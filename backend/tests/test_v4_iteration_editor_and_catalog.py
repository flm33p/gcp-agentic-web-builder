"""Tests for v4 features: iteration mode, content editor, ephemeral refs, visual harness, selectable styles, and catalog categories."""

from __future__ import annotations

import json
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.api import HarnessExecuteRequest
from app.schemas.blueprint import (
    CatalogSectionConfig,
    ContextSource,
    DesignTokens,
    SiteBlueprint,
    SpecialSectionSpec,
    SyncSourcesSectionConfig,
)
from app.schemas.common import (
    CatalogGeneratableField,
    DecisionProvider,
    DeploymentTarget,
    GenerativeProvider,
    HarnessEventKind,
    HarnessRunMode,
    LocaleCode,
    PageBlockKind,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
    SyncInterval,
)
from app.schemas.site_spec import PageBlockSpec
from app.services.design_tokens_service import build_google_fonts_stylesheet_url
from app.services.html_sanitizer import sanitize_free_html, sanitize_scoped_css
from app.services.ingestion_service import IngestionService
from tests.helpers import FakeCreationController, install_fake_creation_llm
from tests.test_v3_unified_e2e_devsecops import _strip_strings_and_comments


def _make_settings() -> Settings:
    return Settings(
        app_env="test",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
    )


def _parse_sse_events(lines: list[str]) -> list[dict[str, Any]]:
    return [json.loads(line[6:]) for line in lines if line.startswith("data: ")]


def _base_blueprint(
    *,
    site_id: str = "v4-site",
    blueprint_id: str = "bp-v4-site",
    special_sections: list[SpecialSectionSpec] | None = None,
    selectable_style_ids: list[str] | None = None,
) -> SiteBlueprint:
    now = datetime.now(UTC)
    return SiteBlueprint(
        blueprint_id=blueprint_id,
        site_id=site_id,
        subdomain=site_id,
        site_title="V4 Visual Portfolio",
        site_description="Portfolio de arquitectura e IA",
        general_instructions="Diseña una web moderna y visual con hero dividido y métricas.",
        recommended_theme=StyleTheme.BENTO,
        style_id="bento",
        show_theme_selector=True,
        selectable_style_ids=selectable_style_ids or [],
        design_tokens=DesignTokens(theme=StyleTheme.BENTO, style_id="bento"),
        deployment_target=DeploymentTarget.GCP_PRIMARY,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        special_sections=special_sections or [],
        created_at=now,
        updated_at=now,
    )


def test_html_sanitizer_preserves_visual_media_download_svg_and_strips_scripts() -> None:
    """Rich media, PDF download links, SVG gradients, and CSS proxy URLs must survive nh3 while XSS is stripped."""
    raw_html = (
        '<section class="awb-hero-split">'
        '<div class="awb-media-frame"><video controls preload="metadata" poster="/api/sites/s1/media/p1">'
        '<source src="/api/sites/s1/media/demo" type="video/mp4"></video></div>'
        '<a class="awb-cta" href="/api/sites/s1/media/cv_pdf" download="cv.pdf" onclick="evil()">Descargar CV</a>'
        '<button type="button">Acción</button>'
        '<svg viewBox="0 0 120 40"><defs>'
        '<linearGradient id="g1" gradientUnits="userSpaceOnUse">'
        '<stop offset="0%" stop-color="#2563EB"/><stop offset="100%" stop-color="#10B981"/>'
        '</linearGradient></defs>'
        '<rect x="0" y="0" width="120" height="40" fill="url(#g1)"/></svg>'
        '<script>alert(1)</script>'
        "</section>"
    )
    cleaned = sanitize_free_html(raw_html)
    assert "<video" in cleaned
    assert '<source src="/api/sites/s1/media/demo"' in cleaned
    assert 'download="cv.pdf"' in cleaned
    assert '<button type="button">' in cleaned
    assert "<linearGradient" in cleaned
    assert "<script" not in cleaned.lower()
    assert "onclick" not in cleaned.lower()

    css = sanitize_scoped_css(
        ".hero { background-image: url(/api/sites/s1/media/bg); } @container (min-width: 500px) { .hero { padding: 2rem; } }",
        "hero-1",
    )
    assert 'url("/api/sites/s1/media/bg")' in css
    assert '@container (min-width: 500px)' in css


def test_build_google_fonts_stylesheet_url_dedupes_and_skips_system_fonts() -> None:
    """Google Fonts URL builder deduplicates custom fonts and omits system stacks."""
    url = build_google_fonts_stylesheet_url("Space Grotesk", "Inter, sans-serif")
    assert url is not None
    assert "Space+Grotesk:wght@" in url
    assert "Inter:wght@" in url

    same = build_google_fonts_stylesheet_url("JetBrains Mono", "JetBrains Mono")
    assert same is not None
    assert same.count("JetBrains+Mono") == 1

    assert build_google_fonts_stylesheet_url("system-ui", "Arial, sans-serif") is None


def test_put_site_content_updates_text_code_protects_special_slot_and_rolls_back() -> None:
    """PUT /sites/{id}/content updates free HTML/CSS at 0 tokens, protects special slots, and versions for rollback."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)
    client = TestClient(app)

    bp = _base_blueprint(
        site_id="v4-content-edit",
        blueprint_id="bp-v4-content-edit",
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-main",
                kind=SpecialSectionKind.CATALOG,
                title="Proyectos",
                catalog_config=CatalogSectionConfig(collection_name="projects"),
            )
        ],
    )
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_res:
        events = _parse_sse_events(list(stream_res.iter_lines()))
    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    spec_v1 = app.state.site_registry.specs[bp.site_id]
    blocks = list(spec_v1.pages[0].blocks)
    free_idx = next(i for i, b in enumerate(blocks) if b.kind == PageBlockKind.FREE_HTML)
    slot_idx = next(i for i, b in enumerate(blocks) if b.kind == PageBlockKind.SPECIAL_SLOT)
    orig_slot_dump = blocks[slot_idx].model_dump(mode="json")

    blocks[free_idx] = PageBlockSpec(
        block_id=blocks[free_idx].block_id,
        kind=PageBlockKind.FREE_HTML,
        order=free_idx,
        html_i18n={
            "es": '<section class="awb-hero"><h1>Título Editado Manualmente</h1><script>xss()</script></section>',
            "en": '<section class="awb-hero"><h1>Manually Edited Title</h1></section>',
        },
        scoped_css=".awb-hero { border-color: var(--awb-primary); }",
    )
    # Tamper attempt on special_slot component_kind must be ignored & original slot preserved
    blocks[slot_idx] = blocks[slot_idx].model_copy(update={"html_i18n": {"es": "<b>tamper</b>"}})

    edit_resp = client.put(
        f"/api/v1/admin/sites/{bp.site_id}/content",
        json={
            "title_i18n": {"es": "Portfolio Editado", "en": "Edited Portfolio"},
            "meta_description_i18n": {"es": "Meta ES", "en": "Meta EN"},
            "blocks": [b.model_dump(mode="json") for b in blocks],
            "change_summary": "Edición manual de prueba",
        },
    )
    assert edit_resp.status_code == 200
    payload = edit_resp.json()
    assert payload["version"] == spec_v1.version + 1
    assert any("nh3" in w for w in payload["warnings"])

    spec_v2 = app.state.site_registry.specs[bp.site_id]
    edited_free = next(b for b in spec_v2.pages[0].blocks if b.block_id == blocks[free_idx].block_id)
    assert "Título Editado Manualmente" in edited_free.html_i18n["es"]
    assert "<script" not in edited_free.html_i18n["es"].lower()
    preserved_slot = next(b for b in spec_v2.pages[0].blocks if b.kind == PageBlockKind.SPECIAL_SLOT)
    assert preserved_slot.component is not None
    assert preserved_slot.component.component_id == orig_slot_dump["component"]["component_id"]
    assert preserved_slot.html_i18n == orig_slot_dump["html_i18n"]

    # Rollback to v1 works cleanly
    rb_resp = client.post(f"/api/v1/admin/sites/{bp.site_id}/versions/{spec_v1.version}/restore")
    assert rb_resp.status_code == 200
    assert rb_resp.json()["site_spec"]["version"] == spec_v2.version + 1


def test_harness_iteration_mode_and_ephemeral_reference_images_not_persisted() -> None:
    """Editing a published site iterates with existing blocks in prompt; ephemeral reference images never persist."""
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _base_blueprint(site_id="v4-iterate-site", blueprint_id="bp-v4-iterate")
    # 1. Initial creation
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_res:
        events_v1 = _parse_sse_events(list(stream_res.iter_lines()))
    assert events_v1[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    # 2. Iteration with ephemeral visual reference image (base64, never stored to GCS/Firestore)
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={
            "blueprint": bp.model_dump(mode="json"),
            "iteration_mode": HarnessRunMode.ITERATE.value,
            "iteration_instructions": "Haz el hero más contrastado y añade sección de logros.",
            "ephemeral_reference_images": [
                {
                    "source_id": "ephemeral-ref-1",
                    "mime_type": "image/png",
                    "inline_base64": "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=",
                    "alt_text": "inspo.png",
                }
            ],
        },
    ) as stream_res:
        events_v2 = _parse_sse_events(list(stream_res.iter_lines()))
    assert events_v2[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    design_calls = [c for c in ctrl.calls if c.widget_id == "harness-design"]
    assert len(design_calls) == 2
    second_call = design_calls[1]
    assert "MODE: ITERATE ON EXISTING WEBSITE" in second_call.prompt
    assert "Haz el hero más contrastado" in second_call.prompt
    assert any(ref.source_id == "ephemeral-ref-1" for ref in second_call.multimodal_refs)

    # Verify ephemeral image is NOT persisted in SiteSpec media_catalogue, sources, blueprint, or checkpoints
    live_spec = app.state.site_registry.specs[bp.site_id]
    live_bp = app.state.site_registry.blueprints[bp.site_id]
    assert all(m.asset_id != "ephemeral-ref-1" for m in live_spec.media_catalogue)
    assert all(s.source_id != "ephemeral-ref-1" for s in live_spec.sources)
    assert all(s.source_id != "ephemeral-ref-1" for s in live_bp.general_reference_sources)
    run_id = events_v2[-1]["run_id"]
    run_rec = app.state.site_registry.runs[run_id]
    assert "ephemeral-ref-1" not in json.dumps(run_rec.checkpoint_state)

    # 3. Explicit regenerate from scratch ignores previous blocks
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={
            "blueprint": bp.model_dump(mode="json"),
            "iteration_mode": HarnessRunMode.REGENERATE.value,
        },
    ) as stream_res:
        events_v3 = _parse_sse_events(list(stream_res.iter_lines()))
    assert events_v3[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    assert "MODE: ITERATE ON EXISTING WEBSITE" not in ctrl.calls[-1].prompt


@pytest.mark.asyncio
async def test_sync_sources_can_iterate_sibling_blocks_and_preserve_special_slots() -> None:
    """Syncing an updated external source can update sibling free_html blocks across the page while keeping slots."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {"etag": '"v1"', "body": "# CV\nRol: Backend Engineer."}

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"], headers={"ETag": feed_state["etag"]})

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )

    bp = _base_blueprint(
        site_id="v4-sync-iterate",
        blueprint_id="bp-v4-sync-iterate",
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-keep",
                kind=SpecialSectionKind.CATALOG,
                title="Proyectos",
                catalog_config=CatalogSectionConfig(collection_name="projects"),
            ),
            SpecialSectionSpec(
                section_id="feed-1",
                kind=SpecialSectionKind.SYNC_SOURCES,
                title="Bio Sync",
                instructions="Mantén el perfil actualizado",
                sync_config=SyncSourcesSectionConfig(
                    source_urls=[
                        ContextSource(
                            source_id="src-cv",
                            source_type=SourceType.MARKDOWN_URL,
                            uri_or_ref="https://example.com/cv.md",
                            sync_enabled=True,
                        )
                    ],
                    sync_interval=SyncInterval.EVERY_24H,
                ),
            ),
        ],
    )
    sse_lines: list[str] = []
    async for chunk in app.state.harness_service.execute_stream(HarnessExecuteRequest(blueprint=bp)):
        sse_lines.extend(chunk.splitlines())
    events = _parse_sse_events(sse_lines)
    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    spec_v1 = app.state.site_registry.specs[bp.site_id]
    hero_block = next(b for b in spec_v1.pages[0].blocks if b.kind == PageBlockKind.FREE_HTML)

    # Even if sync LLM tries to target hero_block by block_id, sync strictly protects hero
    # and writes the update into an isolated source_section_id="feed-1" block.
    ctrl.raw_override_by_widget["sync-patch"] = json.dumps(
        {
            "blocks": [
                {
                    "block_id": hero_block.block_id,
                    "html_i18n": {
                        "es": '<section class="awb-card"><h2>Principal AI Architect</h2></section>',
                        "en": '<section class="awb-card"><h2>Principal AI Architect</h2></section>',
                    },
                    "scoped_css": ".awb-card { border-left: 4px solid var(--awb-primary); }",
                }
            ]
        }
    )

    feed_state["etag"] = '"v2"'
    feed_state["body"] = "# CV\nRol: Principal AI Architect."
    res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert res["status"] == "patched"
    spec_v2 = app.state.site_registry.specs[bp.site_id]
    preserved_hero = next(b for b in spec_v2.pages[0].blocks if b.block_id == hero_block.block_id)
    assert preserved_hero.html_i18n == hero_block.html_i18n
    synced_blocks = [b for b in spec_v2.pages[0].blocks if b.source_section_id == "feed-1"]
    assert len(synced_blocks) == 1
    assert "Principal AI Architect" in synced_blocks[0].html_i18n["es"]
    assert any(
        b.kind == PageBlockKind.SPECIAL_SLOT and b.slot_section_id == "cat-keep"
        for b in spec_v2.pages[0].blocks
    )


def test_selectable_styles_filtering_and_custom_style_design_md_persistence() -> None:
    """Selectable theme chips filter available_styles (locking active style) and styles persist DESIGN.md."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)
    client = TestClient(app)

    create_style = client.post(
        "/api/v1/admin/styles",
        json={
            "name": "Cobalto Editorial V4",
            "base_preset": StyleTheme.BENTO.value,
            "primary_color": "#2563EB",
            "accent_color": "#10B981",
            "background_color": "#0B0F19",
            "surface_color": "#111827",
            "text_color": "#F8FAFC",
            "muted_text_color": "#CBD5E1",
            "active_bg_color": "#2563EB",
            "active_text_color": "#FFFFFF",
            "custom_design_md": "# Brand Tokens\n--awb-primary: #2563EB;",
            "custom_css_vars": {"--awb-glow": "0 0 24px rgba(37,99,235,0.4)"},
        },
    )
    assert create_style.status_code == 200
    created_style = create_style.json()
    assert created_style["custom_design_md"] == "# Brand Tokens\n--awb-primary: #2563EB;"
    assert created_style["custom_css_vars"]["--awb-glow"] == "0 0 24px rgba(37,99,235,0.4)"

    bp = _base_blueprint(
        site_id="v4-styles-site",
        blueprint_id="bp-v4-styles",
        selectable_style_ids=["obsidian"],
    )
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_res:
        events = _parse_sse_events(list(stream_res.iter_lines()))
    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    spec = app.state.site_registry.specs[bp.site_id]
    style_ids = {s.style_id for s in spec.available_styles}
    assert style_ids == {"bento", "obsidian"}  # Active style + selected style only

    state_resp = client.patch(
        f"/api/v1/admin/sites/{bp.site_id}/state",
        json={"selectable_style_ids": ["minimal", created_style["style_id"]]},
    )
    assert state_resp.status_code == 200
    updated_ids = {
        s["style_id"] for s in state_resp.json()["site_spec"]["available_styles"]
    }
    assert updated_ids == {"bento", "minimal", created_style["style_id"]}


def test_catalog_category_crud_public_filter_and_batch_dry_run_preview() -> None:
    """Catalog supports category CRUD, dual category+tag public filtering, and dry-run batch AI diff preview."""
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _base_blueprint(
        site_id="v4-catalog-site",
        blueprint_id="bp-v4-catalog",
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-1",
                kind=SpecialSectionKind.CATALOG,
                title="Proyectos",
                catalog_config=CatalogSectionConfig(collection_name="projects"),
            )
        ],
    )
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_res:
        events = _parse_sse_events(list(stream_res.iter_lines()))
    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    r1 = client.post(
        f"/api/v1/admin/sites/{bp.site_id}/catalog",
        json={
            "collection_name": "projects",
            "title": "App Móvil",
            "category": "En desarrollo",
            "tags": ["Flutter", "Python"],
        },
    )
    assert r1.status_code == 200
    assert r1.json()["category"] == "En desarrollo"

    r2 = client.post(
        f"/api/v1/admin/sites/{bp.site_id}/catalog",
        json={
            "collection_name": "projects",
            "title": "Motor Cloud",
            "category": "Completado",
            "tags": ["Python", "GCP"],
        },
    )
    assert r2.status_code == 200
    item2_id = r2.json()["item_id"]

    # Public combined category + tag filter
    pub = client.get(
        f"/api/v1/sites/{bp.site_id}/collections/projects",
        params={"category": "En desarrollo", "tag": "Python"},
    )
    assert pub.status_code == 200
    assert pub.json()["total"] == 1
    assert pub.json()["items"][0]["title"] == "App Móvil"

    # Batch dry-run preview returns diffs & System 1 category choice without mutating item
    r3 = client.post(
        f"/api/v1/admin/sites/{bp.site_id}/catalog",
        json={
            "collection_name": "projects",
            "title": "Proyecto Sin Categoría",
        },
    )
    assert r3.status_code == 200
    item3_id = r3.json()["item_id"]

    ctrl.raw_override_by_widget["catalog-batch-generate"] = json.dumps(
        {
            "items": [
                {
                    "item_id": item3_id,
                    "summary": "Resumen generado en vista previa.",
                }
            ]
        }
    )
    dry_resp = client.post(
        f"/api/v1/admin/sites/{bp.site_id}/catalog/ai-generate",
        json={
            "collection_name": "projects",
            "item_ids": [item3_id],
            "target_columns": [
                CatalogGeneratableField.CATEGORY.value,
                CatalogGeneratableField.SUMMARY.value,
            ],
            "allowed_categories": ["En desarrollo", "Completado"],
            "only_empty_fields": True,
            "dry_run": True,
        },
    )
    assert dry_resp.status_code == 200
    dry_json = dry_resp.json()
    assert dry_json["dry_run"] is True
    assert dry_json["used_decision_model_for_category"] is True
    assert len(dry_json["changes"]) == 2

    # Dry-run MUST NOT persist changes to registry
    listing_after_dry = client.get(
        f"/api/v1/admin/sites/{bp.site_id}/catalog",
        params={"collection_name": "projects"},
    )
    item3_stored = next(
        it for it in listing_after_dry.json()["items"] if it["item_id"] == item3_id
    )
    assert item3_stored["category"] is None
    assert item3_stored["summary"] is None
    assert item2_id != item3_id


def test_list_plans_cold_start_hydrates_published_specs_from_firestore() -> None:
    """Cold-start GET /admin/plans hydrates registry.specs so has_published_site=True and _admin_plans wins."""
    app = create_app(_make_settings())
    older_bp = _base_blueprint(
        site_id="cold-site",
        blueprint_id="bp-cold-site",
    ).model_dump(mode="json")
    fresher_bp = {
        **older_bp,
        "site_title": "Updated Draft Title From _admin_plans",
    }
    published_spec = {
        "spec_id": "spec-cold-site-v1",
        "site_id": "cold-site",
        "blueprint_id": "bp-cold-site",
        "subdomain": "cold-site",
        "deployment_target": "gcp_primary",
        "is_root_portfolio": False,
        "maintenance_mode": False,
        "live_urls": ["https://web.example.test/sites/cold-site"],
        "published_at": datetime.now(UTC).isoformat(),
    }

    class _MockRemoteFirestore:
        def is_remote_enabled(self) -> bool:
            return True

        async def list_documents(self, collection_path: str, page_size: int = 100):
            if collection_path == "sites":
                return [
                    {
                        "site_id": "cold-site",
                        "blueprint": older_bp,
                        "site_spec": published_spec,
                    }
                ]
            if collection_path == "_admin_plans":
                return [fresher_bp]
            return []

        async def get_document(self, doc_path: str):
            return None

        async def upsert_document(self, doc_path: str, data: dict):
            return True

        async def delete_document(self, doc_path: str):
            return True

    app.state.site_service.firestore = _MockRemoteFirestore()
    client = TestClient(app)

    plans_resp = client.get("/api/v1/admin/plans")
    assert plans_resp.status_code == 200
    body = plans_resp.json()
    assert body["total"] == 1
    plan_summary = body["plans"][0]
    assert plan_summary["blueprint_id"] == "bp-cold-site"
    assert plan_summary["has_published_site"] is True
    assert plan_summary["site_title"] == "Updated Draft Title From _admin_plans"
    assert "cold-site" in app.state.site_registry.specs


def _assert_balanced_delimiters(source: str, path: Path) -> None:
    """Lightweight syntax sanity check for Dart/MJS files when flutter/node are unavailable."""
    stripped = _strip_strings_and_comments(source, is_js=path.suffix in {".mjs", ".ts", ".tsx"})
    assert stripped.count("{") == stripped.count("}"), f"Unbalanced {{}} in {path}"
    assert stripped.count("(") == stripped.count(")"), f"Unbalanced () in {path}"
    assert stripped.count("[") == stripped.count("]"), f"Unbalanced [] in {path}"


def test_admin_content_editor_auth_proxy_and_dialog_contracts() -> None:
    """Regression contracts for Admin OIDC tokens on /spec & /health, proxy no-store, and editor UX."""
    repo_root = Path(__file__).resolve().parents[2]
    api_client = (
        repo_root / "admin_panel" / "lib" / "data" / "services" / "admin_api_client.dart"
    )
    repo_dart = (
        repo_root / "admin_panel" / "lib" / "data" / "repositories" / "admin_repository.dart"
    )
    wizard_vm = (
        repo_root
        / "admin_panel"
        / "lib"
        / "ui"
        / "features"
        / "project_wizard"
        / "view_models"
        / "project_wizard_view_model.dart"
    )
    wizard_view = (
        repo_root
        / "admin_panel"
        / "lib"
        / "ui"
        / "features"
        / "project_wizard"
        / "views"
        / "project_wizard_view.dart"
    )
    editor_dialog = (
        repo_root
        / "admin_panel"
        / "lib"
        / "ui"
        / "core"
        / "widgets"
        / "site_content_editor_dialog.dart"
    )
    proxy_mjs = repo_root / "admin_panel" / "proxy" / "server.mjs"

    api_client_src = api_client.read_text(encoding="utf-8")
    repo_src = repo_dart.read_text(encoding="utf-8")
    wizard_vm_src = wizard_vm.read_text(encoding="utf-8")
    wizard_view_src = wizard_view.read_text(encoding="utf-8")
    editor_src = editor_dialog.read_text(encoding="utf-8")
    proxy_src = proxy_mjs.read_text(encoding="utf-8")

    # 1. AdminApiClient forwards googleIdToken via _requestJson and getPublishedSiteSpec
    request_json_section = api_client_src.split("Future<T> _requestJson<T>(", 1)[1].split(
        "Future<AdminAuthConfig> fetchAuthConfig(", 1
    )[0]
    assert "String? googleIdToken" in request_json_section
    assert "_buildHeaders(" in request_json_section
    assert "googleIdToken: googleIdToken" in request_json_section

    spec_section = api_client_src.split("Future<SiteSpec> getPublishedSiteSpec(", 1)[1].split(
        "Future<Uint8List> downloadSiteZip", 1
    )[0]
    assert "String? googleIdToken" in spec_section
    assert "googleIdToken: googleIdToken" in spec_section

    # 2. AdminRepository forwards session.googleIdToken in getHealth and getPublishedSiteSpec
    health_section = repo_src.split("Future<HealthResponse> getHealth()", 1)[1].split(
        "Future<ListSitesResponse> listSites(", 1
    )[0]
    assert "googleIdToken: session.googleIdToken" in health_section

    repo_spec_section = repo_src.split("Future<SiteSpec> getPublishedSiteSpec(", 1)[1].split(
        "Future<Uint8List> exportSiteZip(", 1
    )[0]
    assert "googleIdToken: session.googleIdToken" in repo_spec_section

    # 3. ProjectWizardViewModel & View surface errors and loading state instead of silent no-op
    assert "bool get isLoadingPublishedSpec => _isLoadingPublishedSpec;" in wizard_vm_src
    fetch_section = wizard_vm_src.split("Future<SiteSpec?> fetchCurrentPublishedSpec()", 1)[
        1
    ].split("void setIterationInstructions(", 1)[0]
    assert "_setFeedback(" in fetch_section
    assert "FeedbackSeverity.error" in fetch_section
    assert "vm.isLoadingPublishedSpec" in wizard_view_src
    assert "widget.onSitePublished?.call();" in wizard_view_src

    # 4. SiteContentEditorDialog preserves Text Mode base HTML & triggers setState on tab switch
    assert "_textModeBaseHtml" in editor_src
    assert "setState(_refreshSegmentsFromActiveBlock)" in editor_src

    # 5. Admin proxy strips upstream Cache-Control and sets no-store on non-SSE API responses
    assert 'lower !== "cache-control"' in proxy_src
    assert 'respHeaders["Cache-Control"] = "no-store";' in proxy_src

    for file_path in (api_client, wizard_vm, wizard_view, editor_dialog, proxy_mjs):
        _assert_balanced_delimiters(file_path.read_text(encoding="utf-8"), file_path)


@pytest.mark.asyncio
async def test_style_service_preserves_preset_borders() -> None:
    """Verify StyleService resolves preset-authentic border_color values."""
    from app.schemas.common import StyleTheme
    from app.services.design_tokens_service import design_tokens_for_theme
    from app.services.style_service import StyleService

    settings = Settings(app_env="test")
    app = create_app(settings)
    style_svc = StyleService(
        settings=settings,
        gateway=app.state.dual_gateway,
        firestore=app.state.firestore_repository,
    )
    brutalist = await style_svc.resolve_design_tokens(StyleTheme.BRUTALIST, "brutalist")
    obsidian = await style_svc.resolve_design_tokens(StyleTheme.OBSIDIAN, "obsidian")
    terminal = await style_svc.resolve_design_tokens(StyleTheme.TERMINAL, "terminal")
    assert brutalist.border_color == design_tokens_for_theme(StyleTheme.BRUTALIST).border_color
    assert obsidian.border_color == design_tokens_for_theme(StyleTheme.OBSIDIAN).border_color
    assert terminal.border_color == design_tokens_for_theme(StyleTheme.TERMINAL).border_color


def test_web_engine_and_dart_static_contracts() -> None:
    """Static delimiter balance and regression contracts across modified web_engine and Dart files."""
    repo_root = Path(__file__).resolve().parents[2]
    toolbar_tsx = repo_root / "web_engine" / "src" / "components" / "islands" / "ThemeLocaleToolbar.tsx"
    exp_tsx = repo_root / "web_engine" / "src" / "components" / "islands" / "SiteExperience.tsx"
    grid_tsx = repo_root / "web_engine" / "src" / "components" / "islands" / "FilterableCardGrid.tsx"
    maint_tsx = repo_root / "web_engine" / "src" / "components" / "islands" / "MaintenanceScreen.tsx"
    tokens_ts = repo_root / "web_engine" / "src" / "lib" / "design-tokens.ts"
    catalog_ts = repo_root / "web_engine" / "src" / "lib" / "catalog-helpers.ts"
    web_test_ts = repo_root / "web_engine" / "tests" / "web_engine.test.ts"
    wizard_view = (
        repo_root / "admin_panel" / "lib" / "ui" / "features" / "project_wizard" / "views" / "project_wizard_view.dart"
    )
    cat_editor = (
        repo_root / "admin_panel" / "lib" / "ui" / "core" / "widgets" / "catalog_editor_panel.dart"
    )
    admin_repo = (
        repo_root / "admin_panel" / "lib" / "data" / "repositories" / "admin_repository.dart"
    )

    assert "bg-zinc-950/92" not in toolbar_tsx.read_text(encoding="utf-8")
    assert "awb-sticky-nav" in exp_tsx.read_text(encoding="utf-8")
    assert "bg-awb-bg/85" not in exp_tsx.read_text(encoding="utf-8")
    assert "bg-awb-surface/60" not in grid_tsx.read_text(encoding="utf-8")
    assert 'event.key === "Escape"' in grid_tsx.read_text(encoding="utf-8")
    assert "bg-awb-bg/60" not in maint_tsx.read_text(encoding="utf-8")
    assert "catalog_translate_chip_" in wizard_view.read_text(encoding="utf-8")
    cat_editor_src = cat_editor.read_text(encoding="utf-8")
    assert "translations: Map<String, dynamic>.from(updated.translations)" in cat_editor_src
    assert "catalog_batch_allow_new_items" in cat_editor_src
    assert "existingItemId: null" in cat_editor_src

    for path in (
        toolbar_tsx,
        exp_tsx,
        grid_tsx,
        maint_tsx,
        tokens_ts,
        catalog_ts,
        web_test_ts,
        wizard_view,
        cat_editor,
        admin_repo,
    ):
        _assert_balanced_delimiters(path.read_text(encoding="utf-8"), path)


@pytest.mark.asyncio
async def test_catalog_batch_generate_proposes_and_persists_new_items() -> None:
    """Batch catalog AI generation can propose new items on empty catalogs and complement existing ones."""
    from app.schemas.api import CatalogBatchGenerateRequest, UpsertCatalogItemRequest

    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    bp = _base_blueprint(
        site_id="v4-catalog-new-items",
        blueprint_id="bp-v4-catalog-new-items",
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-1",
                kind=SpecialSectionKind.CATALOG,
                title="Catálogo",
                catalog_config=CatalogSectionConfig(collection_name="projects"),
            )
        ],
    )
    await app.state.site_service.save_blueprint(bp)

    # 1) Empty catalog + allow_new_items=True + dry_run=True
    ctrl.raw_override_by_widget["catalog-batch-generate"] = json.dumps(
        {
            "items": [],
            "new_items": [
                {
                    "title": "Motor Edge Serverless",
                    "category": "Cloud",
                    "summary": "Despliegue global a $0/mes.",
                    "tags": ["Serverless", "Cloud"],
                },
                {
                    "title": "Guardrail System 1",
                    "category": "Seguridad",
                    "summary": "Validación determinista en 100 ms.",
                    "tags": ["IA"],
                },
                {
                    "title": "Extra No Solicitado",
                    "category": "Cloud",
                    "summary": "Debe recortarse por new_items_count=2.",
                },
            ],
        }
    )

    dry_res = await app.state.site_service.batch_generate_catalog_items(
        bp.site_id,
        CatalogBatchGenerateRequest(
            collection_name="projects",
            target_columns=[
                CatalogGeneratableField.TITLE,
                CatalogGeneratableField.CATEGORY,
                CatalogGeneratableField.SUMMARY,
                CatalogGeneratableField.TAGS,
            ],
            allow_new_items=True,
            new_items_count=2,
            allowed_categories=["Cloud", "Seguridad"],
            allowed_tags=["Serverless", "Cloud", "IA"],
            dry_run=True,
        ),
    )
    assert dry_res.dry_run is True
    assert dry_res.items_created == 2
    assert len(dry_res.created_items) == 2
    assert dry_res.items_processed == 2
    assert [it.title for it in dry_res.created_items] == [
        "Motor Edge Serverless",
        "Guardrail System 1",
    ]
    assert all(d.is_new_item for d in dry_res.changes)
    assert any(d.before_value == "" and d.after_value == "Motor Edge Serverless" for d in dry_res.changes)
    # Dry run must not persist new items yet
    empty_listing = await app.state.site_service.list_catalog_items(bp.site_id, collection_name="projects")
    assert empty_listing.total == 0

    # 2) Existing item + allow_new_items=True + dry_run=False -> enriches existing, deduplicates, persists both
    existing = await app.state.site_service.create_catalog_item(
        bp.site_id,
        UpsertCatalogItemRequest(
            collection_name="projects",
            title="Motor Edge Serverless",
            manually_edited=False,
        ),
    )
    ctrl.raw_override_by_widget["catalog-batch-generate"] = json.dumps(
        {
            "items": [
                {
                    "item_id": existing.item_id,
                    "summary": "Resumen enriquecido para ficha existente.",
                }
            ],
            "new_items": [
                {
                    "title": "motor edge serverless",
                    "category": "Cloud",
                    "summary": "Duplicado que debe filtrarse.",
                },
                {
                    "title": "Pipeline RAG Híbrido",
                    "category": "Cloud",
                    "summary": "Búsqueda vectorial nativa en Firestore.",
                    "tags": ["IA", "Cloud"],
                },
            ],
        }
    )

    apply_res = await app.state.site_service.batch_generate_catalog_items(
        bp.site_id,
        CatalogBatchGenerateRequest(
            collection_name="projects",
            target_columns=[
                CatalogGeneratableField.CATEGORY,
                CatalogGeneratableField.SUMMARY,
                CatalogGeneratableField.TAGS,
            ],
            allow_new_items=True,
            new_items_count=3,
            allowed_categories=["Cloud", "Seguridad"],
            allowed_tags=["Cloud", "IA"],
            dry_run=False,
        ),
    )
    assert apply_res.dry_run is False
    assert len(apply_res.updated_items) == 1
    assert apply_res.updated_items[0].summary == "Resumen enriquecido para ficha existente."
    assert apply_res.items_created == 1
    assert len(apply_res.created_items) == 1
    assert apply_res.created_items[0].title == "Pipeline RAG Híbrido"
    assert apply_res.items_processed == 2

    final_listing = await app.state.site_service.list_catalog_items(bp.site_id, collection_name="projects")
    assert final_listing.total == 2
    assert {it.title for it in final_listing.items} == {
        "Motor Edge Serverless",
        "Pipeline RAG Híbrido",
    }

