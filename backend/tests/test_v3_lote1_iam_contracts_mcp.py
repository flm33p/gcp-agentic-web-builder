"""Comprehensive tests for Reformulación v3 — Lote 1 (Cloud Run IAM OIDC, Contracts v3, Proxies, and Additive MCP Tools)."""

from __future__ import annotations

from datetime import UTC, datetime
from pathlib import Path

import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from pydantic import ValidationError

from app.core.config import Settings
from app.main import create_app
from app.schemas import (
    CatalogItem,
    ComparisonWinner,
    ComponentSpec,
    ContextSource,
    CustomStyleTheme,
    DeploymentTarget,
    EvaluatorInputField,
    EvaluatorInputFieldType,
    EvaluatorInputSchema,
    InferenceBinding,
    InferenceEngineType,
    PageSectionSpec,
    PlanSiteRequest,
    RagMode,
    SiteSpec,
    SourceType,
    StorageStrategy,
    StyleTheme,
    VisitorAIActionRequest,
    VisitorAIActionResponse,
    WidgetBlueprint,
)
from app.services.site_service import (
    _sanitize_legacy_blueprint_dict,
    _sanitize_legacy_site_spec_dict,
)
from tests.helpers import OidcTestHelper, install_fake_creation_llm, sign_rs256_jwt

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent


def test_zero_mcp_admin_token_and_backend_closed_iam() -> None:
    """Verify MCP_ADMIN_TOKEN is removed across backend/infra/env/admin_panel and backend has no allUsers."""
    search_roots = [
        REPO_ROOT / "backend" / "app",
        REPO_ROOT / "infra",
        REPO_ROOT / "admin_panel" / "lib",
        REPO_ROOT / "admin_panel" / "proxy",
        REPO_ROOT / "admin_panel" / "Dockerfile",
        REPO_ROOT / ".env.example",
        REPO_ROOT / "docker-compose.yml",
    ]
    for root in search_roots:
        files = [root] if root.is_file() else [p for p in root.rglob("*") if p.is_file()]
        for file_path in files:
            content = file_path.read_text(encoding="utf-8", errors="ignore")
            assert "mcp_admin_token" not in content.lower(), (
                f"Found forbidden mcp_admin_token reference in {file_path}"
            )

    cloud_run_tf = (REPO_ROOT / "infra" / "modules" / "gcp_cloud_run" / "main.tf").read_text(
        encoding="utf-8"
    )
    public_invoker_block = cloud_run_tf.split(
        'resource "google_cloud_run_v2_service_iam_member" "public_invoker"'
    )[1].split("}")[0]
    assert "backend" not in public_invoker_block
    assert 'member   = "serviceAccount:${var.web_engine_sa_email}"' in cloud_run_tf
    assert 'member   = "serviceAccount:${var.admin_panel_sa_email}"' in cloud_run_tf
    assert "demo_panel_sa_email" not in cloud_run_tf.split("public_invoker")[1]


def test_cloud_run_oidc_iam_enforcement_on_admin_sync_and_mcp() -> None:
    """Verify Control Plane & MCP accept studio/admin OIDC tokens, allow scheduler ONLY on /sync, and reject web_engine SA."""
    admin_sa = "awb-admin-panel-sa@proj.iam.gserviceaccount.com"
    web_sa = "awb-web-engine-sa@proj.iam.gserviceaccount.com"
    sched_sa = "awb-scheduler-sa@proj.iam.gserviceaccount.com"
    admin_email = "owner@flm33p.com"
    audience = "https://awb-backend.run.app"

    settings = Settings(
        require_oidc_auth=True,
        admin_panel_service_account_email=admin_sa,
        web_engine_service_account_email=web_sa,
        scheduler_service_account_email=sched_sa,
        admin_allowed_emails=admin_email,
        backend_oidc_audience=audience,
        google_oidc_certs_url="https://jwks.test/certs",
        gemini_api_key="oidc-gemini-key",
    )
    app = create_app(settings)
    oidc_helper = OidcTestHelper.create(settings)
    app.state.oidc_verifier = oidc_helper.verifier
    install_fake_creation_llm(app.state.dual_gateway)

    admin_sa_jwt = oidc_helper.mint_token(email=admin_sa, audience=audience)
    admin_user_jwt = oidc_helper.mint_token(email=admin_email, audience=audience)
    web_sa_jwt = oidc_helper.mint_token(email=web_sa, audience=audience)
    sched_sa_jwt = oidc_helper.mint_token(email=sched_sa, audience=audience)
    expired_jwt = oidc_helper.mint_token(
        email=admin_email, audience=audience, expires_in_minutes=-10
    )
    wrong_aud_jwt = oidc_helper.mint_token(
        email=admin_email, audience="https://wrong.run.app"
    )
    attacker_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    forged_jwt = sign_rs256_jwt(
        attacker_key,
        oidc_helper.kid,
        {
            "iss": "https://accounts.google.com",
            "aud": audience,
            "email": admin_email,
            "email_verified": True,
            "iat": int(datetime.now(UTC).timestamp()),
            "exp": int(datetime.now(UTC).timestamp()) + 600,
        },
    )

    with TestClient(app) as client:
        # Unauthenticated & invalid tokens rejected with 401 on Admin and MCP
        assert client.get("/api/v1/admin/sites").status_code == 401
        assert client.post(
            "/mcp/sse",
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
        ).status_code == 401

        for denied_token in (web_sa_jwt, expired_jwt, wrong_aud_jwt, forged_jwt):
            denied_headers = {"Authorization": f"Bearer {denied_token}"}
            assert client.get("/api/v1/admin/sites", headers=denied_headers).status_code == 401
            assert (
                client.post(
                    "/mcp/sse",
                    headers=denied_headers,
                    json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
                ).status_code
                == 401
            )

        # Authorized admin_panel SA & admin email succeed on Admin and MCP
        assert (
            client.get(
                "/api/v1/admin/sites",
                headers={"Authorization": f"Bearer {admin_sa_jwt}"},
            ).status_code
            == 200
        )
        assert (
            client.post(
                "/mcp/sse",
                headers={"Authorization": f"Bearer {admin_user_jwt}"},
                json={"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
            ).status_code
            == 200
        )

        # Seed a site so /sync can be invoked
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            headers={"Authorization": f"Bearer {admin_sa_jwt}"},
            json={
                "site_id": "oidc-site",
                "site_title": "OIDC Site",
                "goal_prompt": "Test OIDC sync isolation",
            },
        )
        assert plan_res.status_code == 200
        build_res = client.post(
            "/api/v1/admin/sites/build",
            headers={"Authorization": f"Bearer {admin_sa_jwt}"},
            json={"blueprint": plan_res.json()["blueprint"], "publish_immediately": True},
        )
        assert build_res.status_code == 200

        # Scheduler SA works ONLY on /sync, rejected on other Admin endpoints & MCP
        assert (
            client.post(
                "/api/v1/admin/sites/oidc-site/sync",
                headers={"Authorization": f"Bearer {sched_sa_jwt}"},
                json={"force": False},
            ).status_code
            == 200
        )
        assert (
            client.get(
                "/api/v1/admin/settings",
                headers={"Authorization": f"Bearer {sched_sa_jwt}"},
            ).status_code
            == 401
        )
        assert (
            client.post(
                "/mcp/sse",
                headers={"Authorization": f"Bearer {sched_sa_jwt}"},
                json={"jsonrpc": "2.0", "id": 3, "method": "tools/list"},
            ).status_code
            == 401
        )


def test_deployment_target_cloudflare_edge_removed_and_legacy_docs_migrated() -> None:
    """Verify DeploymentTarget has only gcp_primary + hybrid_load_balanced and legacy docs migrate."""
    assert [t.value for t in DeploymentTarget] == [
        "gcp_primary",
        "hybrid_load_balanced",
    ]
    with pytest.raises(ValueError):
        DeploymentTarget("cloudflare_edge")

    migrated_bp = _sanitize_legacy_blueprint_dict(
        {
            "blueprint_id": "bp-leg",
            "site_id": "leg-site",
            "subdomain": "leg-site",
            "site_title": "Legacy",
            "site_description": "Legacy desc",
            "deployment_target": "cloudflare_edge",
            "planner_rationale": "Legacy",
            "created_at": datetime.now(UTC).isoformat(),
            "updated_at": datetime.now(UTC).isoformat(),
        }
    )
    assert migrated_bp["deployment_target"] == "hybrid_load_balanced"

    migrated_spec = _sanitize_legacy_site_spec_dict(
        {
            "spec_id": "spec-leg",
            "site_id": "leg-site",
            "blueprint_id": "bp-leg",
            "subdomain": "leg-site",
            "deployment_target": "cloudflare_edge",
            "export_config": {"deployment_target": "cloudflare_edge"},
            "published_at": datetime.now(UTC).isoformat(),
        }
    )
    assert migrated_spec["deployment_target"] == "hybrid_load_balanced"
    assert migrated_spec["export_config"]["deployment_target"] == "hybrid_load_balanced"
    validated = SiteSpec.model_validate(migrated_spec)
    assert validated.deployment_target == DeploymentTarget.HYBRID_LOAD_BALANCED


def test_v3_pydantic_contracts_catalog_evaluator_latex_styles_and_parity() -> None:
    """Validate new v3 domain schemas, validators, and Dart/TS parity."""
    # 1. CatalogItem requires >= 1 populated field
    with pytest.raises(ValidationError):
        CatalogItem(item_id="empty-1")

    valid_img_only = CatalogItem(item_id="img-1", media_asset_ids=["asset-1"])
    assert valid_img_only.collection_name == "catalog"
    valid_title_only = CatalogItem(item_id="title-1", title="MacBook Pro M4")
    assert valid_title_only.title == "MacBook Pro M4"

    # 2. rag_mode <-> latex_pdf_mode synchronization
    w_latex = WidgetBlueprint(
        widget_id="rag-assistant",
        widget_type="RagSynthesisBox",
        title_es="CV LaTeX",
        title_en="LaTeX CV",
        storage_strategy=StorageStrategy.FIRESTORE_VECTOR_RAG,
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        binding_id="b-rag",
        latex_pdf_mode=True,
        rationale="WASM LaTeX PDF generation",
    )
    assert w_latex.rag_mode == RagMode.LATEX_DOCUMENT

    b_latex = InferenceBinding(
        binding_id="b-rag",
        widget_id="rag-assistant",
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        primary_provider="gemini_ai_studio",
        model_name="gemini-4-hydrogen",
        rag_mode=RagMode.LATEX_DOCUMENT,
    )
    assert b_latex.latex_pdf_mode is True

    c_latex = ComponentSpec(
        component_id="c-rag",
        widget_id="rag-assistant",
        component_kind="RagSynthesisBox",
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        binding_id="b-rag",
        latex_pdf_mode=True,
    )
    assert c_latex.rag_mode == RagMode.LATEX_DOCUMENT

    # 3. EvaluatorInputSchema + A/B comparison & Hybrid PageSectionSpec + CustomStyleTheme
    eval_schema = EvaluatorInputSchema(
        fields=[
            EvaluatorInputField(
                field_id="gpu_vram",
                field_type=EvaluatorInputFieldType.NUMBER,
                label_es="VRAM (GB)",
                label_en="VRAM (GB)",
                min_value=4,
                max_value=192,
                unit="GB",
            )
        ],
        supports_comparison=True,
    )
    req_ab = VisitorAIActionRequest(
        widget_id="system1-evaluator",
        input_text="Option A",
        comparison_input_text="Option B",
        structured_inputs={"gpu_vram": 16},
        comparison_structured_inputs={"gpu_vram": 8},
    )
    assert req_ab.comparison_input_text == "Option B"
    resp_ab = VisitorAIActionResponse(
        site_id="s1",
        widget_id="system1-evaluator",
        engine_used=InferenceEngineType.DECISION_MODEL,
        provider_used="gemini_decisions",
        model_used="gemini-decision-1",
        latency_ms=12.0,
        comparison_winner=ComparisonWinner.A,
        rag_mode=RagMode.LATEX_DOCUMENT,
        latex_source=r"\documentclass{article}\begin{document}CV\end{document}",
    )
    assert resp_ab.comparison_winner == ComparisonWinner.A

    sec_hybrid = PageSectionSpec(
        section_id="sec-hero",
        order=0,
        title_i18n={"es": "Inicio", "en": "Home"},
        html_template_es='<section><div data-awb-slot="catalog"></div></section>',
        html_template_en='<section><div data-awb-slot="catalog"></div></section>',
        slot_ids=["catalog"],
        components=[
            ComponentSpec(
                component_id="c-eval",
                widget_id="system1-evaluator",
                component_kind="SemaphoreEvaluator",
                engine_type=InferenceEngineType.DECISION_MODEL,
                binding_id="b-dec",
                evaluator_input_schema=eval_schema,
            )
        ],
    )
    assert sec_hybrid.slot_ids == ["catalog"]

    custom_style = CustomStyleTheme(
        style_id="cyber-slate",
        name="Cyber Slate",
        base_preset=StyleTheme.TERMINAL,
    )
    assert custom_style.active_text_color == "#FFFFFF"

    src = ContextSource(
        source_id="global-1",
        source_type=SourceType.RAW_TEXT,
        uri_or_ref="Global context",
        applies_to_sections=["sec-catalog", "sec-rag"],
        sync_enabled=True,
    )
    assert src.applies_to_sections == ["sec-catalog", "sec-rag"]

    # 4. Propagation of show_theme_selector, style_id, and global sources through /plan -> /build -> PATCH /state
    app = create_app(Settings(gemini_api_key="contract-key"))
    install_fake_creation_llm(app.state.dual_gateway)
    with TestClient(app) as client:
        plan_req = PlanSiteRequest(
            site_id="v3-site",
            site_title="V3 Contract Site",
            goal_prompt="Showcase v3 contracts",
            style_id="cyber-slate",
            show_theme_selector=False,
            sources=[src],
        )
        p_res = client.post("/api/v1/admin/sites/plan", json=plan_req.model_dump(mode="json"))
        assert p_res.status_code == 200
        bp = p_res.json()["blueprint"]
        assert bp["style_id"] == "cyber-slate"
        assert bp["show_theme_selector"] is False

        b_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": bp, "publish_immediately": True},
        )
        assert b_res.status_code == 200
        spec = b_res.json()["site_spec"]
        assert spec["show_theme_selector"] is False
        assert spec["design_tokens"]["style_id"] == "cyber-slate"
        assert len(spec["sources"]) == 1

        patch_res = client.patch(
            "/api/v1/admin/sites/v3-site/state",
            json={"show_theme_selector": True},
        )
        assert patch_res.status_code == 200
        assert patch_res.json()["site_spec"]["show_theme_selector"] is True

    # 5. Static cross-check on Dart and TypeScript contracts
    dart_src = (
        REPO_ROOT / "admin_panel" / "lib" / "data" / "models" / "openapi_models.dart"
    ).read_text(encoding="utf-8")
    for expected_dart in (
        "class CatalogItem",
        "class CustomStyleTheme",
        "class EvaluatorInputSchema",
        "enum RagMode",
        "enum ComparisonWinner",
        "showThemeSelector",
    ):
        assert expected_dart in dart_src

    for dart_file in (REPO_ROOT / "admin_panel").rglob("*.dart"):
        if "tool" in dart_file.parts:
            continue
        dart_text = dart_file.read_text(encoding="utf-8")
        assert "cloudflareEdge" not in dart_text, f"Stale cloudflareEdge in {dart_file}"
        assert "firebaseGoogleOAuth" not in dart_text, f"Stale firebaseGoogleOAuth in {dart_file}"
        assert "AdminAuthProvider.bearerToken" not in dart_text, (
            f"Stale AdminAuthProvider.bearerToken in {dart_file}"
        )

    ts_src = (REPO_ROOT / "web_engine" / "src" / "types" / "openapi.ts").read_text(
        encoding="utf-8"
    )
    assert '"cloudflare_edge"' not in ts_src
    for expected_ts in (
        "export interface CatalogItem",
        "export interface CustomStyleTheme",
        "export interface EvaluatorInputSchema",
        "export type RagMode",
        "show_theme_selector: boolean;",
    ):
        assert expected_ts in ts_src


def test_fastmcp_additive_plan_site_and_create_site_tools_with_telegram_audit() -> None:
    """Verify FastMCP exposes 6 tools (no plan-edit tool) and enforces additive-only plan_site/create_site."""
    settings = Settings(gemini_api_key="mcp-v3-gemini-key")
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        list_resp = client.post(
            "/mcp/sse",
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}},
        )
        assert list_resp.status_code == 200
        tools = list_resp.json()["result"]["tools"]
        tool_names = {t["name"] for t in tools}
        assert tool_names == {
            "list_sites_status",
            "get_site_blueprint",
            "query_site_rag",
            "trigger_site_sync",
            "plan_site",
            "create_site",
        }
        assert all("update" not in name and "edit" not in name and "delete" not in name for name in tool_names)

        # 1. plan_site creates a new SiteBlueprint additively
        plan_call = client.post(
            "/mcp/sse",
            json={
                "jsonrpc": "2.0",
                "id": 2,
                "method": "tools/call",
                "params": {
                    "name": "plan_site",
                    "arguments": {
                        "site_id": "mcp-additive-site",
                        "site_title": "MCP Additive Site",
                        "goal_prompt": "Landing page created additively via MCP",
                        "show_theme_selector": False,
                    },
                },
            },
        )
        assert plan_call.status_code == 200
        plan_res = plan_call.json()["result"]
        assert plan_res["isError"] is False
        blueprint_id = plan_res["structuredContent"]["blueprint"]["blueprint_id"]
        assert plan_res["structuredContent"]["blueprint"]["show_theme_selector"] is False

        # 2. Re-calling plan_site on the same site_id is rejected (strictly additive)
        dup_plan_call = client.post(
            "/mcp/sse",
            json={
                "jsonrpc": "2.0",
                "id": 3,
                "method": "tools/call",
                "params": {
                    "name": "plan_site",
                    "arguments": {
                        "site_id": "mcp-additive-site",
                        "site_title": "Overwrite Attempt",
                        "goal_prompt": "Should fail",
                    },
                },
            },
        )
        assert dup_plan_call.status_code == 200
        assert dup_plan_call.json()["result"]["isError"] is True

        # 3. create_site builds & publishes from the planned blueprint
        create_call = client.post(
            "/mcp/sse",
            json={
                "jsonrpc": "2.0",
                "id": 4,
                "method": "tools/call",
                "params": {
                    "name": "create_site",
                    "arguments": {
                        "site_id": "mcp-additive-site",
                        "blueprint_id": blueprint_id,
                        "publish_immediately": True,
                    },
                },
            },
        )
        assert create_call.status_code == 200
        create_res = create_call.json()["result"]
        assert create_res["isError"] is False
        assert create_res["structuredContent"]["site_spec"]["site_id"] == "mcp-additive-site"

        # 4. Re-calling create_site on an already published site is rejected
        dup_create_call = client.post(
            "/mcp/sse",
            json={
                "jsonrpc": "2.0",
                "id": 5,
                "method": "tools/call",
                "params": {
                    "name": "create_site",
                    "arguments": {"site_id": "mcp-additive-site"},
                },
            },
        )
        assert dup_create_call.status_code == 200
        assert dup_create_call.json()["result"]["isError"] is True

        audit_tools = [
            e["metadata"].get("tool_name")
            for e in app.state.telegram_notifier.audit_log
            if e["event_type"] == "mcp_audit"
        ]
        assert "plan_site" in audit_tools
        assert "create_site" in audit_tools


def test_same_origin_proxies_exist_in_admin_panel_and_web_engine() -> None:
    """Verify structural presence of admin_panel OIDC proxy and web_engine Astro API proxy routes."""
    admin_proxy = (REPO_ROOT / "admin_panel" / "proxy" / "server.mjs").read_text(encoding="utf-8")
    assert "ADMIN_ALLOWED_EMAILS" in admin_proxy
    assert "GOOGLE_OAUTH_CLIENT_ID" in admin_proxy
    assert "/auth/config" in admin_proxy

    for rel_route in (
        "web_engine/src/lib/gcp-oidc.ts",
        "web_engine/src/pages/api/sites/resolve.ts",
        "web_engine/src/pages/api/sites/[site_id]/spec.ts",
        "web_engine/src/pages/api/sites/[site_id]/collections/[name].ts",
        "web_engine/src/pages/api/sites/[site_id]/ai-action.ts",
        "web_engine/src/pages/api/sites/[site_id]/media/[asset_id].ts",
    ):
        assert (REPO_ROOT / rel_route).is_file(), f"Missing same-origin proxy file: {rel_route}"

    index_astro = (REPO_ROOT / "web_engine" / "src" / "pages" / "index.astro").read_text(
        encoding="utf-8"
    )
    assert "buildBackendAuthHeaders" in index_astro
