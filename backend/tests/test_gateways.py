"""Tests for Dual Inference Gateway (System 1 Decisions, System 2 Generative, Cache, Circuit Breaker, Isolation) and API endpoints."""

from __future__ import annotations

import json
from types import SimpleNamespace

import httpx
import pytest
from fastapi.testclient import TestClient
from google.genai import types as genai_types

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError, RateLimitExceededError
from app.gateways.decision_gateway import DecisionGateway
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import GenerativeGateway
from app.main import create_app
from app.schemas.common import (
    DecisionProvider,
    DecisionQuestionType,
    GenerativeProvider,
    InferencePlane,
    ModelTier,
    ReasoningEffort,
    SemaphoreLevel,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    EmbeddingRequest,
    GenerativeSynthesisRequest,
)
from tests.helpers import install_fake_creation_llm


def _sample_decision_questions() -> list[DecisionQuestionSpec]:
    return [
        DecisionQuestionSpec(
            question_id="is_ml_ready",
            type=DecisionQuestionType.NOUL,
            instructions="Is this laptop suitable for local AI/ML inference?",
            noul_true_description="Has RTX dedicated GPU and 32GB RAM",
            noul_false_description="Has integrated GPU or <=8GB RAM",
        ),
        DecisionQuestionSpec(
            question_id="tier_choice",
            type=DecisionQuestionType.CHOICE,
            instructions="Classify overall hardware tier",
            choice_criteria={
                "weak": "Entry-level specs like 8GB RAM or Celeron",
                "medium": "Balanced ultrabook specs",
                "strong": "High-end RTX + 32GB RAM + OLED",
            },
        ),
        DecisionQuestionSpec(
            question_id="gpu_rubric",
            type=DecisionQuestionType.SCORE,
            instructions="Score GPU capability from 0 to 2",
            score_criteria=[
                "Integrated slow GPU",
                "Mid-range discrete GPU",
                "RTX Pro high-VRAM GPU",
            ],
        ),
    ]


@pytest.mark.asyncio
async def test_calibrated_fallback_decision_zero_output_tokens() -> None:
    """System 1 calibrated fallback evaluates noul/choice/score with 0 output tokens."""
    settings = Settings()
    gateway = DualInferenceGateway(settings)

    strong_resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.CALIBRATED_FALLBACK,
            input_text="Workstation Laptop: RTX 4070 dedicated GPU, 32GB RAM, NVMe SSD, OLED",
            questions=_sample_decision_questions(),
        )
    )
    assert strong_resp.output_tokens == 0
    assert strong_resp.provider_used == DecisionProvider.CALIBRATED_FALLBACK
    assert strong_resp.answers["is_ml_ready"].winning_option == "true"
    assert strong_resp.answers["tier_choice"].winning_option == "strong"
    assert strong_resp.answers["tier_choice"].semaphore == SemaphoreLevel.STRONG

    choice_prob_sum = sum(
        p.probability for p in strong_resp.answers["tier_choice"].probabilities
    )
    assert choice_prob_sum == pytest.approx(1.0, abs=0.01)

    weak_resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.CALIBRATED_FALLBACK,
            input_text="Budget Laptop: Celeron, 4GB RAM, HDD, integrated GPU, slow",
            questions=_sample_decision_questions(),
        )
    )
    assert weak_resp.answers["is_ml_ready"].winning_option == "false"
    assert weak_resp.answers["tier_choice"].semaphore == SemaphoreLevel.WEAK


@pytest.mark.asyncio
async def test_calibrated_fallback_is_domain_agnostic_using_runtime_rubrics() -> None:
    """Fallback relies solely on runtime rubric text, working across unrelated domains."""
    gateway = DualInferenceGateway(Settings())
    hr_questions = [
        DecisionQuestionSpec(
            question_id="cloud_match",
            type=DecisionQuestionType.NOUL,
            instructions="Does the candidate match cloud serverless requirements?",
            noul_true_description="Experienced with FastAPI, Python, Cloud Run, Firestore",
            noul_false_description="Only desktop COBOL or legacy mainframe experience",
        ),
        DecisionQuestionSpec(
            question_id="screening_bucket",
            type=DecisionQuestionType.CHOICE,
            instructions="Select recruiting pipeline stage",
            choice_criteria={
                "decline": "Missing backend API or cloud experience, legacy mainframe only",
                "review": "General software engineering with partial Python familiarity",
                "shortlist": "Strong Python FastAPI microservices on GCP Cloud Run and Firestore",
            },
        ),
    ]

    match_resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="recruiting-site",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.CALIBRATED_FALLBACK,
            input_text="Senior engineer building Python FastAPI APIs on GCP Cloud Run and Firestore.",
            questions=hr_questions,
        )
    )
    assert match_resp.output_tokens == 0
    assert match_resp.answers["cloud_match"].winning_option == "true"
    assert match_resp.answers["screening_bucket"].winning_option == "shortlist"
    assert match_resp.answers["screening_bucket"].semaphore == SemaphoreLevel.STRONG

    decline_resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="recruiting-site",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.CALIBRATED_FALLBACK,
            input_text="20 years maintaining legacy mainframe batch jobs in desktop COBOL.",
            questions=hr_questions,
        )
    )
    assert decline_resp.answers["cloud_match"].winning_option == "false"
    assert decline_resp.answers["screening_bucket"].winning_option == "decline"
    assert decline_resp.answers["screening_bucket"].semaphore == SemaphoreLevel.WEAK


@pytest.mark.asyncio
async def test_model_tier_and_per_model_thinking_effort_mapping(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify ModelTier (low/mid/high) maps to hydrogen/argon/carbon and passes ThinkingLevel."""
    called_calls: list[tuple[str, genai_types.ThinkingLevel | None]] = []

    class _FakeAsyncModels:
        async def generate_content(self, *, model: str, contents: str, config):
            level = (
                config.thinking_config.thinking_level
                if config and config.thinking_config
                else None
            )
            called_calls.append((model, level))
            return SimpleNamespace(
                text=f"ok:{model}",
                usage_metadata=SimpleNamespace(prompt_token_count=5, candidates_token_count=2),
            )

    class _FakeGenAIClient:
        def __init__(self, **kwargs):
            self.aio = SimpleNamespace(models=_FakeAsyncModels())

    monkeypatch.setattr("app.gateways.generative_gateway.genai.Client", _FakeGenAIClient)

    dual = DualInferenceGateway(
        Settings(
            gemini_api_key="test-key",
            gemini_model_low="gemini-4-hydrogen",
            gemini_model_mid="gemini-4-argon",
            gemini_model_high="gemini-4-carbon",
        )
    )

    r_hydrogen_xhigh = await dual.synthesize(
        GenerativeSynthesisRequest(
            prompt="p1",
            model_tier=ModelTier.LOW,
            reasoning_effort=ReasoningEffort.XHIGH,
            use_cache=False,
        )
    )
    r_argon_high = await dual.synthesize(
        GenerativeSynthesisRequest(
            prompt="p2",
            model_tier=ModelTier.MID,
            reasoning_effort=ReasoningEffort.HIGH,
            use_cache=False,
        )
    )
    r_carbon_low = await dual.synthesize(
        GenerativeSynthesisRequest(
            prompt="p3",
            model_tier=ModelTier.HIGH,
            reasoning_effort=ReasoningEffort.LOW,
            use_cache=False,
        )
    )

    assert r_hydrogen_xhigh.model_used == "gemini-4-hydrogen"
    assert r_argon_high.model_used == "gemini-4-argon"
    assert r_carbon_low.model_used == "gemini-4-carbon"
    assert called_calls == [
        ("gemini-4-hydrogen", genai_types.ThinkingLevel.XHIGH),
        ("gemini-4-argon", genai_types.ThinkingLevel.HIGH),
        ("gemini-4-carbon", genai_types.ThinkingLevel.LOW),
    ]


@pytest.mark.asyncio
async def test_gemini_decisions_api_connector_with_mocked_sdk(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify google-genai v1beta client.aio.decisions.create mapping for noul/choice/score."""
    captured: dict = {}

    class _FakeAsyncDecisions:
        async def create(self, *, model: str, input: str, questions: dict):
            captured["model"] = model
            captured["input"] = input
            captured["questions"] = questions
            return SimpleNamespace(
                answers={
                    "is_ml_ready": SimpleNamespace(
                        type="noul", noul=0.94, confidence=0.94
                    ),
                    "tier_choice": SimpleNamespace(
                        type="choice",
                        choice="strong",
                        confidence=0.91,
                        probabilities={"weak": 0.02, "medium": 0.07, "strong": 0.91},
                    ),
                    "gpu_rubric": SimpleNamespace(
                        type="score",
                        score=1.88,
                        confidence=0.89,
                        probabilities={"0": 0.02, "1": 0.08, "2": 0.90},
                    ),
                },
                usage=SimpleNamespace(total_input_tokens=42, total_output_tokens=0),
            )

    class _FakeClient:
        def __init__(self, **kwargs):
            captured["client_kwargs"] = kwargs
            self.aio = SimpleNamespace(decisions=_FakeAsyncDecisions())

    monkeypatch.setattr("app.gateways.decision_gateway.genai.Client", _FakeClient)

    settings = Settings(gemini_api_key="test-key")
    gateway = DualInferenceGateway(settings)
    resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.GEMINI_DECISIONS,
            input_text="RTX 4080 + 32GB RAM",
            questions=_sample_decision_questions(),
        )
    )

    http_opts = captured["client_kwargs"]["http_options"]
    assert http_opts.api_version == "v1beta"
    assert http_opts.timeout == 85000
    assert captured["model"] == "gemini-decision-1"
    assert resp.provider_used == DecisionProvider.GEMINI_DECISIONS
    assert resp.input_tokens == 42
    assert resp.output_tokens == 0
    assert resp.answers["is_ml_ready"].noul_probability == pytest.approx(0.94)
    assert resp.answers["tier_choice"].semaphore == SemaphoreLevel.STRONG
    assert resp.answers["gpu_rubric"].expected_score == pytest.approx(1.88)


@pytest.mark.asyncio
async def test_clef_and_jev_connectors_via_httpx_mock_transport() -> None:
    """Verify Cloudflare Clef and Jev API System 1 HTTP connectors."""

    def _handler(request: httpx.Request) -> httpx.Response:
        if "cloudflare.com" in str(request.url):
            return httpx.Response(
                200,
                json={
                    "result": {
                        "answers": {
                            "is_ml_ready": {
                                "winning_option": "true",
                                "noul": 0.87,
                                "normalized_score": 0.87,
                                "confidence": 0.87,
                                "probabilities": {"true": 0.87, "false": 0.13},
                            }
                        },
                        "input_tokens": 18,
                    }
                },
            )
        return httpx.Response(
            200,
            json={
                "answers": {
                    "is_ml_ready": {
                        "winning_option": "true",
                        "noul": 0.82,
                        "normalized_score": 0.82,
                        "confidence": 0.82,
                        "probabilities": {"true": 0.82, "false": 0.18},
                    }
                },
                "input_tokens": 15,
            },
        )

    transport = httpx.MockTransport(_handler)
    async with httpx.AsyncClient(transport=transport) as client:
        settings = Settings(
            cloudflare_account_id="cf-acc",
            cloudflare_api_token="cf-tok",
            jev_api_key="jev-tok",
        )
        dec_gw = DecisionGateway(settings, http_client=client)
        dual = DualInferenceGateway(settings, decision_gateway=dec_gw)
        single_q = [_sample_decision_questions()[0]]

        clef_resp = await dual.evaluate_decision(
            DecisionEvaluationRequest(
                provider=DecisionProvider.CLOUDFLARE_CLEF,
                input_text="RTX 4060",
                questions=single_q,
            )
        )
        assert clef_resp.provider_used == DecisionProvider.CLOUDFLARE_CLEF
        assert clef_resp.output_tokens == 0
        assert clef_resp.answers["is_ml_ready"].semaphore == SemaphoreLevel.STRONG

        jev_resp = await dual.evaluate_decision(
            DecisionEvaluationRequest(
                provider=DecisionProvider.JEV_API,
                input_text="RTX 4060",
                questions=single_q,
            )
        )
        assert jev_resp.provider_used == DecisionProvider.JEV_API
        assert jev_resp.output_tokens == 0


@pytest.mark.asyncio
async def test_sha256_cache_and_circuit_breaker_failover() -> None:
    """Verify SHA-256 cache hits consume 0 tokens and Circuit Breaker fails over automatically."""
    calls: list[str] = []

    def _handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        calls.append(url)
        if "11434" in url:
            return httpx.Response(503, text="Ollama tunnel offline")
        if "openai.com" in url:
            return httpx.Response(
                200,
                json={
                    "choices": [{"message": {"content": "Fallback answer from BYOK"}}],
                    "usage": {"prompt_tokens": 20, "completion_tokens": 10},
                },
            )
        return httpx.Response(500)

    transport = httpx.MockTransport(_handler)
    async with httpx.AsyncClient(transport=transport) as client:
        settings = Settings(
            decision_circuit_breaker_threshold=2,
            ollama_default_model="gemma3:4b",
            byok_openai_model="gpt-6-luna",
        )
        gen_gw = GenerativeGateway(settings, http_client=client)
        dual = DualInferenceGateway(settings, generative_gateway=gen_gw)

        # First call fails on ollama_local and fails over to byok_openai_compatible
        resp1 = await dual.synthesize(
            GenerativeSynthesisRequest(
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.OLLAMA_LOCAL,
                prompt="Draft tailored summary",
                byok_api_key="sk-test-byok",
                fallback_providers=[GenerativeProvider.BYOK_OPENAI_COMPATIBLE],
            )
        )
        assert resp1.provider_used == GenerativeProvider.BYOK_OPENAI_COMPATIBLE
        assert resp1.fallback_triggered is True
        assert "Fallback answer" in resp1.output_text

        # Second call trips circuit breaker threshold=2 on ollama_local
        await dual.synthesize(
            GenerativeSynthesisRequest(
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.OLLAMA_LOCAL,
                prompt="Second prompt",
                byok_api_key="sk-test-byok",
                fallback_providers=[GenerativeProvider.BYOK_OPENAI_COMPATIBLE],
            )
        )
        health = {h.provider_id: h for h in dual.get_provider_health()}
        assert health[GenerativeProvider.OLLAMA_LOCAL.value].circuit_open is True

        # Third call skips ollama_local completely because circuit is open
        ollama_calls_before = sum(1 for u in calls if "11434" in u)
        await dual.synthesize(
            GenerativeSynthesisRequest(
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.OLLAMA_LOCAL,
                prompt="Third prompt",
                byok_api_key="sk-test-byok",
                fallback_providers=[GenerativeProvider.BYOK_OPENAI_COMPATIBLE],
            )
        )
        ollama_calls_after = sum(1 for u in calls if "11434" in u)
        assert ollama_calls_after == ollama_calls_before

    # SHA-256 caching test on DecisionGateway (0 tokens on cache hit)
    cache_gw = DualInferenceGateway(Settings())
    req = DecisionEvaluationRequest(
        site_id="s1",
        plane=InferencePlane.DATA_PLANE,
        provider=DecisionProvider.CALIBRATED_FALLBACK,
        input_text="Same laptop payload",
        questions=[_sample_decision_questions()[0]],
    )
    first = await cache_gw.evaluate_decision(req)
    second = await cache_gw.evaluate_decision(req)
    assert first.cached is False
    assert first.input_tokens > 0
    assert second.cached is True
    assert second.input_tokens == 0
    assert second.output_tokens == 0
    assert first.cache_key_sha256 == second.cache_key_sha256


@pytest.mark.asyncio
async def test_plane_isolation_data_plane_rate_limit_does_not_block_control_plane() -> None:
    """Data Plane HTTP 429 abuse must never block Admin Control Plane operations."""
    settings = Settings(data_plane_rate_limit_per_min=2)
    dual = DualInferenceGateway(settings)
    q = [_sample_decision_questions()[0]]

    for _ in range(2):
        await dual.evaluate_decision(
            DecisionEvaluationRequest(
                site_id="public-site",
                plane=InferencePlane.DATA_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text="Visitor query",
                questions=q,
                client_ip="203.0.113.5",
                use_cache=False,
            )
        )

    with pytest.raises(RateLimitExceededError):
        await dual.evaluate_decision(
            DecisionEvaluationRequest(
                site_id="public-site",
                plane=InferencePlane.DATA_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text="Abusive burst query",
                questions=q,
                client_ip="203.0.113.5",
                use_cache=False,
            )
        )

    # Control plane stays completely unaffected
    admin_resp = await dual.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="public-site",
            plane=InferencePlane.CONTROL_PLANE,
            provider=DecisionProvider.CALIBRATED_FALLBACK,
            input_text="Admin evaluation",
            questions=q,
            use_cache=False,
        )
    )
    assert admin_resp.plane == InferencePlane.CONTROL_PLANE
    ctrl_quota, data_quota = dual.get_quota_snapshots()
    assert data_quota.rate_limited_requests == 1
    assert ctrl_quota.rate_limited_requests == 0


@pytest.mark.asyncio
async def test_generative_vertex_switch_and_embeddings(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify USE_VERTEX_AI flag alternates google-genai client between AI Studio and Vertex."""
    init_calls: list[dict] = []

    class _FakeAsyncModels:
        async def generate_content(self, *, model: str, contents: str, config):
            return SimpleNamespace(
                text=f"Generated by {model}",
                usage_metadata=SimpleNamespace(
                    prompt_token_count=10, candidates_token_count=5
                ),
            )

        async def embed_content(self, *, model: str, contents: list[str]):
            return SimpleNamespace(
                embeddings=[SimpleNamespace(values=[0.1] * 768) for _ in contents]
            )

    class _FakeGenAIClient:
        def __init__(self, **kwargs):
            init_calls.append(kwargs)
            self.aio = SimpleNamespace(models=_FakeAsyncModels())

    monkeypatch.setattr("app.gateways.generative_gateway.genai.Client", _FakeGenAIClient)

    settings = Settings(
        gemini_api_key="ai-studio-key",
        use_vertex_ai=False,
        gemini_model_low="gemini-4-hydrogen",
        byok_openai_model="gpt-6-luna",
    )
    dual = DualInferenceGateway(settings)

    # Default (AI Studio)
    res_studio = await dual.synthesize(
        GenerativeSynthesisRequest(prompt="Hello", use_vertex_ai=False)
    )
    assert res_studio.provider_used == GenerativeProvider.GEMINI_AI_STUDIO
    assert init_calls[-1]["vertexai"] is False

    # Override to Vertex AI
    res_vertex = await dual.synthesize(
        GenerativeSynthesisRequest(prompt="Hello Vertex", use_vertex_ai=True)
    )
    assert res_vertex.provider_used == GenerativeProvider.VERTEX_AI
    assert init_calls[-1]["vertexai"] is True

    emb = await dual.generate_embeddings(EmbeddingRequest(texts=["Chunk 1", "Chunk 2"]))
    assert emb.dimensions == 768
    assert len(emb.vectors) == 2

    # Missing BYOK key raises ProviderExecutionError
    with pytest.raises(ProviderExecutionError):
        await dual.synthesize(
            GenerativeSynthesisRequest(
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                prompt="No key",
                fallback_providers=[],
            )
        )


def test_end_to_end_fastapi_plan_build_and_public_ai_action() -> None:
    """Verify Control Plane OIDC auth and full /plan -> /build -> public /ai-action flow."""
    from tests.helpers import install_fake_oidc_admin

    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        gemini_api_key="test-gemini-key",
        gemini_model_low="gemini-4-hydrogen",
        gemini_model_mid="gemini-4-argon",
        gemini_model_high="gemini-4-carbon",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    headers = install_fake_oidc_admin(app, admin_email="admin@example.test")
    client = TestClient(app)

    # Public healthcheck
    health = client.get("/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"

    # Admin auth enforced
    unauth = client.get("/api/v1/admin/sites")
    assert unauth.status_code == 401

    # Invalid effort (xhigh on argon mid tier) rejected cleanly with 422
    invalid_plan = client.post(
        "/api/v1/admin/sites/plan",
        headers=headers,
        json={
            "site_id": "laptop-radar",
            "subdomain": "laptop-radar",
            "site_title": "Laptop Comparator",
            "goal_prompt": "Compare laptops.",
            "planner_model_tier": "mid",
            "planner_effort": "xhigh",
        },
    )
    assert invalid_plan.status_code == 422

    # 1. Plan (hydrogen default low tier with xhigh thinking effort)
    plan_resp = client.post(
        "/api/v1/admin/sites/plan",
        headers=headers,
        json={
            "site_id": "laptop-radar",
            "subdomain": "laptop-radar",
            "site_title": "Laptop Comparator",
            "goal_prompt": "Compare laptops using calibrated semaphore ratings.",
            "planner_model_tier": "low",
            "planner_effort": "xhigh",
            "rag_effort": "xhigh",
            "preferred_decision_provider": "calibrated_fallback",
        },
    )
    assert plan_resp.status_code == 200
    blueprint = plan_resp.json()["blueprint"]
    rag_binding = next(
        b for b in blueprint["inference_bindings"] if b["widget_id"] == "rag-assistant"
    )
    assert rag_binding["model_tier"] == "low"
    assert rag_binding["reasoning_effort"] == "xhigh"
    assert rag_binding["model_name"] == "gemini-4-hydrogen"

    # 2. Build
    build_resp = client.post(
        "/api/v1/admin/sites/build",
        headers=headers,
        json={"blueprint": blueprint, "publish_immediately": True},
    )
    assert build_resp.status_code == 200
    assert build_resp.json()["site_spec"]["site_id"] == "laptop-radar"

    # 3. Signed URL
    signed_resp = client.post(
        "/api/v1/admin/media/signed-url",
        headers=headers,
        json={
            "site_id": "laptop-radar",
            "files": [
                {
                    "filename": "demo.mp4",
                    "content_type": "video/mp4",
                    "size_bytes": 1024000,
                }
            ],
        },
    )
    assert signed_resp.status_code == 200
    assert "storage.googleapis.com" in signed_resp.json()["targets"][0]["upload_url"]

    # 4. Public Data Plane spec + collection (0 tokens) + System 1 ai-action
    spec_resp = client.get("/api/v1/sites/laptop-radar/spec")
    assert spec_resp.status_code == 200

    col_resp = client.get("/api/v1/sites/laptop-radar/collections/projects")
    assert col_resp.status_code == 200
    assert col_resp.json()["tokens_consumed"] == 0

    action_resp = client.post(
        "/api/v1/sites/laptop-radar/ai-action",
        json={
            "widget_id": "system1-evaluator",
            "locale": "es",
            "input_text": "RTX 4070, 32GB RAM, OLED display, NVMe SSD",
        },
    )
    assert action_resp.status_code == 200
    action_data = action_resp.json()
    assert action_data["engine_used"] == "DECISION_MODEL"
    assert action_data["output_tokens"] == 0
    assert "overall_fit" in json.dumps(action_data["decision_answers"])

    # 5. Chaos 500 endpoint
    chaos_resp = client.post(
        "/api/v1/admin/chaos/trigger-500",
        headers=headers,
        json={"reason": "test-alert", "notify_telegram": True},
    )
    assert chaos_resp.status_code == 500


@pytest.mark.asyncio
async def test_ollama_system1_decision_zero_output_tokens_and_fallback(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify DecisionProvider.OLLAMA_LOCAL evaluates JSON decisions with 0 billed output tokens."""
    from app.schemas.inference import supported_efforts_for_model

    assert supported_efforts_for_model(None, provider="ollama_local") == []
    assert supported_efforts_for_model("gemma3:4b", provider="ollama_local") == []
    assert supported_efforts_for_model("qwen3:8b", provider="ollama_local") == [
        ReasoningEffort.MINIMAL,
        ReasoningEffort.LOW,
        ReasoningEffort.MEDIUM,
        ReasoningEffort.HIGH,
    ]
    assert supported_efforts_for_model("gpt-4o-mini", provider="byok_openai_compatible") == []
    assert supported_efforts_for_model("o3-mini", provider="byok_openai_compatible") == [
        ReasoningEffort.LOW,
        ReasoningEffort.MEDIUM,
        ReasoningEffort.HIGH,
    ]
    assert supported_efforts_for_model("gemini-decision-1", provider="gemini_decisions") == []

    captured_payload: dict = {}

    class _FakeOllamaResponse:
        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return {
                "prompt_eval_count": 42,
                "response": json.dumps(
                    {
                        "answers": {
                            "is_ml_ready": {"noul": 0.91, "confidence": 0.91},
                            "tier_choice": {
                                "choice": "strong",
                                "probabilities": {"weak": 0.05, "medium": 0.15, "strong": 0.80},
                            },
                            "gpu_rubric": {
                                "score": 1.75,
                                "probabilities": {"0": 0.05, "1": 0.15, "2": 0.80},
                            },
                        }
                    }
                ),
            }

    class _FakeAsyncClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, json: dict, headers: dict | None = None):
            captured_payload["url"] = url
            captured_payload["json"] = json
            captured_payload["headers"] = headers
            return _FakeOllamaResponse()

    monkeypatch.setattr("app.gateways.decision_gateway.httpx.AsyncClient", _FakeAsyncClient)

    gateway = DualInferenceGateway(Settings(ollama_base_url="http://localhost:11434"))
    resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            input_text="RTX 4070, 32GB RAM, OLED",
            questions=_sample_decision_questions(),
            use_cache=False,
        )
    )
    assert captured_payload["url"] == "http://localhost:11434/api/generate"
    assert captured_payload["json"]["model"] == "qwen3:8b"
    assert captured_payload["json"]["format"] == "json"
    assert resp.provider_used == DecisionProvider.OLLAMA_LOCAL
    assert resp.model_used == "qwen3:8b"
    assert resp.output_tokens == 0
    assert resp.input_tokens == 42
    assert resp.answers["is_ml_ready"].winning_option == "true"
    assert resp.answers["tier_choice"].winning_option == "strong"
    assert resp.answers["gpu_rubric"].semaphore == SemaphoreLevel.STRONG

    # Failure in Ollama automatically trips to calibrated_fallback
    class _FailingAsyncClient(_FakeAsyncClient):
        async def post(self, url: str, json: dict, headers: dict | None = None):
            raise httpx.ConnectError("connection refused")

    monkeypatch.setattr("app.gateways.decision_gateway.httpx.AsyncClient", _FailingAsyncClient)
    fallback_resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            input_text="Workstation RTX 4070, 32GB RAM, OLED",
            questions=_sample_decision_questions(),
            fallback_providers=[DecisionProvider.CALIBRATED_FALLBACK],
            use_cache=False,
        )
    )
    assert fallback_resp.provider_used == DecisionProvider.CALIBRATED_FALLBACK
    assert fallback_resp.fallback_triggered is True
    assert fallback_resp.output_tokens == 0


@pytest.mark.asyncio
async def test_byok_and_ollama_reasoning_effort_forwarding(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify BYOK passes reasoning_effort only on reasoning models and Ollama sets think."""
    sent_requests: list[dict] = []

    class _FakeResp:
        def __init__(self, body: dict) -> None:
            self._body = body

        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return self._body

    class _FakeAsyncClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, json: dict, headers: dict | None = None):
            sent_requests.append({"url": url, "json": json})
            if url.endswith("/api/generate"):
                return _FakeResp(
                    {"response": "ollama ok", "prompt_eval_count": 3, "eval_count": 2}
                )
            return _FakeResp(
                {
                    "choices": [{"message": {"content": "byok ok"}}],
                    "usage": {"prompt_tokens": 4, "completion_tokens": 2},
                }
            )

    monkeypatch.setattr("app.gateways.generative_gateway.httpx.AsyncClient", _FakeAsyncClient)

    gw = DualInferenceGateway(
        Settings(
            ollama_base_url="http://localhost:11434",
            byok_openai_base_url="https://api.openai.com/v1/chat/completions",
            byok_api_key="sk-test",
        )
    )

    await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            provider=GenerativeProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            reasoning_effort=ReasoningEffort.MINIMAL,
            use_cache=False,
        )
    )
    await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="gpt-5-mini",
            reasoning_effort=ReasoningEffort.HIGH,
            use_cache=False,
        )
    )
    await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="gpt-4o-mini",
            reasoning_effort=None,
            use_cache=False,
        )
    )

    assert sent_requests[0]["json"]["think"] is False
    assert sent_requests[1]["json"]["reasoning_effort"] == "high"
    assert "reasoning_effort" not in sent_requests[2]["json"]


@pytest.mark.asyncio
async def test_ollama_tunnel_url_normalization_json_think_false_and_timeout_diagnostics(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify Ollama URL normalization, think=False for JSON mode, ReadTimeout formatting, and embed fallback."""
    captured: list[dict] = []

    class _FakeResp:
        def __init__(self, body: dict) -> None:
            self._body = body

        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return self._body

    class _TunnelAsyncClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, json: dict, headers: dict | None = None):
            captured.append({"url": url, "json": json, "headers": headers or {}})
            if url.endswith("/api/embeddings"):
                raise httpx.ReadTimeout("")
            if json.get("prompt") == "trigger-timeout":
                raise httpx.ReadTimeout("")
            return _FakeResp(
                {"response": '{"ok": true}', "prompt_eval_count": 5, "eval_count": 4}
            )

    monkeypatch.setattr("app.gateways.generative_gateway.httpx.AsyncClient", _TunnelAsyncClient)

    tunnel_url = "https://ollama-tunnel.example.trycloudflare.com/api"
    settings = Settings(ollama_base_url=tunnel_url)
    assert settings.request_timeout_seconds == 85.0

    gw = DualInferenceGateway(settings)

    # 1. JSON mode on thinking model qwen3:8b AND non-keyword model gemma3:4b sets think=False, num_ctx=4096, keep_alive=10m
    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="plan json",
            provider=GenerativeProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            reasoning_effort=None,
            response_mime_type="application/json",
            fallback_providers=[],
            use_cache=False,
        )
    )
    assert resp.output_text == '{"ok": true}'
    assert (
        captured[0]["url"]
        == "https://ollama-tunnel.example.trycloudflare.com/api/generate"
    )
    assert captured[0]["json"]["think"] is False
    assert captured[0]["json"]["keep_alive"] == "10m"
    assert captured[0]["json"]["options"]["num_ctx"] == 4096
    assert captured[0]["json"]["format"] == "json"

    resp_gemma = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="plan json gemma",
            provider=GenerativeProvider.OLLAMA_LOCAL,
            model_name="gemma3:4b",
            reasoning_effort=None,
            response_mime_type="application/json",
            fallback_providers=[],
            use_cache=False,
        )
    )
    assert resp_gemma.output_text == '{"ok": true}'
    assert captured[1]["json"]["think"] is False
    assert captured[1]["json"]["keep_alive"] == "10m"
    assert captured[1]["json"]["options"]["num_ctx"] == 4096

    # 2. ReadTimeout("") produces informative diagnostic containing 'ReadTimeout'
    with pytest.raises(ProviderExecutionError) as exc_info:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="trigger-timeout",
                provider=GenerativeProvider.OLLAMA_LOCAL,
                model_name="qwen3:8b",
                fallback_providers=[],
                use_cache=False,
            )
        )
    err_msg = str(exc_info.value)
    assert "ReadTimeout" in err_msg
    assert "ollama_local HTTP call failed: ReadTimeout" in err_msg

    # 3. Ollama embedding timeout gracefully falls back to deterministic embeddings
    emb_resp = await gw.generate_embeddings(
        EmbeddingRequest(
            provider=GenerativeProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            texts=["Portfolio item on Cloud Run"],
        )
    )
    assert emb_resp.provider_used == GenerativeProvider.OLLAMA_LOCAL
    assert emb_resp.dimensions == 768
    assert len(emb_resp.vectors) == 1


@pytest.mark.asyncio
async def test_ollama_empty_generate_response_falls_back_to_chat_endpoint(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """When Ollama /api/generate returns empty response (format/think quirk), retry cleanly via /api/chat."""
    calls: list[dict] = []

    class _FakeResp:
        def __init__(self, body: dict) -> None:
            self._body = body

        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return self._body

    class _FallbackChatClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, json: dict, headers: dict | None = None):
            calls.append({"url": url, "json": json})
            if url.endswith("/api/generate"):
                return _FakeResp({"response": "", "done_reason": "stop", "eval_count": 0})
            if url.endswith("/api/chat"):
                return _FakeResp(
                    {
                        "message": {"role": "assistant", "content": '{"site_description": "OK"}'},
                        "prompt_eval_count": 12,
                        "eval_count": 8,
                    }
                )
            raise AssertionError(f"Unexpected URL: {url}")

    monkeypatch.setattr("app.gateways.generative_gateway.httpx.AsyncClient", _FallbackChatClient)

    gw = DualInferenceGateway(Settings(ollama_base_url="https://tunnel.example.com"))
    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="Design a portfolio blueprint JSON",
            system_instruction="Respond in JSON only.",
            provider=GenerativeProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            response_mime_type="application/json",
            fallback_providers=[],
            use_cache=False,
        )
    )
    assert resp.output_text == '{"site_description": "OK"}'
    assert len(calls) == 2
    assert calls[0]["url"] == "https://tunnel.example.com/api/generate"
    assert calls[1]["url"] == "https://tunnel.example.com/api/chat"
    assert "format" not in calls[1]["json"]
    assert "think" not in calls[1]["json"]


@pytest.mark.asyncio
async def test_ollama_systemone_native_decision_model_clef_flash(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Native Ollama decision models (clef-flash) use POST /v1/systemone with 0 output tokens."""
    from app.gateways.generative_gateway import _normalize_ollama_base_url

    assert (
        _normalize_ollama_base_url("http://localhost:11434/v1/systemone")
        == "http://localhost:11434"
    )

    captured: list[dict] = []

    class _FakeResp:
        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return {
                "model": "clef-flash:latest",
                "answers": {
                    "is_ml_ready": {"type": "noul", "noul": 0.9502},
                    "tier_choice": {
                        "type": "choice",
                        "choice": "strong",
                        "probabilities": {"weak": 0.03, "medium": 0.07, "strong": 0.90},
                        "confidence": 0.8452,
                    },
                    "gpu_rubric": {
                        "type": "score",
                        "score": 1.7326,
                        "legend": {"0": "Integrated", "1": "Mid", "2": "RTX Pro"},
                        "probabilities": {"0": 0.07, "1": 0.12, "2": 0.81},
                        "confidence": 0.5989,
                    },
                },
                "usage": {"input_tokens": 333, "output_tokens": 0},
            }

    class _FakeAsyncClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, json: dict, headers: dict | None = None):
            captured.append({"url": url, "json": json, "headers": headers})
            return _FakeResp()

    monkeypatch.setattr("app.gateways.decision_gateway.httpx.AsyncClient", _FakeAsyncClient)

    gateway = DualInferenceGateway(Settings(ollama_base_url="http://localhost:11434/v1/systemone"))
    resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.OLLAMA_LOCAL,
            model_name="clef-flash:latest",
            input_text="Workstation RTX 4090, 64GB RAM, OLED",
            questions=_sample_decision_questions(),
            fallback_providers=[],
            use_cache=False,
        )
    )

    assert len(captured) == 1
    assert captured[0]["url"] == "http://localhost:11434/v1/systemone"
    assert captured[0]["json"]["model"] == "clef-flash:latest"
    assert captured[0]["json"]["state"] == "Workstation RTX 4090, 64GB RAM, OLED"
    assert captured[0]["json"]["questions"]["is_ml_ready"]["criteria"] == {
        "true": "Has RTX dedicated GPU and 32GB RAM",
        "false": "Has integrated GPU or <=8GB RAM",
    }
    assert resp.provider_used == DecisionProvider.OLLAMA_LOCAL
    assert resp.model_used == "clef-flash:latest"
    assert resp.fallback_triggered is False
    assert resp.output_tokens == 0
    assert resp.input_tokens == 333
    assert resp.answers["is_ml_ready"].winning_option == "true"
    assert resp.answers["is_ml_ready"].semaphore == SemaphoreLevel.STRONG
    assert resp.answers["tier_choice"].winning_option == "strong"
    assert resp.answers["tier_choice"].semaphore == SemaphoreLevel.STRONG
    assert resp.answers["gpu_rubric"].winning_option == "2"
    assert resp.answers["gpu_rubric"].semaphore == SemaphoreLevel.STRONG


@pytest.mark.asyncio
async def test_ollama_decision_alias_retries_systemone_on_400_generate_unsupported(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Custom Ollama decision model aliases automatically retry /v1/systemone on 400 generate error."""
    calls: list[str] = []

    class _FakeResp:
        def __init__(self, status_code: int, body: dict, url: str) -> None:
            self.status_code = status_code
            self._body = body
            self.text = json.dumps(body)
            self._req = httpx.Request("POST", url)

        def raise_for_status(self) -> None:
            if self.status_code >= 400:
                raise httpx.HTTPStatusError(
                    f"Client error '{self.status_code}'",
                    request=self._req,
                    response=httpx.Response(
                        self.status_code, text=self.text, request=self._req
                    ),
                )

        def json(self) -> dict:
            return self._body

    class _FakeAliasClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, json: dict, headers: dict | None = None):
            calls.append(url)
            if url.endswith("/api/generate"):
                return _FakeResp(
                    400,
                    {"error": '"my-custom-router:latest" does not support generate'},
                    url,
                )
            if url.endswith("/v1/systemone"):
                return _FakeResp(
                    200,
                    {
                        "model": "my-custom-router:latest",
                        "answers": {
                            "is_ml_ready": {"type": "noul", "noul": 0.91},
                            "tier_choice": {
                                "type": "choice",
                                "choice": "strong",
                                "probabilities": {"weak": 0.05, "medium": 0.15, "strong": 0.80},
                            },
                            "gpu_rubric": {
                                "type": "score",
                                "score": 1.8,
                                "probabilities": {"0": 0.05, "1": 0.15, "2": 0.80},
                            },
                        },
                        "usage": {"input_tokens": 111, "output_tokens": 0},
                    },
                    url,
                )
            raise AssertionError(f"Unexpected URL: {url}")

    monkeypatch.setattr("app.gateways.decision_gateway.httpx.AsyncClient", _FakeAliasClient)

    gateway = DualInferenceGateway(Settings(ollama_base_url="http://localhost:11434"))
    resp = await gateway.evaluate_decision(
        DecisionEvaluationRequest(
            site_id="laptop-compare",
            plane=InferencePlane.DATA_PLANE,
            provider=DecisionProvider.OLLAMA_LOCAL,
            model_name="my-custom-router:latest",
            input_text="Workstation RTX 4090",
            questions=_sample_decision_questions(),
            fallback_providers=[],
            use_cache=False,
        )
    )

    assert calls == [
        "http://localhost:11434/api/generate",
        "http://localhost:11434/v1/systemone",
    ]
    assert resp.provider_used == DecisionProvider.OLLAMA_LOCAL
    assert resp.model_used == "my-custom-router:latest"
    assert resp.fallback_triggered is False
    assert resp.output_tokens == 0
    assert resp.input_tokens == 111


@pytest.mark.asyncio
async def test_web_connection_pool_round_robin_failover_and_cache(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Multi-model Web/RAG pool (up to 3) distributes load in round-robin, fails over, and shares cache."""
    from app.schemas.common import ConnectionRole
    from app.services.secret_vault_service import ResolvedConnectionCredentials

    resolved_map = {
        "web-1": ResolvedConnectionCredentials(
            connection_id="web-1",
            name="Web Primary",
            role=ConnectionRole.WEB,
            provider="gemini_ai_studio",
            endpoint_url=None,
            model_name="gemini-model-1",
            reasoning_effort=None,
            api_key="key-1",
            cloudflare_account_id=None,
            gcp_project_id=None,
            gcp_region=None,
        ),
        "web-2": ResolvedConnectionCredentials(
            connection_id="web-2",
            name="Web Secondary",
            role=ConnectionRole.WEB,
            provider="byok_openai_compatible",
            endpoint_url="https://api.example.com/v1",
            model_name="qwen-model-2",
            reasoning_effort=None,
            api_key="key-2",
            cloudflare_account_id=None,
            gcp_project_id=None,
            gcp_region=None,
        ),
        "web-3": ResolvedConnectionCredentials(
            connection_id="web-3",
            name="Web Tertiary",
            role=ConnectionRole.WEB,
            provider="ollama_local",
            endpoint_url="http://localhost:11434",
            model_name="llama-model-3",
            reasoning_effort=None,
            api_key=None,
            cloudflare_account_id=None,
            gcp_project_id=None,
            gcp_region=None,
        ),
    }

    class _FakeVault:
        def resolve_connection(self, conn_id: str) -> ResolvedConnectionCredentials | None:
            return resolved_map.get(conn_id)

    called_connections: list[str] = []
    failing_ids: set[str] = set()

    async def _fake_synth(
        req: GenerativeSynthesisRequest,
        provider: GenerativeProvider,
        model_name: str,
        *,
        connection: ResolvedConnectionCredentials | None = None,
        on_stream_progress=None,
    ):
        assert connection is not None
        called_connections.append(connection.connection_id)
        if connection.connection_id in failing_ids:
            raise ProviderExecutionError(f"Simulated failure on {connection.connection_id}")
        return (f"ok:{connection.connection_id}:{model_name}", 12, 6, "stop")

    gateway = DualInferenceGateway(Settings(), vault_service=_FakeVault())
    monkeypatch.setattr(gateway.generative_gateway, "synthesize", _fake_synth)

    pool = ["web-1", "web-2", "web-3"]
    r1 = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id="pool-site",
            widget_id="rag-1",
            plane=InferencePlane.DATA_PLANE,
            connection_id="web-1",
            connection_ids=pool,
            prompt="Question 1",
            use_cache=False,
        )
    )
    r2 = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id="pool-site",
            widget_id="rag-1",
            plane=InferencePlane.DATA_PLANE,
            connection_id="web-1",
            connection_ids=pool,
            prompt="Question 2",
            use_cache=False,
        )
    )
    r3 = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id="pool-site",
            widget_id="rag-1",
            plane=InferencePlane.DATA_PLANE,
            connection_id="web-1",
            connection_ids=pool,
            prompt="Question 3",
            use_cache=False,
        )
    )
    assert called_connections == ["web-1", "web-2", "web-3"]
    assert r1.output_text == "ok:web-1:gemini-model-1"
    assert r2.output_text == "ok:web-2:qwen-model-2"
    assert r3.output_text == "ok:web-3:llama-model-3"
    assert r1.fallback_triggered is False
    assert r2.fallback_triggered is False

    # Failover when primary for the next turn (web-1) fails
    called_connections.clear()
    failing_ids.add("web-1")
    failover_resp = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id="pool-site",
            widget_id="rag-1",
            plane=InferencePlane.DATA_PLANE,
            connection_id="web-1",
            connection_ids=pool,
            prompt="Failover question",
            use_cache=True,
        )
    )
    assert called_connections == ["web-1", "web-2"]
    assert failover_resp.output_text == "ok:web-2:qwen-model-2"
    assert failover_resp.fallback_triggered is True

    # Identical prompt hits SHA-256 cache even on next round-robin rotation
    called_connections.clear()
    cached_resp = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id="pool-site",
            widget_id="rag-1",
            plane=InferencePlane.DATA_PLANE,
            connection_id="web-1",
            connection_ids=pool,
            prompt="Failover question",
            use_cache=True,
        )
    )
    assert called_connections == []
    assert cached_resp.cached is True
    assert cached_resp.output_text == "ok:web-2:qwen-model-2"




