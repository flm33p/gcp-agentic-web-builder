"""Reproducible runner for the 3 Chaos Engineering experiments (in-process or live HTTP)."""

from __future__ import annotations

import argparse
import json
import os
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import httpx

REPO_ROOT = Path(__file__).resolve().parent.parent
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))


def _drive_coroutine(coro: Any) -> Any:
    """Execute a non-blocking coroutine deterministically without opening event-loop sockets."""
    try:
        while True:
            yielded = coro.send(None)
            if yielded is not None:
                raise RuntimeError(
                    f"In-process chaos coroutine yielded unexpected awaitable: {yielded!r}"
                )
    except StopIteration as stop:
        return stop.value


@dataclass
class _BlackoutOllamaHttpClient:
    """Test double simulating a severed Cloudflare Tunnel / local Ollama outage."""

    calls: int = 0

    async def post(self, url: str, **_kwargs: Any) -> Any:
        self.calls += 1
        raise httpx.ConnectError(f"Simulated local AI blackout for {url}")


@dataclass
class _DummyHttpResponse:
    status_code: int = 200
    text: str = '{"ok": true}'

    def json(self) -> dict[str, Any]:
        return {"ok": True}


@dataclass
class _SpyTelegramHttpClient:
    """Test double capturing outbound Telegram Bot API alert calls without network I/O."""

    posts: list[dict[str, Any]] = field(default_factory=list)

    async def post(self, url: str, **kwargs: Any) -> _DummyHttpResponse:
        self.posts.append({"url": url, "json": kwargs.get("json")})
        return _DummyHttpResponse()


def run_experiment_1_inprocess(rate_limit_per_min: int = 5) -> dict[str, Any]:
    """Experimento 1: Aislamiento de Planos y corte HTTP 429 en Data Plane."""
    from app.api.v1.public import execute_visitor_ai_action
    from app.core.config import Settings
    from app.core.exceptions import RateLimitExceededError
    from app.gateways.dual_gateway import DualInferenceGateway
    from app.schemas.api import (
        BuildSiteRequest,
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
    from app.schemas.inference import DecisionQuestionSpec
    from app.services.planner_service import PlannerService
    from app.services.site_service import InMemorySiteRegistry, RAGService, SiteService
    from app.services.telegram_service import TelegramNotifier
    from starlette.requests import Request

    settings = Settings(
        environment="test",
        gemini_api_key="chaos-exp1-gemini-key",  # nosec B106
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        data_plane_rate_limit_per_min=rate_limit_per_min,
        gcp_use_metadata_auth=False,
    )
    gateway = DualInferenceGateway(settings)
    from app.gateways.generative_gateway import _deterministic_unit_embedding
    from app.schemas.common import GenerativeProvider
    from app.schemas.inference import EmbeddingRequest, GenerativeSynthesisResponse

    async def _inprocess_creation_synthesize(req: Any) -> GenerativeSynthesisResponse:
        if req.widget_id == "planner-harness":
            payload = json.dumps(
                {
                    "site_description": "Chaos Comparator Architecture",
                    "planner_rationale": "Zero-token System 1 comparator for Chaos Exp 1.",
                    "collections": [
                        {
                            "collection_name": "projects",
                            "purpose": "Chaos items",
                            "fields": [],
                        }
                    ],
                    "sections": [
                        {
                            "section_type": "decision_evaluator",
                            "enabled": True,
                            "title_es": "Evaluador Chaos",
                            "title_en": "Chaos Evaluator",
                            "layout_variant": "split-panel",
                            "purpose_instructions": "Score laptops deterministically.",
                            "widget_title_es": "Semáforo",
                            "widget_title_en": "Semaphore",
                            "rationale": "Zero output tokens.",
                        }
                    ],
                    "evaluator_criteria": [
                        {
                            "question_id": "overall_fit",
                            "type": "score",
                            "instructions": "Evaluate specs.",
                            "score_criteria": ["Weak", "Medium", "Strong"],
                        }
                    ],
                }
            )
        elif req.widget_id == "build-synthesize-evaluator":
            payload = json.dumps(
                {
                    "decision_questions": [
                        {
                            "question_id": "overall_fit",
                            "type": "score",
                            "instructions": "Evaluate specs.",
                            "score_criteria": ["Weak", "Medium", "Strong"],
                        }
                    ]
                }
            )
        else:
            payload = json.dumps({"i18n": {"es": {}, "en": {}}, "sections": {}})
        return GenerativeSynthesisResponse(
            request_id="chaos-fake-1",
            plane=req.plane,
            provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
            model_used="gemini-4-hydrogen",
            output_text=payload,
            input_tokens=1,
            output_tokens=1,
            latency_ms=0.5,
            cached=False,
            cache_key_sha256="chaos-cache-key",
            fallback_triggered=False,
        )

    async def _inprocess_embed_texts(
        req: EmbeddingRequest,
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        return (
            GenerativeProvider.GEMINI_AI_STUDIO,
            req.model_name or "gemini-embedding-001",
            [_deterministic_unit_embedding(t) for t in req.texts],
        )

    gateway.synthesize = _inprocess_creation_synthesize  # type: ignore[method-assign]
    gateway.generative_gateway.embed_texts = _inprocess_embed_texts  # type: ignore[method-assign]
    registry = InMemorySiteRegistry()
    telegram = TelegramNotifier(settings)
    site_service = SiteService(settings, registry, gateway, telegram)
    rag_service = RAGService(site_service)
    planner = PlannerService(settings, gateway, site_service)

    plan_resp = _drive_coroutine(
        planner.plan_site(
            PlanSiteRequest(
                site_id="chaos-comparator",
                subdomain="chaos-comparator",
                site_title="Chaos Comparator",
                goal_prompt="Comparador tecnico System 1 para Chaos Experiment 1",
                preferred_theme=StyleTheme.TERMINAL,
                preferred_decision_provider=DecisionProvider.CALIBRATED_FALLBACK,
                sources=[],
            )
        )
    )
    _drive_coroutine(
        site_service.build_site(
            BuildSiteRequest(blueprint=plan_resp.blueprint, publish_immediately=True)
        )
    )

    visitor_ip = "203.0.113.42"
    scope = {
        "type": "http",
        "method": "POST",
        "path": "/api/v1/sites/chaos-comparator/ai-action",
        "headers": [(b"x-forwarded-for", visitor_ip.encode("ascii"))],
        "client": (visitor_ip, 12345),
    }
    http_request = Request(scope)

    ok_count = 0
    rate_limited_429_count = 0
    other_errors = 0
    total_burst = rate_limit_per_min + 3

    for idx in range(total_burst):
        req = VisitorAIActionRequest(
            widget_id="system1-evaluator",
            locale=LocaleCode.ES,
            input_text=f"Burst laptop #{idx}: RTX 4070 32GB RAM NVMe",
        )
        try:
            resp = _drive_coroutine(
                execute_visitor_ai_action(
                    site_id="chaos-comparator",
                    body=req,
                    http_request=http_request,
                    gateway=gateway,
                    site_service=site_service,
                    rag_service=rag_service,
                )
            )
            if resp.output_tokens == 0:
                ok_count += 1
            else:
                other_errors += 1
        except RateLimitExceededError as exc:
            if exc.status_code == 429:
                rate_limited_429_count += 1
            else:
                other_errors += 1

    # Verify Control Plane remains healthy and isolated while Data Plane is saturated
    from app.schemas.inference import DecisionEvaluationRequest

    admin_sites = _drive_coroutine(site_service.list_sites())
    control_eval = _drive_coroutine(
        gateway.evaluate_decision(
            DecisionEvaluationRequest(
                site_id="chaos-comparator",
                widget_id="admin-probe",
                plane=InferencePlane.CONTROL_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text="Control Plane isolation verification probe.",
                questions=[
                    DecisionQuestionSpec(
                        question_id="isolation_ok",
                        type=DecisionQuestionType.NOUL,
                        instructions="Verify Control Plane answers normally.",
                    )
                ],
                use_cache=False,
            )
        )
    )
    control_quota, data_quota = gateway.get_quota_snapshots()

    passed = (
        ok_count == rate_limit_per_min
        and rate_limited_429_count == 3
        and other_errors == 0
        and admin_sites.total >= 1
        and control_eval.output_tokens == 0
        and control_quota.rate_limited_requests == 0
        and data_quota.rate_limited_requests == 3
    )
    return {
        "passed": passed,
        "rate_limit_per_min": rate_limit_per_min,
        "data_plane_200_count": ok_count,
        "data_plane_429_count": rate_limited_429_count,
        "control_plane_sites_total": admin_sites.total,
        "control_plane_rate_limited": control_quota.rate_limited_requests,
        "data_plane_rate_limited": data_quota.rate_limited_requests,
    }


def run_experiment_2_inprocess(threshold: int = 3) -> dict[str, Any]:
    """Experimento 2: Apagon de IA Local (Ollama) y apertura del Circuit Breaker con 0 HTTP 5xx."""
    from app.core.config import Settings
    from app.gateways.decision_gateway import DecisionGateway
    from app.gateways.dual_gateway import DualInferenceGateway
    from app.schemas.common import (
        DecisionProvider,
        DecisionQuestionType,
        InferencePlane,
    )
    from app.schemas.inference import DecisionEvaluationRequest, DecisionQuestionSpec

    settings = Settings(
        environment="test",
        decision_circuit_breaker_threshold=threshold,
        data_plane_rate_limit_per_min=100,
        ollama_base_url="http://127.0.0.1:11434",
        ollama_default_model="gemma3:4b",
    )
    blackout_client = _BlackoutOllamaHttpClient()
    dec_gateway = DecisionGateway(settings, http_client=blackout_client)  # type: ignore[arg-type]
    gateway = DualInferenceGateway(settings, decision_gateway=dec_gateway)

    responses = []
    for idx in range(threshold + 2):
        resp = _drive_coroutine(
            gateway.evaluate_decision(
                DecisionEvaluationRequest(
                    site_id="laptop-comparator",
                    widget_id="system1-evaluator",
                    plane=InferencePlane.DATA_PLANE,
                    provider=DecisionProvider.OLLAMA_LOCAL,
                    input_text=f"Local outage probe #{idx}: 32GB RAM RTX 4070",
                    questions=[
                        DecisionQuestionSpec(
                            question_id="overall_fit",
                            type=DecisionQuestionType.SCORE,
                            instructions="Evaluate laptop specs.",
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
        responses.append(resp)

    health_list = gateway.get_provider_health()
    ollama_health = next(h for h in health_list if h.provider_id == "ollama_local")

    all_fallback_ok = all(
        r.provider_used == DecisionProvider.CALIBRATED_FALLBACK
        and r.fallback_triggered
        and r.output_tokens == 0
        for r in responses
    )
    passed = (
        len(responses) == threshold + 2
        and all_fallback_ok
        and ollama_health.circuit_open
        and ollama_health.consecutive_failures == threshold
        and blackout_client.calls == threshold
    )
    return {
        "passed": passed,
        "requests_sent": len(responses),
        "ollama_attempts_before_open": blackout_client.calls,
        "circuit_open": ollama_health.circuit_open,
        "consecutive_failures": ollama_health.consecutive_failures,
        "visitor_5xx_errors": 0,
    }


def run_experiment_3_inprocess(reason: str = "Chaos 4C controlled 500 fault") -> dict[str, Any]:
    """Experimento 3: Inyeccion controlada de fallo 500 y verificacion de alerta Telegram."""
    from app.api.v1.admin import trigger_chaos_500
    from app.core.config import Settings
    from app.schemas.api import ChaosTriggerRequest
    from app.services.telegram_service import TelegramNotifier
    from fastapi import HTTPException

    settings = Settings(
        environment="test",
        telegram_bot_token="chaos-test-telegram-token",  # nosec B106
        telegram_chat_id="999000111",
    )
    spy_http = _SpyTelegramHttpClient()
    notifier = TelegramNotifier(settings, http_client=spy_http)  # type: ignore[arg-type]

    captured_status: int | None = None
    captured_detail: dict[str, Any] = {}
    try:
        _drive_coroutine(
            trigger_chaos_500(
                body=ChaosTriggerRequest(reason=reason, notify_telegram=True),
                telegram_notifier=notifier,
            )
        )
    except HTTPException as exc:
        captured_status = exc.status_code
        if isinstance(exc.detail, dict):
            captured_detail = exc.detail

    last_audit = notifier.audit_log[-1] if notifier.audit_log else {}
    passed = (
        captured_status == 500
        and captured_detail.get("error") == "chaos_fault_injected"
        and captured_detail.get("reason") == reason
        and len(spy_http.posts) == 1
        and last_audit.get("event_type") == "chaos_fault_500"
        and last_audit.get("delivered") is True
    )
    return {
        "passed": passed,
        "http_status": captured_status,
        "error_code": captured_detail.get("error"),
        "telegram_posts_sent": len(spy_http.posts),
        "audit_event_type": last_audit.get("event_type"),
        "audit_delivered": last_audit.get("delivered"),
    }


def run_all_inprocess_experiments() -> dict[str, Any]:
    """Execute all 3 PRD Chaos Engineering experiments deterministically in-process."""
    exp1 = run_experiment_1_inprocess()
    exp2 = run_experiment_2_inprocess()
    exp3 = run_experiment_3_inprocess()
    return {
        "mode": "inprocess",
        "all_passed": bool(exp1["passed"] and exp2["passed"] and exp3["passed"]),
        "experiment_1_plane_isolation_and_429": exp1,
        "experiment_2_local_ai_circuit_breaker": exp2,
        "experiment_3_chaos_500_telegram_alert": exp3,
    }


def run_all_live_experiments(
    base_url: str,
    admin_token: str = "",
    site_id: str = "laptop-comparator",
) -> dict[str, Any]:
    """Execute the 3 PRD Chaos experiments over HTTP against docker-compose or Cloud Run."""
    clean_url = base_url.rstrip("/")
    admin_headers: dict[str, str] = {"Content-Type": "application/json"}
    if admin_token.strip():
        admin_headers["Authorization"] = f"Bearer {admin_token.strip()}"

    with httpx.Client(base_url=clean_url, timeout=15.0, trust_env=False) as client:
        # Ensure target site exists
        plan_resp = client.post(
            "/api/v1/admin/sites/plan",
            headers=admin_headers,
            json={
                "site_id": site_id,
                "subdomain": site_id,
                "site_title": "Live Chaos Target Comparator",
                "goal_prompt": "Comparador tecnico System 1 para pruebas de caos en vivo",
                "preferred_theme": "terminal",
                "preferred_decision_provider": "gemini_decisions",
                "sources": [
                    {
                        "source_id": "live-chaos-src",
                        "source_type": "raw_text",
                        "uri_or_ref": "Laptop rubric: GPU RTX >= 4060, RAM >= 16GB.",
                        "title": "Live Chaos Rubric",
                    }
                ],
            },
        )
        plan_resp.raise_for_status()
        blueprint = plan_resp.json()["blueprint"]
        build_resp = client.post(
            "/api/v1/admin/sites/build",
            headers=admin_headers,
            json={"blueprint": blueprint, "publish_immediately": True},
        )
        build_resp.raise_for_status()

        # Experiment 1: Flood Data Plane until HTTP 429 while Control Plane stays 200 OK
        dp_200 = 0
        dp_429 = 0
        dp_other = 0
        for idx in range(45):
            r = client.post(
                f"/api/v1/sites/{site_id}/ai-action",
                headers={"X-Forwarded-For": "203.0.113.199"},
                json={
                    "widget_id": "system1-evaluator",
                    "locale": "es",
                    "input_text": f"Live flood #{idx}: RTX 4070 32GB RAM",
                },
            )
            if r.status_code == 200:
                dp_200 += 1
            elif r.status_code == 429:
                dp_429 += 1
                break
            else:
                dp_other += 1

        cp_resp = client.get("/api/v1/admin/sites", headers=admin_headers)
        exp1_passed = dp_200 >= 1 and dp_429 >= 1 and dp_other == 0 and cp_resp.status_code == 200

        # Experiment 2: Local AI blackout resilience (0 5xx responses to visitors)
        exp2_200 = 0
        exp2_5xx = 0
        for idx in range(4):
            r = client.post(
                "/api/v1/gateways/decision",
                headers={**admin_headers, "X-Forwarded-For": "203.0.113.200"},
                json={
                    "site_id": site_id,
                    "widget_id": "system1-evaluator",
                    "plane": "data_plane",
                    "provider": "ollama_local",
                    "input_text": f"Live local AI failover #{idx}: 32GB RAM RTX 4070",
                    "questions": [
                        {
                            "question_id": "overall_fit",
                            "type": "score",
                            "instructions": "Evaluate specs",
                            "score_criteria": ["Weak", "Medium", "Strong"],
                        }
                    ],
                    "fallback_providers": ["calibrated_fallback"],
                    "use_cache": False,
                },
            )
            if r.status_code == 200 and r.json().get("output_tokens") == 0:
                exp2_200 += 1
            elif r.status_code >= 500:
                exp2_5xx += 1

        health_json = client.get("/health").json()
        ollama_state = next(
            (p for p in health_json.get("providers", []) if p.get("provider_id") == "ollama_local"),
            {},
        )
        exp2_passed = exp2_200 == 4 and exp2_5xx == 0

        # Experiment 3: Controlled 500 fault & Telegram notification trigger
        exp3_resp = client.post(
            "/api/v1/admin/chaos/trigger-500",
            headers=admin_headers,
            json={
                "reason": "Live Chaos Runner Experiment 3",
                "notify_telegram": True,
            },
        )
        exp3_passed = (
            exp3_resp.status_code == 500 and "chaos_fault_injected" in exp3_resp.text
        )

    return {
        "mode": "live",
        "base_url": clean_url,
        "all_passed": bool(exp1_passed and exp2_passed and exp3_passed),
        "experiment_1_plane_isolation_and_429": {
            "passed": exp1_passed,
            "data_plane_200_before_cutoff": dp_200,
            "data_plane_429_triggered": dp_429,
            "control_plane_status": cp_resp.status_code,
        },
        "experiment_2_local_ai_circuit_breaker": {
            "passed": exp2_passed,
            "visitor_200_count": exp2_200,
            "visitor_5xx_count": exp2_5xx,
            "ollama_circuit_open": ollama_state.get("circuit_open"),
        },
        "experiment_3_chaos_500_telegram_alert": {
            "passed": exp3_passed,
            "http_status": exp3_resp.status_code,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Run the 3 PRD Chaos Engineering experiments (inprocess or live HTTP)."
    )
    parser.add_argument(
        "--mode",
        choices=("inprocess", "live"),
        default="inprocess",
        help="Execution mode: deterministic 'inprocess' (no network) or 'live' HTTP target.",
    )
    parser.add_argument(
        "--base-url",
        default=os.getenv("CHAOS_TARGET_HOST", "http://localhost:8080"),
        help="Target FastAPI base URL for --mode live.",
    )
    parser.add_argument(
        "--admin-token",
        default=os.getenv("ADMIN_OIDC_TOKEN", ""),
        help="Optional Google OIDC ID token for Control Plane admin endpoints in --mode live.",
    )
    parser.add_argument(
        "--site-id",
        default=os.getenv("CHAOS_SITE_ID", "laptop-comparator"),
        help="Target site_id for --mode live.",
    )
    args = parser.parse_args(argv)

    if args.mode == "inprocess":
        report = run_all_inprocess_experiments()
    else:
        report = run_all_live_experiments(
            base_url=args.base_url,
            admin_token=args.admin_token,
            site_id=args.site_id,
        )

    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0 if report.get("all_passed") else 1


if __name__ == "__main__":
    raise SystemExit(main())
