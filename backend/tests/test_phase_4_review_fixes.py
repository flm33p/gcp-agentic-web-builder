"""Tests for Phase 4 PR review fixes: Scheduler OIDC, Cloudflare Pages Direct Upload, Vault hydration, and prod secrets."""

from __future__ import annotations

import base64
import json
from datetime import UTC, datetime, timedelta

import httpx
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.services.gcp_auth import GoogleOidcTokenVerifier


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


def test_scheduler_google_oidc_token_allowed_only_on_sync() -> None:
    """Cloud Scheduler OIDC ID tokens must work on /sync while staying blocked on other Admin routes."""
    scheduler_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    attacker_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    kid = "scheduler-key-1"
    jwk_payload = {"keys": [_rsa_key_to_jwk(scheduler_key, kid)]}

    def jwks_handler(request: httpx.Request) -> httpx.Response:
        if str(request.url) == "https://jwks.test/certs":
            return httpx.Response(200, json=jwk_payload)
        return httpx.Response(404)

    scheduler_email = "awb-scheduler-sa@demo-proj.iam.gserviceaccount.com"
    backend_url = "https://awb-backend.run.app"
    settings = Settings(
        mcp_admin_token="test-admin-token-0123456789",  # nosec B106
        scheduler_service_account_email=scheduler_email,
        scheduler_oidc_audience=backend_url,
        google_oidc_certs_url="https://jwks.test/certs",
    )
    app = create_app(settings)

    now = datetime.now(UTC)
    valid_claims = {
        "iss": "https://accounts.google.com",
        "aud": backend_url,
        "email": scheduler_email,
        "email_verified": True,
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=10)).timestamp()),
    }
    valid_oidc_jwt = _sign_rs256_jwt(scheduler_key, kid, valid_claims)
    wrong_email_jwt = _sign_rs256_jwt(
        scheduler_key,
        kid,
        {**valid_claims, "email": "other-sa@demo-proj.iam.gserviceaccount.com"},
    )
    wrong_aud_jwt = _sign_rs256_jwt(
        scheduler_key,
        kid,
        {**valid_claims, "aud": "https://wrong-backend.run.app"},
    )
    expired_jwt = _sign_rs256_jwt(
        scheduler_key,
        kid,
        {
            **valid_claims,
            "iat": int((now - timedelta(hours=2)).timestamp()),
            "exp": int((now - timedelta(minutes=5)).timestamp()),
        },
    )
    bad_sig_jwt = _sign_rs256_jwt(attacker_key, kid, valid_claims)

    transport = httpx.MockTransport(jwks_handler)
    mock_client = httpx.AsyncClient(transport=transport)
    app.state.oidc_verifier = GoogleOidcTokenVerifier(settings, http_client=mock_client)
    with TestClient(app) as client:
        admin_headers = {"Authorization": "Bearer test-admin-token-0123456789"}
        plan_resp = client.post(
            "/api/v1/admin/sites/plan",
            headers=admin_headers,
            json={
                "site_id": "ai-news",
                "subdomain": "ai-news",
                "site_title": "AI News",
                "goal_prompt": "Daily AI news portal",
                "sources": [
                    {
                        "source_id": "src-note",
                        "source_type": "raw_text",
                        "uri_or_ref": "Local benchmark note",
                        "title": "Note",
                        "metadata": {"text": "Initial release summary"},
                    }
                ],
            },
        )
        assert plan_resp.status_code == 200
        bp = plan_resp.json()["blueprint"]

        build_resp = client.post(
            "/api/v1/admin/sites/build",
            headers=admin_headers,
            json={"blueprint": bp, "publish_immediately": True},
        )
        assert build_resp.status_code == 200

        # 1. Valid Scheduler OIDC token succeeds on /sync
        sync_ok = client.post(
            "/api/v1/admin/sites/ai-news/sync",
            headers={"Authorization": f"Bearer {valid_oidc_jwt}"},
            json={"force": False},
        )
        assert sync_ok.status_code == 200
        assert sync_ok.json()["site_id"] == "ai-news"

        # 2. Standard Admin Bearer token still works on /sync
        sync_bearer = client.post(
            "/api/v1/admin/sites/ai-news/sync",
            headers=admin_headers,
            json={"force": False},
        )
        assert sync_bearer.status_code == 200

        # 3. Scheduler OIDC token is strictly rejected on other Control Plane endpoints
        settings_denied = client.get(
            "/api/v1/admin/settings",
            headers={"Authorization": f"Bearer {valid_oidc_jwt}"},
        )
        assert settings_denied.status_code == 401

        build_denied = client.post(
            "/api/v1/admin/sites/build",
            headers={"Authorization": f"Bearer {valid_oidc_jwt}"},
            json={},
        )
        assert build_denied.status_code == 401

        # 4. Invalid OIDC claims/signatures are rejected with 401 on /sync
        for bad_token in (wrong_email_jwt, wrong_aud_jwt, expired_jwt, bad_sig_jwt):
            denied = client.post(
                "/api/v1/admin/sites/ai-news/sync",
                headers={"Authorization": f"Bearer {bad_token}"},
                json={"force": False},
            )
            assert denied.status_code == 401
