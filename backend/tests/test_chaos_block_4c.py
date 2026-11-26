"""Chaos Engineering verification & guardrail tests for Block 4C (/chaos)."""

from __future__ import annotations

import ast
import sys
import tomllib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi import HTTPException
from starlette.requests import Request

from app.api.v1.admin import trigger_chaos_500
from app.api.v1.public import execute_visitor_ai_action
from app.core.config import Settings
from app.core.exceptions import RateLimitExceededError
from app.gateways.decision_gateway import DecisionGateway
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    BuildSiteRequest,
    ChaosTriggerRequest,
    PlanSiteRequest,
    VisitorAIActionRequest,
)
from app.schemas.common import (
    DecisionProvider,
    DecisionQuestionType,
    InferencePlane,
    LocaleCode,
    StyleTheme,
)
from app.schemas.inference import DecisionEvaluationRequest, DecisionQuestionSpec
from app.services.planner_service import PlannerService
from app.services.site_service import InMemorySiteRegistry, RAGService, SiteService
from app.services.telegram_service import TelegramNotifier
from tests.helpers import install_fake_creation_llm

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
CHAOS_DIR = REPO_ROOT / "chaos"
PYPROJECT_PATH = REPO_ROOT / "backend" / "pyproject.toml"


def _drive(coro: Any) -> Any:
    """Drive a non-blocking coroutine synchronously without spawning an event-loop socketpair."""
    try:
        while True:
            yielded = coro.send(None)
            assert yielded is None, f"Unexpected non-None awaitable yielded: {yielded!r}"
    except StopIteration as stop:
        return stop.value


@dataclass
class _FailingOllamaClient:
    calls: int = 0

    async def post(self, url: str, **_kwargs: Any) -> Any:
        self.calls += 1
        raise httpx.ConnectError(f"Ollama unreachable at {url}")


@dataclass
class _FakeTelegramOkResponse:
    status_code: int = 200
    text: str = '{"ok": true}'

    def json(self) -> dict[str, Any]:
        return {"ok": True}


@dataclass
class _SpyTelegramClient:
    payloads: list[dict[str, Any]] = field(default_factory=list)

    async def post(self, url: str, **kwargs: Any) -> _FakeTelegramOkResponse:
        self.payloads.append({"url": url, "json": kwargs.get("json")})
        return _FakeTelegramOkResponse()


def test_chaos_files_and_locust_isolation_guardrails() -> None:
    """Verify /chaos artifacts, valid AST definitions, and isolation from backend runtime."""
    for filename in ("requirements.txt", "locustfile.py", "run_experiments.py", "README.md"):
        assert (CHAOS_DIR / filename).is_file(), f"Missing /chaos/{filename}"

    chaos_reqs = (CHAOS_DIR / "requirements.txt").read_text(encoding="utf-8").lower()
    assert "locust" in chaos_reqs

    pyproject = tomllib.loads(PYPROJECT_PATH.read_text(encoding="utf-8"))
    runtime_deps = [dep.lower() for dep in pyproject["project"]["dependencies"]]
    assert all("locust" not in dep for dep in runtime_deps)

    locust_src = (CHAOS_DIR / "locustfile.py").read_text(encoding="utf-8")
    locust_ast = ast.parse(locust_src)
    locust_classes = {
        node.name for node in locust_ast.body if isinstance(node, ast.ClassDef)
    }
    locust_funcs = {
        node.name for node in locust_ast.body if isinstance(node, ast.FunctionDef)
    }
    assert {
        "Experiment1DataPlaneFloodUser",
        "Experiment1ControlPlaneAdminUser",
        "Experiment2LocalAiBlackoutUser",
        "Experiment3TelegramChaos500User",
    }.issubset(locust_classes)
    assert "bootstrap_chaos_target_site" in locust_funcs

    runner_src = (CHAOS_DIR / "run_experiments.py").read_text(encoding="utf-8")
    runner_ast = ast.parse(runner_src)
    runner_funcs = {
        node.name for node in runner_ast.body if isinstance(node, ast.FunctionDef)
    }
    assert {
        "run_experiment_1_inprocess",
        "run_experiment_2_inprocess",
        "run_experiment_3_inprocess",
        "run_all_inprocess_experiments",
        "run_all_live_experiments",
    }.issubset(runner_funcs)


def test_experiment_1_data_plane_rate_limit_429_preserves_control_plane() -> None:
    """Exp 1: Flooding /ai-action hits HTTP 429 on Data Plane while Control Plane stays healthy."""
    settings = Settings(
        environment="test",
        gemini_api_key="chaos-exp1-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        data_plane_rate_limit_per_min=5,
        gcp_use_metadata_auth=False,
    )
    gateway = DualInferenceGateway(settings)
    install_fake_creation_llm(gateway)
    registry = InMemorySiteRegistry()
    telegram = TelegramNotifier(settings)
    site_service = SiteService(settings, registry, gateway, telegram)
    rag_service = RAGService(site_service)
    planner = PlannerService(settings, gateway, site_service)

    plan_resp = _drive(
        planner.plan_site(
            PlanSiteRequest(
                site_id="exp1-site",
                subdomain="exp1-site",
                site_title="Exp 1 Comparator",
                goal_prompt="Comparador System 1 para Chaos Test",
                preferred_theme=StyleTheme.TERMINAL,
                preferred_decision_provider=DecisionProvider.CALIBRATED_FALLBACK,
                sources=[],
            )
        )
    )
    _drive(
        site_service.build_site(
            BuildSiteRequest(blueprint=plan_resp.blueprint, publish_immediately=True)
        )
    )

    visitor_ip = "203.0.113.42"
    http_request = Request(
        {
            "type": "http",
            "method": "POST",
            "path": "/api/v1/sites/exp1-site/ai-action",
            "headers": [(b"x-forwarded-for", visitor_ip.encode("ascii"))],
            "client": (visitor_ip, 50000),
        }
    )

    succeeded = 0
    rate_limited = 0
    for idx in range(8):
        req = VisitorAIActionRequest(
            widget_id="system1-evaluator",
            locale=LocaleCode.ES,
            input_text=f"Flood item #{idx}: 32GB RAM RTX 4070",
        )
        try:
            res = _drive(
                execute_visitor_ai_action(
                    site_id="exp1-site",
                    body=req,
                    http_request=http_request,
                    gateway=gateway,
                    site_service=site_service,
                    rag_service=rag_service,
                )
            )
            assert res.output_tokens == 0
            succeeded += 1
        except RateLimitExceededError as exc:
            assert exc.status_code == 429
            rate_limited += 1

    assert succeeded == 5
    assert rate_limited == 3

    # Control Plane must remain completely unaffected
    admin_listing = _drive(site_service.list_sites())
    assert admin_listing.total == 1
    control_resp = _drive(
        gateway.evaluate_decision(
            DecisionEvaluationRequest(
                site_id="exp1-site",
                widget_id="admin-check",
                plane=InferencePlane.CONTROL_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text="Admin health verification during flood",
                questions=[
                    DecisionQuestionSpec(
                        question_id="admin_ok",
                        type=DecisionQuestionType.NOUL,
                        instructions="Confirm normal operation",
                    )
                ],
                use_cache=False,
            )
        )
    )
    assert control_resp.output_tokens == 0

    control_quota, data_quota = gateway.get_quota_snapshots()
    assert control_quota.rate_limited_requests == 0
    assert data_quota.rate_limited_requests == 3


def test_experiment_2_local_ai_blackout_opens_circuit_breaker_with_zero_5xx() -> None:
    """Exp 2: Local Ollama outage opens circuit at threshold=3 and fails over with 0 errors."""
    settings = Settings(
        environment="test",
        decision_circuit_breaker_threshold=3,
        data_plane_rate_limit_per_min=50,
        ollama_base_url="http://127.0.0.1:11434",
        ollama_default_model="gemma3:4b",
    )
    failing_ollama = _FailingOllamaClient()
    dec_gateway = DecisionGateway(settings, http_client=failing_ollama)  # type: ignore[arg-type]
    gateway = DualInferenceGateway(settings, decision_gateway=dec_gateway)

    for idx in range(5):
        resp = _drive(
            gateway.evaluate_decision(
                DecisionEvaluationRequest(
                    site_id="laptop-comparator",
                    widget_id="system1-evaluator",
                    plane=InferencePlane.DATA_PLANE,
                    provider=DecisionProvider.OLLAMA_LOCAL,
                    input_text=f"Laptop probe #{idx}: 32GB RAM and RTX 4070",
                    questions=[
                        DecisionQuestionSpec(
                            question_id="overall_fit",
                            type=DecisionQuestionType.SCORE,
                            instructions="Score hardware criteria",
                            score_criteria=[
                                "Weak / below baseline criteria",
                                "Medium / balanced trade-offs",
                                "Strong / exceeds baseline criteria",
                            ],
                        )
                    ],
                    fallback_providers=[DecisionProvider.CALIBRATED_FALLBACK],
                    use_cache=False,
                    client_ip="203.0.113.101",
                )
            )
        )
        assert resp.provider_used == DecisionProvider.CALIBRATED_FALLBACK
        assert resp.fallback_triggered is True
        assert resp.output_tokens == 0

    # Circuit opens after 3 failures, so requests #4 and #5 short-circuit without calling Ollama
    assert failing_ollama.calls == 3
    ollama_health = next(
        h for h in gateway.get_provider_health() if h.provider_id == "ollama_local"
    )
    assert ollama_health.circuit_open is True
    assert ollama_health.consecutive_failures == 3


def test_experiment_3_trigger_500_emits_controlled_fault_and_notifies_telegram() -> None:
    """Exp 3: trigger-500 returns HTTP 500 chaos_fault_injected and records Telegram alert."""
    settings = Settings(
        environment="test",
        telegram_bot_token="fake-bot-token-4c",
        telegram_chat_id="11223344",
    )
    spy_client = _SpyTelegramClient()
    notifier = TelegramNotifier(settings, http_client=spy_client)  # type: ignore[arg-type]

    with pytest.raises(HTTPException) as exc_info:
        _drive(
            trigger_chaos_500(
                body=ChaosTriggerRequest(reason="Chaos test 4C", notify_telegram=True),
                telegram_notifier=notifier,
            )
        )

    assert exc_info.value.status_code == 500
    assert isinstance(exc_info.value.detail, dict)
    assert exc_info.value.detail["error"] == "chaos_fault_injected"
    assert exc_info.value.detail["reason"] == "Chaos test 4C"

    assert len(spy_client.payloads) == 1
    sent_text = spy_client.payloads[0]["json"]["text"]
    assert "Chaos test 4C" in sent_text
    assert notifier.audit_log[-1]["event_type"] == "chaos_fault_500"
    assert notifier.audit_log[-1]["delivered"] is True


def test_chaos_run_experiments_inprocess_runner_passes_all_three() -> None:
    """Verify chaos/run_experiments.py passes all 3 PRD experiments deterministically."""
    if str(CHAOS_DIR) not in sys.path:
        sys.path.insert(0, str(CHAOS_DIR))
    import run_experiments

    report = run_experiments.run_all_inprocess_experiments()
    assert report["mode"] == "inprocess"
    assert report["all_passed"] is True
    assert report["experiment_1_plane_isolation_and_429"]["passed"] is True
    assert report["experiment_2_local_ai_circuit_breaker"]["passed"] is True
    assert report["experiment_3_chaos_500_telegram_alert"]["passed"] is True
