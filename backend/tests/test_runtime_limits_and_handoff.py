"""Tests for configurable runtime token/time limits, max_output_tokens override, and SSE slice auto-resume handoff."""

from __future__ import annotations

import json
from datetime import UTC, datetime
from typing import Any

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas.api import HarnessExecuteRequest
from app.schemas.blueprint import HarnessBudgetLimits, SiteBlueprint
from app.schemas.common import (
    DecisionProvider,
    GenerativeProvider,
    HarnessEventKind,
    HarnessRunStatus,
    InferencePlane,
    StyleTheme,
)
from app.schemas.inference import GenerativeSynthesisRequest, GenerativeSynthesisResponse
from app.services.harness_service import HarnessService
from app.services.site_service import InMemorySiteRegistry, SiteService
from app.services.telegram_service import TelegramNotifier


def test_admin_settings_persists_runtime_limits_and_updates_live_settings() -> None:
    """PUT /api/v1/admin/settings persists token/time limits and updates live Settings singleton."""
    settings = Settings(
        secret_vault_key="unit-test-master-vault-key-32bytes!",
    )
    app = create_app(settings)

    with TestClient(app) as client:
        init_res = client.get("/api/v1/admin/settings")
        assert init_res.status_code == 200
        init_body = init_res.json()["settings"]
        assert init_body["harness_max_total_tokens"] == 120000
        assert init_body["harness_max_duration_seconds"] == 600
        assert init_body["harness_stream_slice_max_seconds"] == 480
        assert init_body["harness_max_output_tokens"] is None

        updated_payload = dict(init_body)
        updated_payload.update(
            {
                "harness_max_total_tokens": 500000,
                "harness_max_output_tokens": 32768,
                "harness_max_duration_seconds": 1800,
                "harness_stream_slice_max_seconds": 600,
                "harness_max_repair_attempts": 3,
                "request_timeout_seconds": 120.0,
                "control_plane_stream_inactivity_timeout_seconds": 300.0,
            }
        )
        put_res = client.put("/api/v1/admin/settings", json=updated_payload)
        assert put_res.status_code == 200
        saved = put_res.json()["settings"]
        assert saved["harness_max_total_tokens"] == 500000
        assert saved["harness_max_output_tokens"] == 32768
        assert saved["harness_max_duration_seconds"] == 1800
        assert saved["harness_stream_slice_max_seconds"] == 600
        assert saved["harness_max_repair_attempts"] == 3
        assert saved["request_timeout_seconds"] == 120.0
        assert saved["control_plane_stream_inactivity_timeout_seconds"] == 300.0

        # Live Settings object reflects updates immediately without restart
        live: Settings = app.state.settings
        assert live.harness_default_max_total_tokens == 500000
        assert live.harness_max_output_tokens == 32768
        assert live.harness_default_max_duration_seconds == 1800
        assert live.harness_stream_slice_max_seconds == 600
        assert live.harness_default_max_repair_attempts == 3
        assert live.request_timeout_seconds == 120.0
        assert live.control_plane_stream_inactivity_timeout_seconds == 300.0

        # Clearing harness_max_output_tokens to null (Auto) works cleanly
        updated_payload["harness_max_output_tokens"] = None
        put_auto = client.put("/api/v1/admin/settings", json=updated_payload)
        assert put_auto.status_code == 200
        assert put_auto.json()["settings"]["harness_max_output_tokens"] is None
        assert app.state.settings.harness_max_output_tokens is None

        get_res = client.get("/api/v1/admin/settings")
        assert get_res.status_code == 200
        assert get_res.json()["settings"]["harness_max_total_tokens"] == 500000
        assert get_res.json()["settings"]["harness_max_output_tokens"] is None


class _RecordingCreationGateway(DualInferenceGateway):
    """Test double recording max_output_tokens passed by HarnessService."""

    def __init__(self, settings: Settings) -> None:
        super().__init__(settings)
        self.max_output_tokens_seen: list[int] = []

    async def synthesize_stream(
        self,
        request: GenerativeSynthesisRequest,
        *,
        on_progress: Any = None,
    ) -> GenerativeSynthesisResponse:
        return await self.synthesize(request)

    async def synthesize(
        self, request: GenerativeSynthesisRequest
    ) -> GenerativeSynthesisResponse:
        self.max_output_tokens_seen.append(request.max_output_tokens)
        payload = {
            "site_description": "Demo",
            "hero_headline_es": "Hola",
            "hero_headline_en": "Hi",
            "hero_subtitle_es": "Sub",
            "hero_subtitle_en": "Sub",
            "design_direction": "bento",
            "key_facts": ["F1"],
            "i18n": {
                "es": {
                    "site_title": "Demo",
                    "hero_headline": "Hola",
                    "hero_subtitle": "Sub",
                    "meta_description": "Demo",
                },
                "en": {
                    "site_title": "Demo",
                    "hero_headline": "Hi",
                    "hero_subtitle": "Sub",
                    "meta_description": "Demo",
                },
            },
            "blocks": [
                {
                    "block_id": "hero",
                    "kind": "free_html",
                    "source_section_id": None,
                    "html_i18n": {
                        "es": "<section>Hola</section>",
                        "en": "<section>Hi</section>",
                    },
                    "scoped_css": "",
                }
            ],
        }
        return GenerativeSynthesisResponse(
            request_id=f"req-{len(self.max_output_tokens_seen)}",
            plane=InferencePlane.CONTROL_PLANE,
            provider_used=request.provider or GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_used=request.model_name or "qwen3-local",
            output_text=json.dumps(payload),
            input_tokens=100,
            output_tokens=150,
            latency_ms=10.0,
            cache_key_sha256="test-sha",
        )


def _make_test_harness(
    *,
    harness_max_output_tokens: int | None = None,
) -> tuple[HarnessService, _RecordingCreationGateway, InMemorySiteRegistry]:
    settings = Settings(
        creation_default_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        creation_default_model="qwen3-local",
        byok_api_key="local-key",
        byok_openai_base_url="http://127.0.0.1:8081/v1/chat/completions",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        rag_default_model="qwen3-local",
        harness_max_output_tokens=harness_max_output_tokens,
    )
    registry = InMemorySiteRegistry()
    gateway = _RecordingCreationGateway(settings)
    site_service = SiteService(
        settings=settings,
        registry=registry,
        gateway=gateway,
        telegram=TelegramNotifier(settings),
    )
    harness = HarnessService(
        settings=settings,
        gateway=gateway,
        site_service=site_service,
        heartbeat_interval_seconds=15.0,
    )
    return harness, gateway, registry


def _make_blueprint(limits: HarnessBudgetLimits) -> SiteBlueprint:
    now = datetime.now(UTC)
    return SiteBlueprint(
        blueprint_id="bp-limits-1",
        site_id="limits-demo",
        subdomain="limits-demo",
        site_title="Limits Demo",
        general_instructions="Sitio de prueba de límites.",
        recommended_theme=StyleTheme.BENTO,
        harness_limits=limits,
        created_at=now,
        updated_at=now,
    )


async def _collect_sse_events(
    harness: HarnessService, req: HarnessExecuteRequest
) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = []
    async for frame in harness.execute_stream(req):
        for line in frame.splitlines():
            if line.startswith("data: "):
                events.append(json.loads(line[6:]))
    return events


@pytest.mark.asyncio
async def test_harness_max_output_tokens_overrides_from_blueprint_and_settings() -> None:
    """Both HarnessBudgetLimits.max_output_tokens_per_call and Settings.harness_max_output_tokens override per-call tokens."""
    harness_bp, gw_bp, _ = _make_test_harness(harness_max_output_tokens=16384)
    bp_override = _make_blueprint(
        HarnessBudgetLimits(
            max_steps=12,
            max_duration_seconds=300,
            max_output_tokens_per_call=32768,
        )
    )
    events_bp = await _collect_sse_events(
        harness_bp, HarnessExecuteRequest(blueprint=bp_override)
    )
    assert any(e["kind"] == HarnessEventKind.RUN_COMPLETED.value for e in events_bp)
    assert gw_bp.max_output_tokens_seen
    assert all(tok == 32768 for tok in gw_bp.max_output_tokens_seen)

    # When blueprint leaves max_output_tokens_per_call=None, Settings.harness_max_output_tokens applies
    harness_cfg, gw_cfg, _ = _make_test_harness(harness_max_output_tokens=24576)
    bp_auto = _make_blueprint(
        HarnessBudgetLimits(
            max_steps=12,
            max_duration_seconds=300,
            max_output_tokens_per_call=None,
        )
    )
    events_cfg = await _collect_sse_events(
        harness_cfg, HarnessExecuteRequest(blueprint=bp_auto)
    )
    assert any(e["kind"] == HarnessEventKind.RUN_COMPLETED.value for e in events_cfg)
    assert gw_cfg.max_output_tokens_seen
    assert all(tok == 24576 for tok in gw_cfg.max_output_tokens_seen)


@pytest.mark.asyncio
async def test_harness_sse_slice_handoff_and_cumulative_duration_resume(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """When stream_slice_max_seconds elapses after a step, harness emits HANDOFF, resumes, and completes."""
    harness, _, registry = _make_test_harness()
    bp = _make_blueprint(
        HarnessBudgetLimits(
            max_steps=12,
            max_duration_seconds=600,
            stream_slice_max_seconds=60,
        )
    )

    # Simulate wall-clock time passing quickly during slice 1 so step 1 triggers handoff
    clock = {"now": 1000.0}

    def _fake_monotonic() -> float:
        clock["now"] += 35.0
        return clock["now"]

    monkeypatch.setattr("app.services.harness_service.time.monotonic", _fake_monotonic)

    events_slice1 = await _collect_sse_events(
        harness, HarnessExecuteRequest(blueprint=bp)
    )
    handoffs = [
        e for e in events_slice1 if e["kind"] == HarnessEventKind.HANDOFF.value
    ]
    assert len(handoffs) == 1
    assert not any(e["kind"] == HarnessEventKind.ERROR.value for e in events_slice1)
    assert not any(
        e["kind"] == HarnessEventKind.RUN_COMPLETED.value for e in events_slice1
    )

    handoff_details = handoffs[0]["details"]
    run_id_1 = handoff_details["resume_from_run_id"]
    resume_step = handoff_details["resume_from_step"]
    assert handoff_details["auto_resume"] is True
    assert resume_step >= 2

    rec_1 = registry.runs[run_id_1]
    assert rec_1.status == HarnessRunStatus.INTERRUPTED
    assert rec_1.error_message is None
    assert rec_1.resumable_from_step == resume_step
    assert rec_1.checkpoint_state.get("_meta_elapsed_seconds", 0.0) > 0.0

    # Slice 2: advance slowly so remaining steps finish within stream_slice_max_seconds=60 and max_duration_seconds=600
    def _slow_monotonic() -> float:
        clock["now"] += 0.5
        return clock["now"]

    monkeypatch.setattr("app.services.harness_service.time.monotonic", _slow_monotonic)
    events_slice2 = await _collect_sse_events(
        harness,
        HarnessExecuteRequest(
            blueprint=bp,
            resume_from_run_id=run_id_1,
            resume_from_step=resume_step,
        ),
    )
    completed = [
        e for e in events_slice2 if e["kind"] == HarnessEventKind.RUN_COMPLETED.value
    ]
    assert len(completed) == 1
    run_id_2 = completed[0]["run_id"]
    assert registry.runs[run_id_2].status == HarnessRunStatus.COMPLETED

    # Verify cumulative elapsed budget enforcement across resume
    bp_tight = _make_blueprint(
        HarnessBudgetLimits(
            max_steps=12,
            max_duration_seconds=200,
            stream_slice_max_seconds=60,
        )
    )
    clock_tight = {"now": 5000.0}

    def _tight_step1_monotonic() -> float:
        clock_tight["now"] += 15.0
        return clock_tight["now"]

    monkeypatch.setattr(
        "app.services.harness_service.time.monotonic", _tight_step1_monotonic
    )
    slice_tight = await _collect_sse_events(
        harness, HarnessExecuteRequest(blueprint=bp_tight)
    )
    handoff_tight = next(
        e for e in slice_tight if e["kind"] == HarnessEventKind.HANDOFF.value
    )
    prior_run_id = handoff_tight["details"]["resume_from_run_id"]
    prior_elapsed = registry.runs[prior_run_id].checkpoint_state["_meta_elapsed_seconds"]
    assert 60.0 <= prior_elapsed < 200.0

    # Resume with 80s per tick -> cumulative exceeds 200s max_duration_seconds
    def _tight_resume_monotonic() -> float:
        clock_tight["now"] += 80.0
        return clock_tight["now"]

    monkeypatch.setattr(
        "app.services.harness_service.time.monotonic", _tight_resume_monotonic
    )
    events_exceeded = await _collect_sse_events(
        harness,
        HarnessExecuteRequest(
            blueprint=bp_tight,
            resume_from_run_id=prior_run_id,
            resume_from_step=handoff_tight["details"]["resume_from_step"],
        ),
    )
    errors = [
        e for e in events_exceeded if e["kind"] == HarnessEventKind.ERROR.value
    ]
    assert errors
    assert "Tiempo máximo de ejecución superado" in errors[0]["message"]
