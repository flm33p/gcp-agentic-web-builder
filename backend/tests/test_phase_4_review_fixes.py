"""Tests for Phase 4 PR review fixes: Scheduler OIDC, Cloudflare Pages Direct Upload, Vault hydration, and prod secrets."""

from __future__ import annotations

import base64
import json
from datetime import UTC, datetime, timedelta

import httpx
import pytest
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient
from pydantic import ValidationError

from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas.api import (
    AdminSettingsPayload,
    BuildSiteRequest,
    PlanSiteRequest,
    UpdateSiteStateRequest,
    UpsertSecretRequest,
)
from app.schemas.blueprint import ContextSource
from app.schemas.common import (
    DeploymentTarget,
    SecretProviderKey,
    SecretStorageTarget,
    SourceType,
)
from app.services.gcp_auth import GoogleOidcTokenVerifier
from app.services.planner_service import PlannerService
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import (
    FirestoreRepository,
    InMemorySiteRegistry,
    SiteService,
    from_firestore_fields,
    to_firestore_fields,
)
from app.services.telegram_service import TelegramNotifier
from tests.helpers import install_fake_creation_llm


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
    admin_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    attacker_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    kid = "scheduler-key-1"
    admin_kid = "admin-key-1"
    jwk_payload = {
        "keys": [
            _rsa_key_to_jwk(scheduler_key, kid),
            _rsa_key_to_jwk(admin_key, admin_kid),
        ]
    }

    def jwks_handler(request: httpx.Request) -> httpx.Response:
        if str(request.url) == "https://jwks.test/certs":
            return httpx.Response(200, json=jwk_payload)
        return httpx.Response(404)

    scheduler_email = "awb-scheduler-sa@demo-proj.iam.gserviceaccount.com"
    admin_email = "admin@example.test"
    backend_url = "https://awb-backend.run.app"
    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails=admin_email,
        gemini_api_key="scheduler-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        scheduler_service_account_email=scheduler_email,
        scheduler_oidc_audience=backend_url,
        google_oidc_certs_url="https://jwks.test/certs",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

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
    valid_admin_jwt = _sign_rs256_jwt(
        admin_key,
        admin_kid,
        {**valid_claims, "email": admin_email},
    )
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
        admin_headers = {"Authorization": f"Bearer {valid_admin_jwt}"}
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


@pytest.mark.asyncio
async def test_site_service_build_and_state_succeed_without_cloudflare_credentials() -> None:
    """build_site and update_site_state work for hybrid_load_balanced without Cloudflare credentials."""
    settings = Settings(
        gemini_api_key="hybrid-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    install_fake_creation_llm(gateway)
    telegram = TelegramNotifier(settings)
    site_service = SiteService(
        settings=settings,
        registry=registry,
        gateway=gateway,
        telegram=telegram,
    )
    planner = PlannerService(settings=settings, gateway=gateway, site_service=site_service)

    hybrid_plan = await planner.plan_site(
        PlanSiteRequest(
            site_id="portfolio",
            subdomain="portfolio",
            site_title="Portfolio",
            goal_prompt="Personal portfolio",
            deployment_target=DeploymentTarget.HYBRID_LOAD_BALANCED,
            sources=[
                ContextSource(
                    source_id="bio",
                    source_type=SourceType.RAW_TEXT,
                    uri_or_ref="Cloud architect",
                )
            ],
        )
    )
    res_hybrid = await site_service.build_site(
        BuildSiteRequest(blueprint=hybrid_plan.blueprint, publish_immediately=True)
    )
    assert res_hybrid.site_spec.site_id == "portfolio"

    state_res = await site_service.update_site_state(
        "portfolio", UpdateSiteStateRequest(maintenance_mode=True)
    )
    assert state_res.cloudflare_republished is False
    assert state_res.site_spec.maintenance_mode is True

    gcp_plan = await planner.plan_site(
        PlanSiteRequest(
            site_id="repo-landing",
            subdomain="repo-landing",
            site_title="Repo",
            goal_prompt="Repo landing page",
            deployment_target=DeploymentTarget.GCP_PRIMARY,
            sources=[],
        )
    )
    res_gcp = await site_service.build_site(
        BuildSiteRequest(blueprint=gcp_plan.blueprint, publish_immediately=True)
    )
    assert res_gcp.site_spec.site_id == "repo-landing"


@pytest.mark.asyncio
async def test_secret_vault_hydrates_secrets_and_skips_deleted_or_expired() -> None:
    """SecretVaultService must restore encrypted secrets from Firestore on cold start."""
    docs: dict[str, dict[str, object]] = {}

    def fs_handler(request: httpx.Request) -> httpx.Response:
        marker = "/documents/"
        rel_path = request.url.path.split(marker, 1)[1].strip("/")
        if request.method == "PATCH":
            body = json.loads(request.content.decode("utf-8"))
            docs[rel_path] = {
                "name": f"projects/p/databases/(default)/documents/{rel_path}",
                "fields": body.get("fields", {}),
            }
            return httpx.Response(200, json=docs[rel_path])
        if request.method == "DELETE":
            docs.pop(rel_path, None)
            return httpx.Response(200, json={})
        if request.method == "GET":
            if rel_path in docs:
                return httpx.Response(200, json=docs[rel_path])
            prefix = f"{rel_path}/"
            children = [
                d
                for path_key, d in docs.items()
                if path_key.startswith(prefix) and "/" not in path_key[len(prefix) :]
            ]
            return httpx.Response(200, json={"documents": children})
        return httpx.Response(405)

    # Seed Firestore via a first Vault instance
    seed_settings = Settings(
        gcp_project_id="test-proj",
        firestore_emulator_host="localhost:8085",
        secret_vault_key="vault-master-key-0123456789",  # nosec B106
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(fs_handler)) as fs_client:
        repo1 = FirestoreRepository(seed_settings, http_client=fs_client)
        vault1 = SecretVaultService(seed_settings, firestore=repo1)
        await vault1.upsert_secret(
            UpsertSecretRequest(
                secret_key=SecretProviderKey.CLOUDFLARE_API_TOKEN,
                secret_value="cf-live-secret-9999",
                storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
            )
        )
        await vault1.upsert_secret(
            UpsertSecretRequest(
                secret_key=SecretProviderKey.GITHUB_TOKEN,
                secret_value="ghp_deleted_token",
                storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
            )
        )
        await vault1.delete_secret(SecretProviderKey.GITHUB_TOKEN)
        await vault1.update_admin_settings(
            AdminSettingsPayload(data_plane_rate_limit_per_min=75)
        )

        # Manually insert an already-expired encrypted secret with legacy v1 storage_target in Firestore
        ct_exp, nonce_exp = vault1._encrypt("expired-jev-key", SecretProviderKey.JEV_API_KEY.value)
        expired_doc = {
            "secret_key": SecretProviderKey.JEV_API_KEY.value,
            "ciphertext_b64": ct_exp,
            "nonce_b64": nonce_exp,
            "fingerprint_sha256": "sha256:000000000000",
            "storage_target": "gcp",
            "updated_at": datetime.now(UTC).isoformat(),
            "expires_at": (datetime.now(UTC) - timedelta(minutes=5)).isoformat(),
        }
        docs["_admin_vault/jev_api_key"] = {
            "name": "projects/p/databases/(default)/documents/_admin_vault/jev_api_key",
            "fields": to_firestore_fields(expired_doc),
        }

        # Simulate Cloud Run cold start with a fresh Settings & SecretVaultService
        cold_settings = Settings(
            gcp_project_id="test-proj",
            firestore_emulator_host="localhost:8085",
            secret_vault_key="vault-master-key-0123456789",  # nosec B106
        )
        repo2 = FirestoreRepository(cold_settings, http_client=fs_client)
        vault2 = SecretVaultService(cold_settings, firestore=repo2)
        assert cold_settings.cloudflare_api_token is None

        hydrated_resp = await vault2.get_admin_settings()
        assert cold_settings.cloudflare_api_token is None
        assert (
            vault2.get_secret_value(SecretProviderKey.CLOUDFLARE_API_TOKEN)
            == "cf-live-secret-9999"
        )
        assert vault2.get_secret_value(SecretProviderKey.GITHUB_TOKEN) is None
        assert vault2.get_secret_value(SecretProviderKey.JEV_API_KEY) is None
        assert "_admin_vault/github_token" not in docs
        assert hydrated_resp.settings.data_plane_rate_limit_per_min == 75
        assert hydrated_resp.settings.demo_panel_isolated_network is True
        assert from_firestore_fields(docs["_admin_vault/cloudflare_api_token"]["fields"])[
            "ciphertext_b64"
        ] != "cf-live-secret-9999"


def test_production_settings_fail_closed_on_default_or_weak_secrets(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Production and Cloud Run environments must enforce OIDC and reject default or short vault keys."""
    monkeypatch.delenv("K_SERVICE", raising=False)
    dev_settings = Settings(environment="development")
    assert dev_settings.oidc_enforcement_enabled is False

    valid_vault = "unit-test-vault-" + ("b" * 16)

    with pytest.raises(ValidationError):
        Settings(environment="prod")

    with pytest.raises(ValidationError):
        Settings(
            environment="production",
            secret_vault_key="replace-with-placeholder-key",
        )

    monkeypatch.setenv("K_SERVICE", "awb-backend")
    with pytest.raises(ValidationError):
        Settings(
            environment="development",
            secret_vault_key="short",
        )

    valid_prod = Settings(
        environment="prod",
        secret_vault_key=valid_vault,
    )
    assert valid_prod.environment == "prod"
    assert valid_prod.oidc_enforcement_enabled is True
