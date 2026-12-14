"""Tests for Bloque 2: SSE agentic harness, checkpoints, nh3 sanitizer, DESIGN.md, isolated RAG & Global Score."""

from __future__ import annotations

import json
from datetime import UTC, datetime
from typing import Any

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.main import create_app
from app.schemas.blueprint import (
    CatalogManualItem,
    CatalogSectionConfig,
    ContextSource,
    DesignTokens,
    EvaluatorCriterionSpec,
    EvaluatorSectionConfig,
    HarnessBudgetLimits,
    RagSectionConfig,
    SiteBlueprint,
    SpecialSectionSpec,
)
from app.schemas.common import (
    CatalogMode,
    DecisionProvider,
    DecisionQuestionType,
    DeploymentTarget,
    GenerativeProvider,
    GuardrailFailurePolicy,
    HarnessEventKind,
    HarnessRunStatus,
    LocaleCode,
    PageBlockKind,
    ReasoningEffort,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
)
from app.schemas.inference import DecisionQuestionSpec
from app.services.guardrail_service import DataPlaneGuardrailService
from app.services.html_sanitizer import sanitize_free_html, sanitize_scoped_css
from tests.helpers import FakeCreationController, install_fake_creation_llm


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


def _auth_headers() -> dict[str, str]:
    return {}


def _parse_sse_events(lines: list[str]) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = []
    for line in lines:
        if line.startswith("data: "):
            events.append(json.loads(line[6:]))
    return events


def _sample_v3_blueprint(
    *,
    site_id: str = "v3-studio-site",
    blueprint_id: str = "bp-v3-studio",
    max_steps: int = 12,
    general_instructions: str = "Crea una web técnica limpia sobre sistemas serverless.",
) -> SiteBlueprint:
    return SiteBlueprint(
        blueprint_id=blueprint_id,
        site_id=site_id,
        subdomain=site_id,
        site_title="V3 Studio Demo",
        site_description="Unified 1-step site demo",
        general_instructions=general_instructions,
        recommended_theme=StyleTheme.BENTO,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        deployment_target=DeploymentTarget.HYBRID_LOAD_BALANCED,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        visitor_rate_limit_per_min=30,
        harness_limits=HarnessBudgetLimits(
            max_steps=max_steps,
            max_total_tokens=180000,
            max_duration_seconds=300,
            max_repair_attempts=1,
        ),
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-manual",
                kind=SpecialSectionKind.CATALOG,
                title="Proyectos Destacados",
                instructions="Lista manual de proyectos",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.MANUAL,
                    collection_name="manual_projects",
                    manual_items=[
                        CatalogManualItem(
                            item_id="proj-1",
                            title="Cloud Run Zero-Cost",
                            description="API serverless con escala a cero",
                            tags=["gcp", "cloud-run"],
                            media_ref=ContextSource(
                                source_id="img-m1",
                                source_type=SourceType.MEDIA_ASSET,
                                uri_or_ref="https://storage.googleapis.com/demo/arch.png",
                                title="Diagrama Arquitectura",
                                metadata={"mime_type": "image/png", "cdn_url": "https://storage.googleapis.com/demo/arch.png"},
                            ),
                            link_url="https://example.org/cloud-run",
                        )
                    ],
                ),
            ),
            SpecialSectionSpec(
                section_id="cat-auto",
                kind=SpecialSectionKind.CATALOG,
                title="Galería IA",
                instructions="Empareja las imágenes subidas en ítems descriptivos.",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.AI_AUTO,
                    collection_name="ai_gallery",
                    media_sources=[
                        ContextSource(
                            source_id="media-a1",
                            source_type=SourceType.MEDIA_ASSET,
                            uri_or_ref="https://storage.googleapis.com/demo/photo.png",
                            title="Showcase Photo",
                            metadata={"mime_type": "image/png", "cdn_url": "https://storage.googleapis.com/demo/photo.png"},
                        )
                    ],
                ),
            ),
            SpecialSectionSpec(
                section_id="eval-fit",
                kind=SpecialSectionKind.EVALUATOR,
                title="Evaluador de Encaje",
                instructions="Evalúa propuestas frente a arquitectura serverless.",
                reference_sources=[
                    ContextSource(
                        source_id="eval-ref-1",
                        source_type=SourceType.RAW_TEXT,
                        uri_or_ref="Requisitos mínimos: FastAPI, Firestore Native, presupuesto $0/mes.",
                        title="Criterios Técnicos",
                    )
                ],
                evaluator_config=EvaluatorSectionConfig(
                    decisions_prompt="Comprueba mínimos y puntúa encaje global.",
                    criteria=[
                        EvaluatorCriterionSpec(
                            question=DecisionQuestionSpec(
                                question_id="meets_baseline",
                                type=DecisionQuestionType.NOUL,
                                label="Cumple mínimos",
                                instructions="Comprueba requisitos mínimos.",
                                noul_true_description="Cumple mínimos",
                                noul_false_description="No cumple",
                            ),
                            weight=1.0,
                        ),
                        EvaluatorCriterionSpec(
                            question=DecisionQuestionSpec(
                                question_id="overall_fit",
                                type=DecisionQuestionType.SCORE,
                                label="Encaje global",
                                instructions="Evalúa el encaje global.",
                                score_criteria=["Bajo", "Medio", "Alto"],
                            ),
                            weight=2.0,
                        ),
                    ],
                    pass_images_at_runtime=False,
                ),
            ),
            SpecialSectionSpec(
                section_id="rag-alpha",
                kind=SpecialSectionKind.RAG,
                title="Asistente Alpha",
                instructions="Responde únicamente sobre Kubernetes GKE Autopilot.",
                reference_sources=[
                    ContextSource(
                        source_id="alpha-doc",
                        source_type=SourceType.RAW_TEXT,
                        uri_or_ref="ALPHATOKEN_991: Guía exclusiva de GKE Autopilot y Workload Identity.",
                        title="Doc Alpha",
                    )
                ],
                rag_config=RagSectionConfig(
                    rag_index_id="rag_alpha",
                    task_guardrail_instructions="Solo preguntas sobre GKE Autopilot.",
                    guardrail_system1_enabled=True,
                    guardrail_failure_policy=GuardrailFailurePolicy.FAIL_OPEN,
                ),
            ),
            SpecialSectionSpec(
                section_id="rag-beta",
                kind=SpecialSectionKind.RAG,
                title="Asistente Beta",
                instructions="Responde únicamente sobre Terraform Cloud Run.",
                reference_sources=[
                    ContextSource(
                        source_id="beta-doc",
                        source_type=SourceType.RAW_TEXT,
                        uri_or_ref="BETATOKEN_772: Módulos de Terraform para Cloud Run y Secret Manager.",
                        title="Doc Beta",
                    )
                ],
                rag_config=RagSectionConfig(
                    rag_index_id="rag_beta",
                    task_guardrail_instructions="Solo preguntas sobre módulos Terraform Cloud Run.",
                    guardrail_system1_enabled=True,
                    guardrail_failure_policy=GuardrailFailurePolicy.FAIL_OPEN,
                ),
            ),
        ],
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )


def test_html_and_css_sanitizer_strips_xss_and_scopes_css() -> None:
    """nh3 strips dangerous HTML/scripts while keeping semantic tags, and CSS rules stay block-scoped."""
    dirty_html = (
        '<section class="awb-hero" onclick="alert(1)">'
        '<h1>Título Seguro</h1>'
        '<script>fetch("https://evil.test")</script>'
        '<a href="javascript:alert(2)" target="_blank">Mal Link</a>'
        '<a href="https://example.org" target="_blank">Good Link</a>'
        "</section>"
    )
    cleaned_html = sanitize_free_html(dirty_html)
    assert "<script" not in cleaned_html
    assert "onclick" not in cleaned_html
    assert "javascript:" not in cleaned_html
    assert "awb-hero" in cleaned_html
    assert "https://example.org" in cleaned_html

    dirty_css = (
        '@import url("https://evil.test/steal.css");\n'
        ".awb-hero { background: var(--awb-surface); }\n"
        ".awb-badge, h1 { color: var(--awb-primary); behavior: url(evil.htc); }"
    )
    scoped = sanitize_scoped_css(dirty_css, "hero-1")
    assert "@import" not in scoped
    assert "behavior:" not in scoped.lower()
    assert '[data-awb-block="hero-1"] .awb-hero' in scoped
    assert '[data-awb-block="hero-1"] .awb-badge' in scoped
    assert '[data-awb-block="hero-1"] h1' in scoped


def test_parse_design_md_and_draft_signed_urls() -> None:
    """Parse generic DESIGN.md CSS variables at 0 tokens and scope draft uploads to drafts/{bp_id}/."""
    app = create_app(_make_settings())
    client = TestClient(app)

    parse_resp = client.post(
        "/api/v1/admin/design-tokens/parse",
        headers=_auth_headers(),
        json={
            "base_theme": "minimal",
            "raw_markdown": (
                "# Custom System\n"
                "```css\n"
                ":root {\n"
                "  --awb-primary: #3b82f6;\n"
                "  --awb-accent: #10b981;\n"
                "  --awb-bg: #0f172a;\n"
                "  --awb-surface: #1e293b;\n"
                "  --awb-radius: 14px;\n"
                "  --brand-glow: #38bdf8;\n"
                "}\n"
                "```\n"
                "Heading Font: Space Grotesk\n"
                "Body Font: Inter\n"
            ),
        },
    )
    assert parse_resp.status_code == 200
    parsed = parse_resp.json()
    tokens = parsed["design_tokens"]
    assert tokens["primary_color"].upper() == "#3B82F6"
    assert tokens["background_color"].upper() == "#0F172A"
    assert tokens["color_scheme"] == "dark"
    assert tokens["border_radius_px"] == 14
    assert tokens["font_heading"] == "Space Grotesk"
    assert tokens["custom_css_vars"]["--brand-glow"] == "#38bdf8"

    signed_resp = client.post(
        "/api/v1/admin/media/signed-url",
        headers=_auth_headers(),
        json={
            "site_id": "v3-draft-site",
            "blueprint_id": "bp-draft-42",
            "is_draft": True,
            "files": [
                {
                    "filename": "Hero Diagram.png",
                    "content_type": "image/png",
                    "size_bytes": 1024,
                }
            ],
        },
    )
    assert signed_resp.status_code == 200
    target = signed_resp.json()["targets"][0]
    assert target["gcs_object_path"].startswith("drafts/bp-draft-42/")


@pytest.mark.asyncio
async def test_sse_harness_happy_path_isolated_rag_global_evaluator_and_mcp() -> None:
    """Verify full 7-step SSE run, hybrid blocks, isolated RAG sections, weighted global score & MCP trace."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)
    client = TestClient(app)

    bp = _sample_v3_blueprint()
    draft_resp = client.post(
        "/api/v1/admin/projects/draft",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    )
    assert draft_resp.status_code == 200
    assert client.get(f"/api/v1/sites/{bp.site_id}/spec").status_code == 404

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_resp:
        assert stream_resp.status_code == 200
        raw_lines = [line for line in stream_resp.iter_lines()]

    events = _parse_sse_events(raw_lines)
    kinds = [e["kind"] for e in events]
    assert HarnessEventKind.RUN_STARTED.value in kinds
    assert HarnessEventKind.CHECKPOINT_SAVED.value in kinds
    assert kinds[-1] == HarnessEventKind.RUN_COMPLETED.value
    completed_event = events[-1]
    assert completed_event["details"]["version"] == 1

    # Blueprint is now locked and saved
    bp_resp = client.get(f"/api/v1/admin/plans/{bp.blueprint_id}", headers=_auth_headers())
    assert bp_resp.status_code == 200
    assert bp_resp.json()["site_id_locked"] is True
    assert bp_resp.json()["last_run_status"] == HarnessRunStatus.COMPLETED.value

    # SiteSpec has hybrid free_html + special_slot blocks
    spec_resp = client.get(f"/api/v1/sites/{bp.site_id}/spec")
    assert spec_resp.status_code == 200
    spec_data = spec_resp.json()
    blocks = spec_data["pages"][0]["blocks"]
    block_kinds = [b["kind"] for b in blocks]
    assert PageBlockKind.FREE_HTML.value in block_kinds
    assert block_kinds.count(PageBlockKind.SPECIAL_SLOT.value) == 5

    # Manual & AI_AUTO collections populated
    manual_col = client.get(f"/api/v1/sites/{bp.site_id}/collections/manual_projects")
    assert manual_col.status_code == 200
    assert manual_col.json()["items"][0]["title"] == "Cloud Run Zero-Cost"

    auto_col = client.get(f"/api/v1/sites/{bp.site_id}/collections/ai_gallery")
    assert auto_col.status_code == 200
    assert len(auto_col.json()["items"]) >= 1

    # Weighted Evaluator Global Score returned by Data Plane
    eval_resp = client.post(
        f"/api/v1/sites/{bp.site_id}/ai-action",
        json={
            "widget_id": "eval-fit",
            "locale": "es",
            "input_text": "Propuesta con FastAPI y Firestore en Free Tier.",
        },
    )
    assert eval_resp.status_code == 200
    eval_json = eval_resp.json()
    assert eval_json["global_score"] is not None
    assert eval_json["global_score"]["criteria_count"] == 2
    assert eval_json["global_score"]["total_weight"] == pytest.approx(3.0)
    assert 0.0 <= eval_json["global_score"]["percentage"] <= 100.0

    # Strict RAG isolation by section_id
    alpha_chunks = await app.state.rag_service.query(
        bp.site_id, "ALPHATOKEN_991 BETATOKEN_772", section_id="rag-alpha"
    )
    beta_chunks = await app.state.rag_service.query(
        bp.site_id, "ALPHATOKEN_991 BETATOKEN_772", section_id="rag-beta"
    )
    assert any("ALPHATOKEN_991" in c for c in alpha_chunks)
    assert not any("BETATOKEN_772" in c for c in alpha_chunks)
    assert any("BETATOKEN_772" in c for c in beta_chunks)
    assert not any("ALPHATOKEN_991" in c for c in beta_chunks)

    # FastMCP get_run_trace and section-isolated query_site_rag over /mcp/sse
    trace_resp = client.post(
        "/mcp/sse",
        headers=_auth_headers(),
        json={
            "jsonrpc": "2.0",
            "id": 10,
            "method": "tools/call",
            "params": {"name": "get_run_trace", "arguments": {"site_id": bp.site_id}},
        },
    )
    assert trace_resp.status_code == 200
    trace_payload = trace_resp.json()["result"]["structuredContent"]
    assert trace_payload["site_id"] == bp.site_id
    assert trace_payload["status"] == HarnessRunStatus.COMPLETED.value
    assert len(trace_payload["events"]) >= 5

    rag_mcp_resp = client.post(
        "/mcp/sse",
        headers=_auth_headers(),
        json={
            "jsonrpc": "2.0",
            "id": 11,
            "method": "tools/call",
            "params": {
                "name": "query_site_rag",
                "arguments": {
                    "site_id": bp.site_id,
                    "query": "ALPHATOKEN_991",
                    "top_k": 3,
                    "section_id": "rag-alpha",
                },
            },
        },
    )
    assert rag_mcp_resp.status_code == 200
    assert any(
        "ALPHATOKEN_991" in c
        for c in rag_mcp_resp.json()["result"]["structuredContent"]["result"]
    )


def test_harness_layout_repair_and_failure_preserves_live_site() -> None:
    """Verify structural repair_attempt triggers on missing slot, and LLM outage preserves v1 live site + draft."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    telegram_calls: list[dict[str, str]] = []

    async def _fake_fail_notify(
        *, site_id: str, run_id: str, step_name: str, error_message: str
    ) -> bool:
        telegram_calls.append(
            {"site_id": site_id, "run_id": run_id, "step_name": step_name, "error": error_message}
        )
        return True

    app.state.telegram_notifier.notify_harness_failed = _fake_fail_notify  # type: ignore[method-assign]
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="repair-demo-site", blueprint_id="bp-repair-demo")
    # Force harness-design to emit a deterministic CSS contrast violation and drop special_slot blocks
    ctrl.raw_override_by_widget["harness-design"] = json.dumps(
        {
            "i18n": {
                "es": {"site_title": "Test", "hero_headline": "H", "hero_subtitle": "S", "meta_description": "M"},
                "en": {"site_title": "Test", "hero_headline": "H", "hero_subtitle": "S", "meta_description": "M"},
            },
            "blocks": [
                {
                    "block_id": "hero",
                    "kind": "free_html",
                    "html_i18n": {"es": "<div class='awb-hero'><a class='awb-btn' href='#slot-cat-manual'>Hi</a></div>", "en": "<div class='awb-hero'><a class='awb-btn' href='#slot-cat-manual'>Hi</a></div>"},
                    "scoped_css": ".awb-btn { background: var(--awb-active-bg); color: var(--awb-primary); }",
                }
            ],
        }
    )
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert any(e["kind"] == HarnessEventKind.REPAIR_ATTEMPT.value for e in events)
    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value

    # Now edit instructions on the draft and simulate failure on harness-design -> v1 stays live!
    ctrl.raw_override_by_widget.pop("harness-design", None)
    ctrl.fail_on_widgets.add("harness-design")
    edited_bp = bp.model_copy(update={"general_instructions": "Nueva instrucción v2 que fallará."})
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": edited_bp.model_dump(mode="json")},
    ) as fail_resp:
        fail_events = _parse_sse_events([ln for ln in fail_resp.iter_lines()])

    assert fail_events[-1]["kind"] == HarnessEventKind.ERROR.value
    assert len(telegram_calls) == 1
    assert telegram_calls[0]["site_id"] == bp.site_id

    # Draft retains failed edit + run status
    saved_bp = client.get(f"/api/v1/admin/plans/{bp.blueprint_id}", headers=_auth_headers()).json()
    assert saved_bp["general_instructions"] == "Nueva instrucción v2 que fallará."
    assert saved_bp["last_run_status"] == HarnessRunStatus.FAILED.value

    # Previously published v1 site stays untouched!
    live_spec = client.get(f"/api/v1/sites/{bp.site_id}/spec").json()
    assert live_spec["version"] == 1


def test_budget_halt_and_resume_from_checkpoint() -> None:
    """Tight step budget halts cleanly with saved checkpoint; resume finishes from step N."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="resume-demo", blueprint_id="bp-resume", max_steps=2)
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert events[-1]["kind"] == HarnessEventKind.ERROR.value
    failed_run_id = events[-1]["details"]["run_id"]
    run_detail = client.get(f"/api/v1/admin/runs/{failed_run_id}", headers=_auth_headers()).json()
    assert run_detail["status"] == HarnessRunStatus.FAILED.value
    assert run_detail["last_completed_step"] == 2
    assert run_detail["resumable_from_step"] == 3

    # Raise budget & resume from checkpoint step 3
    resumed_bp = bp.model_copy(
        update={"harness_limits": HarnessBudgetLimits(max_steps=12, max_total_tokens=180000)}
    )
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={
            "blueprint": resumed_bp.model_dump(mode="json"),
            "resume_from_run_id": failed_run_id,
            "resume_from_step": 3,
        },
    ) as res_resp:
        res_events = _parse_sse_events([ln for ln in res_resp.iter_lines()])

    assert res_events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    step_started_indices = [
        e["step_index"] for e in res_events if e["kind"] == HarnessEventKind.STEP_STARTED.value
    ]
    assert step_started_indices[0] == 3

    completed_run_id = res_events[-1]["details"]["run_id"]
    cancel_resp = client.post(
        f"/api/v1/admin/runs/{completed_run_id}/cancel",
        headers=_auth_headers(),
    )
    assert cancel_resp.status_code == 200
    assert cancel_resp.json()["run_id"] == completed_run_id
    assert cancel_resp.json()["status"] == HarnessRunStatus.COMPLETED.value


def test_apply_config_no_ai_version_rollback_and_guardrail_policies() -> None:
    """0-token config apply updates theme/manual catalog, rejects AI changes with 422, and restores v1."""
    app = create_app(_make_settings())
    ctrl = install_fake_creation_llm(app.state.dual_gateway)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="config-no-ai-site", blueprint_id="bp-config-no-ai")
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        list(resp.iter_lines())

    calls_after_publish = len(ctrl.calls)

    # Safe edits: change theme + rate limit + add manual item (0 LLM tokens)
    updated_sections = list(bp.special_sections)
    updated_sections[0] = updated_sections[0].model_copy(
        update={
            "catalog_config": CatalogSectionConfig(
                mode=CatalogMode.MANUAL,
                collection_name="manual_projects",
                manual_items=[
                    CatalogManualItem(
                        item_id="proj-2",
                        title="Manual Item v2",
                        description="Updated at 0 tokens",
                        tags=["zero-token"],
                    )
                ],
            )
        }
    )
    safe_bp = bp.model_copy(
        update={
            "recommended_theme": StyleTheme.OBSIDIAN,
            "visitor_rate_limit_per_min": 60,
            "special_sections": updated_sections,
        }
    )
    cfg_resp = client.post(
        "/api/v1/admin/projects/apply-config",
        headers=_auth_headers(),
        json={"blueprint": safe_bp.model_dump(mode="json")},
    )
    assert cfg_resp.status_code == 200
    assert len(ctrl.calls) == calls_after_publish
    assert cfg_resp.json()["version"] == 2
    assert cfg_resp.json()["site_spec"]["design_tokens"]["theme"] == StyleTheme.OBSIDIAN.value

    # Changing general instructions without AI must fail with HTTP 422 requires_ai_regeneration
    unsafe_bp = safe_bp.model_copy(update={"general_instructions": "Rewrite everything!"})
    rej_resp = client.post(
        "/api/v1/admin/projects/apply-config",
        headers=_auth_headers(),
        json={"blueprint": unsafe_bp.model_dump(mode="json")},
    )
    assert rej_resp.status_code == 422
    assert rej_resp.json()["error"] == "requires_ai_regeneration"

    # Version history & restore to v1 at 0 tokens
    versions_resp = client.get(
        f"/api/v1/admin/sites/{bp.site_id}/versions", headers=_auth_headers()
    )
    assert versions_resp.status_code == 200
    assert versions_resp.json()["active_version"] == 2
    assert len(versions_resp.json()["versions"]) == 2

    restore_resp = client.post(
        f"/api/v1/admin/sites/{bp.site_id}/versions/1/restore", headers=_auth_headers()
    )
    assert restore_resp.status_code == 200
    assert restore_resp.json()["site_spec"]["design_tokens"]["theme"] == StyleTheme.BENTO.value
    assert len(ctrl.calls) == calls_after_publish


@pytest.mark.asyncio
async def test_task_scoped_guardrail_fail_open_vs_fail_closed() -> None:
    """Verify fail_open allows vs fail_closed blocks when System 1 guardrail provider errors."""
    app = create_app(_make_settings())
    gateway = app.state.dual_gateway

    async def _failing_decision(_req: Any) -> Any:
        raise ProviderExecutionError("Decision engine unreachable")

    gateway.evaluate_decision = _failing_decision  # type: ignore[method-assign]

    open_dec = await DataPlaneGuardrailService.screen_with_system1(
        gateway,
        app.state.secret_vault_service,
        site_id="s1",
        guardrail_connection_id=None,
        visitor_text="¿Cómo funciona GKE Autopilot?",
        task_instructions="Solo preguntas sobre GKE Autopilot.",
        failure_policy=GuardrailFailurePolicy.FAIL_OPEN,
    )
    assert not open_dec.blocked

    closed_dec = await DataPlaneGuardrailService.screen_with_system1(
        gateway,
        app.state.secret_vault_service,
        site_id="s1",
        guardrail_connection_id=None,
        visitor_text="¿Cómo funciona GKE Autopilot?",
        task_instructions="Solo preguntas sobre GKE Autopilot.",
        failure_policy=GuardrailFailurePolicy.FAIL_CLOSED,
    )
    assert closed_dec.blocked is True
    assert "fail_closed" in closed_dec.reason


def test_harness_runs_with_named_vault_connections_and_multimodal_images() -> None:
    """Named vault connections (.use_vertex_ai) and multimodal images run cleanly end-to-end."""
    app = create_app(_make_settings())
    ctrl = install_fake_creation_llm(app.state.dual_gateway)
    client = TestClient(app)

    conn_creation = client.post(
        "/api/v1/admin/settings/connections",
        headers=_auth_headers(),
        json={
            "name": "Ollama Creation",
            "role": "creation",
            "provider": "ollama_local",
            "endpoint_url": "http://localhost:11434",
            "model_name": "bonsai-2:27b",
        },
    )
    assert conn_creation.status_code == 200
    creation_id = next(
        c["connection_id"]
        for c in conn_creation.json()["connections"]
        if c["name"] == "Ollama Creation"
    )

    conn_web = client.post(
        "/api/v1/admin/settings/connections",
        headers=_auth_headers(),
        json={
            "name": "Gemini Web",
            "role": "web",
            "provider": "gemini_ai_studio",
            "model_name": "gemini-4-hydrogen",
            "api_key": "test-web-key",
        },
    )
    assert conn_web.status_code == 200
    web_id = next(
        c["connection_id"]
        for c in conn_web.json()["connections"]
        if c["name"] == "Gemini Web"
    )

    # 1x1 transparent PNG inline image reference
    png_b64 = (
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk"
        "+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )
    bp = _sample_v3_blueprint(
        site_id="named-conn-site",
        blueprint_id="bp-named-conn",
    ).model_copy(
        update={
            "creation_connection_id": creation_id,
            "creation_connection_name": "Ollama Creation",
            "web_connection_id": web_id,
            "web_connection_name": "Gemini Web",
            "general_reference_sources": [
                ContextSource(
                    source_id="img-1",
                    source_type=SourceType.MEDIA_ASSET,
                    uri_or_ref=f"data:image/png;base64,{png_b64}",
                    title="Hero Reference",
                )
            ],
            "special_sections": [
                SpecialSectionSpec(
                    section_id="sec-rag",
                    kind=SpecialSectionKind.RAG,
                    title="Asistente",
                    instructions="Responder sobre arquitectura cloud.",
                    rag_config=RagSectionConfig(
                        rag_index_id="rag_asistente",
                        guardrail_system1_enabled=False,
                    ),
                )
            ],
        }
    )

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_resp:
        assert stream_resp.status_code == 200
        events = _parse_sse_events(list(stream_resp.iter_lines()))

    kinds = [e["kind"] for e in events]
    assert HarnessEventKind.ERROR.value not in kinds
    assert HarnessEventKind.RUN_COMPLETED.value in kinds
    assert len(ctrl.calls) >= 2

    runs_resp = client.get("/api/v1/admin/runs", headers=_auth_headers())
    assert runs_resp.status_code == 200
    latest_run = runs_resp.json()["runs"][0]
    assert latest_run["status"] == HarnessRunStatus.COMPLETED.value
    assert latest_run["finished_at"] is not None

    site_resp = client.get(f"/api/v1/sites/{bp.site_id}/spec")
    assert site_resp.status_code == 200


def test_harness_unexpected_exception_emits_error_and_marks_failed(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Unexpected exceptions inside harness worker emit SSE ERROR and persist FAILED status."""
    app = create_app(_make_settings())
    client = TestClient(app)
    harness = app.state.harness_service

    async def _boom(_ctx: Any) -> None:
        raise KeyError("boom")

    monkeypatch.setattr(harness, "_step_2_ingest_and_analyze", _boom)

    bp = _sample_v3_blueprint(site_id="boom-site", blueprint_id="bp-boom")
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as stream_resp:
        assert stream_resp.status_code == 200
        events = _parse_sse_events(list(stream_resp.iter_lines()))

    error_events = [e for e in events if e["kind"] == HarnessEventKind.ERROR.value]
    assert error_events
    assert "boom" in error_events[0]["message"]

    runs_resp = client.get(
        f"/api/v1/admin/runs?site_id={bp.site_id}", headers=_auth_headers()
    )
    assert runs_resp.status_code == 200
    run_rec = runs_resp.json()["runs"][0]
    assert run_rec["status"] == HarnessRunStatus.FAILED.value
    assert run_rec["finished_at"] is not None
    assert "boom" in (run_rec["error_message"] or "")


@pytest.mark.asyncio
async def test_harness_hydrates_vault_before_resolving_connections(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify HarnessService awaits vault_service.ensure_hydrated() at pipeline start."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)
    harness = app.state.harness_service
    vault = app.state.secret_vault_service

    hydrated_calls: list[str] = []
    orig_ensure_hydrated = vault.ensure_hydrated

    async def _tracked_hydrate(*, force: bool = False) -> None:
        hydrated_calls.append("hydrated")
        await orig_ensure_hydrated(force=force)

    orig_resolve = harness._resolve_connections

    def _tracked_resolve(ctx: Any) -> tuple[bool, list[str], bool, list[str], bool, list[str]]:
        assert hydrated_calls == ["hydrated"]
        return orig_resolve(ctx)

    monkeypatch.setattr(vault, "ensure_hydrated", _tracked_hydrate)
    monkeypatch.setattr(harness, "_resolve_connections", _tracked_resolve)

    from app.schemas.api import HarnessExecuteRequest

    bp = _sample_v3_blueprint(site_id="hydrate-site", blueprint_id="bp-hydrate")
    async for _ in harness.execute_stream(HarnessExecuteRequest(blueprint=bp)):
        pass

    assert hydrated_calls == ["hydrated"]


@pytest.mark.asyncio
async def test_harness_step_6_large_rag_batches_and_omits_vectors_from_remote_checkpoint() -> None:
    """Verify >100 RAG chunks batch safely, omit vectors from remote step-6 checkpoint, and keep step-7 resume safe."""
    import httpx

    from app.schemas.api import HarnessExecuteRequest
    from app.schemas.inference import EmbeddingRequest
    from app.services.harness_service import _HarnessRunContext

    commit_paths: list[str] = []
    saved_docs: dict[str, dict[str, Any]] = {}

    def fs_handler(request: httpx.Request) -> httpx.Response:
        if request.method == "POST" and request.url.path.endswith("/documents:commit"):
            body = json.loads(request.content.decode("utf-8"))
            for w in body.get("writes", []):
                upd = w.get("update")
                if isinstance(upd, dict) and upd.get("name"):
                    commit_paths.append(str(upd["name"]))
            return httpx.Response(200, json={"writeResults": []})
        if request.method == "PATCH":
            saved_docs[str(request.url.path)] = json.loads(request.content.decode("utf-8"))
            return httpx.Response(200, json={"fields": {}})
        if request.method == "GET":
            return httpx.Response(404, json={"error": "not found"})
        return httpx.Response(200, json={})

    settings = Settings(
        app_env="test",
        gcp_project_id="remote-harness-proj",
        firestore_emulator_host="127.0.0.1:8080",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

    embedding_batch_sizes: list[int] = []

    async def _fake_embed_texts(
        req: EmbeddingRequest,
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        embedding_batch_sizes.append(len(req.texts))
        return (
            GenerativeProvider.GEMINI_AI_STUDIO,
            "gemini-embedding-001",
            [[0.1, 0.2, 0.3] for _ in req.texts],
        )

    app.state.dual_gateway.generative_gateway.embed_texts = _fake_embed_texts  # type: ignore[method-assign]

    async with httpx.AsyncClient(transport=httpx.MockTransport(fs_handler)) as fs_client:
        app.state.firestore_repository._http_client = fs_client
        harness = app.state.harness_service

        # Build a markdown source with 174 distinct headings -> 174 chunks in step 6
        large_markdown = "\n\n".join(
            f"## Release Entry {idx}\nDetails for item {idx} in knowledge base."
            for idx in range(174)
        )
        bp = _sample_v3_blueprint(
            site_id="large-rag-harness",
            blueprint_id="bp-large-rag-harness",
        ).model_copy(
            update={
                "special_sections": [
                    SpecialSectionSpec(
                        section_id="sec-rag-large",
                        kind=SpecialSectionKind.RAG,
                        title="Knowledge Base",
                        instructions="Answer using the knowledge base.",
                        reference_sources=[
                            ContextSource(
                                source_id="kb-doc",
                                source_type=SourceType.RAW_TEXT,
                                uri_or_ref="inline://release-notes",
                                title="Release Notes",
                                metadata={"content": large_markdown},
                            )
                        ],
                        rag_config=RagSectionConfig(
                            rag_index_id="rag_kb",
                            guardrail_system1_enabled=False,
                        ),
                    )
                ]
            }
        )

        events: list[dict[str, Any]] = []
        async for chunk in harness.execute_stream(HarnessExecuteRequest(blueprint=bp)):
            for line in chunk.splitlines():
                if line.startswith("data: "):
                    events.append(json.loads(line[6:]))

        kinds = [e["kind"] for e in events]
        assert HarnessEventKind.ERROR.value not in kinds
        assert HarnessEventKind.RUN_COMPLETED.value in kinds
        assert len(embedding_batch_sizes) >= 4
        assert sum(embedding_batch_sizes) == 174
        assert all(1 <= size <= 50 for size in embedding_batch_sizes)
        assert any("/rag_chunks/" in path for path in commit_paths)

        runs = await app.state.site_service.list_run_records(site_id=bp.site_id)
        assert runs.runs
        run_rec = runs.runs[0]
        assert run_rec.status == HarnessRunStatus.COMPLETED
        s6 = run_rec.checkpoint_state["step_6"]
        assert s6["rag_chunks"] == []
        assert s6["rag_chunks_persisted"] is True
        assert s6["rag_chunk_count"] == 174

        # Simulate step-7 resume from persisted checkpoint when registry already has chunks
        existing_sentinel = [{"chunk_id": "existing-1", "text": "preserved"}]
        app.state.site_service.registry.rag_chunks[bp.site_id] = list(existing_sentinel)
        resumed_ctx = _HarnessRunContext(
            run=run_rec,
            blueprint=bp,
            request=HarnessExecuteRequest(blueprint=bp),
            started_mono=0.0,
            queue=__import__("asyncio").Queue(),
            special_sections=list(bp.special_sections),
        )
        harness._resolve_connections(resumed_ctx)
        harness._hydrate_context_from_checkpoint(resumed_ctx, run_rec.checkpoint_state)
        assert resumed_ctx.rag_chunks == []
        assert resumed_ctx.rag_chunks_persisted_remotely is True
        await harness._step_7_publish_and_version(resumed_ctx)
        assert app.state.site_service.registry.rag_chunks[bp.site_id] == existing_sentinel


def test_harness_validator_catches_contrast_antipatterns_and_broken_anchors() -> None:
    """Verify deterministic validator detects theme-breaking CSS contrast rules and broken #anchors."""
    from app.services.harness_validator import validate_free_blocks_deterministic

    bad_blocks = [
        {
            "block_id": "hero",
            "kind": "free_html",
            "html_i18n": {
                "es": '<div class="awb-hero"><span class="awb-eyebrow">Tag</span><a class="awb-cta" href="#catalogo">Ver</a></div>',
            },
            "scoped_css": (
                '[data-awb-block="hero"] .awb-eyebrow { color: var(--awb-primary); background: var(--awb-active-bg); }\n'
                '[data-awb-block="hero"] .awb-cta { background: var(--awb-accent); color: #1a1a1a; }'
            ),
        },
        {
            "block_id": "faq",
            "kind": "free_html",
            "html_i18n": {
                "es": '<div class="awb-faq"><details><summary>Q</summary><p>A</p></details></div>',
            },
            "scoped_css": (
                '[data-awb-block="faq"] .awb-faq details[open] { background: var(--awb-active-bg); }\n'
                '[data-awb-block="faq"] .awb-glass { background: linear-gradient(135deg, var(--awb-surface), var(--awb-active-bg)); }'
            ),
        },
    ]
    report = validate_free_blocks_deterministic(
        site_id="bad-css-site",
        blocks=bad_blocks,
        valid_asset_ids=set(),
    )
    assert report.passed is False
    rules = {v.rule for v in report.violations}
    assert "css_primary_on_active_bg" in rules
    assert "css_hardcoded_text_on_theme_token" in rules
    assert "css_active_bg_without_active_text" in rules
    assert "broken_internal_anchor" in rules

    good_blocks = [
        {
            "block_id": "hero",
            "kind": "free_html",
            "html_i18n": {
                "es": '<div class="awb-hero"><span class="awb-eyebrow">Tag</span><a class="awb-cta" href="#slot-cat-1">Ver</a></div>',
            },
            "scoped_css": (
                '[data-awb-block="hero"] .awb-eyebrow { color: var(--awb-active-text); background: var(--awb-active-bg); }\n'
                '[data-awb-block="hero"] .awb-cta { background: var(--awb-active-bg); color: var(--awb-active-text); }'
            ),
        },
        {
            "block_id": "slot-cat-1",
            "kind": "special_slot",
            "slot_section_id": "cat-1",
        },
        {
            "block_id": "faq",
            "kind": "free_html",
            "html_i18n": {
                "es": '<div class="awb-faq"><details><summary>Q</summary><p>A</p></details></div>',
            },
            "scoped_css": (
                '[data-awb-block="faq"] .awb-faq details[open] { background: var(--awb-active-bg); color: var(--awb-active-text); }\n'
                '[data-awb-block="faq"] .awb-faq details[open] summary, [data-awb-block="faq"] .awb-faq details[open] p { color: var(--awb-active-text); }'
            ),
        },
    ]
    clean_report = validate_free_blocks_deterministic(
        site_id="good-css-site",
        blocks=good_blocks,
        valid_asset_ids=set(),
    )
    assert clean_report.passed is True, clean_report.error_summary()


@pytest.mark.asyncio
async def test_harness_promotes_hero_first_rewrites_broken_anchors_and_translates_catalog_selectively() -> None:
    """Verify Hero-first ordering, #catalogo -> #slot-... rewrite, and configurable catalog item translations."""
    from app.schemas.api import HarnessExecuteRequest
    from app.schemas.blueprint import CatalogItem
    from app.schemas.common import CatalogGeneratableField

    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    # Deliberately place Hero at the END and use broken #catalogo anchor
    ctrl.raw_override_by_widget["harness-design"] = json.dumps(
        {
            "i18n": {
                "es": {"site_title": "Hogar Feliz", "hero_headline": "Hogar", "hero_subtitle": "Sub", "meta_description": "Desc"},
                "en": {"site_title": "Happy Home", "hero_headline": "Home", "hero_subtitle": "Sub", "meta_description": "Desc"},
            },
            "blocks": [
                {
                    "block_id": "kpis",
                    "kind": "free_html",
                    "html_i18n": {"es": '<section class="awb-kpi-strip"><div class="awb-kpi-card"><div class="awb-kpi">12</div></div></section>'},
                    "scoped_css": "",
                },
                {
                    "block_id": "slot-cat-pets",
                    "kind": "special_slot",
                    "slot_section_id": "cat-pets",
                },
                {
                    "block_id": "hero",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": '<section class="awb-hero"><h1 class="awb-title">Adopta</h1><a class="awb-cta" href="#catalogo">Ver catálogo</a></section>',
                        "en": '<section class="awb-hero"><h1 class="awb-title">Adopt</h1><a class="awb-cta" href="#catalogo">View catalog</a></section>',
                    },
                    "scoped_css": '[data-awb-block="hero"] .awb-cta { background: var(--awb-active-bg); color: var(--awb-active-text); }',
                },
            ],
        }
    )

    bp = SiteBlueprint(
        blueprint_id="bp-pets-i18n",
        site_id="pets-i18n",
        subdomain="pets-i18n",
        site_title="Hogar Feliz",
        site_description="Adopción responsable",
        general_instructions="Web de adopción de perros.",
        recommended_theme=StyleTheme.BRUTALIST,
        design_tokens=DesignTokens(theme=StyleTheme.BRUTALIST),
        deployment_target=DeploymentTarget.HYBRID_LOAD_BALANCED,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        catalog_items=[
            CatalogItem(
                item_id="dog-1",
                collection_name="pets",
                title="Doggy",
                category="perro",
                summary="Perfil de un perro disponible para adopción.",
                description="Este artículo corresponde a un perro sociable.",
                tags=["azul", "verde"],
            )
        ],
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-pets",
                kind=SpecialSectionKind.CATALOG,
                title="Perros",
                instructions="Catálogo de perros",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.AI_AUTO,
                    collection_name="pets",
                    # Default translatable_fields: category, summary, description (NOT title or tags)
                ),
            )
        ],
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )

    harness = app.state.harness_service
    async for _ in harness.execute_stream(HarnessExecuteRequest(blueprint=bp)):
        pass

    spec = await app.state.site_service.get_published_spec("pets-i18n")
    ordered_blocks = sorted(spec.pages[0].blocks, key=lambda b: b.order)
    assert ordered_blocks[0].block_id == "hero"
    assert "#slot-cat-pets" in ordered_blocks[0].html_i18n["es"]
    assert "#catalogo" not in ordered_blocks[0].html_i18n["es"]

    slot_block = next(b for b in ordered_blocks if b.kind == PageBlockKind.SPECIAL_SLOT)
    assert slot_block.component is not None
    assert slot_block.component.props["title_es"] == "Perros"
    assert slot_block.component.props["title_en"] == "[EN] Perros"

    col_es = await app.state.site_service.query_collection("pets-i18n", "pets")
    assert col_es.total == 1
    tr_en = col_es.items[0]["translations"]["en"]
    assert tr_en["category"] == "[EN] perro"
    assert tr_en["summary"].startswith("[EN] ")
    assert tr_en["description"].startswith("[EN] ")
    assert "title" not in tr_en
    assert "tags" not in tr_en

    # Querying by translated EN category still resolves the item
    col_filtered = await app.state.site_service.query_collection(
        "pets-i18n", "pets", category="[EN] perro"
    )
    assert col_filtered.total == 1

    # Opt-in translation of title + tags when selected by admin
    bp_opt_in = bp.model_copy(
        update={
            "blueprint_id": "bp-pets-optin",
            "site_id": "pets-optin",
            "subdomain": "pets-optin",
            "special_sections": [
                bp.special_sections[0].model_copy(
                    update={
                        "catalog_config": CatalogSectionConfig(
                            mode=CatalogMode.AI_AUTO,
                            collection_name="pets",
                            translatable_fields=[
                                CatalogGeneratableField.TITLE,
                                CatalogGeneratableField.CATEGORY,
                                CatalogGeneratableField.TAGS,
                            ],
                        )
                    }
                )
            ],
        }
    )
    async for _ in harness.execute_stream(HarnessExecuteRequest(blueprint=bp_opt_in)):
        pass

    col_opt = await app.state.site_service.query_collection("pets-optin", "pets")
    tr_opt_en = col_opt.items[0]["translations"]["en"]
    assert tr_opt_en["title"] == "[EN] Doggy"
    assert tr_opt_en["category"] == "[EN] perro"
    assert tr_opt_en["tags"] == ["[EN] azul", "[EN] verde"]
    assert "summary" not in tr_opt_en


def test_missing_slots_injected_deterministically_without_llm_repair_or_block_loss() -> None:
    """When val_report passes and only special_slots are missing, skip LLM repair and keep all blocks."""
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="no-loss-slots", blueprint_id="bp-no-loss-slots")
    # Remove all but one special_section so missing_slots=['cat-manual']
    bp = bp.model_copy(update={"special_sections": [bp.special_sections[0]]})

    ctrl.raw_override_by_widget["harness-design"] = json.dumps(
        {
            "i18n": {
                "es": {"site_title": "Mascotas", "hero_headline": "Adopta", "hero_subtitle": "Sub", "meta_description": "Meta"},
                "en": {"site_title": "Pets", "hero_headline": "Adopt", "hero_subtitle": "Sub", "meta_description": "Meta"},
            },
            "blocks": [
                {
                    "block_id": "hero",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": "<header class='awb-hero'><h1>Adopta hoy</h1><a href='#slot-cat-manual'>Ver</a></header>",
                        "en": "<header class='awb-hero'><h1>Adopt today</h1><a href='#slot-cat-manual'>View</a></header>",
                    },
                    "scoped_css": ".awb-hero { padding: 2rem; }",
                },
                {
                    "block_id": "adoption-process",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": "<section class='awb-card'><h2>Proceso</h2><p>Paso 1, 2 y 3.</p></section>",
                        "en": "<section class='awb-card'><h2>Process</h2><p>Step 1, 2 and 3.</p></section>",
                    },
                    "scoped_css": "",
                },
                {
                    "block_id": "pet-care-guide",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": "<section class='awb-card'><h2>Cuidados</h2><p>Guía veterinaria.</p></section>",
                        "en": "<section class='awb-card'><h2>Care</h2><p>Vet guide.</p></section>",
                    },
                    "scoped_css": "",
                },
            ],
        }
    )

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    assert not any(e["kind"] == HarnessEventKind.REPAIR_ATTEMPT.value for e in events)
    assert "harness-repair-layout" not in [c.widget_id for c in ctrl.calls]

    spec = client.get(f"/api/v1/sites/{bp.site_id}/spec").json()
    block_ids = [b["block_id"] for b in sorted(spec["pages"][0]["blocks"], key=lambda x: x["order"])]
    assert "hero" in block_ids
    assert "adoption-process" in block_ids
    assert "pet-care-guide" in block_ids
    assert any(b["kind"] == "special_slot" and b["slot_section_id"] == "cat-manual" for b in spec["pages"][0]["blocks"])


def test_partial_layout_repair_preserves_untouched_blocks_over_2500_chars() -> None:
    """Repairing one offending block in a >3000-char layout must merge by block_id without wiping sibling blocks."""
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="partial-repair", blueprint_id="bp-partial-repair")
    bp = bp.model_copy(update={"special_sections": [bp.special_sections[0]]})

    long_copy_a = "Historia detallada del refugio y bienestar animal. " * 35  # > 1700 chars
    long_copy_b = "Requisitos transparentes de adopción responsable. " * 35  # > 1700 chars

    ctrl.raw_override_by_widget["harness-design"] = json.dumps(
        {
            "i18n": {
                "es": {"site_title": "Refugio", "hero_headline": "Adopta", "hero_subtitle": "Sub", "meta_description": "Meta"},
                "en": {"site_title": "Shelter", "hero_headline": "Adopt", "hero_subtitle": "Sub", "meta_description": "Meta"},
            },
            "blocks": [
                {
                    "block_id": "hero",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": f"<header class='awb-hero'><h1>Refugio</h1><p>{long_copy_a}</p></header>",
                        "en": f"<header class='awb-hero'><h1>Shelter</h1><p>{long_copy_a}</p></header>",
                    },
                    "scoped_css": ".awb-hero { padding: 2rem; }",
                },
                {
                    "block_id": "story",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": f"<section class='awb-card'><h2>Nuestra Misión</h2><p>{long_copy_b}</p></section>",
                        "en": f"<section class='awb-card'><h2>Our Mission</h2><p>{long_copy_b}</p></section>",
                    },
                    "scoped_css": "",
                },
                {
                    "block_id": "slot-cat-manual",
                    "kind": "special_slot",
                    "slot_section_id": "cat-manual",
                },
                {
                    "block_id": "faq",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": "<section class='awb-card'><span class='awb-pill'>FAQ</span><p>Dudas frecuentes.</p></section>",
                        "en": "<section class='awb-card'><span class='awb-pill'>FAQ</span><p>Common questions.</p></section>",
                    },
                    "scoped_css": ".awb-pill { background: var(--awb-active-bg); color: var(--awb-primary); }",
                },
            ],
        }
    )

    ctrl.raw_override_by_widget["harness-repair-layout"] = json.dumps(
        {
            "blocks": [
                {
                    "block_id": "faq",
                    "kind": "free_html",
                    "html_i18n": {
                        "es": "<section class='awb-card'><span class='awb-pill'>FAQ</span><p>Dudas resueltas.</p></section>",
                        "en": "<section class='awb-card'><span class='awb-pill'>FAQ</span><p>Answered questions.</p></section>",
                    },
                    "scoped_css": ".awb-pill { background: var(--awb-active-bg); color: var(--awb-active-text); }",
                }
            ]
        }
    )

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    assert any(e["kind"] == HarnessEventKind.REPAIR_ATTEMPT.value for e in events)
    repair_calls = [c for c in ctrl.calls if c.widget_id == "harness-repair-layout"]
    assert len(repair_calls) == 1
    assert 'id="faq"' in repair_calls[0].prompt
    assert 'id="story"' not in repair_calls[0].prompt

    spec = client.get(f"/api/v1/sites/{bp.site_id}/spec").json()
    blocks_by_id = {b["block_id"]: b for b in spec["pages"][0]["blocks"]}
    assert set(blocks_by_id.keys()) == {"hero", "story", "slot-cat-manual", "faq"}
    assert "Historia detallada" in blocks_by_id["hero"]["html_i18n"]["es"]
    assert "Requisitos transparentes" in blocks_by_id["story"]["html_i18n"]["es"]
    assert "Dudas resueltas." in blocks_by_id["faq"]["html_i18n"]["es"]
    assert "var(--awb-active-text)" in blocks_by_id["faq"]["scoped_css"]


def test_step3_single_shot_delimited_layout_and_i18n_fallback() -> None:
    """Step 3 generates full base-locale layout in 1 delimited call (no batching) and translates secondary locales."""
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="modular-step3", blueprint_id="bp-modular-step3")
    ctrl.raw_override_by_widget["harness-design"] = (
        '<!-- AWB_META\n'
        '{"i18n": {"es": {"site_title": "Refugio Modular", "hero_headline": "Adopta con responsabilidad", '
        '"hero_subtitle": "Conectamos animales rescatados con hogares.", "meta_description": "Refugio de mascotas."}}, '
        '"section_titles": {"es": {"cat-manual": "Animales en Adopción"}}}\n'
        '-->\n\n'
        '<!-- AWB_BLOCK id="hero" kind="free_html" -->\n'
        '<style>.awb-hero { padding-top: 2rem; }</style>\n'
        '<header class="awb-hero"><h1 class="awb-title" data-awb-fx="blur-text">Refugio Modular</h1></header>\n'
        '<!-- /AWB_BLOCK -->\n\n'
        '<!-- AWB_BLOCK id="mission" kind="free_html" -->\n'
        '<section class="awb-section"><h2>Nuestra misión</h2><p>Cuidado responsable.</p></section>\n'
        '<!-- /AWB_BLOCK -->\n\n'
        '<!-- AWB_SLOT section_id="cat-manual" -->\n\n'
        '<!-- AWB_BLOCK id="process" kind="free_html" -->\n'
        '<section class="awb-section"><h2>Proceso de adopción</h2></section>\n'
        '<!-- /AWB_BLOCK -->\n\n'
        '<!-- AWB_BLOCK id="care" kind="free_html" -->\n'
        '<section class="awb-section"><h2>Guía de cuidados</h2></section>\n'
        '<!-- /AWB_BLOCK -->'
    )

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    widget_seq = [c.widget_id for c in ctrl.calls]
    assert widget_seq.count("harness-design") == 1
    assert "harness-design-batch" not in widget_seq
    assert "harness-design-i18n" in widget_seq

    design_call = next(c for c in ctrl.calls if c.widget_id == "harness-design")
    assert design_call.response_mime_type is None

    spec = client.get(f"/api/v1/sites/{bp.site_id}/spec").json()
    ordered = sorted(spec["pages"][0]["blocks"], key=lambda b: b["order"])
    assert [b["block_id"] for b in ordered[:2]] == ["hero", "mission"]
    assert any(b["kind"] == "special_slot" and b["slot_section_id"] == "cat-manual" for b in ordered)
    assert ordered[0]["block_id"] == "hero"
    assert ordered[0]["html_i18n"]["es"] != ordered[0]["html_i18n"]["en"]
    assert "[EN]" in ordered[0]["html_i18n"]["en"]
    assert 'data-awb-fx="blur-text"' in ordered[0]["html_i18n"]["es"]
    assert spec["i18n_dictionary"]["en"]["hero_headline"].startswith("[EN] ")
    slot_blk = next(b for b in ordered if b["kind"] == "special_slot" and b["slot_section_id"] == "cat-manual")
    assert slot_blk["component"]["props"]["title_es"] == "Proyectos Destacados"
    assert slot_blk["component"]["props"]["title_en"] == "[EN] Proyectos Destacados"


def test_step3_monolingual_skips_design_i18n() -> None:
    """Monolingual sites must NOT invoke harness-design-i18n or batch calls."""
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="mono-step3", blueprint_id="bp-mono-step3").model_copy(
        update={
            "supported_locales": [LocaleCode.ES],
            "default_locale": LocaleCode.ES,
        }
    )

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    widget_seq = [c.widget_id for c in ctrl.calls]
    assert widget_seq.count("harness-design") == 1
    assert "harness-design-batch" not in widget_seq
    assert "harness-design-i18n" not in widget_seq


def test_step3_truncation_emits_warning_and_mechanical_calls_downgrade_effort() -> None:
    """finish_reason='length' on harness-design emits SSE WARNING + details.truncated, and mechanical widgets downgrade reasoning_effort."""
    settings = _make_settings().model_copy(
        update={"creation_default_effort": ReasoningEffort.HIGH}
    )
    app = create_app(settings)
    ctrl = FakeCreationController()
    ctrl.finish_reason_by_widget["harness-design"] = "length"
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = _sample_v3_blueprint(site_id="trunc-step3", blueprint_id="bp-trunc-step3")

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = _parse_sse_events([ln for ln in resp.iter_lines()])

    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    trunc_results = [
        e
        for e in events
        if e["kind"] == HarnessEventKind.TOOL_RESULT.value
        and e.get("details", {}).get("widget_id") == "harness-design"
    ]
    assert trunc_results
    assert trunc_results[0]["details"]["finish_reason"] == "length"
    assert trunc_results[0]["details"]["truncated"] is True

    trunc_warnings = [
        e
        for e in events
        if e["kind"] == HarnessEventKind.WARNING.value
        and "truncada" in e.get("message", "").lower()
    ]
    assert trunc_warnings

    # gemini-4-hydrogen supports MINIMAL, so mechanical calls downgrade from HIGH -> MINIMAL
    design_call = next(c for c in ctrl.calls if c.widget_id == "harness-design")
    assert design_call.reasoning_effort == ReasoningEffort.HIGH
    i18n_calls = [c for c in ctrl.calls if c.widget_id == "harness-design-i18n"]
    assert i18n_calls
    assert all(c.reasoning_effort == ReasoningEffort.MINIMAL for c in i18n_calls)



