"""Integral E2E, DevSecOps, and Cross-Stack Verification Suite for Reformulación v3 — Lote 5."""

from __future__ import annotations

import re
from pathlib import Path

import httpx
import pytest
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
    InferencePlane,
    PlannedSectionType,
    RagMode,
    SiteSpec,
)
from app.services.harness_validator import validate_latex_document, validate_site_spec_deterministic
from app.services.ingestion_service import IngestionService
from tests.helpers import install_fake_creation_llm

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent

_FORBIDDEN_BADGES = (
    "zero_tokens_badge",
    "data_plane_isolated",
    "sandbox_notice",
    "output_tokens=",
)

_SECRET_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("gcp_api_key", re.compile(r"AIza[0-9A-Za-z_-]{35}")),
    ("github_pat", re.compile(r"ghp_[0-9A-Za-z]{36}")),
    ("openai_sk", re.compile(r"sk-[0-9A-Za-z]{32,}")),
    ("private_key_block", re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----")),
)

_IGNORED_SCAN_PARTS = frozenset(
    {".git", ".venv", ".terraform", "node_modules", "build", "__pycache__", ".dart_tool"}
)


@pytest.mark.asyncio
async def test_v3_e2e_full_lifecycle_styles_plan_catalog_build_data_plane_sync_and_mcp() -> None:
    """Exercise the complete v3 lifecycle end-to-end across Styles, Plan, Catalog, Build, Media, Data Plane, Sync, and MCP."""
    remote_state = {
        "etag": '"e2e-v1"',
        "body": (
            "# Cloud Architecture Notes\n\n"
            "## Harness v3 Release\n"
            "Six-layer harness with same-origin OIDC proxies and WASM LaTeX.\n"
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

    settings = Settings(
        gemini_api_key="e2e-v3-gemini-key",
        gcs_media_bucket="awb-private-media-e2e",
        public_base_domain="flm33p.com",
    )

    async with httpx.AsyncClient(transport=httpx.MockTransport(_md_handler)) as web_client:
        app = create_app(settings)
        gateway: DualInferenceGateway = app.state.dual_gateway
        install_fake_creation_llm(gateway)
        base_synthesize = gateway.synthesize

        async def _e2e_synthesize(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
            if req.plane == InferencePlane.DATA_PLANE and req.widget_id == "rag-assistant":
                return GenerativeSynthesisResponse(
                    request_id="e2e-latex-dp-1",
                    plane=req.plane,
                    provider_used="gemini_ai_studio",  # type: ignore[arg-type]
                    model_used="gemini-4-hydrogen",
                    output_text=(
                        "```latex\n"
                        "\\documentclass{article}\n"
                        "\\usepackage{geometry}\n"
                        "\\begin{document}\n"
                        "\\section*{Tailored Cloud CV}\n"
                        "Serverless Cloud Run IAM and Astro SSR.\n"
                        "\\end{document}\n"
                        "```"
                    ),
                    input_tokens=30,
                    output_tokens=55,
                    latency_ms=4.0,
                    cached=False,
                    cache_key_sha256="e2e-tex-1",
                )
            return await base_synthesize(req)

        gateway.synthesize = _e2e_synthesize  # type: ignore[method-assign]

        ingestion = IngestionService(settings, web_http_client=web_client)
        site_service = app.state.site_service
        site_service.ingestion_service = ingestion
        app.state.ingestion_service = ingestion

        with TestClient(app) as client:
            # 1. Custom Styles: manual WCAG AA rejection (422), manual valid create, and AI generation
            bad_style = client.post(
                "/api/v1/admin/styles",
                json={
                    "name": "Low Contrast Reject",
                    "background_color": "#0F172A",
                    "surface_color": "#1E293B",
                    "text_color": "#1F2937",
                    "active_bg_color": "#111827",
                    "active_text_color": "#1F2937",
                },
            )
            assert bad_style.status_code == 422
            assert bad_style.json()["error"] == "wcag_aa_contrast_violation"

            manual_style = client.post(
                "/api/v1/admin/styles",
                json={
                    "style_id": "e2e-slate",
                    "name": "E2E Slate",
                    "description": "High-contrast slate preset for E2E",
                    "base_preset": "bento",
                    "primary_color": "#635BFF",
                    "accent_color": "#10B981",
                    "background_color": "#0B0F19",
                    "surface_color": "#111827",
                    "text_color": "#F8FAFC",
                    "muted_text_color": "#94A3B8",
                    "active_bg_color": "#635BFF",
                    "active_text_color": "#FFFFFF",
                },
            )
            assert manual_style.status_code == 200
            CustomStyleTheme.model_validate(manual_style.json())

            ai_style = client.post(
                "/api/v1/admin/styles/generate",
                json={
                    "name": "E2E AI Aurora",
                    "prompt": "Modern dark editorial palette",
                    "base_preset": "minimal",
                    "save_immediately": True,
                },
            )
            assert ai_style.status_code == 200
            assert ai_style.json()["wcag_aa_passed"] is True

            # 2. Plan (/plan): reject retired cloudflare_edge (422), succeed with hybrid_load_balanced
            rejected_plan = client.post(
                "/api/v1/admin/sites/plan",
                json={
                    "site_id": "e2e-portfolio",
                    "subdomain": "e2e",
                    "site_title": "E2E Portfolio",
                    "goal_prompt": "Should fail with retired target",
                    "deployment_target": "cloudflare_edge",
                },
            )
            assert rejected_plan.status_code == 422

            plan_res = client.post(
                "/api/v1/admin/sites/plan",
                json={
                    "site_id": "e2e-portfolio",
                    "subdomain": "e2e",
                    "site_title": "E2E Portfolio",
                    "goal_prompt": "Show projects catalog, evaluate A/B candidates, and generate LaTeX CV",
                    "deployment_target": "hybrid_load_balanced",
                    "style_id": "e2e-slate",
                    "show_theme_selector": False,
                    "preferred_decision_provider": "calibrated_fallback",
                    "requested_sections": [
                        PlannedSectionType.CATALOG_DB.value,
                        PlannedSectionType.DECISION_EVALUATOR.value,
                        PlannedSectionType.RAG_ASSISTANT.value,
                        PlannedSectionType.MEDIA_GALLERY.value,
                    ],
                    "sources": [
                        {
                            "source_id": "feed-1",
                            "source_type": "markdown_url",
                            "uri_or_ref": "https://example.com/e2e-notes",
                            "title": "Architecture Feed",
                            "sync_enabled": True,
                        },
                        {
                            "source_id": "asset-hero",
                            "source_type": "media_asset",
                            "uri_or_ref": "https://storage.googleapis.com/awb-private-media-e2e/sites/e2e-portfolio/media/hero.png",
                            "title": "Hero Screenshot",
                            "metadata": {
                                "gcs_object_path": "sites/e2e-portfolio/media/hero.png",
                                "mime_type": "image/png",
                                "size_bytes": "4096",
                            },
                        },
                    ],
                },
            )
            assert plan_res.status_code == 200
            bp = plan_res.json()["blueprint"]
            blueprint_id = bp["blueprint_id"]

            # Configure 1-field catalog item on plan, LaTeX PDF mode on RAG, and A/B schema on Evaluator
            bp["catalog_items"] = [
                {
                    "item_id": "plan-item-1",
                    "collection_name": "projects",
                    "media_asset_ids": ["asset-hero"],
                    "summary": "Manual curated summary preserved across AI batch fill",
                    "manually_edited": False,
                }
            ]
            for sec in bp["sections"]:
                for w in sec["widgets"]:
                    if w["widget_id"] == "rag-assistant":
                        w["latex_pdf_mode"] = True
                        w["rag_mode"] = RagMode.LATEX_DOCUMENT.value
                    if w["widget_id"] == "system1-evaluator":
                        w["evaluator_input_schema"] = EvaluatorInputSchema(
                            fields=[
                                EvaluatorInputField(
                                    field_id="ram_gb",
                                    field_type=EvaluatorInputFieldType.NUMBER,
                                    label_es="Memoria RAM",
                                    label_en="RAM Memory",
                                    min_value=8,
                                    max_value=128,
                                    unit="GB",
                                )
                            ],
                            supports_comparison=True,
                        ).model_dump(mode="json")

            update_plan = client.put(f"/api/v1/admin/plans/{blueprint_id}", json=bp)
            assert update_plan.status_code == 200

            # 3. Batch AI generation on the Plan catalog preserving non-empty fields
            plan_batch = client.post(
                f"/api/v1/admin/plans/{blueprint_id}/catalog/ai-generate",
                json={
                    "collection_name": "projects",
                    "item_ids": ["plan-item-1"],
                    "target_columns": [
                        CatalogGeneratableField.TITLE.value,
                        CatalogGeneratableField.SUMMARY.value,
                        CatalogGeneratableField.TAGS.value,
                    ],
                    "only_empty_fields": True,
                    "allowed_tags": ["cloud", "serverless"],
                    "locale": "es",
                },
            )
            assert plan_batch.status_code == 200
            plan_batch_item = plan_batch.json()["updated_items"][0]
            assert plan_batch_item["title"] == "AI Title plan-item-1"
            assert plan_batch_item["summary"] == "Manual curated summary preserved across AI batch fill"
            assert set(plan_batch_item["tags"]).issubset({"cloud", "serverless"})

            # Refresh blueprint after batch AI and Build (/build)
            refreshed_bp = client.get(f"/api/v1/admin/plans/{blueprint_id}").json()
            build_res = client.post(
                "/api/v1/admin/sites/build",
                json={"blueprint": refreshed_bp, "publish_immediately": True},
            )
            assert build_res.status_code == 200
            spec_dict = build_res.json()["site_spec"]
            spec = SiteSpec.model_validate(spec_dict)
            assert validate_site_spec_deterministic(spec).passed
            assert spec.show_theme_selector is False
            assert spec.design_tokens.style_id == "e2e-slate"
            assert any(s.style_id == "e2e-slate" for s in spec.available_styles)
            assert {s.source_id for s in spec.sources} == {"feed-1", "asset-hero"}
            assert spec.media_catalogue[0].cdn_url == "/api/sites/e2e-portfolio/media/asset-hero"

            for sec in spec.pages[0].sections:
                joined = f"{sec.html_template_es}\n{sec.html_template_en}"
                for badge in _FORBIDDEN_BADGES:
                    assert badge not in joined
                for slot_id in sec.slot_ids:
                    assert joined.count(f'data-awb-slot="{slot_id}"') >= 1

            # 4. Live Catalog CRUD + Batch AI + Signed GET Media redirect
            live_create = client.post(
                "/api/v1/admin/sites/e2e-portfolio/catalog",
                json={
                    "collection_name": "projects",
                    "media_asset_ids": ["asset-hero"],
                    "manually_edited": True,
                },
            )
            assert live_create.status_code == 200
            live_item_id = live_create.json()["item_id"]

            live_batch = client.post(
                "/api/v1/admin/sites/e2e-portfolio/catalog/ai-generate",
                json={
                    "collection_name": "projects",
                    "item_ids": [live_item_id],
                    "target_columns": [CatalogGeneratableField.TITLE.value],
                    "only_empty_fields": True,
                    "locale": "en",
                },
            )
            assert live_batch.status_code == 200
            assert live_batch.json()["updated_items"][0]["title"] == f"AI Title {live_item_id}"

            live_edit = client.put(
                f"/api/v1/admin/sites/e2e-portfolio/catalog/{live_item_id}",
                json={
                    "collection_name": "projects",
                    "title": "Locked Manual Live Title",
                    "manually_edited": True,
                },
            )
            assert live_edit.status_code == 200

            media_redirect = client.get(
                "/api/v1/sites/e2e-portfolio/media/asset-hero",
                follow_redirects=False,
            )
            assert media_redirect.status_code == 302
            assert "X-Goog-Algorithm=GOOG4-RSA-SHA256" in media_redirect.headers["location"]
            assert "max-age=300" in media_redirect.headers["cache-control"]

            # 5. Public Data Plane: resolve, spec, collections, A/B decision, LaTeX RAG, and Admin ZIP export
            resolved = client.get("/api/v1/sites/resolve", params={"subdomain": "e2e"})
            assert resolved.status_code == 200
            assert resolved.json()["found"] is True
            assert resolved.json()["site_id"] == "e2e-portfolio"

            pub_spec = client.get("/api/v1/sites/e2e-portfolio/spec")
            assert pub_spec.status_code == 200
            assert pub_spec.json()["site_id"] == "e2e-portfolio"

            pub_col = client.get("/api/v1/sites/e2e-portfolio/collections/projects")
            assert pub_col.status_code == 200
            assert any(it["item_id"] == live_item_id for it in pub_col.json()["catalog_items"])

            ab_eval = client.post(
                "/api/v1/sites/e2e-portfolio/ai-action",
                json={
                    "widget_id": "system1-evaluator",
                    "locale": "en",
                    "input_text": "Strong proven cloud architecture",
                    "comparison_input_text": "Weak draft missing reliability",
                    "structured_inputs": {"ram_gb": 64},
                    "comparison_structured_inputs": {"ram_gb": 8},
                },
            )
            assert ab_eval.status_code == 200
            assert ab_eval.json()["comparison_decision_answers"] is not None
            assert ab_eval.json()["comparison_winner"] in {w.value for w in ComparisonWinner}

            rag_latex = client.post(
                "/api/v1/sites/e2e-portfolio/ai-action",
                json={
                    "widget_id": "rag-assistant",
                    "locale": "en",
                    "input_text": "Generate a CV for Principal Cloud Architect",
                },
            )
            assert rag_latex.status_code == 200
            assert rag_latex.json()["rag_mode"] == RagMode.LATEX_DOCUMENT.value
            assert rag_latex.json()["latex_source"] is not None
            assert validate_latex_document(rag_latex.json()["latex_source"]).passed

            zip_res = client.get("/api/v1/admin/sites/e2e-portfolio/export.zip")
            assert zip_res.status_code == 200
            assert zip_res.content[:4] == b"PK\x03\x04"

            # 6. Cascading Sync: HTTP 304 -> 0 updates, then delta update preserving manually_edited items
            sync_304 = client.post(
                "/api/v1/admin/sites/e2e-portfolio/sync",
                json={"force": False},
            )
            assert sync_304.status_code == 200
            assert sync_304.json()["updated_sources"] == 0
            assert sync_304.json()["spec_refreshed"] is False

            remote_state["etag"] = '"e2e-v2"'
            remote_state["body"] = (
                "# Cloud Architecture Notes\n\n"
                "## Harness v3 Release\n"
                "Six-layer harness with same-origin OIDC proxies and WASM LaTeX.\n\n"
                "## Cascade Sync Verified\n"
                "Delta embeddings updated without touching manual catalog rows.\n"
            )
            sync_v2 = client.post(
                "/api/v1/admin/sites/e2e-portfolio/sync",
                json={"force": False},
            )
            assert sync_v2.status_code == 200
            assert sync_v2.json()["updated_sources"] == 1
            assert sync_v2.json()["spec_refreshed"] is True

            col_after_sync = client.get(
                "/api/v1/admin/sites/e2e-portfolio/catalog",
                params={"collection_name": "projects"},
            ).json()["items"]
            assert any(it["title"] == "Locked Manual Live Title" for it in col_after_sync)

            # 7. FastMCP additive tools (6 tools, no edit/delete plan tools) + plan_site audit
            mcp_list = client.post(
                "/mcp/sse",
                json={"jsonrpc": "2.0", "id": 10, "method": "tools/list", "params": {}},
            )
            assert mcp_list.status_code == 200
            tool_names = {t["name"] for t in mcp_list.json()["result"]["tools"]}
            assert tool_names == {
                "list_sites_status",
                "get_site_blueprint",
                "query_site_rag",
                "trigger_site_sync",
                "plan_site",
                "create_site",
            }
            mcp_plan = client.post(
                "/mcp/sse",
                json={
                    "jsonrpc": "2.0",
                    "id": 11,
                    "method": "tools/call",
                    "params": {
                        "name": "plan_site",
                        "arguments": {
                            "site_id": "e2e-mcp-site",
                            "site_title": "E2E MCP Site",
                            "goal_prompt": "Additive site planned via FastMCP in E2E suite",
                        },
                    },
                },
            )
            assert mcp_plan.status_code == 200
            assert mcp_plan.json()["result"]["isError"] is False
            assert any(
                e["event_type"] == "mcp_audit" and e["metadata"].get("tool_name") == "plan_site"
                for e in site_service.telegram.audit_log
            )


def test_v3_devsecops_zero_static_tokens_secrets_or_allusers_backend() -> None:
    """Audit repo code/IaC/CI for zero static tokens, zero leaked secrets, closed backend IAM, and zero cloudflare_edge."""
    scan_targets = [
        REPO_ROOT / "backend" / "app",
        REPO_ROOT / "admin_panel",
        REPO_ROOT / "web_engine",
        REPO_ROOT / "infra",
        REPO_ROOT / "chaos",
        REPO_ROOT / ".github" / "workflows",
        REPO_ROOT / ".env.example",
        REPO_ROOT / "docker-compose.yml",
    ]
    for target in scan_targets:
        files = [target] if target.is_file() else [p for p in target.rglob("*") if p.is_file()]
        for file_path in files:
            if any(part in _IGNORED_SCAN_PARTS for part in file_path.parts):
                continue
            # Exclude test fixtures from secret/token regex sweeps
            if "tests" in file_path.parts or file_path.name.endswith("_test.dart"):
                continue
            text = file_path.read_text(encoding="utf-8", errors="ignore")
            assert "mcp_admin_token" not in text.lower(), (
                f"Static MCP_ADMIN_TOKEN reference found in {file_path}"
            )
            for secret_name, pattern in _SECRET_PATTERNS:
                assert pattern.search(text) is None, (
                    f"Potential leaked {secret_name} matched in {file_path}"
                )

    cloud_run_tf = (REPO_ROOT / "infra" / "modules" / "gcp_cloud_run" / "main.tf").read_text(
        encoding="utf-8"
    )
    public_invoker_block = cloud_run_tf.split(
        'resource "google_cloud_run_v2_service_iam_member" "public_invoker"'
    )[1].split("\n}")[0]
    assert "backend" not in public_invoker_block
    assert "allUsers" in public_invoker_block

    no_cloudflare_edge_roots = [
        REPO_ROOT / "admin_panel" / "lib",
        REPO_ROOT / "admin_panel" / "proxy",
        REPO_ROOT / "admin_panel" / "web",
        REPO_ROOT / "web_engine" / "src",
        REPO_ROOT / "backend" / "app" / "schemas",
        REPO_ROOT / "openapi.json",
        REPO_ROOT / "backend" / "openapi.json",
    ]
    for target in no_cloudflare_edge_roots:
        files = [target] if target.is_file() else [p for p in target.rglob("*") if p.is_file()]
        for file_path in files:
            content = file_path.read_text(encoding="utf-8", errors="ignore")
            assert "cloudflare_edge" not in content, (
                f"Retired cloudflare_edge remained in {file_path}"
            )


def test_v3_cross_stack_proxy_and_contract_invariants() -> None:
    """Verify Astro SSR same-origin proxy routes and Admin Node OIDC proxy security headers."""
    ssr_routes = (
        "web_engine/src/pages/api/sites/resolve.ts",
        "web_engine/src/pages/api/sites/[site_id]/spec.ts",
        "web_engine/src/pages/api/sites/[site_id]/ai-action.ts",
        "web_engine/src/pages/api/sites/[site_id]/collections/[name].ts",
        "web_engine/src/pages/api/sites/[site_id]/media/[asset_id].ts",
    )
    for rel_route in ssr_routes:
        content = (REPO_ROOT / rel_route).read_text(encoding="utf-8")
        assert "proxyDataPlaneRequest" in content, (
            f"SSR route {rel_route} must delegate to proxyDataPlaneRequest"
        )

    admin_proxy = (REPO_ROOT / "admin_panel" / "proxy" / "server.mjs").read_text(encoding="utf-8")
    assert "Cross-Origin-Opener-Policy" in admin_proxy
    assert "same-origin-allow-popups" in admin_proxy
    assert "demo_isolated" in admin_proxy
    assert "JwksCache" in admin_proxy
    assert "MCP_ADMIN_TOKEN" not in admin_proxy
