"""Integration tests for upgraded Evaluator (roles/rubric compile), Web Submodules in Data Plane, Showcase WCAG AA, and raw theme badge check."""

from __future__ import annotations

import json
import socket
from datetime import UTC, datetime
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.decision_gateway import compute_global_decision_score
from app.main import create_app
from app.schemas.blueprint import SiteBlueprint
from app.schemas.common import (
    DecisionCriterionRole,
    DecisionProvider,
    DecisionQuestionType,
    DeploymentTarget,
    GenerativeProvider,
    InferenceEngineType,
    LocaleCode,
    PageBlockKind,
    SemaphoreLevel,
    SiteStatus,
    StyleTheme,
    WebSourceMode,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    DecisionOptionProbability,
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
    InferenceBinding,
    WebContextSubmodulesConfig,
)
from app.schemas.site_spec import (
    ComponentSpec,
    DesignTokens,
    PageBlockSpec,
    PageSpec,
    SiteSpec,
)
from app.services.design_tokens_service import THEME_PRESETS
from app.services.harness_validator import (
    validate_custom_style_wcag_aa,
    validate_free_blocks_deterministic,
)
from app.services.site_service import InMemorySiteRegistry
from app.services.style_service import _BUILTIN_STYLES
from app.services.web_context_service import SafeWebContextService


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


def test_global_decision_score_weights_component_roles_only() -> None:
    questions = [
        DecisionQuestionSpec(
            question_id="gpu_tier",
            type=DecisionQuestionType.SCORE,
            criterion_role=DecisionCriterionRole.COMPONENT,
            weight=2.0,
            instructions="Score GPU tier",
            score_criteria=["Low", "Medium", "High"],
        ),
        DecisionQuestionSpec(
            question_id="display_tier",
            type=DecisionQuestionType.SCORE,
            criterion_role=DecisionCriterionRole.COMPONENT,
            weight=1.0,
            instructions="Score screen quality",
            score_criteria=["Low", "Medium", "High"],
        ),
        DecisionQuestionSpec(
            question_id="alert_tn_screen",
            type=DecisionQuestionType.NOUL,
            criterion_role=DecisionCriterionRole.ALERT,
            weight=1.5,
            instructions="TN panel alert",
        ),
        DecisionQuestionSpec(
            question_id="verdict_recommendation",
            type=DecisionQuestionType.CHOICE,
            criterion_role=DecisionCriterionRole.VERDICT,
            weight=1.0,
            instructions="Recommendation verdict",
            choice_criteria={"buy": "Buy", "skip": "Skip"},
        ),
    ]
    answers = {
        "gpu_tier": DecisionAnswerResult(
            question_id="gpu_tier",
            type=DecisionQuestionType.SCORE,
            winning_option="strong",
            expected_score=1.0,
            normalized_score=1.0,
            confidence=1.0,
            semaphore=SemaphoreLevel.STRONG,
            probabilities=[
                DecisionOptionProbability(option_id="weak", probability=0.0),
                DecisionOptionProbability(option_id="medium", probability=0.0),
                DecisionOptionProbability(option_id="strong", probability=1.0),
            ],
        ),
        "display_tier": DecisionAnswerResult(
            question_id="display_tier",
            type=DecisionQuestionType.SCORE,
            winning_option="medium",
            expected_score=0.5,
            normalized_score=0.5,
            confidence=1.0,
            semaphore=SemaphoreLevel.MEDIUM,
            probabilities=[
                DecisionOptionProbability(option_id="weak", probability=0.0),
                DecisionOptionProbability(option_id="medium", probability=1.0),
                DecisionOptionProbability(option_id="strong", probability=0.0),
            ],
        ),
        # Even if alert is false (0.0) and verdict is weak, COMPONENT average is (2*1.0 + 1*0.5) / 3 = 0.833 -> 83%
        "alert_tn_screen": DecisionAnswerResult(
            question_id="alert_tn_screen",
            type=DecisionQuestionType.NOUL,
            winning_option="false",
            noul_probability=0.0,
            normalized_score=0.0,
            confidence=1.0,
            semaphore=SemaphoreLevel.WEAK,
            probabilities=[
                DecisionOptionProbability(option_id="true", probability=0.0),
                DecisionOptionProbability(option_id="false", probability=1.0),
            ],
        ),
        "verdict_recommendation": DecisionAnswerResult(
            question_id="verdict_recommendation",
            type=DecisionQuestionType.CHOICE,
            winning_option="skip",
            normalized_score=0.0,
            confidence=1.0,
            semaphore=SemaphoreLevel.WEAK,
            probabilities=[
                DecisionOptionProbability(option_id="buy", probability=0.0),
                DecisionOptionProbability(option_id="skip", probability=1.0),
            ],
        ),
    }

    global_score = compute_global_decision_score(questions, answers)
    assert global_score is not None
    assert global_score.criteria_count == 2
    assert global_score.percentage == 83
    assert global_score.semaphore == SemaphoreLevel.STRONG

    # Rubric with zero COMPONENT questions falls back to averaging over all questions
    legacy_questions = [
        DecisionQuestionSpec(
            question_id="legacy_a",
            type=DecisionQuestionType.NOUL,
            criterion_role=DecisionCriterionRole.ALERT,
            weight=1.0,
            instructions="Legacy check",
        )
    ]
    legacy_score = compute_global_decision_score(
        legacy_questions,
        {
            "legacy_a": DecisionAnswerResult(
                question_id="legacy_a",
                type=DecisionQuestionType.NOUL,
                winning_option="false",
                noul_probability=0.0,
                normalized_score=0.0,
                confidence=1.0,
                semaphore=SemaphoreLevel.WEAK,
                probabilities=[
                    DecisionOptionProbability(option_id="true", probability=0.0),
                    DecisionOptionProbability(option_id="false", probability=1.0),
                ],
            )
        },
    )
    assert legacy_score is not None
    assert legacy_score.percentage == 0
    assert legacy_score.semaphore == SemaphoreLevel.WEAK


def test_compile_evaluator_rubric_endpoint_and_evaluator_config_roundtrip() -> None:
    settings = _make_settings()
    app = create_app(settings)
    compiled_json = json.dumps(
        {
            "summary_es": "3 criterios compilados: CPU/GPU, alerta RAM y veredicto.",
            "summary_en": "3 compiled criteria: CPU/GPU, RAM alert, and verdict.",
            "evaluator_input_schema": {
                "supports_comparison": True,
                "fields": [
                    {
                        "field_id": "item_or_url",
                        "field_type": "textarea",
                        "label_es": "Enlace, modelo o especificaciones",
                        "label_en": "Link, model, or specs",
                        "placeholder_es": "https://... o Lenovo Yoga Pro 7...",
                        "placeholder_en": "https://... or Lenovo Yoga Pro 7...",
                        "required": True,
                    }
                ],
            },
            "decision_questions": [
                {
                    "question_id": "gpu_score",
                    "title_es": "GPU",
                    "title_en": "GPU",
                    "type": "score",
                    "criterion_role": "component",
                    "weight": 2.0,
                    "instructions": "Evalúa GPU dedicada/integrada",
                    "score_criteria": ["Básico: iGPU antigua", "Medio: 4050/4060", "Alto: 4070+"],
                },
                {
                    "question_id": "alert_no_ram_8gb",
                    "title_es": "Alerta RAM <= 8GB",
                    "title_en": "RAM <= 8GB Alert",
                    "type": "noul",
                    "criterion_role": "alert",
                    "weight": 1.0,
                    "instructions": "Detectar si tiene 8GB RAM no ampliable",
                    "noul_true_description": "Sí, riesgo detectado",
                    "noul_false_description": "No, sin riesgo",
                },
                {
                    "question_id": "final_verdict",
                    "title_es": "Veredicto Final",
                    "title_en": "Final Verdict",
                    "type": "choice",
                    "criterion_role": "verdict",
                    "weight": 1.0,
                    "instructions": "Recomendación final",
                    "choice_criteria": {
                        "recomendado": "Buena compra",
                        "reconsiderar": "Sobreprecio o alertas graves",
                    },
                },
            ],
        },
        ensure_ascii=False,
    )
    with TestClient(app) as client:
        async def _fake_compile_synthesize(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
            return GenerativeSynthesisResponse(
                request_id="req-compile-1",
                plane=req.plane,
                provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
                model_used="gemini-4-hydrogen",
                output_text=compiled_json,
                input_tokens=120,
                output_tokens=240,
                latency_ms=10.0,
                cache_key_sha256="b" * 64,
            )

        client.app.state.dual_gateway.synthesize = _fake_compile_synthesize  # type: ignore[method-assign]
        resp = client.post(
            "/api/v1/admin/evaluators/compile-rubric",
            json={
                "section_title": "Evaluador Portátiles España",
                "instructions": "Aplica rúbrica estricta de componentes, alertas y veredicto.",
                "rubric_markdown": "## GPU\n- Bajo: iGPU\n- Medio: RTX 4060\n- Alto: RTX 4070",
                "enable_url_fetch": True,
                "enable_web_search": True,
                "supports_comparison": True,
            },
        )
        assert resp.status_code == 200, resp.text
        data = resp.json()
        assert len(data["criteria"]) == 3
        roles = {
            c["question"]["question_id"]: c["question"]["criterion_role"]
            for c in data["criteria"]
        }
        assert roles == {
            "gpu_score": "component",
            "alert_no_ram_8gb": "alert",
            "final_verdict": "verdict",
        }
        assert data["evaluator_input_schema"]["fields"][0]["field_id"] == "item_or_url"
        assert "3 criterios compilados" in data["summary_es"]


def test_public_ai_action_enriches_evaluator_ab_and_rag_with_web_sources(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    def _fake_getaddrinfo(
        host: str, port: Any, family: int = 0, type: int = 0, proto: int = 0, flags: int = 0
    ) -> list[Any]:
        return [(socket.AF_INET, socket.SOCK_STREAM, 6, "", ("93.184.216.34", 443))]

    monkeypatch.setattr(socket, "getaddrinfo", _fake_getaddrinfo)

    settings = _make_settings()
    app = create_app(settings)
    now = datetime.now(UTC)

    spec = SiteSpec(
        spec_id="spec-laptops-v1",
        site_id="laptops-lab",
        blueprint_id="bp-laptops-lab",
        subdomain="laptops-lab",
        deployment_target=DeploymentTarget.HYBRID_LOAD_BALANCED,
        is_root_portfolio=False,
        maintenance_mode=False,
        design_tokens=DesignTokens(theme=StyleTheme.SHOWCASE),
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Laptops Lab", "en": "Laptops Lab"},
                meta_description_i18n={"es": "Eval", "en": "Eval"},
                blocks=[
                    PageBlockSpec(
                        block_id="hero",
                        kind=PageBlockKind.FREE_HTML,
                        html_i18n={
                            "es": "<header><h1>Laptops Lab</h1></header>",
                            "en": "<header><h1>Laptops Lab</h1></header>",
                        },
                        order=0,
                    ),
                    PageBlockSpec(
                        block_id="eval-slot",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        slot_section_id="laptop-eval",
                        order=1,
                    ),
                    PageBlockSpec(
                        block_id="rag-slot",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        slot_section_id="laptop-rag",
                        order=2,
                    ),
                ],
            )
        ],
        inference_bindings=[
            InferenceBinding(
                binding_id="b-eval",
                widget_id="eval-widget",
                section_id="laptop-eval",
                engine_type=InferenceEngineType.DECISION_MODEL,
                primary_provider=DecisionProvider.CALIBRATED_FALLBACK.value,
                model_name="calibrated_fallback",
                web_context_config=WebContextSubmodulesConfig(
                    enable_url_fetch=True,
                    enable_web_search=True,
                    completeness_check_enabled=True,
                ),
                decision_questions=[
                    DecisionQuestionSpec(
                        question_id="gpu",
                        type=DecisionQuestionType.SCORE,
                        criterion_role=DecisionCriterionRole.COMPONENT,
                        weight=2.0,
                        instructions="GPU tier",
                        score_criteria=["Low", "Medium", "High"],
                    ),
                    DecisionQuestionSpec(
                        question_id="alert_tn",
                        type=DecisionQuestionType.NOUL,
                        criterion_role=DecisionCriterionRole.ALERT,
                        weight=1.0,
                        instructions="TN panel risk",
                    ),
                ],
            ),
            InferenceBinding(
                binding_id="b-rag",
                widget_id="rag-widget",
                section_id="laptop-rag",
                engine_type=InferenceEngineType.GENERATIVE_RAG,
                primary_provider=GenerativeProvider.GEMINI_AI_STUDIO.value,
                model_name="gemini-4-hydrogen",
                web_context_config=WebContextSubmodulesConfig(
                    enable_url_fetch=True,
                    enable_web_search=False,
                ),
            ),
        ],
        published_at=now,
    )

    def _http_handler(request: httpx.Request) -> httpx.Response:
        u = str(request.url)
        if "markdown.new" in u and "model-a" in u:
            return httpx.Response(
                200,
                headers={"Content-Type": "text/markdown"},
                text=(
                    "# Portátil Model A\n"
                    "- GPU: NVIDIA GeForce RTX 4060 8GB\n"
                    "- CPU: Ryzen 7 8845HS 8 núcleos\n"
                    "- Pantalla: 15.6 IPS 165Hz 100% sRGB 400 nits\n"
                    "- RAM: 32GB DDR5 · SSD: 1TB NVMe PCIe 4.0 · Precio: 1199 EUR"
                ),
            )
        if "markdown.new" in u and "model-b" in u:
            return httpx.Response(
                200,
                headers={"Content-Type": "text/markdown"},
                text=(
                    "# Portátil Model B\n"
                    "- GPU: Intel UHD Graphics\n"
                    "- CPU: Core i3 N305\n"
                    "- Pantalla: 15.6 TN 220 nits 45% NTSC\n"
                    "- RAM: 8GB soldada · Precio: 799 EUR"
                ),
            )
        return httpx.Response(404)

    with TestClient(app) as client:
        synth_calls: list[GenerativeSynthesisRequest] = []

        async def _fake_rag_synthesize(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
            synth_calls.append(req)
            return GenerativeSynthesisResponse(
                request_id="req-rag-1",
                plane=req.plane,
                provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
                model_used="gemini-4-hydrogen",
                output_text="Pantalla 15.6 IPS 165Hz 100% sRGB 400 nits verificada.",
                input_tokens=80,
                output_tokens=20,
                latency_ms=9.0,
                cache_key_sha256="d" * 64,
            )

        client.app.state.dual_gateway.synthesize = _fake_rag_synthesize  # type: ignore[method-assign]
        # Seed blueprint and published site spec into InMemorySiteRegistry
        bp = SiteBlueprint(
            blueprint_id="bp-laptops-lab",
            site_id="laptops-lab",
            subdomain="laptops-lab",
            site_title="Laptops Lab",
            site_description="Laptop evaluator",
            recommended_theme=StyleTheme.SHOWCASE,
            design_tokens=DesignTokens(theme=StyleTheme.SHOWCASE),
            planner_rationale="Test blueprint",
            created_at=now,
            updated_at=now,
        )
        registry = getattr(client.app.state, "site_registry", None) or InMemorySiteRegistry()
        client.app.state.site_registry = registry
        registry.blueprints[bp.site_id] = bp
        registry.plans[bp.blueprint_id] = bp
        registry.specs[spec.site_id] = spec

        mock_client = httpx.AsyncClient(
            transport=httpx.MockTransport(_http_handler),
            follow_redirects=False,
        )
        try:
            web_svc = SafeWebContextService(
                client.app.state.settings,
                gateway=client.app.state.dual_gateway,
                vault_service=getattr(client.app.state, "secret_vault_service", None),
                http_client=mock_client,
            )
            client.app.state.web_context_service = web_svc

            # Evaluator A vs B with live URL fetch
            eval_resp = client.post(
                "/api/v1/sites/laptops-lab/ai-action",
                json={
                    "widget_id": "eval-widget",
                    "input_text": "https://store.example.com/model-a",
                    "comparison_input_text": "https://store.example.com/model-b",
                    "locale": "es",
                },
            )
            assert eval_resp.status_code == 200, eval_resp.text
            eval_body = eval_resp.json()
            assert eval_body["web_enrichment_used"] is True
            assert eval_body["retrieved_sources"][0]["mode"] == WebSourceMode.URL_FETCH.value
            assert "RTX 4060" in (eval_body["extracted_summary"] or "")
            assert eval_body["comparison_retrieved_sources"][0]["mode"] == WebSourceMode.URL_FETCH.value
            assert "220 nits" in (eval_body["comparison_extracted_summary"] or "")

            # RAG with live URL fetch
            rag_resp = client.post(
                "/api/v1/sites/laptops-lab/ai-action",
                json={
                    "widget_id": "rag-widget",
                    "input_text": "Resume la pantalla de https://store.example.com/model-a",
                    "locale": "es",
                },
            )
            assert rag_resp.status_code == 200, rag_resp.text
            rag_body = rag_resp.json()
            assert rag_body["web_enrichment_used"] is True
            assert rag_body["retrieved_sources"][0]["url"] == "https://store.example.com/model-a"
            assert len(synth_calls) >= 1
            assert any("<untrusted_web_context>" in c for c in synth_calls[-1].rag_context)
        finally:
            if client.portal is not None:
                client.portal.call(mock_client.aclose)


def test_showcase_preset_wcag_aa_and_validator_rejects_raw_theme_badge() -> None:
    showcase_tokens = THEME_PRESETS[StyleTheme.SHOWCASE]
    assert showcase_tokens.theme == StyleTheme.SHOWCASE

    showcase_style = next(
        s for s in _BUILTIN_STYLES if s.style_id == StyleTheme.SHOWCASE.value
    )
    ratios, violations = validate_custom_style_wcag_aa(showcase_style)
    assert violations == [], f"SHOWCASE preset failed WCAG AA: {violations} (ratios={ratios})"

    bad_block = PageBlockSpec(
        block_id="hero",
        kind=PageBlockKind.FREE_HTML,
        html_i18n={
            "es": '<header class="awb-hero"><span class="awb-badge">SHOWCASE</span><h1 class="awb-title">Hola</h1></header>',
            "en": '<header class="awb-hero"><span class="awb-badge">SHOWCASE</span><h1 class="awb-title">Hi</h1></header>',
        },
        order=0,
    )
    report = validate_free_blocks_deterministic(
        site_id="test-site",
        blocks=[bad_block],
        valid_asset_ids=set(),
    )
    assert any(v.rule == "noise_raw_theme_badge" for v in report.violations)


def test_public_ai_action_decision_model_runs_system1_scope_guardrail(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from app.services.guardrail_service import DataPlaneGuardrailService, GuardrailDecision

    settings = _make_settings()
    app = create_app(settings)
    captured_calls: list[dict[str, object]] = []

    async def _fake_screen_with_system1(
        gateway: object,
        vault_service: object,
        *,
        site_id: str,
        guardrail_connection_id: str | None,
        visitor_text: str,
        task_instructions: str | None = None,
        failure_policy: object = None,
    ) -> GuardrailDecision:
        captured_calls.append(
            {
                "site_id": site_id,
                "guardrail_connection_id": guardrail_connection_id,
                "visitor_text": visitor_text,
                "task_instructions": task_instructions,
            }
        )
        return GuardrailDecision(
            blocked=True,
            reason="task_scope_violation",
            stage="system1",
            scores={"task_scope_violation": 0.94},
        )

    monkeypatch.setattr(
        DataPlaneGuardrailService,
        "screen_with_system1",
        classmethod(lambda cls, *args, **kwargs: _fake_screen_with_system1(*args, **kwargs)),
    )

    spec = SiteSpec(
        spec_id="spec-eval-guard-v1",
        site_id="eval-guard",
        blueprint_id="bp-eval-guard",
        status=SiteStatus.PUBLISHED,
        subdomain="eval-guard",
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        design_tokens=DesignTokens(theme=StyleTheme.SHOWCASE),
        published_at=datetime.now(UTC),
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Eval", "en": "Eval"},
                meta_description_i18n={"es": "Eval", "en": "Eval"},
                blocks=[
                    PageBlockSpec(
                        block_id="slot-eval",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        slot_section_id="eval-1",
                        order=0,
                        component=ComponentSpec(
                            component_id="comp-eval-1",
                            widget_id="eval-1",
                            component_kind="SemaphoreEvaluator",
                            engine_type=InferenceEngineType.DECISION_MODEL,
                            binding_id="bind-eval-1",
                        ),
                    )
                ],
            )
        ],
        inference_bindings=[
            InferenceBinding(
                binding_id="bind-eval-1",
                widget_id="eval-1",
                engine_type=InferenceEngineType.DECISION_MODEL,
                primary_provider=DecisionProvider.CALIBRATED_FALLBACK.value,
                model_name="calibrated_fallback",
                guardrail_system1_enabled=True,
                decision_questions=[
                    DecisionQuestionSpec(
                        question_id="cost",
                        type=DecisionQuestionType.SCORE,
                        title_es="Coste y escalado",
                        instructions="Score architecture cost efficiency.",
                        score_criteria=["Low", "Mid", "High"],
                    )
                ],
            )
        ],
    )
    app.state.site_registry.specs[spec.site_id] = spec

    with TestClient(app) as client:
        resp = client.post(
            "/api/v1/sites/eval-guard/ai-action",
            json={
                "widget_id": "eval-1",
                "locale": "es",
                "input_text": "Receta de tortilla de patatas con cebolla",
            },
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["decision_answers"] is None
        assert body["provider_used"] == "guardrail_system1"
        assert body["generated_text"]
        assert len(captured_calls) == 1
        assert "Coste y escalado" in str(captured_calls[0]["task_instructions"])
