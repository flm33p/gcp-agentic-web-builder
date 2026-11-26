"""Comprehensive tests for Estabilización v2 — Lote 1 (Backend, AI Real, Readiness, Plans/Sites Lifecycle)."""

from __future__ import annotations

import base64
import json
import zlib
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas.common import (
    DeploymentTarget,
    PlannedSectionType,
    SecretStorageTarget,
)
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import (
    FirestoreRepository,
    InMemorySiteRegistry,
    SiteService,
    to_firestore_fields,
)
from app.services.telegram_service import TelegramNotifier
from tests.helpers import FakeCreationController, install_fake_creation_llm


class _FirestoreRestEmulator:
    """In-memory Firestore REST v1 emulator supporting GET/PATCH/DELETE and list."""

    def __init__(self) -> None:
        self.documents: dict[str, dict[str, Any]] = {}

    def handler(self, request: httpx.Request) -> httpx.Response:
        if request.method == "POST" and request.url.path.endswith("/documents:commit"):
            body = json.loads(request.content.decode("utf-8"))
            marker = "/documents/"
            for write in body.get("writes", []):
                if not isinstance(write, dict):
                    continue
                if "update" in write and isinstance(write["update"], dict):
                    name = str(write["update"].get("name") or "")
                    if marker in name:
                        rel = name.split(marker, 1)[1].strip("/")
                        self.documents[rel] = {
                            "name": f"projects/local/databases/(default)/documents/{rel}",
                            "fields": write["update"].get("fields", {}),
                        }
                elif "delete" in write and isinstance(write["delete"], str):
                    name = write["delete"]
                    if marker in name:
                        rel = name.split(marker, 1)[1].strip("/")
                        self.documents.pop(rel, None)
            return httpx.Response(200, json={"writeResults": []})

        marker = "/documents/"
        if marker not in request.url.path:
            return httpx.Response(404)
        rel_path = request.url.path.split(marker, 1)[1].strip("/")

        if request.method == "PATCH":
            body = json.loads(request.content.decode("utf-8"))
            self.documents[rel_path] = {
                "name": f"projects/local/databases/(default)/documents/{rel_path}",
                "fields": body.get("fields", {}),
            }
            return httpx.Response(200, json=self.documents[rel_path])

        if request.method == "DELETE":
            self.documents.pop(rel_path, None)
            return httpx.Response(200, json={})

        if request.method == "GET":
            if rel_path in self.documents:
                return httpx.Response(200, json=self.documents[rel_path])
            prefix = f"{rel_path}/"
            children = [
                doc
                for path_key, doc in self.documents.items()
                if path_key.startswith(prefix) and "/" not in path_key[len(prefix) :]
            ]
            if children:
                return httpx.Response(200, json={"documents": children})
            if len(rel_path.split("/")) % 2 == 1:
                return httpx.Response(200, json={"documents": []})
            return httpx.Response(404)

        return httpx.Response(405)


def _minimal_pdf_b64(lines: list[str]) -> str:
    ops = ["BT", "/F1 12 Tf", "72 720 Td"]
    for idx, line in enumerate(lines):
        esc = line.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
        if idx > 0:
            ops.append("0 -18 Td")
        ops.append(f"({esc}) Tj")
    ops.append("ET")
    compressed = zlib.compress("\n".join(ops).encode("latin-1"))
    objs = [
        b"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n",
        b"2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n",
        b"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>\nendobj\n",
        (
            f"4 0 obj\n<< /Length {len(compressed)} /Filter /FlateDecode >>\nstream\n".encode("ascii")
            + compressed
            + b"\nendstream\nendobj\n"
        ),
    ]
    out = bytearray(b"%PDF-1.4\n")
    offsets: list[int] = []
    for o in objs:
        offsets.append(len(out))
        out.extend(o)
    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode("ascii"))
    for off in offsets:
        out.extend(f"{off:010d} 00000 n \n".encode("ascii"))
    out.extend(
        f"trailer\n<< /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n".encode("ascii")
    )
    return base64.b64encode(bytes(out)).decode("ascii")


@pytest.mark.asyncio
async def test_vault_v1_to_v2_hydration_migration_and_readiness_computation() -> None:
    """Verify legacy v1 Firestore settings hydrate cleanly into 3-engine v2 and readiness updates live."""
    fake_fs = _FirestoreRestEmulator()
    v1_settings_doc = {
        "settings": {
            "default_secret_storage": "hybrid_sync",
            "enabled_generative_providers": ["gemini_ai_studio", "ollama_local"],
            "enabled_decision_providers": ["gemini_decisions", "cloudflare_clef"],
            "default_generative_provider": "gemini_ai_studio",
            "default_model_tier": "mid",
            "default_reasoning_effort": "medium",
            "default_deployment_target": "gcp_primary",
            "portfolio_deployment_target": "hybrid_load_balanced",
            "use_vertex_ai": False,
            "demo_panel_isolated_network": True,
            "data_plane_rate_limit_per_min": 42,
        }
    }
    fake_fs.documents["_admin_config/runtime_settings"] = {
        "name": "projects/local/databases/(default)/documents/_admin_config/runtime_settings",
        "fields": to_firestore_fields(v1_settings_doc),
    }

    settings = Settings(
        gcp_project_id="v2-test-proj",
        firestore_emulator_host="localhost:8085",
        secret_vault_key="v2-master-vault-key-0123456789",
        public_base_domain="flm33p.com",
        web_engine_public_url="https://web-engine.run.app",
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(fake_fs.handler)) as fs_client:
        fs_repo = FirestoreRepository(settings, http_client=fs_client)
        vault = SecretVaultService(settings, firestore=fs_repo)

        hydrated = await vault.get_admin_settings()
        assert hydrated.settings.default_secret_storage == SecretStorageTarget.FIRESTORE_AES256_GCM
        assert hydrated.settings.default_creation_provider.value == "gemini_ai_studio"
        assert hydrated.settings.default_rag_provider.value == "gemini_ai_studio"
        assert hydrated.settings.data_plane_rate_limit_per_min == 42
        assert hydrated.readiness.creation_ready is False
        assert "CONNECTION_CREATION" in hydrated.readiness.creation_missing
        assert hydrated.readiness.public_base_domain == "flm33p.com"
        assert hydrated.readiness.web_engine_public_url == "https://web-engine.run.app"


def test_plan_prerequisite_gating_422_and_explicit_503_failure() -> None:
    """Verify strict 422 prerequisite blocks and explicit 503 failure if Creation LLM fails or returns invalid JSON."""
    headers: dict[str, str] = {}

    # 1. Missing Creation LLM key -> 422 missing_prerequisites
    app_no_key = create_app(
        Settings(
            gemini_api_key=None,
            creation_default_model="gemini-4-hydrogen",
            rag_default_model="gemini-4-hydrogen",
        )
    )
    with TestClient(app_no_key) as client:
        res = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "missing-llm",
                "site_title": "Missing LLM",
                "goal_prompt": "Test gating",
            },
        )
        assert res.status_code == 422
        assert res.json()["error"] == "missing_prerequisites"
        assert "GEMINI_API_KEY" in res.json()["details"]["missing"]

    # 2. Cloudflare/Hybrid without subdomain -> 422 (does not require Cloudflare API token)
    app_no_cf = create_app(
        Settings(
            gemini_api_key="ok-key",
            creation_default_model="gemini-4-hydrogen",
            rag_default_model="gemini-4-hydrogen",
        )
    )
    install_fake_creation_llm(app_no_cf.state.dual_gateway)
    with TestClient(app_no_cf) as client:
        res_cf = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "cf-missing",
                "site_title": "CF Missing",
                "goal_prompt": "Test CF gating",
                "deployment_target": DeploymentTarget.HYBRID_LOAD_BALANCED.value,
            },
        )
        assert res_cf.status_code == 422
        missing_codes = res_cf.json()["details"]["missing"]
        assert "SUBDOMAIN" in missing_codes
        assert "CLOUDFLARE_API_TOKEN" not in missing_codes

        # 3. RAG / Decision activated without ready provider -> 422
        res_dec = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "dec-missing",
                "site_title": "Dec Missing",
                "goal_prompt": "Test Decision gating",
                "requested_sections": [PlannedSectionType.DECISION_EVALUATOR.value],
                "preferred_decision_provider": "jev_api",
            },
        )
        assert res_dec.status_code == 422
        assert "JEV_API_KEY" in res_dec.json()["details"]["missing"]

        # 4. GCP_PRIMARY without subdomain succeeds and derives clean subdomain slug
        res_gcp_ok = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "My_GCP Site!",
                "site_title": "GCP Primary No Subdomain",
                "goal_prompt": "Showcase architecture without Cloudflare subdomain.",
                "deployment_target": DeploymentTarget.GCP_PRIMARY.value,
                "preferred_decision_provider": "calibrated_fallback",
            },
        )
        assert res_gcp_ok.status_code == 200
        assert res_gcp_ok.json()["blueprint"]["subdomain"] == "my-gcp-site"

    # 5. Creation LLM failure or invalid JSON fails explicitly with HTTP 503
    app_fail = create_app(
        Settings(
            gemini_api_key="ok-key",
            creation_default_model="gemini-4-hydrogen",
            rag_default_model="gemini-4-hydrogen",
        )
    )
    ctrl_bad = FakeCreationController(
        raw_override_by_widget={"planner-harness": "not valid json at all"}
    )
    install_fake_creation_llm(app_fail.state.dual_gateway, ctrl_bad)
    with TestClient(app_fail) as client:
        bad_json_res = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "bad-json",
                "site_title": "Bad JSON",
                "goal_prompt": "Fail cleanly",
            },
        )
        assert bad_json_res.status_code == 503

        ctrl_bad.raw_override_by_widget.clear()
        ctrl_bad.fail_on_widgets.add("planner-harness")
        llm_err_res = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "llm-down",
                "site_title": "LLM Down",
                "goal_prompt": "Fail cleanly on outage",
            },
        )
        assert llm_err_res.status_code == 503


@pytest.mark.asyncio
async def test_real_ai_build_enrichment_bilingual_catalog_evaluator_csv_json_and_sandbox() -> None:
    """Verify /build invokes Creation LLM for catalog items, Evaluator criteria from CSV/JSON/PDF, i18n, and sanitized Sandbox HTML."""
    settings = Settings(
        gemini_api_key="v2-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        public_base_domain="flm33p.com",
        web_engine_public_url="https://web-engine.run.app",
    )
    app = create_app(settings)
    ctrl = FakeCreationController(
        sandbox_html_override=(
            '<base href="https://evil.example">'
            '<script src="https://evil.example/evil.js"></script>'
            '<div id="calc"><strong>ROI Calculator</strong></div>'
            "<script>console.log('inline ok');</script>"
        )
    )
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    headers: dict[str, str] = {}

    pdf_b64 = _minimal_pdf_b64(
        [
            "Architecture Portfolio Showcase",
            "Serverless Cloud Run Platform on Free Tier",
        ]
    )
    csv_b64 = base64.b64encode(
        b"criterion,weight,threshold\nVRAM_GB,high,>=16GB\nRAM_GB,high,>=32GB\n"
    ).decode("ascii")
    json_b64 = base64.b64encode(
        json.dumps({"rubric": "Prefer RTX workstation over Celeron"}).encode("utf-8")
    ).decode("ascii")

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "enriched-site",
                "site_title": "Enriched AI Site",
                "goal_prompt": "Showcase PDF work, score specs with reference CSV/JSON, and embed calculator sandbox.",
                "requested_sections": [
                    PlannedSectionType.CATALOG_DB.value,
                    PlannedSectionType.DECISION_EVALUATOR.value,
                    PlannedSectionType.RAG_ASSISTANT.value,
                    PlannedSectionType.SANDBOX_HTML.value,
                ],
                "sources": [
                    {
                        "source_id": "cv-pdf",
                        "source_type": "pdf_document",
                        "uri_or_ref": f"data:application/pdf;base64,{pdf_b64}",
                        "title": "Architecture PDF",
                    }
                ],
            },
        )
        assert plan_res.status_code == 200
        blueprint = plan_res.json()["blueprint"]

        # Attach CSV + JSON reference files and custom purpose_instructions to Evaluator section
        for sec in blueprint["sections"]:
            assert sec["purpose_instructions"] != ""
            if sec["section_type"] == "decision_evaluator":
                sec["purpose_instructions"] = (
                    "Evalúa portátiles para inferencia local comparando VRAM y RAM."
                )
                sec["reference_sources"] = [
                    {
                        "source_id": "ref-csv",
                        "source_type": "raw_text",
                        "uri_or_ref": "hardware-rubric.csv",
                        "title": "Rubric CSV",
                        "metadata": {"content_base64": csv_b64},
                    },
                    {
                        "source_id": "ref-json",
                        "source_type": "raw_text",
                        "uri_or_ref": "weights.json",
                        "title": "Weights JSON",
                        "metadata": {"content_base64": json_b64},
                    },
                ]

        build_res = client.post(
            "/api/v1/admin/sites/build",
            headers=headers,
            json={"blueprint": blueprint, "publish_immediately": True},
        )
        assert build_res.status_code == 200
        spec = build_res.json()["site_spec"]

        # Verify all Creation LLM /build phases ran
        widgets_invoked = [c.widget_id for c in ctrl.calls]
        assert "planner-harness" in widgets_invoked
        assert "build-structure-items" in widgets_invoked
        assert "build-synthesize-evaluator" in widgets_invoked
        assert "build-bilingual-copy" in widgets_invoked
        assert "build-sandbox-html" in widgets_invoked

        # 1. Verify Evaluator synthesis included parsed CSV & JSON contents in prompt
        eval_call = next(
            c for c in ctrl.calls if c.widget_id == "build-synthesize-evaluator"
        )
        assert "VRAM_GB" in eval_call.prompt
        assert "Prefer RTX workstation over Celeron" in eval_call.prompt
        dec_binding = next(
            b for b in spec["inference_bindings"] if b["engine_type"] == "DECISION_MODEL"
        )
        assert {q["type"] for q in dec_binding["decision_questions"]} == {
            "noul",
            "choice",
            "score",
        }

        # 2. Verify structured catalog item populated from Creation LLM
        col_res = client.get("/api/v1/sites/enriched-site/collections/projects")
        assert col_res.status_code == 200
        assert any(
            it["id"] == "ai-structured-item-1" for it in col_res.json()["items"]
        )

        # 3. Verify bilingual copy ES/EN populated
        assert spec["i18n_dictionary"]["es"]["cta_explore"] == "Explorar catálogo"
        assert spec["i18n_dictionary"]["en"]["cta_explore"] == "Explore catalog"

        # 4. Verify Sandbox HTML generated & sanitized (<base> and external <script src> stripped)
        sandbox_comp = next(
            c
            for sec in spec["pages"][0]["sections"]
            for c in sec["components"]
            if c["component_kind"] == "SandboxIframeBlock"
        )
        assert sandbox_comp["sandbox_iframe"]["enabled"] is True
        safe_html = sandbox_comp["sandbox_iframe"]["html_content"]
        assert "<base" not in safe_html.lower()
        assert "evil.example/evil.js" not in safe_html
        assert "ROI Calculator" in safe_html


@pytest.mark.asyncio
async def test_plans_crud_and_sites_lifecycle_root_transfer_maintenance_and_resolve() -> None:
    """Verify full Plans CRUD + duplicate, atomic root portfolio transfer, live_urls, maintenance 503, delete, and /resolve."""
    fake_fs = _FirestoreRestEmulator()
    cf_deploys: list[dict[str, Any]] = []

    def cf_handler(request: httpx.Request) -> httpx.Response:
        path = request.url.path
        if path.endswith("/upload-token"):
            return httpx.Response(200, json={"success": True, "result": {"jwt": "cf-jwt"}})
        if path.endswith("/check-missing"):
            return httpx.Response(200, json={"success": True, "result": []})
        if path.endswith("/upsert-hashes"):
            return httpx.Response(200, json={"success": True, "result": True})
        if path.endswith("/deployments"):
            cf_deploys.append({"body": request.content.decode("utf-8", errors="ignore")})
            return httpx.Response(200, json={"success": True, "result": {"id": "dep-1"}})
        return httpx.Response(404)

    settings = Settings(
        gcp_project_id="lifecycle-proj",
        firestore_emulator_host="localhost:8085",
        gemini_api_key="lifecycle-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        public_base_domain="flm33p.com",
        web_engine_public_url="https://web-engine.run.app",
    )

    async with httpx.AsyncClient(transport=httpx.MockTransport(fake_fs.handler)) as fs_client:
        app = create_app(settings)
        gateway: DualInferenceGateway = app.state.dual_gateway
        install_fake_creation_llm(gateway)
        fs_repo = FirestoreRepository(settings, http_client=fs_client)
        site_service = SiteService(
            settings=settings,
            registry=InMemorySiteRegistry(),
            gateway=gateway,
            telegram=TelegramNotifier(settings),
            firestore=fs_repo,
        )
        # Rebind app services to use the emulator-backed repositories
        app.state.firestore_repository = fs_repo
        app.state.secret_vault_service.firestore = fs_repo
        app.state.site_service = site_service
        app.state.planner_service.site_service = site_service
        app.state.rag_service = app.state.rag_service.__class__(site_service)
        app.state.sync_service = app.state.sync_service.__class__(site_service)

        headers: dict[str, str] = {}
        with TestClient(app) as client:
            # 1. Create two plans (site-a gcp_primary, site-b hybrid_load_balanced)
            res_a = client.post(
                "/api/v1/admin/sites/plan",
                headers=headers,
                json={
                    "site_id": "site-a",
                    "site_title": "Site Alpha",
                    "goal_prompt": "Alpha portfolio.",
                    "deployment_target": "gcp_primary",
                },
            )
            assert res_a.status_code == 200
            bp_a = res_a.json()["blueprint"]

            # List plans & inspect plan A
            plans_list = client.get("/api/v1/admin/plans", headers=headers)
            assert plans_list.status_code == 200
            assert plans_list.json()["total"] == 1
            assert plans_list.json()["plans"][0]["blueprint_id"] == bp_a["blueprint_id"]

            # Update plan A title
            bp_a["site_title"] = "Site Alpha Updated"
            upd_a = client.put(
                f"/api/v1/admin/plans/{bp_a['blueprint_id']}",
                headers=headers,
                json=bp_a,
            )
            assert upd_a.status_code == 200
            assert upd_a.json()["site_title"] == "Site Alpha Updated"

            # Duplicate plan A -> site-b (hybrid)
            dup_res = client.post(
                f"/api/v1/admin/plans/{bp_a['blueprint_id']}/duplicate",
                headers=headers,
                json={
                    "new_site_id": "site-b",
                    "new_subdomain": "beta",
                    "new_site_title": "Site Beta",
                },
            )
            assert dup_res.status_code == 200
            bp_b = dup_res.json()
            assert bp_b["site_id"] == "site-b"
            assert bp_b["subdomain"] == "beta"
            assert bp_b["blueprint_id"] != bp_a["blueprint_id"]

            # Build both sites
            build_a = client.post(
                "/api/v1/admin/sites/build",
                headers=headers,
                json={"blueprint": upd_a.json(), "publish_immediately": True},
            )
            assert build_a.status_code == 200
            assert build_a.json()["site_spec"]["live_urls"] == [
                "https://web-engine.run.app/sites/site-a"
            ]

            build_b = client.post(
                "/api/v1/admin/sites/build",
                headers=headers,
                json={"blueprint": bp_b, "publish_immediately": True},
            )
            assert build_b.status_code == 200

            # Root resolve before assigning any root returns unassigned
            root_unassigned = client.get("/api/v1/sites/resolve", params={"root": "true"})
            assert root_unassigned.status_code == 200
            assert root_unassigned.json()["found"] is False
            assert root_unassigned.json()["reason"] == "root_unassigned"
            assert root_unassigned.json()["maintenance_mode"] is True

            # Assign site-a as root -> auto-switches to hybrid_load_balanced + root live_urls
            state_a = client.patch(
                "/api/v1/admin/sites/site-a/state",
                headers=headers,
                json={"is_root_portfolio": True},
            )
            assert state_a.status_code == 200
            body_a = state_a.json()
            assert body_a["site_spec"]["is_root_portfolio"] is True
            assert body_a["site_spec"]["deployment_target"] == "hybrid_load_balanced"
            assert body_a["cloudflare_republished"] is False
            assert body_a["site_spec"]["live_urls"] == [
                "https://flm33p.com",
                "https://www.flm33p.com",
                "https://web-engine.run.app/sites/site-a",
            ]

            # Transfer root to site-b atomically -> demotes site-a and promotes site-b
            state_b = client.patch(
                "/api/v1/admin/sites/site-b/state",
                headers=headers,
                json={"is_root_portfolio": True},
            )
            assert state_b.status_code == 200
            assert state_b.json()["previous_root_site_id"] == "site-a"
            assert state_b.json()["site_spec"]["is_root_portfolio"] is True

            spec_a_after = client.get("/api/v1/sites/site-a/spec").json()
            assert spec_a_after["is_root_portfolio"] is False

            # Resolve root now returns site-b
            root_ok = client.get("/api/v1/sites/resolve", params={"root": "true"})
            assert root_ok.status_code == 200
            assert root_ok.json()["found"] is True
            assert root_ok.json()["site_id"] == "site-b"
            assert root_ok.json()["reason"] == "ok"

            # Put site-b in maintenance -> resolve hides site_spec & ai-action returns 503
            maint_res = client.patch(
                "/api/v1/admin/sites/site-b/state",
                headers=headers,
                json={"maintenance_mode": True},
            )
            assert maint_res.status_code == 200
            assert maint_res.json()["site_spec"]["maintenance_mode"] is True

            root_maint = client.get("/api/v1/sites/resolve", params={"root": "true"})
            assert root_maint.status_code == 200
            assert root_maint.json()["found"] is True
            assert root_maint.json()["maintenance_mode"] is True
            assert root_maint.json()["reason"] == "maintenance"
            assert root_maint.json()["site_spec"] is None

            sub_maint = client.get("/api/v1/sites/resolve", params={"subdomain": "beta"})
            assert sub_maint.status_code == 200
            assert sub_maint.json()["reason"] == "maintenance"

            resolve_empty = client.get("/api/v1/sites/resolve")
            assert resolve_empty.status_code == 422
            assert resolve_empty.json()["error"] == "invalid_resolve_query"

            resolve_site_id = client.get("/api/v1/sites/resolve", params={"site_id": "site-a"})
            assert resolve_site_id.status_code == 200
            assert resolve_site_id.json()["found"] is True
            assert resolve_site_id.json()["reason"] == "ok"

            ai_blocked = client.post(
                "/api/v1/sites/site-b/ai-action",
                json={"widget_id": "catalog-grid", "locale": "es", "input_text": "hi"},
            )
            assert ai_blocked.status_code == 503
            assert ai_blocked.json()["error"] == "site_in_maintenance"

            # Verify plan retrieval & cold Firestore plan hydration
            got_plan = client.get(
                f"/api/v1/admin/plans/{bp_a['blueprint_id']}", headers=headers
            )
            assert got_plan.status_code == 200
            assert got_plan.json()["site_title"] == "Site Alpha Updated"

            cold_site_service = SiteService(
                settings=settings,
                registry=InMemorySiteRegistry(),
                gateway=gateway,
                telegram=TelegramNotifier(settings),
                firestore=fs_repo,
            )
            hydrated_plans = await cold_site_service.list_plans()
            assert hydrated_plans.total == 2

            # Delete site-a and plan B
            del_site = client.delete("/api/v1/admin/sites/site-a", headers=headers)
            assert del_site.status_code == 200
            assert del_site.json()["deleted"] is True
            assert "sites/site-a" not in fake_fs.documents

            del_plan = client.delete(
                f"/api/v1/admin/plans/{bp_b['blueprint_id']}", headers=headers
            )
            assert del_plan.status_code == 200
            assert del_plan.json()["deleted"] is True
            assert f"_admin_plans/{bp_b['blueprint_id']}" not in fake_fs.documents
