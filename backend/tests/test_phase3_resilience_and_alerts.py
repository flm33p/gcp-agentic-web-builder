"""Phase 3 hardening tests: SSE disconnect/cancel, shared HTTP pool, tenacity retries, genai LRU/timeout, and Pub/Sub alerts."""

from __future__ import annotations

import asyncio
import base64
import json
import logging
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import httpx
import pytest
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.retry import execute_with_retry
from app.gateways.decision_gateway import DecisionGateway
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import GenerativeGateway
from app.main import create_app
from app.schemas.api import HarnessExecuteRequest
from app.schemas.blueprint import HarnessRunRecord, SiteBlueprint
from app.schemas.common import (
    GenerativeProvider,
    HarnessRunStatus,
    StyleTheme,
)
from app.services.gcp_auth import GoogleOidcTokenVerifier
from app.services.harness_service import HarnessService
from app.services.site_service import FirestoreRepository, InMemorySiteRegistry, SiteService
from app.services.telegram_service import TelegramNotifier

REPO_ROOT = Path(__file__).resolve().parents[2]


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _int_to_b64url(value: int) -> str:
    byte_len = max(1, (value.bit_length() + 7) // 8)
    return _b64url_encode(value.to_bytes(byte_len, "big"))


def _rsa_key_to_jwk(private_key: rsa.RSAPrivateKey, kid: str) -> dict[str, str]:
    pub_numbers = private_key.public_key().public_numbers()
    return {
        "kty": "RSA",
        "alg": "RS256",
        "use": "sig",
        "kid": kid,
        "n": _int_to_b64url(pub_numbers.n),
        "e": _int_to_b64url(pub_numbers.e),
    }


def _sign_rs256_jwt(
    private_key: rsa.RSAPrivateKey,
    kid: str,
    claims: dict[str, object],
) -> str:
    header = {"alg": "RS256", "typ": "JWT", "kid": kid}
    header_b64 = _b64url_encode(json.dumps(header, separators=(",", ":")).encode("utf-8"))
    payload_b64 = _b64url_encode(json.dumps(claims, separators=(",", ":")).encode("utf-8"))
    signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
    sig = private_key.sign(signing_input, padding.PKCS1v15(), hashes.SHA256())
    return f"{header_b64}.{payload_b64}.{_b64url_encode(sig)}"


def _sample_blueprint(site_id: str = "phase3-site") -> SiteBlueprint:
    now = datetime.now(UTC)
    return SiteBlueprint(
        blueprint_id=f"bp-{site_id}",
        site_id=site_id,
        subdomain=site_id,
        site_title="Phase 3 Test Site",
        general_instructions="Sitio de prueba Fase 3",
        recommended_theme=StyleTheme.OBSIDIAN,
        created_at=now,
        updated_at=now,
    )


@pytest.mark.asyncio
async def test_sse_disconnect_cancels_worker_in_finally_and_marks_interrupted() -> None:
    """Client disconnect during SSE wait cancels background worker and marks INTERRUPTED."""
    settings = Settings(
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        gemini_api_key="test-key",
    )
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    telegram = TelegramNotifier(settings)
    site_service = SiteService(
        settings=settings,
        registry=registry,
        gateway=gateway,
        telegram=telegram,
    )
    harness = HarnessService(
        settings=settings,
        gateway=gateway,
        site_service=site_service,
        telegram=telegram,
        heartbeat_interval_seconds=0.05,
    )

    step_started = asyncio.Event()
    worker_cancelled = asyncio.Event()

    async def slow_step(_ctx: Any) -> None:
        step_started.set()
        try:
            await asyncio.sleep(10.0)
        except asyncio.CancelledError:
            worker_cancelled.set()
            raise

    harness._step_2_ingest_and_analyze = slow_step  # type: ignore[method-assign]

    disconnected = False

    async def is_disconnected() -> bool:
        return disconnected

    stream = harness.execute_stream(
        HarnessExecuteRequest(blueprint=_sample_blueprint("disconnect-site")),
        is_disconnected=is_disconnected,
    )

    # Consume initial events until step 2 is waiting
    async def wait_and_disconnect() -> list[str]:
        frames: list[str] = []
        async for frame in stream:
            frames.append(frame)
            if step_started.is_set():
                nonlocal disconnected
                disconnected = True
        return frames

    frames = await wait_and_disconnect()
    assert len(frames) >= 1
    assert worker_cancelled.is_set()
    assert len(harness._cancelled_runs) == 0
    runs = list(registry.runs.values())
    assert len(runs) == 1
    assert runs[0].status == HarnessRunStatus.INTERRUPTED


@pytest.mark.asyncio
async def test_cross_instance_firestore_cancel_and_anti_overwrite_with_ttl() -> None:
    """Remote Firestore CANCELLED stops worker across instances and save_run_record refuses to overwrite."""
    stored_docs: dict[str, dict[str, Any]] = {}
    patch_queries: list[str] = []

    def fs_handler(request: httpx.Request) -> httpx.Response:
        marker = "/documents/"
        rel_path = request.url.path.split(marker, 1)[1].strip("/")
        if request.method == "PATCH":
            patch_queries.append(str(request.url.query))
            payload = json.loads(request.content.decode("utf-8"))
            existing_fields = dict(stored_docs.get(rel_path, {}).get("fields", {}))
            existing_fields.update(payload.get("fields", {}))
            stored_docs[rel_path] = {
                "name": f"projects/p/databases/(default)/documents/{rel_path}",
                "fields": existing_fields,
            }
            return httpx.Response(200, json=stored_docs[rel_path])
        if request.method == "GET":
            doc = stored_docs.get(rel_path)
            if doc is None:
                return httpx.Response(404, json={"error": "not found"})
            return httpx.Response(200, json=doc)
        return httpx.Response(405)

    fs_client = httpx.AsyncClient(transport=httpx.MockTransport(fs_handler))
    settings = Settings(
        gcp_project_id="demo-proj",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        gemini_api_key="test-key",
    )
    firestore = FirestoreRepository(settings, http_client=fs_client)
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    site_service = SiteService(
        settings=settings,
        registry=registry,
        gateway=gateway,
        telegram=TelegramNotifier(settings),
        firestore=firestore,
    )
    harness = HarnessService(
        settings=settings,
        gateway=gateway,
        site_service=site_service,
        heartbeat_interval_seconds=0.05,
    )

    # Simulate an active run saved on instance A
    now = datetime.now(UTC)
    run = HarnessRunRecord(
        run_id="run-cross-123",
        blueprint_id="bp-cross",
        site_id="cross-site",
        status=HarnessRunStatus.RUNNING,
        current_step=2,
        started_at=now,
        updated_at=now,
    )
    await site_service.save_run_record(run)
    run_fields = stored_docs["_admin_runs/run-cross-123"]["fields"]
    assert "timestampValue" in run_fields["expire_at"]

    # Instance B cancels via Firestore (with updateMask.fieldPaths)
    await harness.cancel_run("run-cross-123")
    assert any("updateMask.fieldPaths=status" in q for q in patch_queries)
    assert (
        stored_docs["_admin_runs/run-cross-123"]["fields"]["status"]["stringValue"]
        == "cancelled"
    )

    # Instance A tries to save a late checkpoint as RUNNING -> blocked by anti-overwrite guard
    registry.runs.pop("run-cross-123", None)
    returned = await site_service.save_run_record(
        run.model_copy(update={"status": HarnessRunStatus.RUNNING, "current_step": 3})
    )
    assert returned.status == HarnessRunStatus.CANCELLED
    assert (
        stored_docs["_admin_runs/run-cross-123"]["fields"]["status"]["stringValue"]
        == "cancelled"
    )
    await fs_client.aclose()


def test_admin_proxy_sse_abort_controller_wiring() -> None:
    """Verify admin_panel/proxy/server.mjs wires AbortController without false POST req.close aborts."""
    proxy_src = (REPO_ROOT / "admin_panel" / "proxy" / "server.mjs").read_text(
        encoding="utf-8"
    )
    assert "const upstreamAbort = new AbortController()" in proxy_src
    assert "signal: upstreamAbort.signal" in proxy_src
    assert 'req.on("aborted", abortUpstream)' in proxy_src
    assert 'res.on("close",' in proxy_src
    assert 'req.on("close", abortUpstream)' not in proxy_src
    assert "sseStream.destroy()" in proxy_src


def test_fastapi_lifespan_manages_shared_http_client_without_enabling_remote_firestore() -> None:
    """Lifespan shares one httpx.AsyncClient across services and closes it cleanly on exit."""
    app = create_app(Settings())
    assert app.state.shared_http_client is None

    with TestClient(app):
        shared = app.state.shared_http_client
        assert isinstance(shared, httpx.AsyncClient)
        assert not shared.is_closed
        # Shared pool must NOT falsely turn on remote Firestore in local dev!
        assert app.state.firestore_repository.is_remote_enabled() is False
        assert app.state.firestore_repository._shared_http_client is shared
        assert app.state.media_service._shared_http_client is shared
        assert app.state.telegram_notifier._shared_http_client is shared
        assert app.state.dual_gateway.generative_gateway._shared_http_client is shared
        assert app.state.dual_gateway.decision_gateway._shared_http_client is shared
        assert app.state.ingestion_service.github_extractor._shared_http_client is shared
        assert app.state.endpoint_catalog_service._shared_http_client is shared
        assert app.state.oidc_verifier._shared_http_client is shared

    assert app.state.shared_http_client is None
    assert shared.is_closed


def test_genai_client_lru_cache_and_explicit_timeout(monkeypatch: pytest.MonkeyPatch) -> None:
    """Both GenerativeGateway and DecisionGateway reuse cached genai.Client instances with explicit timeout."""
    created_calls: list[dict[str, Any]] = []

    class FakeGenAIClient:
        def __init__(self, **kwargs: Any) -> None:
            created_calls.append(kwargs)

    monkeypatch.setattr("app.gateways.generative_gateway.genai.Client", FakeGenAIClient)
    monkeypatch.setattr("app.gateways.decision_gateway.genai.Client", FakeGenAIClient)

    settings = Settings(request_timeout_seconds=12.5)
    gen_gw = GenerativeGateway(settings)
    c1 = gen_gw._build_genai_client(use_vertex_ai=False, api_key="key-A")
    c2 = gen_gw._build_genai_client(use_vertex_ai=False, api_key="key-A")
    c3 = gen_gw._build_genai_client(use_vertex_ai=False, api_key="key-B")
    assert c1 is c2
    assert c1 is not c3
    assert len(created_calls) == 2
    assert created_calls[0]["http_options"].timeout == 12500

    dec_gw = DecisionGateway(settings)
    d1 = dec_gw._build_genai_client(api_key="key-A")
    d2 = dec_gw._build_genai_client(api_key="key-A")
    assert d1 is d2
    assert len(created_calls) == 3
    assert created_calls[2]["http_options"].timeout == 12500
    assert created_calls[2]["http_options"].api_version == "v1beta"


@pytest.mark.asyncio
async def test_execute_with_retry_retries_transient_only() -> None:
    """execute_with_retry retries 429/503 up to 3 total attempts and does not retry 400."""
    attempts_503 = 0

    async def flaky_503() -> httpx.Response:
        nonlocal attempts_503
        attempts_503 += 1
        req = httpx.Request("GET", "https://example.test/flaky")
        if attempts_503 < 3:
            return httpx.Response(503, request=req)
        return httpx.Response(200, request=req, json={"ok": True})

    ok_resp = await execute_with_retry(
        flaky_503, max_attempts=3, base_wait_seconds=0.001, max_wait_seconds=0.005
    )
    assert ok_resp.status_code == 200
    assert attempts_503 == 3

    attempts_400 = 0

    async def bad_400() -> httpx.Response:
        nonlocal attempts_400
        attempts_400 += 1
        return httpx.Response(400, request=httpx.Request("GET", "https://example.test/bad"))

    bad_resp = await execute_with_retry(
        bad_400, max_attempts=3, base_wait_seconds=0.001, max_wait_seconds=0.005
    )
    assert bad_resp.status_code == 400
    assert attempts_400 == 1


@pytest.mark.asyncio
async def test_http_400_degradation_logs_explicit_warning(
    caplog: pytest.LogCaptureFixture,
) -> None:
    """HTTP 400 fallback for Ollama think/images logs an explicit warning."""
    calls = 0

    def ollama_handler(request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        body = json.loads(request.content.decode("utf-8"))
        if "think" in body:
            return httpx.Response(400, text="unknown field: think")
        return httpx.Response(200, json={"response": "OK fallback", "prompt_eval_count": 5, "eval_count": 3})

    client = httpx.AsyncClient(transport=httpx.MockTransport(ollama_handler))
    gw = GenerativeGateway(Settings(), http_client=client)
    caplog.set_level(logging.WARNING)
    text, _, _, _ = await gw._synthesize_ollama(
        "Return JSON",
        model_name="llama3.2:latest",
        system_instruction=None,
        temperature=0.0,
        max_output_tokens=64,
        response_mime_type="application/json",
        base_url="http://ollama.local:11434",
    )
    await client.aclose()
    assert text == "OK fallback"
    assert calls == 2
    assert any("rejected 'think' with HTTP 400" in rec.message for rec in caplog.records)


def test_pubsub_monitoring_alert_endpoint_oidc_and_telegram_translation() -> None:
    """POST /api/v1/admin/ops/monitoring-alert accepts Pub/Sub OIDC tokens and translates Monitoring/Billing alerts."""
    pubsub_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    attacker_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    kid = "pubsub-key-1"
    jwk_payload = {"keys": [_rsa_key_to_jwk(pubsub_key, kid)]}

    sent_telegram_messages: list[str] = []

    def transport_handler(request: httpx.Request) -> httpx.Response:
        if str(request.url) == "https://jwks.test/certs":
            return httpx.Response(200, json=jwk_payload)
        if "api.telegram.org" in str(request.url):
            body = json.loads(request.content.decode("utf-8"))
            sent_telegram_messages.append(body["text"])
            return httpx.Response(200, json={"ok": True})
        return httpx.Response(404)

    pubsub_sa = "awb-scheduler-sa@demo-proj.iam.gserviceaccount.com"
    backend_url = "https://awb-backend-123.us-central1.run.app"
    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        scheduler_service_account_email=pubsub_sa,
        pubsub_push_service_account_email=pubsub_sa,
        backend_oidc_audience=backend_url,
        google_oidc_certs_url="https://jwks.test/certs",
        telegram_bot_token="123456:TESTTOKEN",  # nosec B106
        telegram_chat_id="-100123456",
    )
    app = create_app(settings)
    mock_http = httpx.AsyncClient(transport=httpx.MockTransport(transport_handler))
    app.state.oidc_verifier = GoogleOidcTokenVerifier(settings, http_client=mock_http)
    app.state.telegram_notifier._http_client = mock_http

    now = datetime.now(UTC)
    claims = {
        "iss": "https://accounts.google.com",
        "aud": backend_url,
        "email": pubsub_sa,
        "email_verified": True,
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=10)).timestamp()),
    }
    valid_pubsub_jwt = _sign_rs256_jwt(pubsub_key, kid, claims)
    bad_sig_jwt = _sign_rs256_jwt(attacker_key, kid, claims)

    incident_payload = {
        "incident": {
            "policy_name": "awb Backend HTTP 500 Alert",
            "state": "open",
            "condition_name": "Cloud Run Backend 5xx spike",
            "resource": {"labels": {"service_name": "awb-backend"}},
            "summary": "3 HTTP 5xx errors in 5m",
            "url": "https://console.cloud.google.com/monitoring/alerting/incidents/123",
        }
    }
    budget_payload = {
        "budgetDisplayName": "awb-free-tier-guardrail",
        "costAmount": 1.25,
        "budgetAmount": 5.0,
        "currencyCode": "USD",
        "alertThresholdExceeded": 0.25,
    }

    with TestClient(app) as client:
        # Unauthenticated or bad signature rejected
        assert client.post("/api/v1/admin/ops/monitoring-alert", json={"message": {"data": ""}}).status_code == 401
        assert (
            client.post(
                "/api/v1/admin/ops/monitoring-alert",
                headers={"Authorization": f"Bearer {bad_sig_jwt}"},
                json={"message": {"data": ""}},
            ).status_code
            == 401
        )

        # Pub/Sub SA cannot access regular admin routes like /settings
        assert (
            client.get(
                "/api/v1/admin/settings",
                headers={"Authorization": f"Bearer {valid_pubsub_jwt}"},
            ).status_code
            == 401
        )

        # Monitoring incident decoded & forwarded to Telegram
        r_inc = client.post(
            "/api/v1/admin/ops/monitoring-alert",
            headers={"Authorization": f"Bearer {valid_pubsub_jwt}"},
            json={
                "subscription": "projects/demo-proj/subscriptions/awb-alerts-push",
                "message": {
                    "data": base64.b64encode(json.dumps(incident_payload).encode("utf-8")).decode("ascii"),
                    "messageId": "m-1",
                },
            },
        )
        assert r_inc.status_code == 200
        inc_body = r_inc.json()
        assert inc_body["alert_kind"] == "monitoring_incident"
        assert inc_body["delivered_to_telegram"] is True

        # Billing budget alert decoded & forwarded to Telegram
        r_bud = client.post(
            "/api/v1/admin/ops/monitoring-alert",
            headers={"Authorization": f"Bearer {valid_pubsub_jwt}"},
            json={
                "subscription": "projects/demo-proj/subscriptions/awb-alerts-push",
                "message": {
                    "data": base64.b64encode(json.dumps(budget_payload).encode("utf-8")).decode("ascii"),
                    "messageId": "m-2",
                },
            },
        )
        assert r_bud.status_code == 200
        bud_body = r_bud.json()
        assert bud_body["alert_kind"] == "billing_budget"
        assert bud_body["delivered_to_telegram"] is True

    assert len(sent_telegram_messages) == 2
    assert "awb Backend HTTP 500 Alert" in sent_telegram_messages[0]
    assert "awb-free-tier-guardrail" in sent_telegram_messages[1]
