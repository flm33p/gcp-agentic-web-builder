"""Security hardening tests for Fase 1 (error sanitization, CORS, OIDC fail-closed, gateways, MCP, IP spoofing)."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta
from pathlib import Path

import httpx
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from starlette.requests import Request

from app.core.config import Settings
from app.core.exceptions import UnauthorizedAdminError
from app.core.security import _build_expected_audiences, extract_client_ip
from app.gateways.generative_gateway import _format_httpx_error
from app.main import create_app
from app.schemas.blueprint import DesignTokens, SiteBlueprint, SpecialSectionSpec
from app.schemas.common import (
    DecisionProvider,
    DecisionQuestionType,
    GenerativeProvider,
    InferenceEngineType,
    RagMode,
    SpecialSectionKind,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    InferenceBinding,
)
from app.schemas.site_spec import (
    ExportConfig,
    PageBlockKind,
    PageBlockSpec,
    PageSpec,
    SiteSpec,
    SiteStatus,
)
from app.services.gcp_auth import GoogleOidcTokenVerifier
from tests.helpers import install_fake_oidc_admin
from tests.test_phase_4_review_fixes import _rsa_key_to_jwk, _sign_rs256_jwt

REPO_ROOT = Path(__file__).resolve().parents[2]


def _publish_test_site(app, *, site_id: str = "sec-site") -> None:
    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id=f"bp-{site_id}",
        site_id=site_id,
        subdomain=site_id,
        site_title="Security Test Site",
        recommended_theme=StyleTheme.BENTO,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        created_at=now,
        updated_at=now,
        special_sections=[
            SpecialSectionSpec(
                section_id="eval-sec",
                kind=SpecialSectionKind.EVALUATOR,
                title="Evaluator",
            ),
            SpecialSectionSpec(
                section_id="rag-sec",
                kind=SpecialSectionKind.RAG,
                title="Assistant",
            ),
        ],
    )
    spec = SiteSpec(
        spec_id=f"spec-{site_id}-v1",
        site_id=site_id,
        blueprint_id=bp.blueprint_id,
        version=1,
        status=SiteStatus.PUBLISHED,
        subdomain=site_id,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Inicio", "en": "Home"},
                meta_description_i18n={"es": "Prueba", "en": "Test"},
                blocks=[
                    PageBlockSpec(
                        block_id="slot-eval-sec",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=0,
                        slot_section_id="eval-sec",
                    ),
                    PageBlockSpec(
                        block_id="slot-rag-sec",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=1,
                        slot_section_id="rag-sec",
                    ),
                ],
            )
        ],
        inference_bindings=[
            InferenceBinding(
                binding_id="bind-eval",
                widget_id="eval-sec",
                engine_type=InferenceEngineType.DECISION_MODEL,
                primary_provider=DecisionProvider.CALIBRATED_FALLBACK.value,
                model_name="calibrated-rubric-heuristic-v1",
                decision_questions=[
                    DecisionQuestionSpec(
                        question_id="fit",
                        type=DecisionQuestionType.NOUL,
                        instructions="Does input match?",
                        noul_true_description="RTX GPU",
                        noul_false_description="CPU only",
                    )
                ],
            ),
            InferenceBinding(
                binding_id="bind-rag",
                widget_id="rag-sec",
                engine_type=InferenceEngineType.GENERATIVE_RAG,
                primary_provider=GenerativeProvider.OLLAMA_LOCAL.value,
                model_name="qwen3:8b",
                rag_mode=RagMode.MARKDOWN_ASSISTANT,
                section_id="rag-sec",
            ),
        ],
        export_config=ExportConfig(),
        published_at=now,
    )
    app.state.site_registry.blueprints[site_id] = bp
    app.state.site_registry.plans[bp.blueprint_id] = bp
    app.state.site_registry.specs[site_id] = spec


def test_format_httpx_error_sanitizes_upstream_url_and_body() -> None:
    """Upstream provider URLs and response payloads are never exposed in error strings."""
    secret_url = "https://internal-ollama.corp.local:11434/api/generate"
    req = httpx.Request("POST", secret_url)
    resp = httpx.Response(502, text='{"error":"prompt leaked: CONFIDENTIAL_DOC_TEXT"}', request=req)
    status_exc = httpx.HTTPStatusError("Bad Gateway", request=req, response=resp)

    formatted_status = _format_httpx_error(status_exc, secret_url, 30.0)
    assert formatted_status == "HTTP 502"
    assert "internal-ollama" not in formatted_status
    assert "CONFIDENTIAL_DOC_TEXT" not in formatted_status

    timeout_exc = httpx.ReadTimeout("timed out reading https://internal-ollama.corp.local")
    formatted_timeout = _format_httpx_error(timeout_exc, secret_url, 30.0)
    assert "internal-ollama" not in formatted_timeout
    assert "ReadTimeout" in formatted_timeout

    conn_exc = httpx.ConnectError("All connection attempts failed to 10.240.0.5")
    formatted_conn = _format_httpx_error(conn_exc, secret_url, 30.0)
    assert formatted_conn == "ConnectError"
    assert "10.240.0.5" not in formatted_conn


def test_public_ai_action_sanitizes_provider_errors_and_no_wildcard_cors(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Data Plane /ai-action returns generic 503 on provider failure without ACAO: *."""
    settings = Settings(
        environment="prod",
        secret_vault_key="prod-secret-vault-key-1234567890",
        ollama_base_url="https://secret-tunnel.internal.test:11434",
    )
    app = create_app(settings)
    _publish_test_site(app, site_id="sec-site")

    class _FailingClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, headers: dict | None = None, json: dict | None = None):
            req = httpx.Request("POST", url)
            resp = httpx.Response(
                500,
                text='{"error":"SENSITIVE_PROMPT_CHUNK_SECRET"}',
                request=req,
            )
            raise httpx.HTTPStatusError("Upstream 500", request=req, response=resp)

    monkeypatch.setattr("app.gateways.generative_gateway.httpx.AsyncClient", _FailingClient)

    with TestClient(app) as client:
        res = client.post(
            "/api/v1/sites/sec-site/ai-action",
            headers={"Origin": "https://evil.attacker.example"},
            json={
                "widget_id": "rag-sec",
                "locale": "en",
                "input_text": "Tell me about the architecture.",
            },
        )
        assert res.status_code == 503
        assert "access-control-allow-origin" not in res.headers
        body = res.json()
        assert body["error"] == "provider_unavailable"
        assert "SENSITIVE_PROMPT_CHUNK_SECRET" not in res.text
        assert "secret-tunnel.internal.test" not in res.text
        assert body["details"] == {}


def test_production_cors_blocks_arbitrary_origin_and_500_is_generic() -> None:
    """In production with empty ALLOWED_CORS_ORIGINS, arbitrary origins get no ACAO and 500s hide trace details."""
    settings = Settings(
        environment="prod",
        secret_vault_key="prod-secret-vault-key-1234567890",
        backend_oidc_audience="https://awb-backend-123.us-central1.run.app",
    )
    app = create_app(settings)

    @app.get("/_boom_test")
    async def _boom() -> dict[str, str]:
        raise ValueError("secret-internal-dsn-password")

    with TestClient(app, raise_server_exceptions=False) as client:
        preflight = client.options(
            "/api/v1/sites/resolve",
            headers={
                "Origin": "https://evil.attacker.example",
                "Access-Control-Request-Method": "GET",
            },
        )
        assert "access-control-allow-origin" not in preflight.headers

        err_res = client.get(
            "/_boom_test",
            headers={"Origin": "https://evil.attacker.example"},
        )
        assert err_res.status_code == 500
        assert "access-control-allow-origin" not in err_res.headers
        payload = err_res.json()
        assert payload["error"] == "internal_server_error"
        assert payload["message"] == "Internal server error."
        assert "ValueError" not in err_res.text
        assert "secret-internal-dsn-password" not in err_res.text
        assert payload["details"].get("request_id")


def test_gateway_endpoints_require_admin_oidc_and_ignore_body_rate_overrides() -> None:
    """Direct /api/v1/gateways/* endpoints require Admin OIDC (rejecting MCP SA) and ignore body overrides."""
    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        mcp_client_service_account_email="awb-mcp-client-sa@test.iam.gserviceaccount.com",
        data_plane_rate_limit_per_min=1,
    )
    app = create_app(settings)
    admin_headers = install_fake_oidc_admin(app, admin_email="admin@example.test")

    decision_payload = {
        "site_id": "gw-sec",
        "widget_id": "w1",
        "plane": "data_plane",
        "provider": "calibrated_fallback",
        "input_text": "Workstation RTX 4080",
        "questions": [
            {
                "question_id": "q1",
                "type": "noul",
                "instructions": "Has GPU?",
                "noul_true_description": "RTX",
                "noul_false_description": "CPU",
            }
        ],
        "client_ip": "198.51.100.99",
        "rate_limit_per_min_override": 600,
    }

    with TestClient(app) as client:
        assert client.post("/api/v1/gateways/decision", json=decision_payload).status_code == 401
        assert (
            client.post(
                "/api/v1/gateways/generative",
                json={"prompt": "hi", "plane": "data_plane"},
            ).status_code
            == 401
        )
        assert client.post("/api/v1/gateways/embeddings", json={"texts": ["hi"]}).status_code == 401

        # First Admin-authenticated Data Plane gateway call succeeds
        ok_res = client.post(
            "/api/v1/gateways/decision",
            headers=admin_headers,
            json=decision_payload,
        )
        assert ok_res.status_code == 200

        # Second call from same IP with different client_ip & override=600 MUST hit configured limit=1 (429)
        limited_res = client.post(
            "/api/v1/gateways/decision",
            headers=admin_headers,
            json={
                **decision_payload,
                "client_ip": "203.0.113.200",
                "rate_limit_per_min_override": 600,
            },
        )
        assert limited_res.status_code == 429
        assert "access-control-allow-origin" not in limited_res.headers

    # MCP client SA must be rejected on /api/v1/gateways/*
    app_mcp = create_app(settings)
    mcp_headers = install_fake_oidc_admin(
        app_mcp,
        admin_email="awb-mcp-client-sa@test.iam.gserviceaccount.com",
    )
    with TestClient(app_mcp) as client:
        assert (
            client.post(
                "/api/v1/gateways/decision",
                headers=mcp_headers,
                json=decision_payload,
            ).status_code
            == 401
        )


def test_visitor_ai_action_rejects_decision_questions_and_uses_binding() -> None:
    """Visitors cannot inject custom decision_questions into /api/v1/sites/{id}/ai-action."""
    app = create_app(Settings())
    _publish_test_site(app, site_id="sec-eval")

    with TestClient(app) as client:
        injected = client.post(
            "/api/v1/sites/sec-eval/ai-action",
            json={
                "widget_id": "eval-sec",
                "locale": "en",
                "input_text": "RTX 4090 workstation",
                "decision_questions": [
                    {
                        "question_id": "evil",
                        "type": "noul",
                        "instructions": "Injected question",
                    }
                ],
            },
        )
        assert injected.status_code == 422

        valid = client.post(
            "/api/v1/sites/sec-eval/ai-action",
            json={
                "widget_id": "eval-sec",
                "locale": "en",
                "input_text": "RTX 4090 workstation",
            },
        )
        assert valid.status_code == 200
        assert set(valid.json()["decision_answers"].keys()) == {"fit"}


@pytest.mark.asyncio
async def test_oidc_verifier_fails_closed_when_expected_audiences_empty() -> None:
    """GoogleOidcTokenVerifier must reject tokens when expected_audiences is empty."""
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    jwk_payload = {"keys": [_rsa_key_to_jwk(key, "k1")]}

    def handler(_req: httpx.Request) -> httpx.Response:
        return httpx.Response(200, json=jwk_payload)

    settings = Settings(google_oidc_certs_url="https://jwks.test/certs")
    now = datetime.now(UTC)
    jwt = _sign_rs256_jwt(
        key,
        "k1",
        {
            "iss": "https://accounts.google.com",
            "aud": "https://awb-backend.run.app",
            "email": "admin@example.test",
            "email_verified": True,
            "iat": int(now.timestamp()),
            "exp": int((now + timedelta(minutes=5)).timestamp()),
        },
    )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        verifier = GoogleOidcTokenVerifier(settings, http_client=client)
        with pytest.raises(UnauthorizedAdminError):
            await verifier.verify_google_id_token(
                jwt,
                allowed_emails={"admin@example.test"},
                expected_audiences=set(),
            )


def test_build_expected_audiences_ignores_host_in_production() -> None:
    """In production, valid audiences come strictly from configured CSV/env, never Host headers."""
    prod_settings = Settings(
        environment="prod",
        secret_vault_key="prod-secret-vault-key-1234567890",
        backend_oidc_audience="https://awb-backend-123.us-central1.run.app, https://legacy.a.run.app/",
        scheduler_oidc_audience="https://sched.run.app/",
        google_oauth_client_id="client-123.apps.googleusercontent.com",
    )
    audiences = _build_expected_audiences(
        prod_settings,
        proto="http",
        host="attacker.evil.example",
        path="/api/v1/admin/sites",
    )
    assert audiences == {
        "https://awb-backend-123.us-central1.run.app",
        "https://legacy.a.run.app",
        "https://sched.run.app",
        "client-123.apps.googleusercontent.com",
    }
    assert "http://attacker.evil.example" not in audiences


def test_extract_client_ip_production_anti_spoofing() -> None:
    """In production, extract_client_ip uses rightmost X-Forwarded-For and verifies Origin Secret for CF-Connecting-IP."""
    prod_settings = Settings(
        environment="prod",
        secret_vault_key="prod-secret-vault-key-1234567890",
        origin_verify_secret="worker-origin-secret-999",
    )
    app_stub = type("AppStub", (), {"state": type("StateStub", (), {"settings": prod_settings})()})()

    spoofed_req = Request(
        {
            "type": "http",
            "method": "POST",
            "path": "/api/v1/sites/s1/ai-action",
            "app": app_stub,
            "headers": [
                (b"cf-connecting-ip", b"1.1.1.1"),
                (b"x-awb-origin-verify", b"wrong-secret"),
                (b"x-forwarded-for", b"9.9.9.9, 198.51.100.77"),
            ],
            "client": ("10.0.0.1", 12345),
        }
    )
    assert extract_client_ip(spoofed_req) == "198.51.100.77"

    verified_req = Request(
        {
            "type": "http",
            "method": "POST",
            "path": "/api/v1/sites/s1/ai-action",
            "app": app_stub,
            "headers": [
                (b"cf-connecting-ip", b"203.0.113.55"),
                (b"x-awb-origin-verify", b"worker-origin-secret-999"),
                (b"x-forwarded-for", b"9.9.9.9, 198.51.100.77"),
            ],
            "client": ("10.0.0.1", 12345),
        }
    )
    assert extract_client_ip(verified_req) == "203.0.113.55"


def test_mcp_dns_rebinding_protection_rejects_untrusted_host_in_prod() -> None:
    """FastMCP /mcp/sse enforces TransportSecuritySettings Host validation in production."""
    settings = Settings(
        environment="prod",
        secret_vault_key="prod-secret-vault-key-1234567890",
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        backend_oidc_audience="https://awb-backend-123.us-central1.run.app",
    )
    app = create_app(settings)
    headers = install_fake_oidc_admin(app, admin_email="admin@example.test")

    with TestClient(app) as client:
        denied = client.post(
            "/mcp/sse",
            headers={**headers, "Host": "evil-rebinding.attacker.local"},
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}},
        )
        assert denied.status_code == 421

        allowed = client.post(
            "/mcp/sse",
            headers={**headers, "Host": "awb-backend-123.us-central1.run.app"},
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}},
        )
        assert allowed.status_code == 200
        assert len(allowed.json()["result"]["tools"]) == 11


def test_admin_proxy_and_web_engine_phase1_security_hygiene() -> None:
    """Verify admin_panel/proxy/server.mjs and web_engine/src/lib/gcp-oidc.ts Fase 1 hardening."""
    proxy_src = (REPO_ROOT / "admin_panel" / "proxy" / "server.mjs").read_text(encoding="utf-8")
    assert 'pathname === "/health"' in proxy_src
    assert "requireClientId" in proxy_src
    assert "verifyCloudflareAccessJwt" in proxy_src
    assert "CF_ACCESS_AUD" in proxy_src
    assert "CF_ACCESS_TEAM_DOMAIN" in proxy_src

    oidc_ts = (REPO_ROOT / "web_engine" / "src" / "lib" / "gcp-oidc.ts").read_text(encoding="utf-8")
    assert 'lower.startsWith("access-control-")' in oidc_ts
    assert "ORIGIN_VERIFY_SECRET" in oidc_ts

    eval_tsx = (
        REPO_ROOT / "web_engine" / "src" / "components" / "islands" / "SemaphoreEvaluator.tsx"
    ).read_text(encoding="utf-8")
    assert "decision_questions:" not in eval_tsx
