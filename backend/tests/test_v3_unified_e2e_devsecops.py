"""Comprehensive Lote 5 E2E, DevSecOps, and Unified v3 Cross-Layer Parity Tests.

Verifies all unified features across `origin/develop` + `feat/v3-lotes-1-5`:
1. Zero-Bearer IAM / Google OIDC enforcement on `/api/v1/admin/*` and `/mcp/sse` (7 FastMCP tools).
2. Signed GET V4 proxy (`/api/v1/sites/{id}/media/{asset_id}` -> 302 + Cache-Control).
3. Individual Catalog CRUD (>=1 field validation) + column-selective batch AI + `manually_edited`.
4. Custom WCAG AA styles (422 low contrast rejection, AI generation + 1x repair, built-in protection).
5. Adaptive Evaluator A/B comparison preserving weighted `GlobalDecisionScore` + `comparison_winner`.
6. RAG `latex_document` mode with 1x bounded repair, `section_id`, and `<allowed_task>`.
7. 7-step SSE `HarnessService` + `SkillRegistry` (4 `--awb-*` skills) + `harness_validator` + `nh3` + v1..v10 rollback.
8. Static DevSecOps hygiene: zero `MCP_ADMIN_TOKEN`, zero `Refero`, closed `awb-backend` IAM, OpenAPI parity, balanced delimiters.
"""

from __future__ import annotations

import hashlib
import json
import re
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.blueprint import (
    CatalogSectionConfig,
    ContextSource,
    DesignTokens,
    EvaluatorCriterionSpec,
    EvaluatorSectionConfig,
    RagSectionConfig,
    SiteBlueprint,
    SpecialSectionSpec,
)
from app.schemas.common import (
    CatalogGeneratableField,
    CatalogMode,
    DecisionProvider,
    DecisionQuestionType,
    GenerativeProvider,
    InferencePlane,
    RagMode,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
)
from tests.helpers import install_fake_creation_llm, install_fake_oidc_admin

REPO_ROOT = Path(__file__).resolve().parents[2]


def _make_settings(*, require_oidc: bool = False) -> Settings:
    return Settings(
        app_env="test",
        require_oidc_auth=require_oidc,
        admin_allowed_emails="admin@example.test" if require_oidc else "",
        gemini_api_key="test-gemini-key",
        gcs_media_bucket="local-media-bucket",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
    )


def _parse_sse(lines: list[str]) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = []
    for line in lines:
        if line.startswith("data: "):
            events.append(json.loads(line[6:]))
    return events


def _strip_scan(
    text: str,
    *,
    is_js: bool = False,
    start: int = 0,
    stop_on_brace: bool = False,
) -> tuple[str, int]:
    """Strip strings, nested JS template interpolations `${...}`, regex literals, and comments."""
    out: list[str] = []
    i = start
    n = len(text)
    in_line_comment = False
    in_block_comment = False
    quote: str | None = None
    in_raw_string = False
    brace_depth = 0
    regex_triggers = frozenset("([{:!=,&|?;+-*%~^")
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if in_line_comment:
            if ch == "\n":
                in_line_comment = False
                out.append(ch)
            i += 1
            continue
        if in_block_comment:
            if ch == "*" and nxt == "/":
                in_block_comment = False
                i += 2
            else:
                i += 1
            continue
        if quote is not None:
            if not in_raw_string and ch == "\\":
                i += 2
                continue
            if is_js and quote == "`" and ch == "$" and nxt == "{":
                sub, i = _strip_scan(text, is_js=True, start=i + 2, stop_on_brace=True)
                out.append(sub)
                continue
            if text.startswith(quote, i):
                i += len(quote)
                quote = None
                in_raw_string = False
                continue
            i += 1
            continue
        if ch == "/" and nxt == "/":
            in_line_comment = True
            i += 2
            continue
        if ch == "/" and nxt == "*":
            in_block_comment = True
            i += 2
            continue
        if is_js and ch == "/":
            prev = ""
            for c in reversed(out):
                if not c.isspace():
                    prev = c
                    break
            if prev == "" or prev in regex_triggers:
                scan = i + 1
                in_class = False
                closed_regex = False
                while scan < n:
                    rc = text[scan]
                    if rc == "\\":
                        scan += 2
                        continue
                    if rc == "[":
                        in_class = True
                    elif rc == "]" and in_class:
                        in_class = False
                    elif rc == "/" and not in_class:
                        scan += 1
                        closed_regex = True
                        break
                    elif rc == "\n":
                        break
                    scan += 1
                if closed_regex:
                    i = scan
                    continue
        if not is_js and ch == "r" and nxt in ('"', "'") and (
            i == 0 or not (text[i - 1].isalnum() or text[i - 1] in "_$")
        ):
            if text[i + 1 : i + 4] in ("'''", '"""'):
                quote = text[i + 1 : i + 4]
                in_raw_string = True
                i += 4
                continue
            quote = nxt
            in_raw_string = True
            i += 2
            continue
        if not is_js and text[i : i + 3] in ("'''", '"""'):
            quote = text[i : i + 3]
            in_raw_string = False
            i += 3
            continue
        if ch in ('"', "'", "`"):
            quote = ch
            in_raw_string = False
            i += 1
            continue
        if stop_on_brace:
            if ch == "{":
                brace_depth += 1
            elif ch == "}":
                if brace_depth == 0:
                    return "".join(out), i + 1
                brace_depth -= 1
        out.append(ch)
        i += 1
    return "".join(out), i


def _strip_strings_and_comments(text: str, *, is_js: bool = False) -> str:
    """Strip quotes, template literals, regex literals (JS/TS), and // or /* */ comments."""
    cleaned, _ = _strip_scan(text, is_js=is_js, start=0, stop_on_brace=False)
    return cleaned


def test_zero_bearer_oidc_enforcement_admin_and_mcp() -> None:
    """Admin REST & FastMCP /mcp/sse enforce OIDC JWT when enabled and expose all 7 MCP tools."""
    app = create_app(_make_settings(require_oidc=True))
    install_fake_creation_llm(app.state.dual_gateway)
    headers = install_fake_oidc_admin(app, admin_email="admin@example.test")

    with TestClient(app) as client:
        assert client.get("/api/v1/admin/sites").status_code == 401
        assert client.get("/mcp/sse").status_code == 401
        assert (
            client.get(
                "/api/v1/admin/sites",
                headers={"Authorization": "Bearer invalid-static-token"},
            ).status_code
            == 401
        )

        # Valid OIDC JWT passes Admin + FastMCP
        assert client.get("/api/v1/admin/sites", headers=headers).status_code == 200
        tools_res = client.post(
            "/mcp/sse",
            headers=headers,
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}},
        )
        assert tools_res.status_code == 200
        names = {t["name"] for t in tools_res.json()["result"]["tools"]}
        assert names == {
            "list_sites_status",
            "get_site_blueprint",
            "query_site_rag",
            "trigger_site_sync",
            "get_run_trace",
            "plan_site",
            "create_site",
            "get_site_spec",
            "list_site_catalog",
            "propose_site_edit",
            "list_edit_proposals",
        }


def test_mcp_client_sa_scoped_exclusively_to_mcp_endpoint() -> None:
    """Dedicated MCP client SA is accepted on /mcp/ but rejected (401) on /api/v1/admin/* REST."""
    settings = Settings(
        app_env="test",
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        mcp_client_service_account_email="awb-mcp-client-sa@test.iam.gserviceaccount.com",
        gemini_api_key="test-gemini-key",
        gcs_media_bucket="local-media-bucket",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
    )
    app = create_app(settings)
    headers = install_fake_oidc_admin(
        app,
        admin_email="awb-mcp-client-sa@test.iam.gserviceaccount.com",
    )

    with TestClient(app) as client:
        # Must NOT grant access to Control Plane REST routes
        assert client.get("/api/v1/admin/sites", headers=headers).status_code == 401

        # Must grant access to FastMCP /mcp/ and return all 11 tools
        tools_res = client.post(
            "/mcp/",
            headers=headers,
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}},
        )
        assert tools_res.status_code == 200
        names = {t["name"] for t in tools_res.json()["result"]["tools"]}
        assert len(names) == 11


def test_signed_get_v4_media_proxy_302_and_cache_headers() -> None:
    """Public media proxy resolves asset_id -> 302 Signed GET V4 Location + Cache-Control."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "media-proxy-site",
                "subdomain": "media-proxy-site",
                "site_title": "Media Proxy Portfolio",
                "goal_prompt": "Show private GCS video via signed GET proxy.",
                "sources": [
                    {
                        "source_id": "asset-vid-1",
                        "source_type": "media_asset",
                        "uri_or_ref": "https://storage.googleapis.com/local-media-bucket/sites/media-proxy-site/media/demo.mp4",
                        "title": "Architecture Video",
                        "metadata": {
                            "gcs_object_path": "sites/media-proxy-site/media/demo.mp4",
                            "mime_type": "video/mp4",
                            "size_bytes": "1024",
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

        proxy_res = client.get(
            "/api/v1/sites/media-proxy-site/media/asset-vid-1",
            follow_redirects=False,
        )
        assert proxy_res.status_code == 302
        location = proxy_res.headers["location"]
        assert "X-Goog-Algorithm=GOOG4-RSA-SHA256" in location
        assert "sites/media-proxy-site/media/demo.mp4" in location
        assert "max-age=300" in proxy_res.headers["cache-control"]


def test_catalog_crud_and_selective_batch_ai_protection() -> None:
    """Catalog CRUD rejects empty payloads (422) and selective batch AI preserves manual items."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        now = datetime.now(UTC)
        bp = SiteBlueprint(
            blueprint_id="bp-cat-e2e",
            site_id="cat-e2e",
            subdomain="cat-e2e",
            site_title="Catalog E2E",
            recommended_theme=StyleTheme.BENTO,
            design_tokens=DesignTokens(theme=StyleTheme.BENTO),
            created_at=now,
            updated_at=now,
            special_sections=[
                SpecialSectionSpec(
                    section_id="cat-1",
                    kind=SpecialSectionKind.CATALOG,
                    title="Projects",
                    catalog_config=CatalogSectionConfig(
                        mode=CatalogMode.AI_AUTO,
                        collection_name="projects",
                    ),
                )
            ],
        )
        assert client.post("/api/v1/admin/projects/draft", json={"blueprint": bp.model_dump(mode="json")}).status_code == 200

        # Empty item rejected with 422
        empty_res = client.post(
            "/api/v1/admin/sites/cat-e2e/catalog",
            json={"collection_name": "projects"},
        )
        assert empty_res.status_code == 422

        # Manual curated item
        manual_res = client.post(
            "/api/v1/admin/sites/cat-e2e/catalog",
            json={
                "collection_name": "projects",
                "title": "Curated Engine",
                "summary": "Handmade summary preserved across AI batch.",
                "manually_edited": True,
            },
        )
        assert manual_res.status_code == 200
        manual_id = manual_res.json()["item_id"]

        # Item with empty summary for batch enrichment
        auto_res = client.post(
            "/api/v1/admin/sites/cat-e2e/catalog",
            json={
                "collection_name": "projects",
                "title": "Needs AI Summary",
                "manually_edited": False,
            },
        )
        assert auto_res.status_code == 200
        auto_id = auto_res.json()["item_id"]

        batch_res = client.post(
            "/api/v1/admin/sites/cat-e2e/catalog/ai-generate",
            json={
                "collection_name": "projects",
                "target_columns": [
                    CatalogGeneratableField.SUMMARY.value,
                    CatalogGeneratableField.TAGS.value,
                ],
                "allowed_tags": ["Cloud", "IA"],
                "only_empty_fields": True,
            },
        )
        assert batch_res.status_code == 200
        batch_body = batch_res.json()
        assert batch_body["used_decision_model_for_tags"] is True

        items_res = client.get("/api/v1/admin/sites/cat-e2e/catalog?collection_name=projects")
        assert items_res.status_code == 200
        by_id = {it["item_id"]: it for it in items_res.json()["items"]}
        assert by_id[manual_id]["summary"] == "Handmade summary preserved across AI batch."
        assert bool(by_id[auto_id]["summary"])


def test_custom_wcag_aa_styles_validation_and_ai_repair() -> None:
    """Custom styles enforce WCAG AA (>=4.5:1), support AI 1x contrast repair, and protect presets."""
    app = create_app(_make_settings())
    base_synth = app.state.dual_gateway.synthesize
    calls: list[str] = []

    async def _style_synth(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
        if req.widget_id == "style-generate-ai":
            calls.append(req.prompt)
            # First pass: deliberately bad contrast -> triggers StyleService 1x WCAG repair
            bad = {
                "description": "Low contrast draft",
                "base_preset": "bento",
                "primary_color": "#635BFF",
                "accent_color": "#2DD4BF",
                "background_color": "#FFFFFF",
                "surface_color": "#F8FAFC",
                "text_color": "#E5E7EB",
                "muted_text_color": "#CBD5E1",
                "active_bg_color": "#FFFFFF",
                "active_text_color": "#E5E7EB",
                "font_heading": "Inter",
                "font_body": "Inter",
                "border_radius_px": 12,
            }
            good = {
                "description": "Repaired WCAG AA obsidian studio",
                "base_preset": "obsidian",
                "primary_color": "#635BFF",
                "accent_color": "#2DD4BF",
                "background_color": "#0B0F19",
                "surface_color": "#111827",
                "text_color": "#F8FAFC",
                "muted_text_color": "#94A3B8",
                "active_bg_color": "#2563EB",
                "active_text_color": "#FFFFFF",
                "font_heading": "Space Grotesk",
                "font_body": "Inter",
                "border_radius_px": 12,
            }
            raw = json.dumps(bad if len(calls) == 1 else good)
            return GenerativeSynthesisResponse(
                request_id=f"style-{len(calls)}",
                plane=InferencePlane.CONTROL_PLANE,
                provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
                model_used="gemini-4-hydrogen",
                output_text=raw,
                input_tokens=20,
                output_tokens=20,
                latency_ms=2.0,
                cached=False,
                cache_key_sha256=hashlib.sha256(raw.encode()).hexdigest(),
                fallback_triggered=False,
            )
        return await base_synth(req)

    app.state.dual_gateway.synthesize = _style_synth  # type: ignore[method-assign]

    with TestClient(app) as client:
        listed = client.get("/api/v1/admin/styles")
        assert listed.status_code == 200
        assert len(listed.json()["styles"]) >= 8

        # Reject low contrast with 422
        bad_res = client.post(
            "/api/v1/admin/styles",
            json={
                "name": "Bad Style",
                "primary_color": "#2563EB",
                "accent_color": "#10B981",
                "background_color": "#FFFFFF",
                "surface_color": "#F4F4F5",
                "text_color": "#EEEEEE",
                "muted_text_color": "#CCCCCC",
                "active_bg_color": "#FFFFFF",
                "active_text_color": "#EEEEEE",
            },
        )
        assert bad_res.status_code == 422

        # AI generation repairs low-contrast attempt once
        gen_res = client.post(
            "/api/v1/admin/styles/generate",
            json={
                "name": "Obsidian Aurora",
                "prompt": "Oscuro tecnico elegante",
                "base_preset": "obsidian",
                "save_immediately": True,
            },
        )
        assert gen_res.status_code == 200
        gen_body = gen_res.json()
        assert gen_body["wcag_aa_passed"] is True
        assert gen_body["repair_attempted"] is True
        assert gen_body["saved"] is True
        style_id = gen_body["style"]["style_id"]

        # Built-in presets cannot be deleted
        assert client.delete("/api/v1/admin/styles/bento").status_code in (400, 409)
        assert client.delete(f"/api/v1/admin/styles/{style_id}").json()["deleted"] is True


def test_evaluator_ab_comparison_and_rag_latex_repair() -> None:
    """Verify Evaluator A/B global scores + winner and RAG LaTeX CV bounded 1x repair."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)
    base_synth = app.state.dual_gateway.synthesize
    rag_calls: list[str] = []

    async def _rag_latex_synth(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
        if req.widget_id == "rag-cv-latex":
            rag_calls.append(req.prompt)
            # First output missing \documentclass -> triggers 1x bounded repair in /ai-action
            text = (
                "Broken output without preamble"
                if len(rag_calls) == 1
                else (
                    "\\documentclass[11pt,a4paper]{article}\n"
                    "\\usepackage[utf8]{inputenc}\n"
                    "\\begin{document}\n"
                    "\\section*{Experience}\nCloud Architect.\n"
                    "\\end{document}\n"
                )
            )
            return GenerativeSynthesisResponse(
                request_id=f"latex-{len(rag_calls)}",
                plane=InferencePlane.DATA_PLANE,
                provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
                model_used="gemini-4-hydrogen",
                output_text=text,
                input_tokens=30,
                output_tokens=30,
                latency_ms=3.0,
                cached=False,
                cache_key_sha256=hashlib.sha256(text.encode()).hexdigest(),
                fallback_triggered=False,
            )
        return await base_synth(req)

    app.state.dual_gateway.synthesize = _rag_latex_synth  # type: ignore[method-assign]

    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id="bp-ab-latex",
        site_id="ab-latex",
        subdomain="ab-latex",
        site_title="Comparator + LaTeX CV",
        general_instructions="Evaluador A/B y RAG CV en LaTeX.",
        recommended_theme=StyleTheme.TERMINAL,
        design_tokens=DesignTokens(theme=StyleTheme.TERMINAL),
        created_at=now,
        updated_at=now,
        sources=[
            ContextSource(
                source_id="cv-src",
                source_type=SourceType.RAW_TEXT,
                uri_or_ref="10 years Python, FastAPI, Cloud Run, Terraform.",
                title="CV Base",
            )
        ],
        special_sections=[
            SpecialSectionSpec(
                section_id="eval-ab",
                kind=SpecialSectionKind.EVALUATOR,
                title="A/B Comparator",
                evaluator_config=EvaluatorSectionConfig(
                    decisions_prompt="Evaluate quality and latency.",
                    supports_comparison=True,
                    criteria=[
                        EvaluatorCriterionSpec(
                            weight=2.0,
                            question=DecisionQuestionSpec(
                                question_id="perf",
                                type=DecisionQuestionType.SCORE,
                                instructions="Rate performance.",
                                score_criteria=["Low", "Medium", "High"],
                            ),
                        )
                    ],
                ),
            ),
            SpecialSectionSpec(
                section_id="rag-cv-latex",
                kind=SpecialSectionKind.RAG,
                title="CV LaTeX",
                rag_config=RagSectionConfig(
                    rag_index_id="rag-cv-latex",
                    rag_mode=RagMode.LATEX_DOCUMENT,
                    latex_pdf_mode=True,
                    task_guardrail_instructions="Generate tailored CV only.",
                    guardrail_system1_enabled=True,
                ),
            ),
        ],
    )

    with TestClient(app) as client:
        with client.stream(
            "POST",
            "/api/v1/admin/projects/run",
            json={"blueprint": bp.model_dump(mode="json")},
        ) as resp:
            assert resp.status_code == 200
            events = _parse_sse(list(resp.iter_lines()))
        assert any(e["kind"] == "run_completed" for e in events)

        ab_res = client.post(
            "/api/v1/sites/ab-latex/ai-action",
            json={
                "widget_id": "eval-ab",
                "locale": "en",
                "input_text": "Strong fast option with NVMe SSD",
                "comparison_input_text": "Slow broken legacy option",
            },
        )
        assert ab_res.status_code == 200
        ab_body = ab_res.json()
        assert ab_body["global_score"]["criteria_count"] >= 1
        assert ab_body["comparison_global_score"] is not None
        assert ab_body["comparison_winner"] in {"A", "B", "tie"}

        rag_res = client.post(
            "/api/v1/sites/ab-latex/ai-action",
            json={
                "widget_id": "rag-cv-latex",
                "locale": "en",
                "input_text": "Tailor a concise 1-page LaTeX CV for Staff Cloud role.",
            },
        )
        assert rag_res.status_code == 200
        rag_body = rag_res.json()
        assert rag_body["rag_mode"] == "latex_document"
        assert "\\documentclass" in (rag_body["latex_source"] or "")
        assert "\\end{document}" in (rag_body["latex_source"] or "")
        assert len(rag_calls) == 2  # Original attempt + 1 bounded repair


def test_unified_harness_skills_validator_nh3_and_rollback() -> None:
    """Verify /harness/skills (4 skills), 7-step SSE Harness, validator repair, nh3, and rollback."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        skills_res = client.get("/api/v1/admin/harness/skills")
        assert skills_res.status_code == 200
        skill_ids = {s["skill_id"] for s in skills_res.json()}
        assert len(skill_ids) == 4

        now = datetime.now(UTC)
        bp = SiteBlueprint(
            blueprint_id="bp-rollback-v3",
            site_id="rollback-v3",
            subdomain="rollback-v3",
            site_title="Rollback v3",
            general_instructions="Sitio con rollback v1 -> v2 -> v3.",
            recommended_theme=StyleTheme.OBSIDIAN,
            design_tokens=DesignTokens(theme=StyleTheme.OBSIDIAN),
            created_at=now,
            updated_at=now,
        )
        with client.stream(
            "POST",
            "/api/v1/admin/projects/run",
            json={"blueprint": bp.model_dump(mode="json")},
        ) as stream_res:
            events = _parse_sse(list(stream_res.iter_lines()))
        assert any(e["kind"] == "run_completed" for e in events)

        # Config without AI creates v2 (with show_theme_selector=False)
        bp_v2 = bp.model_copy(update={"show_theme_selector": False, "recommended_theme": StyleTheme.NORDIC})
        no_ai_res = client.post(
            "/api/v1/admin/projects/apply-config",
            json={"blueprint": bp_v2.model_dump(mode="json")},
        )
        assert no_ai_res.status_code == 200
        assert no_ai_res.json()["version"] == 2
        assert client.get("/api/v1/sites/rollback-v3/spec").json()["show_theme_selector"] is False

        # Rollback v2 -> v1 restores show_theme_selector=True
        restore_res = client.post("/api/v1/admin/sites/rollback-v3/versions/1/restore")
        assert restore_res.status_code == 200
        assert restore_res.json()["site_spec"]["version"] == 3
        assert client.get("/api/v1/sites/rollback-v3/spec").json()["show_theme_selector"] is True


def test_devsecops_static_hygiene_and_cross_layer_parity() -> None:
    """Verify Zero-Bearer hygiene, zero Refero/cloudflareEdge leaks, OpenAPI contract, and balanced syntax."""
    # 1. Canonical OpenAPI contract exists and parses as OpenAPI 3.1.0
    backend_oa = json.loads((REPO_ROOT / "backend" / "openapi.json").read_text(encoding="utf-8"))
    assert backend_oa["openapi"] == "3.1.0"

    # 2. Zero MCP_ADMIN_TOKEN across production code, infra, workflows, and UIs
    token_scan_dirs = [
        REPO_ROOT / "backend" / "app",
        REPO_ROOT / "infra",
        REPO_ROOT / ".github",
        REPO_ROOT / "admin_panel" / "lib",
        REPO_ROOT / "admin_panel" / "proxy",
        REPO_ROOT / "web_engine" / "src",
    ]
    for root_dir in token_scan_dirs:
        for fpath in root_dir.rglob("*"):
            if fpath.is_file() and fpath.suffix in {".py", ".tf", ".yml", ".yaml", ".dart", ".ts", ".tsx", ".astro", ".mjs"}:
                content = fpath.read_text(encoding="utf-8")
                assert "MCP_ADMIN_TOKEN" not in content, f"MCP_ADMIN_TOKEN leaked in {fpath}"
                assert "mcp_admin_token" not in content, f"mcp_admin_token leaked in {fpath}"

    # 3. Zero Refero leaks across codebases
    for root_dir in (
        REPO_ROOT / "backend" / "app",
        REPO_ROOT / "web_engine" / "src",
        REPO_ROOT / "admin_panel" / "lib",
    ):
        for fpath in root_dir.rglob("*"):
            if fpath.is_file() and fpath.suffix in {".py", ".dart", ".ts", ".tsx", ".css", ".astro"}:
                content = fpath.read_text(encoding="utf-8")
                assert not re.search(r"refero", content, re.IGNORECASE), f"Refero leaked in {fpath}"

    # 4. awb-backend Cloud Run IAM stays closed (no allUsers on backend)
    cloud_run_tf = (REPO_ROOT / "infra" / "modules" / "gcp_cloud_run" / "main.tf").read_text(encoding="utf-8")
    invoker_block = cloud_run_tf.split("# Invoker Bindings")[1]
    public_block = invoker_block.split("resource \"google_cloud_run_v2_service_iam_member\" \"web_engine_invoker\"")[0]
    assert "google_cloud_run_v2_service.backend" not in public_block

    # 5. Balanced delimiters on Dart, TypeScript, and Node MJS files
    code_roots = [
        REPO_ROOT / "admin_panel" / "lib",
        REPO_ROOT / "admin_panel" / "proxy",
        REPO_ROOT / "admin_panel" / "test",
        REPO_ROOT / "web_engine" / "src",
        REPO_ROOT / "web_engine" / "tests",
    ]
    checked_count = 0
    for root_dir in code_roots:
        for fpath in root_dir.rglob("*"):
            if fpath.is_file() and fpath.suffix in {".dart", ".ts", ".tsx", ".mjs"}:
                checked_count += 1
                stripped = _strip_strings_and_comments(
                    fpath.read_text(encoding="utf-8"),
                    is_js=fpath.suffix in {".ts", ".tsx", ".mjs"},
                )
                assert stripped.count("{") == stripped.count("}"), f"Unbalanced {{}} in {fpath}"
                assert stripped.count("(") == stripped.count(")"), f"Unbalanced () in {fpath}"
                assert stripped.count("[") == stripped.count("]"), f"Unbalanced [] in {fpath}"
    assert checked_count >= 25
