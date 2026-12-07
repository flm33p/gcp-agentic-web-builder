"""Tests for Control Plane LLM streaming, no-retry on ReadTimeout, budget-based JSON repair & harness live telemetry."""

from __future__ import annotations

import json
import logging
from collections.abc import AsyncIterator
from datetime import UTC, datetime
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import StreamProgressUpdate
from app.main import create_app
from app.schemas.api import (
    EndpointProbeRequest,
    HarnessExecuteRequest,
    UpsertCatalogItemRequest,
)
from app.schemas.blueprint import (
    CatalogItem,
    CatalogSectionConfig,
    HarnessBudgetLimits,
    SiteBlueprint,
    SpecialSectionSpec,
)
from app.schemas.common import (
    CatalogMode,
    DecisionProvider,
    GenerativeProvider,
    HarnessEventKind,
    HarnessRunStatus,
    InferencePlane,
    ReasoningEffort,
    SpecialSectionKind,
    StyleTheme,
)
from app.schemas.inference import GenerativeSynthesisRequest, MultimodalAttachment
from app.services.endpoint_catalog_service import EndpointCatalogService
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.harness_service import HarnessService
from app.services.site_service import FirestoreRepository, InMemorySiteRegistry, SiteService
from app.services.telegram_service import TelegramNotifier


class _MockStreamResponse:
    def __init__(
        self,
        *,
        status_code: int = 200,
        headers: dict[str, str] | None = None,
        lines: list[str] | None = None,
        body_bytes: bytes = b"",
    ) -> None:
        self.status_code = status_code
        self.headers = headers or {"content-type": "text/event-stream"}
        self._lines = lines or []
        self._body_bytes = body_bytes
        self.request = httpx.Request("POST", "https://local-llm.example/v1/chat/completions")

    async def __aenter__(self) -> _MockStreamResponse:
        return self

    async def __aexit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
        return None

    async def aread(self) -> bytes:
        return self._body_bytes

    def raise_for_status(self) -> None:
        if self.status_code >= 400:
            raise httpx.HTTPStatusError(
                f"HTTP {self.status_code}",
                request=self.request,
                response=httpx.Response(self.status_code, request=self.request, content=self._body_bytes),
            )

    async def aiter_lines(self) -> AsyncIterator[str]:
        for line in self._lines:
            yield line


@pytest.mark.asyncio
async def test_byok_openai_stream_reasoning_and_no_retry_on_read_timeout() -> None:
    """BYOK streaming parses reasoning_content + content + usage and never retries ReadTimeout."""
    sse_lines = [
        'data: {"choices":[{"delta":{"reasoning_content":"Analizando estructura..."}}]}',
        'data: {"choices":[{"delta":{"content":"{\\"ok\\": "}}]}',
        'data: {"choices":[{"delta":{"content":"true}"}}],"usage":{"prompt_tokens":120,"completion_tokens":45}}',
        "data: [DONE]",
    ]
    calls = 0

    class _Client:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            nonlocal calls
            calls += 1
            payload = kwargs.get("json") or {}
            messages = payload.get("messages") or []
            if any("timeout" in str(m.get("content", "")) for m in messages):
                raise httpx.ReadTimeout("slow local model")
            return _MockStreamResponse(lines=sse_lines)

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _Client()  # type: ignore[assignment]

    updates: list[StreamProgressUpdate] = []

    async def _on_progress(u: StreamProgressUpdate) -> None:
        updates.append(u)

    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            plane=InferencePlane.CONTROL_PLANE,
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="qwen3.8-flash",
            byok_api_key="test-key",
            response_mime_type="application/json",
            fallback_providers=[],
            use_cache=False,
        ),
        on_stream_progress=_on_progress,
    )

    assert resp.output_text == '{"ok": true}'
    assert resp.input_tokens == 120
    assert resp.output_tokens == 45
    phases = [u.phase for u in updates]
    assert "waiting" in phases
    assert "thinking" in phases
    assert "generating" in phases
    assert calls == 1

    # ReadTimeout must fail after 1 attempt (not 3 retries)
    calls = 0
    with pytest.raises(ProviderExecutionError) as exc_info:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="trigger timeout",
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name="qwen3.8-flash",
                byok_api_key="test-key",
                fallback_providers=[],
                use_cache=False,
            ),
            on_stream_progress=_on_progress,
        )
    assert calls == 1
    assert "ReadTimeout after 120s" in str(exc_info.value)


@pytest.mark.asyncio
async def test_byok_openai_stream_inline_think_tag_splitting() -> None:
    """Inline <think>...</think> split across SSE chunks emits thinking phase and returns clean JSON."""
    sse_lines = [
        'data: {"choices":[{"delta":{"content":"<thi"}}]}',
        'data: {"choices":[{"delta":{"content":"nk>paso 1 razonamiento</th"}}]}',
        'data: {"choices":[{"delta":{"content":"ink>{\\"site\\": \\"ok\\"}"}}]}',
        "data: [DONE]",
    ]

    class _Client:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(lines=sse_lines)

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _Client()  # type: ignore[assignment]

    updates: list[StreamProgressUpdate] = []

    async def _on_progress(u: StreamProgressUpdate) -> None:
        updates.append(u)

    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            plane=InferencePlane.CONTROL_PLANE,
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="qwen3-local",
            byok_api_key="test-key",
            fallback_providers=[],
            use_cache=False,
        ),
        on_stream_progress=_on_progress,
    )

    assert resp.output_text == '{"site": "ok"}'
    phases = [u.phase for u in updates]
    assert "thinking" in phases
    assert "generating" in phases


@pytest.mark.asyncio
async def test_ollama_stream_ndjson_progress_and_tokens() -> None:
    """Ollama NDJSON streaming tracks thinking + response and reads eval_count on done."""
    ndjson_lines = [
        json.dumps({"thinking": "planificando...", "done": False}),
        json.dumps({"response": '{"blocks": ', "done": False}),
        json.dumps(
            {
                "response": "[]}",
                "done": True,
                "prompt_eval_count": 88,
                "eval_count": 32,
            }
        ),
    ]

    class _Client:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(
                headers={"content-type": "application/x-ndjson"},
                lines=ndjson_lines,
            )

    settings = Settings(ollama_base_url="http://127.0.0.1:11434")
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _Client()  # type: ignore[assignment]

    updates: list[StreamProgressUpdate] = []

    async def _on_progress(u: StreamProgressUpdate) -> None:
        updates.append(u)

    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="ollama stream",
            plane=InferencePlane.CONTROL_PLANE,
            provider=GenerativeProvider.OLLAMA_LOCAL,
            model_name="qwen3:8b",
            response_mime_type="application/json",
            fallback_providers=[],
            use_cache=False,
        ),
        on_stream_progress=_on_progress,
    )

    assert resp.output_text == '{"blocks": []}'
    assert resp.input_tokens == 88
    assert resp.output_tokens == 32
    assert any(u.phase == "thinking" for u in updates)
    assert any(u.phase == "generating" for u in updates)


@pytest.mark.asyncio
async def test_invoke_json_with_repair_respects_remaining_budget_instead_of_20s_cutoff() -> None:
    """JSON repair runs even after >20s call when budget permits, and skips when <15s remain."""

    class _SlowThenFixedGateway:
        def __init__(self) -> None:
            self.calls = 0

        async def synthesize(
            self,
            request: GenerativeSynthesisRequest,
            *,
            on_stream_progress: Any = None,
        ) -> Any:
            from app.schemas.inference import GenerativeSynthesisResponse

            self.calls += 1
            if self.calls == 1:
                return GenerativeSynthesisResponse(
                    request_id="r1",
                    plane=request.plane,
                    provider_used=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                    model_used="local-qwen",
                    output_text="not valid json {",
                    input_tokens=100,
                    output_tokens=50,
                    latency_ms=48000.0,  # >20s legacy cutoff
                    cached=False,
                    cache_key_sha256="k1",
                )
            return GenerativeSynthesisResponse(
                request_id="r2",
                plane=request.plane,
                provider_used=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_used="local-qwen",
                output_text='{"repaired": true}',
                input_tokens=40,
                output_tokens=10,
                latency_ms=1200.0,
                cached=False,
                cache_key_sha256="k2",
            )

    gw = _SlowThenFixedGateway()
    repairs: list[tuple[int, str]] = []

    async def _on_repair(attempt: int, err: str) -> None:
        repairs.append((attempt, err))

    req = GenerativeSynthesisRequest(
        prompt="build",
        plane=InferencePlane.CONTROL_PLANE,
        provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        model_name="local-qwen",
    )
    parsed, _ = await ControlPlaneStructuredHarness.invoke_json_with_repair(
        gw,  # type: ignore[arg-type]
        req,
        max_repair_attempts=1,
        on_repair_attempt=_on_repair,
        remaining_budget_seconds=200.0,
    )
    assert parsed == {"repaired": True}
    assert len(repairs) == 1

    # Now with insufficient budget (<15s remaining after call)
    gw_tight = _SlowThenFixedGateway()
    with pytest.raises(ProviderExecutionError) as exc_info:
        await ControlPlaneStructuredHarness.invoke_json_with_repair(
            gw_tight,  # type: ignore[arg-type]
            req,
            max_repair_attempts=1,
            remaining_budget_seconds=50.0,  # 50 - 48 = 2s < 15s
        )
    assert gw_tight.calls == 1
    assert "remaining in budget" in str(exc_info.value)


@pytest.mark.asyncio
async def test_harness_stream_emits_live_stream_heartbeat_without_persisting() -> None:
    """HarnessService emits non-persisted live_stream heartbeat events and enriched summaries."""
    sse_lines = [
        'data: {"choices":[{"delta":{"reasoning_content":"Pensando diseño..."}}]}',
        'data: {"choices":[{"delta":{"content":"{\\"site_description\\":\\"Demo\\",\\"hero_headline_es\\":\\"Hola\\",\\"hero_headline_en\\":\\"Hi\\",\\"hero_subtitle_es\\":\\"Sub\\",\\"hero_subtitle_en\\":\\"Sub\\",\\"design_direction\\":\\"bento\\",\\"key_facts\\":[\\"F1\\"],\\"i18n\\":{\\"es\\":{\\"site_title\\":\\"Demo\\",\\"hero_headline\\":\\"Hola\\",\\"hero_subtitle\\":\\"Sub\\",\\"meta_description\\":\\"Demo\\"},\\"en\\":{\\"site_title\\":\\"Demo\\",\\"hero_headline\\":\\"Hi\\",\\"hero_subtitle\\":\\"Sub\\",\\"meta_description\\":\\"Demo\\"}},\\"blocks\\":[{\\"block_id\\":\\"hero\\",\\"kind\\":\\"free_html\\",\\"source_section_id\\":null,\\"html_i18n\\":{\\"es\\":\\"<section>Hola</section>\\",\\"en\\":\\"<section>Hi</section>\\"},\\"scoped_css\\":\\"\\"}]}"}}],"usage":{"prompt_tokens":100,"completion_tokens":80}}',
        "data: [DONE]",
    ]

    class _StreamingClient:
        def __init__(self) -> None:
            self.max_tokens_seen: list[int] = []

        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            payload = kwargs.get("json") or {}
            if "max_tokens" in payload:
                self.max_tokens_seen.append(int(payload["max_tokens"]))
            return _MockStreamResponse(lines=sse_lines)

    settings = Settings(
        creation_default_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        creation_default_model="qwen3-local",
        byok_api_key="local-key",
        byok_openai_base_url="http://127.0.0.1:8081/v1/chat/completions",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        rag_default_model="qwen3-local",
    )
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    streaming_client = _StreamingClient()
    gateway.generative_gateway._http_client = streaming_client  # type: ignore[assignment]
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

    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id="bp-stream-1",
        site_id="stream-demo",
        subdomain="stream-demo",
        site_title="Stream Demo",
        general_instructions="Web de prueba con streaming.",
        recommended_theme=StyleTheme.BENTO,
        harness_limits=HarnessBudgetLimits(max_steps=12, max_duration_seconds=300),
        created_at=now,
        updated_at=now,
    )

    events: list[dict[str, Any]] = []
    async for frame in harness.execute_stream(HarnessExecuteRequest(blueprint=bp)):
        for line in frame.splitlines():
            if line.startswith("data: "):
                events.append(json.loads(line[6:]))

    live_hbs = [
        e
        for e in events
        if e.get("kind") == HarnessEventKind.HEARTBEAT.value
        and e.get("details", {}).get("live_stream") is True
    ]
    assert len(live_hbs) >= 2
    assert any(e["details"].get("phase") == "thinking" for e in live_hbs)
    assert any(e["details"].get("phase") == "generating" for e in live_hbs)

    completed = [e for e in events if e.get("kind") == HarnessEventKind.RUN_COMPLETED.value]
    assert len(completed) == 1
    assert "publicado en versión v1 en " in completed[0]["message"]

    # Heartbeats must NOT be persisted in run.events
    run_id = completed[0]["run_id"]
    run_record = registry.runs[run_id]
    assert run_record.status == HarnessRunStatus.COMPLETED
    assert all(ev.kind != HarnessEventKind.HEARTBEAT for ev in run_record.events)
    assert 16384 in streaming_client.max_tokens_seen


@pytest.mark.asyncio
async def test_byok_openai_stream_empty_output_reports_thinking_length_diagnostic() -> None:
    """When reasoning exhausts max_tokens with finish_reason=length and 0 visible content, error reports exact diagnostics."""
    sse_lines = [
        'data: {"choices":[{"delta":{"reasoning_content":"Pensando en detalle sobre el layout... "}}]}',
        'data: {"choices":[{"delta":{},"finish_reason":"length"}],"usage":{"prompt_tokens":3085,"completion_tokens":16384,"completion_tokens_details":{"reasoning_tokens":16384}}}',
        "data: [DONE]",
    ]

    class _Client:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(lines=sse_lines)

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _Client()  # type: ignore[assignment]

    async def _noop_progress(_u: StreamProgressUpdate) -> None:
        return None

    with pytest.raises(ProviderExecutionError) as exc_info:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="design layout",
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name="qwen3.8-flash-next-iq3_xxs",
                byok_api_key="test-key",
                max_output_tokens=16384,
                fallback_providers=[],
                use_cache=False,
            ),
            on_stream_progress=_noop_progress,
        )

    msg = str(exc_info.value)
    assert "finish_reason=length" in msg
    assert "max_tokens=16384" in msg
    assert "16384 tok thinking" in msg
    assert "0 tok salida visible" in msg


@pytest.mark.asyncio
async def test_byok_thinking_model_skips_response_format_supports_minimal_and_delta_thinking() -> None:
    """BYOK qwen3 skips response_format, uses chat_template_kwargs on MINIMAL (with 400 fallback), and reads delta.thinking."""
    seen_payloads: list[dict[str, Any]] = []
    attempt = 0

    class _Client:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            nonlocal attempt
            attempt += 1
            payload = dict(kwargs.get("json") or {})
            seen_payloads.append(payload)
            if attempt == 1:
                return _MockStreamResponse(
                    status_code=400,
                    headers={"content-type": "application/json"},
                    body_bytes=b'{"error":"chat_template_kwargs unsupported"}',
                )
            return _MockStreamResponse(
                lines=[
                    'data: {"choices":[{"delta":{"thinking":"razonando con delta.thinking..."}}]}',
                    'data: {"choices":[{"delta":{"content":"{\\"ok\\":true}"}}]}',
                    "data: [DONE]",
                ]
            )

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _Client()  # type: ignore[assignment]

    updates: list[StreamProgressUpdate] = []

    async def _on_progress(u: StreamProgressUpdate) -> None:
        updates.append(u)

    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            plane=InferencePlane.CONTROL_PLANE,
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="qwen3.8-flash-next-iq3_xxs",
            byok_api_key="test-key",
            reasoning_effort=ReasoningEffort.MINIMAL,
            response_mime_type="application/json",
            fallback_providers=[],
            use_cache=False,
        ),
        on_stream_progress=_on_progress,
    )

    assert resp.output_text == '{"ok":true}'
    assert "response_format" not in seen_payloads[0]
    assert seen_payloads[0]["chat_template_kwargs"] == {"enable_thinking": False}
    assert "chat_template_kwargs" not in seen_payloads[1]
    assert any(u.phase == "thinking" for u in updates)


@pytest.mark.asyncio
async def test_byok_stream_propagates_sse_error_and_reports_sse_chunks_count() -> None:
    """BYOK SSE stream propagates chunk.error explicitly and reports sse_chunks on empty stream."""

    class _ErrorStreamClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(
                lines=['data: {"error":{"message":"context overflow on local engine"}}']
            )

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _ErrorStreamClient()  # type: ignore[assignment]

    async def _noop(_u: StreamProgressUpdate) -> None:
        return None

    with pytest.raises(ProviderExecutionError) as err_exc:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="hello",
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name="qwen3.8-flash-next-iq3_xxs",
                byok_api_key="test-key",
                fallback_providers=[],
                use_cache=False,
            ),
            on_stream_progress=_noop,
        )
    assert "context overflow on local engine" in str(err_exc.value)

    class _EmptyStreamClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(lines=[])

    gw.generative_gateway._http_client = _EmptyStreamClient()  # type: ignore[assignment]
    with pytest.raises(ProviderExecutionError) as empty_exc:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="hello",
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name="qwen3.8-flash-next-iq3_xxs",
                byok_api_key="test-key",
                fallback_providers=[],
                use_cache=False,
            ),
            on_stream_progress=_noop,
        )
    assert "sse_chunks=0" in str(empty_exc.value)


@pytest.mark.asyncio
async def test_harness_step7_and_catalog_crud_enforce_strict_firestore_rest_path_parity(
    caplog: pytest.LogCaptureFixture,
) -> None:
    """Harness Step 7 + catalog CRUD satisfy Firestore REST v1 even-doc/odd-collection parity."""
    docs: dict[str, dict[str, Any]] = {}
    recorded_ops: list[tuple[str, str]] = []
    marker = "/documents/"

    def _invalid_path(msg: str) -> httpx.Response:
        return httpx.Response(
            400,
            json={"error": {"code": 400, "message": msg, "status": "INVALID_ARGUMENT"}},
        )

    def _handler(request: httpx.Request) -> httpx.Response:
        path = request.url.path
        if path.endswith("/documents:commit") and request.method == "POST":
            body = json.loads(request.content.decode("utf-8"))
            for write in body.get("writes", []):
                if "update" in write:
                    full_name = str(write["update"]["name"])
                    rel = full_name.split(marker, 1)[1].strip("/")
                    segs = [s for s in rel.split("/") if s]
                    if len(segs) % 2 != 0:
                        return _invalid_path(f"Odd segments in commit update: {rel}")
                    docs[rel] = {"name": full_name, "fields": write["update"].get("fields", {})}
                    recorded_ops.append(("COMMIT_UPDATE", rel))
                elif "delete" in write:
                    full_name = str(write["delete"])
                    rel = full_name.split(marker, 1)[1].strip("/")
                    segs = [s for s in rel.split("/") if s]
                    if len(segs) % 2 != 0:
                        return _invalid_path(f"Odd segments in commit delete: {rel}")
                    docs.pop(rel, None)
                    recorded_ops.append(("COMMIT_DELETE", rel))
            return httpx.Response(200, json={"writeResults": []})

        assert marker in path, f"Unexpected Firestore URL path: {path}"
        rel = path.split(marker, 1)[1].strip("/")
        segs = [s for s in rel.split("/") if s]
        is_collection_list = request.method == "GET" and "pageSize" in request.url.params

        if is_collection_list:
            if len(segs) % 2 != 1:
                return _invalid_path(
                    f"Collection list requires odd segments, got {len(segs)}: {rel}"
                )
            prefix = f"{rel}/"
            matched = [
                d
                for k, d in docs.items()
                if k.startswith(prefix) and "/" not in k[len(prefix) :]
            ]
            recorded_ops.append(("LIST", rel))
            return httpx.Response(200, json={"documents": matched})

        if len(segs) % 2 != 0:
            return _invalid_path(
                f"Document {request.method} requires even segments, got {len(segs)}: {rel}"
            )

        if request.method == "PATCH":
            payload = json.loads(request.content.decode("utf-8"))
            docs[rel] = {
                "name": f"projects/test/databases/(default)/documents/{rel}",
                "fields": payload.get("fields", {}),
            }
            recorded_ops.append(("PATCH", rel))
            return httpx.Response(200, json=docs[rel])
        if request.method == "GET":
            recorded_ops.append(("GET", rel))
            if rel not in docs:
                return httpx.Response(404, json={"error": {"code": 404, "status": "NOT_FOUND"}})
            return httpx.Response(200, json=docs[rel])
        if request.method == "DELETE":
            recorded_ops.append(("DELETE", rel))
            docs.pop(rel, None)
            return httpx.Response(200, json={})
        return _invalid_path(f"Unsupported method {request.method}")

    sse_lines = [
        'data: {"choices":[{"delta":{"content":"{\\"site_description\\":\\"Demo\\",\\"hero_headline_es\\":\\"Hola\\",\\"hero_headline_en\\":\\"Hi\\",\\"hero_subtitle_es\\":\\"Sub\\",\\"hero_subtitle_en\\":\\"Sub\\",\\"design_direction\\":\\"bento\\",\\"key_facts\\":[\\"F1\\"],\\"i18n\\":{\\"es\\":{\\"site_title\\":\\"Demo\\",\\"hero_headline\\":\\"Hola\\",\\"hero_subtitle\\":\\"Sub\\",\\"meta_description\\":\\"Demo\\"},\\"en\\":{\\"site_title\\":\\"Demo\\",\\"hero_headline\\":\\"Hi\\",\\"hero_subtitle\\":\\"Sub\\",\\"meta_description\\":\\"Demo\\"}},\\"blocks\\":[{\\"block_id\\":\\"hero\\",\\"kind\\":\\"free_html\\",\\"source_section_id\\":null,\\"html_i18n\\":{\\"es\\":\\"<section>Hola</section>\\",\\"en\\":\\"<section>Hi</section>\\"},\\"scoped_css\\":\\"\\"},{\\"block_id\\":\\"slot-cat\\",\\"kind\\":\\"special_slot\\",\\"slot_section_id\\":\\"cat-1\\"}]}"}}],"usage":{"prompt_tokens":90,"completion_tokens":70}}',
        "data: [DONE]",
    ]

    class _StreamingClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(lines=sse_lines)

    settings = Settings(
        gcp_project_id="test-proj",
        firestore_emulator_host="127.0.0.1:8080",
        creation_default_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        creation_default_model="qwen3-local",
        byok_api_key="local-key",
        byok_openai_base_url="http://127.0.0.1:8081/v1/chat/completions",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        rag_default_model="qwen3-local",
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(_handler)) as fs_http:
        fs_repo = FirestoreRepository(settings, http_client=fs_http)
        registry = InMemorySiteRegistry()
        gateway = DualInferenceGateway(settings)
        gateway.generative_gateway._http_client = _StreamingClient()  # type: ignore[assignment]
        site_service = SiteService(
            settings=settings,
            registry=registry,
            gateway=gateway,
            telegram=TelegramNotifier(settings),
            firestore=fs_repo,
        )
        harness = HarnessService(
            settings=settings,
            gateway=gateway,
            site_service=site_service,
            heartbeat_interval_seconds=15.0,
        )

        now = datetime.now(UTC)
        bp = SiteBlueprint(
            blueprint_id="bp-fs-parity",
            site_id="fs-parity-demo",
            subdomain="fs-parity-demo",
            site_title="Firestore Parity Demo",
            general_instructions="Catálogo técnico.",
            recommended_theme=StyleTheme.BENTO,
            harness_limits=HarnessBudgetLimits(max_steps=12, max_duration_seconds=300),
            special_sections=[
                SpecialSectionSpec(
                    section_id="cat-1",
                    kind=SpecialSectionKind.CATALOG,
                    title="Proyectos",
                    catalog_config=CatalogSectionConfig(
                        mode=CatalogMode.AI_AUTO,
                        collection_name="projects",
                    ),
                )
            ],
            catalog_items=[
                CatalogItem(
                    item_id="proj-a",
                    collection_name="projects",
                    title="Proyecto A",
                    tags=["fastapi"],
                ),
                CatalogItem(
                    item_id="proj-b",
                    collection_name="projects",
                    title="Proyecto B",
                    tags=["gcp"],
                ),
            ],
            created_at=now,
            updated_at=now,
        )

        events: list[dict[str, Any]] = []
        async for frame in harness.execute_stream(HarnessExecuteRequest(blueprint=bp)):
            for line in frame.splitlines():
                if line.startswith("data: "):
                    events.append(json.loads(line[6:]))

        assert any(e.get("kind") == HarnessEventKind.RUN_COMPLETED.value for e in events)
        assert not any(e.get("kind") == HarnessEventKind.ERROR.value for e in events)
        assert "sites/fs-parity-demo/collections/projects/items/proj-a" in docs
        assert "sites/fs-parity-demo/collections/projects/items/proj-b" in docs

        # Force remote list/query paths & test catalog CRUD against strict parity rules
        registry.collections["fs-parity-demo"]["projects"] = []
        listed = await site_service.list_catalog_items("fs-parity-demo", collection_name="projects")
        assert {it.item_id for it in listed.items} == {"proj-a", "proj-b"}

        registry.collections["fs-parity-demo"]["projects"] = []
        queried = await site_service.query_collection(
            "fs-parity-demo", "projects", tag="fastapi"
        )
        assert queried.total == 1

        created = await site_service.create_catalog_item(
            "fs-parity-demo",
            UpsertCatalogItemRequest(
                collection_name="projects",
                title="Proyecto C",
                tags=["rag"],
            ),
        )
        expected_doc = f"sites/fs-parity-demo/collections/projects/items/{created.item_id}"
        assert expected_doc in docs

        await site_service.update_catalog_item(
            "fs-parity-demo",
            created.item_id,
            UpsertCatalogItemRequest(
                collection_name="projects",
                title="Proyecto C v2",
                tags=["rag"],
            ),
        )
        await site_service.delete_catalog_item(
            "fs-parity-demo", created.item_id, collection_name="projects"
        )
        assert expected_doc not in docs
        assert any(op == ("LIST", "sites/fs-parity-demo/collections/projects/items") for op in recorded_ops)

        # Direct bad-path check: logs INVALID_ARGUMENT server-side, keeps DomainError sanitized
        with caplog.at_level(logging.WARNING), pytest.raises(DomainError) as bad_exc:
            await fs_repo.upsert_document("sites/x/collections/projects/odd-item", {"id": "1"})
        assert bad_exc.value.message == "Firestore persistence unavailable during upsert_document."
        assert "INVALID_ARGUMENT" not in bad_exc.value.message
        assert "INVALID_ARGUMENT" in caplog.text


@pytest.mark.asyncio
async def test_byok_sse_propagates_finish_reason_length() -> None:
    """DualInferenceGateway.synthesize must propagate finish_reason from BYOK SSE stream."""

    class _TruncatedSseClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _MockStreamResponse:
            return _MockStreamResponse(
                lines=[
                    'data: {"choices":[{"delta":{"content":"{\\"blocks\\":[]"},"finish_reason":null}]}',
                    'data: {"choices":[{"delta":{"content":"}"},"finish_reason":"length"}],"usage":{"prompt_tokens":120,"completion_tokens":16384}}',
                    "data: [DONE]",
                ]
            )

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _TruncatedSseClient()  # type: ignore[assignment]

    async def _noop(_u: StreamProgressUpdate) -> None:
        return None

    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            plane=InferencePlane.CONTROL_PLANE,
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="stepfun-ai/step-5-preview",
            byok_api_key="test-key",
            fallback_providers=[],
            use_cache=False,
        ),
        on_stream_progress=_noop,
    )
    assert resp.finish_reason == "length"
    assert resp.output_tokens == 16384


@pytest.mark.asyncio
async def test_execute_stream_emits_sse_error_event_on_pre_pipeline_domain_error() -> None:
    """Pre-pipeline DomainError (e.g. 409 site_id_locked) must emit an SSE ERROR event, never 0 bytes."""
    app = create_app(
        Settings(
            app_env="test",
            gemini_api_key="test-gemini-key",
            decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
            rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
            rag_default_model="gemini-4-hydrogen",
            creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
            creation_default_model="gemini-4-hydrogen",
        )
    )
    now = datetime.now(UTC)
    locked_bp = SiteBlueprint(
        blueprint_id="bp-locked-1",
        site_id="locked-site",
        subdomain="locked-site",
        site_title="Locked Site",
        site_id_locked=True,
        created_at=now,
        updated_at=now,
    )
    await app.state.site_service.save_blueprint(locked_bp)

    changed_bp = locked_bp.model_copy(
        update={
            "site_id": "new-site",
            "subdomain": "new-site",
        }
    )
    client = TestClient(app)
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={"blueprint": changed_bp.model_dump(mode="json")},
    ) as stream_resp:
        assert stream_resp.status_code == 200
        raw_lines = [line for line in stream_resp.iter_lines()]

    events = [json.loads(line[6:]) for line in raw_lines if line.startswith("data: ")]
    assert len(events) == 1
    err_evt = events[0]
    assert err_evt["kind"] == HarnessEventKind.ERROR.value
    assert err_evt["details"]["error_code"] == "site_id_locked"
    assert "locked-site" in err_evt["message"]


@pytest.mark.asyncio
async def test_byok_stream_non_400_http_error_reads_body_before_raise() -> None:
    """Non-400 streaming HTTP errors must call aread() before raise_for_status() to avoid ResponseNotRead."""

    class _UnreadByteStream(httpx.AsyncByteStream):
        def __init__(self, content: bytes) -> None:
            self._content = content

        async def __aiter__(self) -> AsyncIterator[bytes]:
            yield self._content

        async def aclose(self) -> None:
            return None

    class _StrictStreamContext:
        def __init__(self, status_code: int, body: bytes) -> None:
            req = httpx.Request("POST", "https://local-llm.example/v1/chat/completions")
            self._resp = httpx.Response(
                status_code,
                request=req,
                headers={"content-type": "application/json"},
                stream=_UnreadByteStream(body),
            )

        async def __aenter__(self) -> httpx.Response:
            return self._resp

        async def __aexit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
            await self._resp.aclose()

    class _BadGatewayClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _StrictStreamContext:
            return _StrictStreamContext(502, b'{"error":"bad gateway"}')

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _BadGatewayClient()  # type: ignore[assignment]

    async def _noop(_u: StreamProgressUpdate) -> None:
        return None

    with pytest.raises(ProviderExecutionError) as exc_info:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="hello",
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name="stepfun-ai/step-5-preview",
                byok_api_key="test-key",
                fallback_providers=[],
                use_cache=False,
            ),
            on_stream_progress=_noop,
        )

    assert "HTTP 502" in str(exc_info.value)
    assert "ResponseNotRead" not in str(exc_info.value)


@pytest.mark.asyncio
async def test_endpoint_probe_byok_smoke_test_handles_four_tuple_synthesize() -> None:
    """EndpointCatalogService smoke test must handle 4-tuple GenerativeGateway.synthesize output."""

    async def _handler(request: httpx.Request) -> httpx.Response:
        if request.method == "GET" and request.url.path.endswith("/models"):
            return httpx.Response(
                200,
                json={"data": [{"id": "nvidia/llama-3.3-nemotron-super-49b-v1"}]},
            )
        if request.method == "POST" and request.url.path.endswith("/chat/completions"):
            return httpx.Response(
                200,
                json={
                    "choices": [
                        {
                            "message": {"content": "OK"},
                            "finish_reason": "stop",
                        }
                    ],
                    "usage": {"prompt_tokens": 12, "completion_tokens": 2},
                },
            )
        return httpx.Response(404, json={"error": "not found"})

    async with httpx.AsyncClient(transport=httpx.MockTransport(_handler)) as http_client:
        svc = EndpointCatalogService(Settings(), http_client=http_client)
        resp = await svc.probe_endpoint(
            EndpointProbeRequest(
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                endpoint_url="https://integrate.api.nvidia.com/v1",
                api_key_override="nvapi-test",
                model_name="nvidia/llama-3.3-nemotron-super-49b-v1",
                test_prompt="Responde OK",
            )
        )

    assert resp.reachable is True
    assert resp.configured is True
    assert len(resp.models) == 1
    assert resp.smoke_test_output is not None
    assert "OK" in resp.smoke_test_output


@pytest.mark.asyncio
async def test_byok_stream_preserves_images_when_degrading_422_stream_options() -> None:
    """BYOK streaming strips unsupported 422 stream_options while preserving multimodal images intact."""

    class _UnreadByteStream(httpx.AsyncByteStream):
        def __init__(self, content: bytes) -> None:
            self._content = content

        async def __aiter__(self) -> AsyncIterator[bytes]:
            yield self._content

        async def aclose(self) -> None:
            return None

    class _StrictStreamContext:
        def __init__(
            self,
            status_code: int,
            body: bytes,
            *,
            content_type: str = "application/json",
        ) -> None:
            req = httpx.Request("POST", "https://local-llm.example/v1/chat/completions")
            self._resp = httpx.Response(
                status_code,
                request=req,
                headers={"content-type": content_type},
                stream=_UnreadByteStream(body),
            )

        async def __aenter__(self) -> httpx.Response:
            return self._resp

        async def __aexit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
            await self._resp.aclose()

    attempts: list[dict[str, Any]] = []

    class _DegradingStreamClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _StrictStreamContext:
            payload = dict(kwargs.get("json") or {})
            attempts.append(payload)
            if "stream_options" in payload:
                return _StrictStreamContext(
                    422,
                    b'{"error":"stream_options unsupported"}',
                )
            sse_body = (
                b'data: {"choices":[{"delta":{"content":"OK"},"finish_reason":"stop"}],'
                b'"usage":{"prompt_tokens":15,"completion_tokens":1}}\n\n'
                b"data: [DONE]\n\n"
            )
            return _StrictStreamContext(200, sse_body, content_type="text/event-stream")

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _DegradingStreamClient()  # type: ignore[assignment]

    async def _noop(_u: StreamProgressUpdate) -> None:
        return None

    tiny_png_b64 = (
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )
    resp = await gw.synthesize(
        GenerativeSynthesisRequest(
            prompt="hello",
            plane=InferencePlane.CONTROL_PLANE,
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_name="inkling-2-mini-ud-q4_k_xl",
            byok_api_key="test-key",
            multimodal_refs=[
                MultimodalAttachment(
                    source_id="img-1",
                    mime_type="image/png",
                    inline_base64=tiny_png_b64,
                )
            ],
            fallback_providers=[],
            use_cache=False,
        ),
        on_stream_progress=_noop,
    )

    assert len(attempts) == 2
    assert any(
        isinstance(m.get("content"), list)
        and any(part.get("type") == "image_url" for part in m["content"])
        for m in attempts[1]["messages"]
        if isinstance(m, dict)
    )
    assert resp.output_text == "OK"
    assert resp.finish_reason == "stop"


@pytest.mark.asyncio
async def test_byok_stream_reports_explicit_multimodal_error_without_stripping_images() -> None:
    """BYOK streaming never drops images silently on HTTP 500; it surfaces an explicit manual action error."""

    class _UnreadByteStream(httpx.AsyncByteStream):
        def __init__(self, content: bytes) -> None:
            self._content = content

        async def __aiter__(self) -> AsyncIterator[bytes]:
            yield self._content

        async def aclose(self) -> None:
            return None

    class _StrictStreamContext:
        def __init__(self, status_code: int, body: bytes) -> None:
            req = httpx.Request("POST", "https://local-llm.example/v1/chat/completions")
            self._resp = httpx.Response(
                status_code,
                request=req,
                headers={"content-type": "application/json"},
                stream=_UnreadByteStream(body),
            )

        async def __aenter__(self) -> httpx.Response:
            return self._resp

        async def __aexit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
            await self._resp.aclose()

    calls = 0

    class _RejectingMultimodalClient:
        def stream(self, method: str, url: str, **kwargs: Any) -> _StrictStreamContext:
            nonlocal calls
            calls += 1
            return _StrictStreamContext(
                500,
                b'{"error":{"message":"image input is not supported"}}',
            )

    settings = Settings(control_plane_stream_inactivity_timeout_seconds=120.0)
    gw = DualInferenceGateway(settings)
    gw.generative_gateway._http_client = _RejectingMultimodalClient()  # type: ignore[assignment]

    async def _noop(_u: StreamProgressUpdate) -> None:
        return None

    tiny_png_b64 = (
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )
    with pytest.raises(ProviderExecutionError) as exc_info:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                prompt="hello",
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name="inkling-2-mini-ud-q4_k_xl",
                byok_api_key="test-key",
                multimodal_refs=[
                    MultimodalAttachment(
                        source_id="img-1",
                        mime_type="image/png",
                        inline_base64=tiny_png_b64,
                    )
                ],
                fallback_providers=[],
                use_cache=False,
            ),
            on_stream_progress=_noop,
        )

    assert calls == 1
    assert "HTTP 500" in str(exc_info.value)
    assert "imagen(es)" in str(exc_info.value)
    assert "manualmente" in str(exc_info.value)
