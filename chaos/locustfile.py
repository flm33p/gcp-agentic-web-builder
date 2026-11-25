"""Locust Chaos Engineering & Load Testing suite for AI Web & Portfolio Engine.

Implements the 3 Chaos Engineering experiments defined in docs/PRD_MASTER.md:
1. Experiment 1 — Data Plane Flood & Control Plane Isolation (HTTP 429 on public /ai-action
   while /api/v1/admin/sites maintains normal 200 OK latency).
2. Experiment 2 — Local AI Blackout & Circuit Breaker Failover (ollama_local outage opens
   circuit breaker after threshold=3 and fails over seamlessly with 0 HTTP 5xx to visitors).
3. Experiment 3 — Controlled 500 Injection & Real-Time Telegram Alert (/api/v1/admin/chaos/trigger-500).
"""

from __future__ import annotations

import logging
import os
import uuid
from typing import Any

import httpx
from locust import HttpUser, between, events, task

logger = logging.getLogger("chaos.locust")

CHAOS_TARGET_HOST = os.getenv("CHAOS_TARGET_HOST", "http://localhost:8080").rstrip("/")
CHAOS_SITE_ID = os.getenv("CHAOS_SITE_ID", "laptop-comparator")
ADMIN_OIDC_TOKEN = os.getenv("ADMIN_OIDC_TOKEN", "").strip()
CHAOS_ENABLE_EXP3_500 = os.getenv("CHAOS_ENABLE_EXP3_500", "true").strip().lower() in {
    "1",
    "true",
    "yes",
}


def _admin_headers() -> dict[str, str]:
    headers = {"Content-Type": "application/json"}
    if ADMIN_OIDC_TOKEN:
        headers["Authorization"] = f"Bearer {ADMIN_OIDC_TOKEN}"
    return headers


@events.test_start.add_listener
def bootstrap_chaos_target_site(environment: Any, **_kwargs: Any) -> None:
    """Ensure the target site and System 1 widget exist before starting load generation."""
    base_url = (getattr(environment, "host", None) or CHAOS_TARGET_HOST).rstrip("/")
    plan_payload = {
        "site_id": CHAOS_SITE_ID,
        "subdomain": CHAOS_SITE_ID,
        "site_title": "Chaos Target Laptop Comparator",
        "goal_prompt": (
            "Comparador tecnico de portatiles con semaforo System 1 "
            "(Gemini Decisions / Clef / Jev) y evaluacion de hardware."
        ),
        "preferred_theme": "terminal",
        "preferred_decision_provider": "gemini_decisions",
        "sources": [
            {
                "source_id": "chaos-rubric",
                "source_type": "raw_text",
                "uri_or_ref": (
                    "Hardware evaluation rubric: GPU RTX >= 4060, RAM >= 16GB, "
                    "NVMe SSD, and battery autonomy >= 8h."
                ),
                "title": "Chaos Laptop Rubric",
            }
        ],
    }

    try:
        with httpx.Client(timeout=10.0, trust_env=False) as client:
            plan_resp = client.post(
                f"{base_url}/api/v1/admin/sites/plan",
                headers=_admin_headers(),
                json=plan_payload,
            )
            if plan_resp.status_code >= 400:
                logger.warning(
                    "Chaos bootstrap /plan returned %s: %s",
                    plan_resp.status_code,
                    plan_resp.text,
                )
                return

            blueprint = plan_resp.json().get("blueprint")
            if not isinstance(blueprint, dict):
                logger.warning("Chaos bootstrap /plan response missing blueprint object.")
                return

            build_resp = client.post(
                f"{base_url}/api/v1/admin/sites/build",
                headers=_admin_headers(),
                json={"blueprint": blueprint, "publish_immediately": True},
            )
            if build_resp.status_code >= 400:
                logger.warning(
                    "Chaos bootstrap /build returned %s: %s",
                    build_resp.status_code,
                    build_resp.text,
                )
            else:
                logger.info("Chaos bootstrap ensured site '%s' is published.", CHAOS_SITE_ID)
    except httpx.HTTPError as exc:
        logger.warning("Chaos bootstrap skipped (target unreachable at %s): %s", base_url, exc)


class Experiment1DataPlaneFloodUser(HttpUser):
    """Simulates a public visitor burst hitting Data Plane AI actions to verify HTTP 429 cutoff."""

    host = CHAOS_TARGET_HOST
    weight = 8
    wait_time = between(0.01, 0.05)

    @task
    def flood_visitor_ai_action(self) -> None:
        """Attack POST /api/v1/sites/{site_id}/ai-action from a shared public visitor IP."""
        payload = {
            "widget_id": "system1-evaluator",
            "locale": "es",
            "input_text": (
                f"Chaos flood probe {uuid.uuid4().hex[:8]}: "
                "RTX 4070 8GB, 32GB DDR5, 1TB NVMe, 10h battery"
            ),
        }
        headers = {
            "Content-Type": "application/json",
            "X-Forwarded-For": "203.0.113.99",
        }
        with self.client.post(
            f"/api/v1/sites/{CHAOS_SITE_ID}/ai-action",
            json=payload,
            headers=headers,
            name="/api/v1/sites/[site_id]/ai-action [Exp1 Data Plane]",
            catch_response=True,
        ) as resp:
            if resp.status_code == 200:
                resp.success()
            elif resp.status_code == 429:
                # Expected Data Plane rate-limiting defense under flood traffic
                resp.success()
            else:
                resp.failure(
                    f"Unexpected Data Plane status {resp.status_code}: {resp.text[:200]}"
                )


class Experiment1ControlPlaneAdminUser(HttpUser):
    """Verifies Control Plane Admin endpoints stay responsive without 429 during Data Plane floods."""

    host = CHAOS_TARGET_HOST
    weight = 2
    wait_time = between(0.2, 0.5)

    @task(3)
    def list_admin_sites(self) -> None:
        """Poll GET /api/v1/admin/sites ensuring Control Plane isolation."""
        with self.client.get(
            "/api/v1/admin/sites",
            headers=_admin_headers(),
            name="/api/v1/admin/sites [Exp1 Control Plane]",
            catch_response=True,
        ) as resp:
            if resp.status_code == 200:
                resp.success()
            else:
                resp.failure(
                    f"Control Plane degraded ({resp.status_code}): {resp.text[:200]}"
                )

    @task(1)
    def check_health(self) -> None:
        """Inspect /health quotas and circuit breaker telemetry."""
        with self.client.get(
            "/health",
            name="/health [Exp1 Telemetry]",
            catch_response=True,
        ) as resp:
            if resp.status_code == 200 and "control_plane_quota" in resp.text:
                resp.success()
            else:
                resp.failure(f"Health endpoint degraded ({resp.status_code})")


class Experiment2LocalAiBlackoutUser(HttpUser):
    """Simulates local Ollama blackout and validates Circuit Breaker failover without HTTP 5xx."""

    host = CHAOS_TARGET_HOST
    weight = 3
    wait_time = between(0.1, 0.3)

    @task
    def evaluate_with_local_ai_failover(self) -> None:
        """Call System 1 with ollama_local primary and calibrated_fallback safety net."""
        payload = {
            "site_id": CHAOS_SITE_ID,
            "widget_id": "system1-evaluator",
            "plane": "data_plane",
            "provider": "ollama_local",
            "input_text": (
                f"Failover probe {uuid.uuid4().hex[:8]}: "
                "Strong GPU and 32GB RAM exceeding baseline criteria."
            ),
            "questions": [
                {
                    "question_id": "overall_fit",
                    "type": "score",
                    "instructions": "Evaluate laptop hardware against engineering rubric.",
                    "score_criteria": [
                        "Weak / below baseline criteria",
                        "Medium / balanced trade-offs",
                        "Strong / exceeds baseline criteria",
                    ],
                }
            ],
            "fallback_providers": ["calibrated_fallback"],
            "use_cache": False,
        }
        headers = {
            "Content-Type": "application/json",
            "X-Forwarded-For": "203.0.113.101",
        }
        with self.client.post(
            "/api/v1/gateways/decision",
            json=payload,
            headers=headers,
            name="/api/v1/gateways/decision [Exp2 Local AI Failover]",
            catch_response=True,
        ) as resp:
            if resp.status_code == 429:
                resp.success()
                return
            if resp.status_code != 200:
                resp.failure(
                    f"Visitor received error {resp.status_code} during failover: {resp.text[:200]}"
                )
                return

            body = resp.json()
            if body.get("output_tokens") != 0:
                resp.failure(f"Expected 0 output tokens, got {body.get('output_tokens')}")
            elif (
                body.get("provider_used") == "calibrated_fallback"
                and not body.get("fallback_triggered")
            ):
                resp.failure("Failover to calibrated_fallback did not mark fallback_triggered=true")
            else:
                resp.success()


class Experiment3TelegramChaos500User(HttpUser):
    """Triggers a controlled HTTP 500 fault to test Cloud Monitoring and Telegram alerting."""

    host = CHAOS_TARGET_HOST
    weight = 1
    fixed_count = 1
    wait_time = between(2.0, 4.0)

    @task
    def trigger_controlled_500(self) -> None:
        """Invoke POST /api/v1/admin/chaos/trigger-500 once per test run."""
        if not CHAOS_ENABLE_EXP3_500:
            self.stop(force=True)
            return

        with self.client.post(
            "/api/v1/admin/chaos/trigger-500",
            headers=_admin_headers(),
            json={
                "reason": "Locust Experiment 3: Controlled 500 fault injection",
                "notify_telegram": True,
            },
            name="/api/v1/admin/chaos/trigger-500 [Exp3 Telegram Alert]",
            catch_response=True,
        ) as resp:
            if resp.status_code == 500 and "chaos_fault_injected" in resp.text:
                resp.success()
            else:
                resp.failure(
                    f"Expected controlled HTTP 500 chaos_fault_injected, got {resp.status_code}"
                )
        self.stop(force=True)
