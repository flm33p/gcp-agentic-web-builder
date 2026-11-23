"""Security & UX flow tests for AES-256-GCM Secret Vault, auto-expiration purge, and dynamic sections/media."""

from datetime import UTC, datetime, timedelta

import httpx
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.common import (
    DeploymentTarget,
    PlannedSectionType,
    SecretProviderKey,
    SecretStorageTarget,
)
from app.services.cloudflare_pages_service import CloudflarePagesDeployer
from app.services.secret_vault_service import SecretVaultService
from tests.helpers import install_fake_creation_llm


def test_secret_vault_aes256_gcm_encryption_no_plaintext_and_auto_expiration_purge() -> None:
    """Verify AES-256-GCM encryption at rest, zero plaintext readback, and automatic expiration purge."""
    settings = Settings(
        mcp_admin_token="vault-admin-token-123",
        secret_vault_key="unit-test-master-vault-key-32bytes!",
        gemini_api_key=None,
    )
    app = create_app(settings)
    headers = {"Authorization": "Bearer vault-admin-token-123"}
    raw_secret = "AIzaSySuperSecretGeminiKey987654321"

    with TestClient(app) as client:
        # 1. Initial GET /api/v1/admin/settings shows gemini_api_key unconfigured
        res_init = client.get("/api/v1/admin/settings", headers=headers)
        assert res_init.status_code == 200
        body_init = res_init.json()
        gemini_item = next(
            s for s in body_init["secrets"] if s["secret_key"] == "gemini_api_key"
        )
        assert gemini_item["configured"] is False
        assert gemini_item["masked_value"] == ""
        assert body_init["readiness"]["creation_ready"] is False

        # Legacy storage targets outside firestore_aes256_gcm are rejected with 422
        res_legacy = client.post(
            "/api/v1/admin/settings/secrets",
            headers=headers,
            json={
                "secret_key": "gemini_api_key",
                "secret_value": raw_secret,
                "storage_target": "gcp",
            },
        )
        assert res_legacy.status_code == 422

        # 2. Upsert secret in single Firestore AES-256-GCM vault with future expiration
        future_exp = (datetime.now(UTC) + timedelta(minutes=10)).isoformat()
        res_upsert = client.post(
            "/api/v1/admin/settings/secrets",
            headers=headers,
            json={
                "secret_key": "gemini_api_key",
                "secret_value": raw_secret,
                "storage_target": SecretStorageTarget.FIRESTORE_AES256_GCM.value,
                "expires_at": future_exp,
            },
        )
        assert res_upsert.status_code == 200
        upsert_body = res_upsert.json()
        # Raw secret must NEVER appear in response JSON
        assert raw_secret not in res_upsert.text
        status_payload = next(
            s for s in upsert_body["secrets"] if s["secret_key"] == "gemini_api_key"
        )
        assert status_payload["configured"] is True
        assert status_payload["storage_target"] == "firestore_aes256_gcm"
        assert upsert_body["readiness"]["creation_ready"] is True
        assert upsert_body["readiness"]["rag_ready"] is True
        assert status_payload["masked_value"].startswith("AIza")
        assert status_payload["masked_value"].endswith("4321")
        assert status_payload["fingerprint_sha256"].startswith("sha256:")

        # Verify encrypted at-rest envelope inside vault service
        vault: SecretVaultService = app.state.secret_vault_service
        envelope = vault._entries[SecretProviderKey.GEMINI_API_KEY]
        assert raw_secret not in envelope.ciphertext_b64
        assert envelope.nonce_b64 != ""
        # Verify round-trip AES-256-GCM decryption works internally
        assert (
            vault._decrypt(
                envelope.ciphertext_b64,
                envelope.nonce_b64,
                SecretProviderKey.GEMINI_API_KEY.value,
            )
            == raw_secret
        )
        # Runtime settings updated in-memory for immediate gateway usage
        assert settings.gemini_api_key == raw_secret

        # 3. Past expiration date on submission immediately purges and does not activate
        past_exp = (datetime.now(UTC) - timedelta(seconds=10)).isoformat()
        res_past = client.post(
            "/api/v1/admin/settings/secrets",
            headers=headers,
            json={
                "secret_key": "jev_api_key",
                "secret_value": "jev_secret_key_value",
                "storage_target": SecretStorageTarget.FIRESTORE_AES256_GCM.value,
                "expires_at": past_exp,
            },
        )
        assert res_past.status_code == 200
        assert "jev_api_key" in res_past.json()["purged_expired_keys"]
        assert settings.jev_api_key is None

        # 4. Simulate key expiration passing and verify automatic purge
        envelope.expires_at = datetime.now(UTC) - timedelta(seconds=1)
        res_after_exp = client.get("/api/v1/admin/settings", headers=headers)
        assert res_after_exp.status_code == 200
        after_body = res_after_exp.json()
        assert "gemini_api_key" in after_body["purged_expired_keys"]
        gemini_after = next(
            s for s in after_body["secrets"] if s["secret_key"] == "gemini_api_key"
        )
        assert gemini_after["configured"] is False
        assert SecretProviderKey.GEMINI_API_KEY not in vault._entries
        assert settings.gemini_api_key is None


def test_admin_settings_update_and_delete_secret() -> None:
    """Verify updating preconfigured technical options and explicitly deleting a secret."""
    settings = Settings(mcp_admin_token="vault-admin-token-123")
    app = create_app(settings)
    headers = {"Authorization": "Bearer vault-admin-token-123"}

    with TestClient(app) as client:
        # Upsert Cloudflare token + account id
        res_cf = client.post(
            "/api/v1/admin/settings/secrets",
            headers=headers,
            json={
                "secret_key": "cloudflare_api_token",
                "secret_value": "cf_live_token_abcdef123456",
                "storage_target": SecretStorageTarget.FIRESTORE_AES256_GCM.value,
            },
        )
        assert res_cf.status_code == 200
        assert settings.cloudflare_api_token == "cf_live_token_abcdef123456"

        # Update global settings with 3 separate default engines (no deployment targets)
        res_put = client.put(
            "/api/v1/admin/settings",
            headers=headers,
            json={
                "default_secret_storage": "firestore_aes256_gcm",
                "enabled_generative_providers": ["gemini_ai_studio", "ollama_local"],
                "enabled_decision_providers": ["gemini_decisions", "cloudflare_clef"],
                "default_creation_provider": "gemini_ai_studio",
                "default_creation_model": "gemini-4-carbon",
                "default_creation_effort": "high",
                "default_rag_provider": "ollama_local",
                "default_rag_model": "qwen2.5-coder:7b",
                "default_rag_effort": "medium",
                "default_decision_provider": "cloudflare_clef",
                "default_decision_model": "@cf/clef/clef-flash",
                "use_vertex_ai": False,
                "demo_panel_isolated_network": False,
                "data_plane_rate_limit_per_min": 25,
                "ollama_base_url": "http://localhost:11434",
                "ollama_default_model": "qwen2.5-coder:7b",
                "byok_openai_base_url": "https://openrouter.ai/api/v1/chat/completions",
                "byok_default_model": "gpt-4o-mini",
                "jev_api_url": "https://jev.custom.example/v1/decide",
            },
        )
        assert res_put.status_code == 200
        put_body = res_put.json()
        put_data = put_body["settings"]
        assert put_data["default_secret_storage"] == "firestore_aes256_gcm"
        assert put_data["default_creation_model"] == "gemini-4-carbon"
        assert put_data["default_rag_provider"] == "ollama_local"
        assert put_data["default_decision_provider"] == "cloudflare_clef"
        assert put_data["demo_panel_isolated_network"] is True
        assert put_body["readiness"]["rag_ready"] is True
        assert put_body["readiness"]["decision_ready"] is False
        assert "CLOUDFLARE_ACCOUNT_ID" in put_body["readiness"]["decision_missing"]
        assert (
            put_data["byok_openai_base_url"]
            == "https://openrouter.ai/api/v1/chat/completions"
        )
        assert put_data["jev_api_url"] == "https://jev.custom.example/v1/decide"
        assert settings.data_plane_rate_limit_per_min == 25
        assert settings.creation_default_model == "gemini-4-carbon"
        assert settings.rag_default_model == "qwen2.5-coder:7b"
        assert (
            settings.byok_openai_base_url
            == "https://openrouter.ai/api/v1/chat/completions"
        )
        assert settings.jev_api_url == "https://jev.custom.example/v1/decide"

        # Delete Cloudflare secret
        res_del = client.delete(
            "/api/v1/admin/settings/secrets/cloudflare_api_token",
            headers=headers,
        )
        assert res_del.status_code == 200
        cf_after = next(
            s
            for s in res_del.json()["secrets"]
            if s["secret_key"] == "cloudflare_api_token"
        )
        assert cf_after["configured"] is False
        assert settings.cloudflare_api_token is None


def test_plan_and_build_multimedia_integration_and_section_filtering() -> None:
    """Verify uploaded MEDIA_ASSET sources create sec-media and populate SiteSpec.media_catalogue."""
    settings = Settings(
        mcp_admin_token="vault-admin-token-123",
        gemini_api_key="test-gemini-key",
        cloudflare_account_id="cf-acct-test",
        cloudflare_api_token="cf-tok-test",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    app.state.site_service.cloudflare_deployer = CloudflarePagesDeployer(
        settings,
        http_client=httpx.AsyncClient(
            transport=httpx.MockTransport(lambda _r: httpx.Response(500))
        ),
    )
    headers = {"Authorization": "Bearer vault-admin-token-123"}

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            headers=headers,
            json={
                "site_id": "portfolio",
                "subdomain": "portfolio",
                "site_title": "Portfolio Híbrido GCP + Cloudflare",
                "goal_prompt": "Mostrar proyectos Cloud/IA, vídeo de arquitectura y síntesis de CV.",
                "preferred_theme": "bento",
                "deployment_target": DeploymentTarget.HYBRID_LOAD_BALANCED.value,
                "supported_locales": ["es", "en"],
                "requested_sections": [
                    PlannedSectionType.CATALOG_DB.value,
                    PlannedSectionType.RAG_ASSISTANT.value,
                ],
                "sources": [
                    {
                        "source_id": "asset_demo_video",
                        "source_type": "media_asset",
                        "uri_or_ref": "https://storage.googleapis.com/media-bucket/sites/portfolio/media/demo.mp4",
                        "title": "Demo Arquitectura Multi-Cloud",
                        "metadata": {
                            "gcs_object_path": "sites/portfolio/media/demo.mp4",
                            "mime_type": "video/mp4",
                            "size_bytes": "204800",
                        },
                    }
                ],
            },
        )
        assert plan_res.status_code == 200
        blueprint = plan_res.json()["blueprint"]
        assert blueprint["deployment_target"] == "hybrid_load_balanced"

        section_ids = [s["section_id"] for s in blueprint["sections"]]
        # Because a media_asset source was attached, sec-media is automatically included!
        assert "sec-catalog" in section_ids
        assert "sec-rag" in section_ids
        assert "sec-media" in section_ids

        # Disable sec-rag before building to verify enabled filtering
        for sec in blueprint["sections"]:
            if sec["section_id"] == "sec-rag":
                sec["enabled"] = False

        build_res = client.post(
            "/api/v1/admin/sites/build",
            headers=headers,
            json={
                "blueprint": blueprint,
                "publish_immediately": True,
            },
        )
        assert build_res.status_code == 200
        site_spec = build_res.json()["site_spec"]
        assert site_spec["deployment_target"] == "hybrid_load_balanced"
        assert len(site_spec["media_catalogue"]) == 1
        assert site_spec["media_catalogue"][0]["asset_id"] == "asset_demo_video"
        assert site_spec["media_catalogue"][0]["mime_type"] == "video/mp4"

        built_section_ids = [
            s["section_id"] for s in site_spec["pages"][0]["sections"]
        ]
        assert "sec-catalog" in built_section_ids
        assert "sec-media" in built_section_ids
        assert "sec-rag" not in built_section_ids


def test_endpoint_probe_route_discovers_models_and_checks_fallback(monkeypatch) -> None:
    """Verify POST /api/v1/admin/endpoints/probe discovers Ollama/BYOK models and tests fallback."""
    settings = Settings(mcp_admin_token="vault-admin-token-123")
    app = create_app(settings)
    headers = {"Authorization": "Bearer vault-admin-token-123"}

    class _FakeProbeResp:
        def __init__(self, status_code: int, payload: dict) -> None:
            self.status_code = status_code
            self._payload = payload

        def json(self) -> dict:
            return self._payload

    class _FakeProbeClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def get(self, url: str, headers: dict | None = None):
            if url.endswith("/api/tags"):
                return _FakeProbeResp(
                    200,
                    {"models": [{"name": "llama3.2:3b"}, {"name": "qwen3:8b"}]},
                )
            if url.endswith("/models"):
                return _FakeProbeResp(
                    200,
                    {"data": [{"id": "gpt-5-mini"}, {"id": "gpt-4o-mini"}]},
                )
            return _FakeProbeResp(404, {})

    monkeypatch.setattr("app.services.endpoint_catalog_service.httpx.AsyncClient", _FakeProbeClient)

    with TestClient(app) as client:
        # 1. Calibrated fallback (0-token local heuristic)
        res_fb = client.post(
            "/api/v1/admin/endpoints/probe",
            headers=headers,
            json={"provider": "calibrated_fallback", "test_prompt": "Test rubric"},
        )
        assert res_fb.status_code == 200
        fb = res_fb.json()
        assert fb["reachable"] is True
        assert fb["models"][0]["model_id"] == "calibrated-rubric-heuristic-v1"
        assert "output_tokens=0" in (fb["smoke_test_output"] or "")

        # 2. Ollama local model discovery + per-model supported efforts
        res_ol = client.post(
            "/api/v1/admin/endpoints/probe",
            headers=headers,
            json={"provider": "ollama_local", "endpoint_url": "http://localhost:11434"},
        )
        assert res_ol.status_code == 200
        ol = res_ol.json()
        assert ol["reachable"] is True
        assert [m["model_id"] for m in ol["models"]] == ["llama3.2:3b", "qwen3:8b"]
        assert ol["models"][1]["supports_decision"] is True
        assert "high" in ol["models"][1]["supported_efforts"]

        # 3. BYOK OpenAI-compatible model discovery + per-model efforts
        res_byok = client.post(
            "/api/v1/admin/endpoints/probe",
            headers=headers,
            json={
                "provider": "byok_openai_compatible",
                "endpoint_url": "https://api.openai.com/v1/chat/completions",
            },
        )
        assert res_byok.status_code == 200
        byok = res_byok.json()
        assert byok["reachable"] is True
        by_id = {m["model_id"]: m for m in byok["models"]}
        assert "xhigh" in by_id["gpt-5-mini"]["supported_efforts"]
        assert "xhigh" not in by_id["gpt-4o-mini"]["supported_efforts"]

