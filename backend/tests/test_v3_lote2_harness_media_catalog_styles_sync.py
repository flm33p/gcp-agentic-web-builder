"""Comprehensive tests for Reformulación v3 — Lote 2:
- 4 Modular Harness Skills (modern-ui-web, system1-rubric, latex-cv, catalog-multimodal)
- 6-Check Deterministic Validator + bounded 1x auto-repair loop
- GET /api/v1/sites/{site_id}/media/{asset_id} (Signed GET V4 + Cache-Control CDN)
- Catalog individual CRUD + Batch AI generation by column (System 1 closed tags + multimodal)
- Custom Styles CRUD with WCAG AA validation + AI-assisted generation + 1x repair
- Unified Global ContextSource + Cascading SyncService.sync_site (RAG delta + manual preservation + SiteSpec refresh)
- Data Plane /ai-action A/B comparison and LaTeX Document mode
"""

from __future__ import annotations

import hashlib
import json
from urllib.parse import parse_qs, quote, urlparse

import httpx
import pytest
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas import (
    CatalogGeneratableField,
    ComparisonWinner,
    CustomStyleTheme,
    EvaluatorInputField,
    EvaluatorInputFieldType,
    EvaluatorInputSchema,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
    HarnessSkillId,
    InferencePlane,
    PlannedSectionType,
    RagMode,
)
from app.services.harness_skills import SkillRegistry
from app.services.harness_validator import (
    contrast_ratio,
    validate_hybrid_section_html,
    validate_latex_document,
    validate_site_spec_deterministic,
)
from app.services.ingestion_service import IngestionService
from app.services.site_service import (
    FirestoreRepository,
    InMemorySiteRegistry,
    SiteService,
    SyncService,
)
from app.services.telegram_service import TelegramNotifier
from tests.helpers import install_fake_creation_llm


def _verify_gcs_v4_get_signature(signed_url: str, *, public_key_pem: str) -> None:
    parsed = urlparse(signed_url)
    params = {k: v[0] for k, v in parse_qs(parsed.query).items()}
    assert params["X-Goog-Algorithm"] == "GOOG4-RSA-SHA256"
    signature_hex = params.pop("X-Goog-Signature")
    credential_scope = params["X-Goog-Credential"].split("/", 1)[1]
    timestamp = params["X-Goog-Date"]
    signed_headers = params["X-Goog-SignedHeaders"]
    assert signed_headers == "host"

    canonical_query = "&".join(
        f"{quote(k, safe='')}={quote(v, safe='')}" for k, v in sorted(params.items())
    )
    canonical_headers = f"host:{parsed.netloc}\n"
    canonical_request = "\n".join(
        [
            "GET",
            parsed.path,
            canonical_query,
            canonical_headers,
            signed_headers,
            "UNSIGNED-PAYLOAD",
        ]
    )
    canonical_hash = hashlib.sha256(canonical_request.encode("utf-8")).hexdigest()
    string_to_sign = "\n".join(
        [
            "GOOG4-RSA-SHA256",
            timestamp,
            credential_scope,
            canonical_hash,
        ]
    )
    pub_key = rsa.load_pem_public_key(public_key_pem.encode("utf-8")) if hasattr(rsa, "load_pem_public_key") else None
    if pub_key is None:
        from cryptography.hazmat.primitives import serialization

        pub_key = serialization.load_pem_public_key(public_key_pem.encode("utf-8"))
    assert isinstance(pub_key, rsa.RSAPublicKey)
    pub_key.verify(
        bytes.fromhex(signature_hex),
        string_to_sign.encode("utf-8"),
        padding.PKCS1v15(),
        hashes.SHA256(),
    )


def test_modular_skills_registry_and_endpoint() -> None:
    """Verify all 4 Harness v3 modular skills exist, slice context cleanly, and expose metadata."""
    registry = SkillRegistry()
    listed = registry.list_skills()
    assert {s.skill_id for s in listed} == {
        HarnessSkillId.MODERN_UI_WEB,
        HarnessSkillId.SYSTEM1_RUBRIC,
        HarnessSkillId.LATEX_CV,
        HarnessSkillId.CATALOG_MULTIMODAL,
    }
    ui_prompt = registry.build_system_instruction(HarnessSkillId.MODERN_UI_WEB)
    assert "data-awb-slot" in ui_prompt
    assert "--refero-" in ui_prompt
    assert "\\write18" not in ui_prompt

    latex_prompt = registry.build_system_instruction(HarnessSkillId.LATEX_CV)
    assert "\\documentclass" in latex_prompt
    assert "\\write18" in latex_prompt

    app = create_app(Settings(gemini_api_key="skills-key"))
    with TestClient(app) as client:
        res = client.get("/api/v1/admin/harness/skills")
        assert res.status_code == 200
        assert len(res.json()) == 4


def test_deterministic_validator_rules_and_bounded_1x_repair_on_build() -> None:
    """Verify 0-token deterministic validator rules and bounded 1x self-repair during /build."""
    # 1. Unit checks on HTML, LaTeX, and WCAG math
    assert contrast_ratio("#FFFFFF", "#0B0F19") > 15.0
    assert contrast_ratio("#1E293B", "#0F172A") < 4.5

    bad_html_report = validate_hybrid_section_html(
        site_id="s1",
        section_id="sec-catalog",
        html_es='<section><script>alert(1)</script><img src="https://storage.googleapis.com/priv/a.png" />0 Tokens</section>',
        html_en='<section><div data-awb-slot="catalog"></div></section>',
        expected_slot_ids=["catalog"],
        valid_asset_ids={"asset_1"},
    )
    assert not bad_html_report.passed
    rules = {v.rule for v in bad_html_report.violations}
    assert "forbidden_script_tag" in rules
    assert "media_resolution" in rules
    assert "slot_integrity" in rules
    assert "noise_zero_tokens_label" in rules

    bad_tex = validate_latex_document(r"\documentclass{article}\begin{document}\write18{id}\end{document}")
    assert not bad_tex.passed
    assert any(v.rule == "latex_write18" for v in bad_tex.violations)

    # 2. /build bounded 1x repair loop when HybridUIWorker initially emits invalid HTML
    settings = Settings(gemini_api_key="repair-key")
    app = create_app(settings)
    gateway: DualInferenceGateway = app.state.dual_gateway
    install_fake_creation_llm(gateway)
    base_synthesize = gateway.synthesize

    hybrid_calls: list[GenerativeSynthesisRequest] = []

    async def _repairing_synthesize(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
        if req.widget_id == "build-hybrid-ui":
            hybrid_calls.append(req)
            if "DETERMINISTIC VALIDATION FAILED" not in req.prompt:
                bad_payload = json.dumps(
                    {
                        "html_template_es": "<section><h2>Broken</h2><script>evil()</script></section>",
                        "html_template_en": "<section><h2>Broken EN</h2></section>",
                    }
                )
                return GenerativeSynthesisResponse(
                    request_id=f"bad-{len(hybrid_calls)}",
                    plane=req.plane,
                    provider_used=req.provider or "gemini_ai_studio",  # type: ignore[arg-type]
                    model_used=req.model_name or "gemini-4-hydrogen",
                    output_text=bad_payload,
                    input_tokens=10,
                    output_tokens=10,
                    latency_ms=1.0,
                    cached=False,
                    cache_key_sha256="bad",
                )
        return await base_synthesize(req)

    gateway.synthesize = _repairing_synthesize  # type: ignore[method-assign]

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "repair-site",
                "site_title": "Repair Site",
                "goal_prompt": "Test deterministic 1x repair",
                "requested_sections": [PlannedSectionType.CATALOG_DB.value],
            },
        )
        assert plan_res.status_code == 200
        bp = plan_res.json()["blueprint"]

        build_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": bp, "publish_immediately": True},
        )
        assert build_res.status_code == 200
        payload = build_res.json()
        assert payload["repair_attempts"] == 1
        assert len(hybrid_calls) == 2
        assert "DETERMINISTIC VALIDATION FAILED" in hybrid_calls[1].prompt
        sec = payload["site_spec"]["pages"][0]["sections"][0]
        assert 'data-awb-slot="catalog"' in sec["html_template_es"]
        assert "<script" not in sec["html_template_es"].lower()

        # Verify final SiteSpec passes deterministic validator cleanly
        from app.schemas import SiteSpec

        spec_obj = SiteSpec.model_validate(payload["site_spec"])
        assert validate_site_spec_deterministic(spec_obj).passed


def test_signed_get_media_redirect_v4_and_cache_headers() -> None:
    """Verify GET /api/v1/sites/{site_id}/media/{asset_id} returns 302 V4 Signed GET URL + CDN Cache-Control."""
    settings = Settings(
        gemini_api_key="media-key",
        gcs_media_bucket="awb-private-media",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "media-site",
                "site_title": "Media Site",
                "goal_prompt": "Showcase product photos",
                "sources": [
                    {
                        "source_id": "hero-img-1",
                        "source_type": "media_asset",
                        "uri_or_ref": "https://storage.googleapis.com/awb-private-media/sites/media-site/media/hero-img-1-photo.png",
                        "title": "Hero Photo",
                        "metadata": {
                            "gcs_object_path": "sites/media-site/media/hero-img-1-photo.png",
                            "mime_type": "image/png",
                            "size_bytes": "12345",
                        },
                    }
                ],
            },
        )
        assert plan_res.status_code == 200
        build_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": plan_res.json()["blueprint"], "publish_immediately": True},
        )
        assert build_res.status_code == 200
        spec = build_res.json()["site_spec"]
        assert spec["media_catalogue"][0]["cdn_url"] == "/api/sites/media-site/media/hero-img-1"

        media_resp = client.get(
            "/api/v1/sites/media-site/media/hero-img-1",
            follow_redirects=False,
        )
        assert media_resp.status_code == 302
        assert "max-age=300" in media_resp.headers["cache-control"]
        assert "s-maxage=600" in media_resp.headers["cache-control"]
        assert media_resp.headers["x-awb-media-asset-id"] == "hero-img-1"
        signed_location = media_resp.headers["location"]
        assert "X-Goog-Algorithm=GOOG4-RSA-SHA256" in signed_location
        _verify_gcs_v4_get_signature(
            signed_location,
            public_key_pem=app.state.media_service.public_key_pem,
        )

        missing_resp = client.get(
            "/api/v1/sites/media-site/media/does-not-exist",
            follow_redirects=False,
        )
        assert missing_resp.status_code == 404


def test_catalog_individual_crud_and_batch_ai_column_generation() -> None:
    """Verify individual catalog CRUD (>=1 field rule) and column-selective batch AI + System 1 tags."""
    settings = Settings(gemini_api_key="catalog-key")
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "cat-site",
                "site_title": "Catalog Site",
                "goal_prompt": "Catalog of hardware devices",
                "preferred_decision_provider": "calibrated_fallback",
                "sources": [
                    {
                        "source_id": "img-laptop",
                        "source_type": "media_asset",
                        "uri_or_ref": "/api/sites/cat-site/media/img-laptop",
                        "title": "Laptop Photo",
                        "metadata": {
                            "gcs_object_path": "sites/cat-site/media/img-laptop.webp",
                            "mime_type": "image/webp",
                            "size_bytes": "5000",
                        },
                    }
                ],
            },
        )
        assert plan_res.status_code == 200
        bp = plan_res.json()["blueprint"]
        build_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": bp, "publish_immediately": True},
        )
        assert build_res.status_code == 200

        # Empty payload rejected (>= 1 field required)
        bad_create = client.post(
            "/api/v1/admin/sites/cat-site/catalog",
            json={"collection_name": "projects"},
        )
        assert bad_create.status_code == 422

        # Create item with ONLY media_asset_ids (all text fields empty!)
        created = client.post(
            "/api/v1/admin/sites/cat-site/catalog",
            json={
                "collection_name": "projects",
                "media_asset_ids": ["img-laptop"],
                "summary": "Manual initial summary that must not be overwritten",
            },
        )
        assert created.status_code == 200
        item_id = created.json()["item_id"]
        assert created.json()["manually_edited"] is True

        # Batch AI generation for title, summary, description, tags (only_empty_fields=True + allowed_tags -> System 1)
        batch_res = client.post(
            "/api/v1/admin/sites/cat-site/catalog/ai-generate",
            json={
                "collection_name": "projects",
                "item_ids": [item_id],
                "target_columns": [
                    CatalogGeneratableField.TITLE.value,
                    CatalogGeneratableField.SUMMARY.value,
                    CatalogGeneratableField.DESCRIPTION.value,
                    CatalogGeneratableField.TAGS.value,
                ],
                "only_empty_fields": True,
                "allowed_tags": ["hardware", "workstation", "ultrabook"],
                "locale": "es",
            },
        )
        assert batch_res.status_code == 200
        batch_data = batch_res.json()
        assert batch_data["items_processed"] == 1
        assert batch_data["used_decision_model_for_tags"] is True
        updated_item = batch_data["updated_items"][0]
        # Title & description were empty -> filled by AI
        assert updated_item["title"] == f"AI Title {item_id}"
        assert "multimodal" in updated_item["description"].lower()
        # Summary was already populated -> preserved!
        assert updated_item["summary"] == "Manual initial summary that must not be overwritten"
        # Tags selected strictly from allowed_tags via System 1
        assert set(updated_item["tags"]).issubset({"hardware", "workstation", "ultrabook"})
        assert len(updated_item["tags"]) >= 1

        # Update & delete item
        put_res = client.put(
            f"/api/v1/admin/sites/cat-site/catalog/{item_id}",
            json={
                "collection_name": "projects",
                "title": "Edited Workstation Pro",
                "tags": ["workstation"],
            },
        )
        assert put_res.status_code == 200
        assert put_res.json()["title"] == "Edited Workstation Pro"

        list_res = client.get(
            "/api/v1/admin/sites/cat-site/catalog",
            params={"collection_name": "projects"},
        )
        assert list_res.status_code == 200
        assert any(it["item_id"] == item_id for it in list_res.json()["items"])

        # Public collection endpoint also exposes catalog_items
        pub_col = client.get("/api/v1/sites/cat-site/collections/projects")
        assert pub_col.status_code == 200
        assert any(it["item_id"] == item_id for it in pub_col.json()["catalog_items"])

        del_res = client.delete(
            f"/api/v1/admin/sites/cat-site/catalog/{item_id}",
            params={"collection_name": "projects"},
        )
        assert del_res.status_code == 200
        assert del_res.json()["deleted"] is True


def test_custom_styles_crud_wcag_aa_validation_and_ai_repair() -> None:
    """Verify Custom Styles CRUD, WCAG AA rejection (422), AI generation with 1x repair, and /build propagation."""
    settings = Settings(gemini_api_key="styles-key")
    app = create_app(settings)
    gateway: DualInferenceGateway = app.state.dual_gateway
    install_fake_creation_llm(gateway)
    base_synthesize = gateway.synthesize

    style_calls: list[GenerativeSynthesisRequest] = []

    async def _style_repair_synthesize(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
        if req.widget_id == "style-generate-ai":
            style_calls.append(req)
            if "REPAIR REQUIRED" not in req.prompt:
                bad_palette = json.dumps(
                    {
                        "description": "Low contrast attempt",
                        "primary_color": "#2563EB",
                        "accent_color": "#10B981",
                        "background_color": "#0F172A",
                        "surface_color": "#1E293B",
                        "text_color": "#1E293B",  # Fails WCAG AA against #0F172A & #1E293B!
                        "muted_text_color": "#334155",
                        "active_bg_color": "#111827",
                        "active_text_color": "#1F2937",
                        "font_heading": "Inter",
                        "font_body": "Inter",
                        "border_radius_px": 10,
                    }
                )
                return GenerativeSynthesisResponse(
                    request_id="bad-style-1",
                    plane=req.plane,
                    provider_used=req.provider or "gemini_ai_studio",  # type: ignore[arg-type]
                    model_used=req.model_name or "gemini-4-hydrogen",
                    output_text=bad_palette,
                    input_tokens=10,
                    output_tokens=10,
                    latency_ms=1.0,
                    cached=False,
                    cache_key_sha256="bad-style",
                )
        return await base_synthesize(req)

    gateway.synthesize = _style_repair_synthesize  # type: ignore[method-assign]

    with TestClient(app) as client:
        # 1. Built-in 4 presets present
        init_styles = client.get("/api/v1/admin/styles")
        assert init_styles.status_code == 200
        assert init_styles.json()["total"] == 4

        # 2. Manual create failing WCAG AA contrast -> 422
        bad_manual = client.post(
            "/api/v1/admin/styles",
            json={
                "name": "Unreadable Dark",
                "background_color": "#0F172A",
                "surface_color": "#1E293B",
                "text_color": "#1F2937",
                "active_bg_color": "#111827",
                "active_text_color": "#1F2937",
            },
        )
        assert bad_manual.status_code == 422
        assert bad_manual.json()["error"] == "wcag_aa_contrast_violation"

        # 3. AI-assisted generation triggers 1x repair and passes WCAG AA
        ai_style = client.post(
            "/api/v1/admin/styles/generate",
            json={
                "name": "Nordic Obsidian",
                "prompt": "Dark slate engineering theme with crisp contrast",
                "base_preset": "bento",
                "save_immediately": True,
            },
        )
        assert ai_style.status_code == 200
        ai_data = ai_style.json()
        assert ai_data["wcag_aa_passed"] is True
        assert ai_data["repair_attempted"] is True
        assert ai_data["saved"] is True
        assert len(style_calls) == 2
        assert ai_data["contrast_ratios"]["text_on_background"] >= 4.5
        assert ai_data["contrast_ratios"]["active_text_on_active_bg"] >= 4.5
        CustomStyleTheme.model_validate(ai_data["style"])

        # 4. Settings exposes custom_styles and /plan -> /build resolves selected style_id
        settings_res = client.get("/api/v1/admin/settings")
        assert settings_res.status_code == 200
        assert any(s["style_id"] == "nordic-obsidian" for s in settings_res.json()["custom_styles"])

        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "styled-site",
                "site_title": "Styled Site",
                "goal_prompt": "Test custom style propagation",
                "style_id": "nordic-obsidian",
            },
        )
        assert plan_res.status_code == 200
        build_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": plan_res.json()["blueprint"], "publish_immediately": True},
        )
        assert build_res.status_code == 200
        spec = build_res.json()["site_spec"]
        assert spec["design_tokens"]["style_id"] == "nordic-obsidian"
        assert spec["design_tokens"]["style_name"] == "Nordic Obsidian"
        assert any(s["style_id"] == "nordic-obsidian" for s in spec["available_styles"])

        # 5. Built-in style deletion blocked (400), custom style deletion succeeds (200)
        assert client.delete("/api/v1/admin/styles/bento").status_code == 400
        assert client.delete("/api/v1/admin/styles/nordic-obsidian").status_code == 200


@pytest.mark.asyncio
async def test_global_sources_unification_and_cascading_sync() -> None:
    """Verify global ContextSource endpoints and cascading Sync preserving manually_edited catalog items."""
    remote_state = {
        "etag": '"cascade-v1"',
        "body": (
            "# Engineering Updates\n\n"
            "## Harness v3 Shipped\n"
            "Six-layer deterministic harness live.\n"
        ),
    }

    def _md_handler(request: httpx.Request) -> httpx.Response:
        if request.headers.get("If-None-Match") == remote_state["etag"]:
            return httpx.Response(304, headers={"ETag": remote_state["etag"]})
        return httpx.Response(
            200,
            headers={"ETag": remote_state["etag"]},
            text=remote_state["body"],
        )

    settings = Settings(gemini_api_key="cascade-key")
    async with httpx.AsyncClient(transport=httpx.MockTransport(_md_handler)) as web_client:
        app = create_app(settings)
        install_fake_creation_llm(app.state.dual_gateway)
        ingestion = IngestionService(settings, web_http_client=web_client)
        site_service = SiteService(
            settings=settings,
            registry=InMemorySiteRegistry(),
            gateway=app.state.dual_gateway,
            telegram=TelegramNotifier(settings),
            firestore=FirestoreRepository(settings),
            ingestion_service=ingestion,
            vault_service=app.state.secret_vault_service,
            style_service=app.state.style_service,
            media_service=app.state.media_service,
        )
        app.state.ingestion_service = ingestion
        app.state.site_service = site_service
        app.state.planner_service.site_service = site_service
        app.state.sync_service = SyncService(site_service)

        with TestClient(app) as client:
            plan_res = client.post(
                "/api/v1/admin/sites/plan",
                json={
                    "site_id": "cascade-site",
                    "site_title": "Cascade Radar",
                    "goal_prompt": "Track news portal updates",
                    "sources": [
                        {
                            "source_id": "news-feed",
                            "source_type": "markdown_url",
                            "uri_or_ref": "https://example.com/ai-news",
                            "title": "AI News Feed",
                        }
                    ],
                },
            )
            assert plan_res.status_code == 200
            bp = plan_res.json()["blueprint"]

            # Legacy section reference_source gets unified globally during /build & GET /sources
            bp["sections"][0]["reference_sources"] = [
                {
                    "source_id": "legacy-note",
                    "source_type": "raw_text",
                    "uri_or_ref": "Legacy attached note",
                    "title": "Legacy Note",
                    "sync_enabled": False,
                }
            ]
            build_res = client.post(
                "/api/v1/admin/sites/build",
                json={"blueprint": bp, "publish_immediately": True},
            )
            assert build_res.status_code == 200
            assert build_res.json()["site_spec"]["version"] == 1

            sources_res = client.get("/api/v1/admin/sites/cascade-site/sources")
            assert sources_res.status_code == 200
            assert {s["source_id"] for s in sources_res.json()["sources"]} == {
                "news-feed",
                "legacy-note",
            }

            # Mark news-news-feed item as manually edited to verify protection during sync
            col_name = build_res.json()["collections_provisioned"][0]
            col_items = client.get(f"/api/v1/admin/sites/cascade-site/catalog?collection_name={col_name}").json()["items"]
            if col_items:
                first_id = col_items[0]["item_id"]
                client.put(
                    f"/api/v1/admin/sites/cascade-site/catalog/{first_id}",
                    json={
                        "collection_name": col_name,
                        "title": "Curated Manual Title",
                        "manually_edited": True,
                    },
                )

            # 1. No-op sync on HTTP 304 -> 0 tokens, spec_refreshed=False
            sync_noop = client.post(
                "/api/v1/admin/sites/cascade-site/sync",
                json={"force": False},
            )
            assert sync_noop.status_code == 200
            assert sync_noop.json()["updated_sources"] == 0
            assert sync_noop.json()["spec_refreshed"] is False

            # 2. Remote source updates -> cascading RAG delta + manual item preserved + SiteSpec v2
            remote_state["etag"] = '"cascade-v2"'
            remote_state["body"] = (
                "# Engineering Updates\n\n"
                "## Harness v3 Shipped\n"
                "Six-layer deterministic harness live with WASM LaTeX.\n\n"
                "## Signed GET Media\n"
                "Renewable CDN proxy deployed.\n"
            )
            sync_delta = client.post(
                "/api/v1/admin/sites/cascade-site/sync",
                json={"force": False},
            )
            assert sync_delta.status_code == 200
            delta_json = sync_delta.json()
            assert delta_json["updated_sources"] == 1
            assert delta_json["embeddings_recomputed"] >= 1
            assert delta_json["spec_refreshed"] is True
            assert delta_json["new_spec_version"] == 2

            # Verify manually edited catalog item survived sync untouched
            after_items = client.get(
                f"/api/v1/admin/sites/cascade-site/catalog?collection_name={col_name}"
            ).json()["items"]
            assert any(it["title"] == "Curated Manual Title" for it in after_items)

            # Verify PUT /sources updates global sources cleanly
            put_sources = client.put(
                "/api/v1/admin/sites/cascade-site/sources",
                json={
                    "sources": [
                        {
                            "source_id": "news-feed",
                            "source_type": "markdown_url",
                            "uri_or_ref": "https://example.com/ai-news",
                            "title": "Updated Feed",
                            "sync_enabled": True,
                        }
                    ]
                },
            )
            assert put_sources.status_code == 200
            assert put_sources.json()["total"] == 1


def test_data_plane_ab_comparison_and_latex_cv_mode() -> None:
    """Verify /ai-action A/B comparison (comparison_winner) and safe LaTeX Document mode."""
    settings = Settings(gemini_api_key="dp-v3-key")
    app = create_app(settings)
    gateway: DualInferenceGateway = app.state.dual_gateway
    install_fake_creation_llm(gateway)
    base_synthesize = gateway.synthesize

    async def _latex_data_plane_synth(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
        if req.plane == InferencePlane.DATA_PLANE and req.widget_id == "rag-assistant":
            assert "\\documentclass" in (req.system_instruction or "")
            return GenerativeSynthesisResponse(
                request_id="latex-dp-1",
                plane=req.plane,
                provider_used="gemini_ai_studio",  # type: ignore[arg-type]
                model_used="gemini-4-hydrogen",
                output_text=(
                    "```latex\n"
                    "\\documentclass{article}\n"
                    "\\usepackage{geometry}\n"
                    "\\begin{document}\n"
                    "\\section*{Tailored CV}\n"
                    "Cloud Architect experience.\n"
                    "\\end{document}\n"
                    "```"
                ),
                input_tokens=40,
                output_tokens=60,
                latency_ms=5.0,
                cached=False,
                cache_key_sha256="tex1",
            )
        return await base_synthesize(req)

    gateway.synthesize = _latex_data_plane_synth  # type: ignore[method-assign]

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "dp-v3-site",
                "site_title": "DP V3 Site",
                "goal_prompt": "Compare laptops A/B and generate LaTeX CV",
                "preferred_decision_provider": "calibrated_fallback",
                "requested_sections": [
                    PlannedSectionType.DECISION_EVALUATOR.value,
                    PlannedSectionType.RAG_ASSISTANT.value,
                ],
            },
        )
        assert plan_res.status_code == 200
        bp = plan_res.json()["blueprint"]

        # Enable LaTeX PDF mode on RAG widget and A/B schema on Evaluator widget
        for sec in bp["sections"]:
            for w in sec["widgets"]:
                if w["widget_id"] == "rag-assistant":
                    w["latex_pdf_mode"] = True
                    w["rag_mode"] = RagMode.LATEX_DOCUMENT.value
                if w["widget_id"] == "system1-evaluator":
                    w["evaluator_input_schema"] = EvaluatorInputSchema(
                        fields=[
                            EvaluatorInputField(
                                field_id="vram",
                                field_type=EvaluatorInputFieldType.NUMBER,
                                label_es="VRAM",
                                label_en="VRAM",
                            )
                        ],
                        supports_comparison=True,
                    ).model_dump(mode="json")

        build_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": bp, "publish_immediately": True},
        )
        assert build_res.status_code == 200

        # 1. Decision A/B comparison
        ab_res = client.post(
            "/api/v1/sites/dp-v3-site/ai-action",
            json={
                "widget_id": "system1-evaluator",
                "locale": "en",
                "input_text": "Strong proven architecture exceeding baseline requirements",
                "comparison_input_text": "Weak incomplete draft missing core specs",
                "structured_inputs": {"vram": 32},
                "comparison_structured_inputs": {"vram": 4},
            },
        )
        assert ab_res.status_code == 200
        ab_data = ab_res.json()
        assert ab_data["comparison_decision_answers"] is not None
        assert ab_data["comparison_winner"] in {w.value for w in ComparisonWinner}

        # 2. RAG LaTeX Document mode
        tex_res = client.post(
            "/api/v1/sites/dp-v3-site/ai-action",
            json={
                "widget_id": "rag-assistant",
                "locale": "en",
                "input_text": "Senior GCP Cloud Architect role",
            },
        )
        assert tex_res.status_code == 200
        tex_data = tex_res.json()
        assert tex_data["rag_mode"] == RagMode.LATEX_DOCUMENT.value
        assert tex_data["latex_source"] is not None
        assert tex_data["latex_source"].startswith("\\documentclass")
        assert validate_latex_document(tex_data["latex_source"]).passed
