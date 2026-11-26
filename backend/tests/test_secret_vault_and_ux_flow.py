"""Security & UX flow tests for AES-256-GCM Secret Vault, Named Connections, Zero Defaults, Unified Telegram, and Dynamic Models."""

from datetime import UTC, datetime, timedelta

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.common import (
    DeploymentTarget,
    PlannedSectionType,
    SecretProviderKey,
    SecretStorageTarget,
)
from app.schemas.inference import supported_efforts_for_model
from app.services.secret_vault_service import SecretVaultService
from tests.helpers import install_fake_creation_llm


def test_secret_vault_aes256_gcm_encryption_no_plaintext_and_auto_expiration_purge() -> None:
    """Verify AES-256-GCM encryption at rest, zero plaintext or masked readback, and automatic expiration purge."""
    settings = Settings(
        secret_vault_key="unit-test-master-vault-key-32bytes!",
        gemini_api_key=None,
    )
    app = create_app(settings)
    headers: dict[str, str] = {}
    raw_secret = "ghp_SuperSecretGitHubPat987654321"

    with TestClient(app) as client:
        # 1. Initial GET /api/v1/admin/settings shows zero defaults and NO masked_value key anywhere
        res_init = client.get("/api/v1/admin/settings", headers=headers)
        assert res_init.status_code == 200
        assert "masked_value" not in res_init.text
        body_init = res_init.json()
        assert body_init["connections"] == []
        assert body_init["settings"]["default_creation_model"] == ""
        assert body_init["settings"]["default_creation_effort"] is None
        assert body_init["settings"]["ollama_base_url"] == ""
        assert body_init["settings"]["byok_openai_base_url"] == ""
        gh_item = next(
            s for s in body_init["secrets"] if s["secret_key"] == "github_token"
        )
        assert gh_item["configured"] is False
        assert body_init["readiness"]["creation_ready"] is False

        # Legacy storage targets outside firestore_aes256_gcm are rejected with 422
        res_legacy = client.post(
            "/api/v1/admin/settings/secrets",
            headers=headers,
            json={
                "secret_key": "github_token",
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
                "secret_key": "github_token",
                "secret_value": raw_secret,
                "storage_target": SecretStorageTarget.FIRESTORE_AES256_GCM.value,
                "expires_at": future_exp,
            },
        )
        assert res_upsert.status_code == 200
        upsert_body = res_upsert.json()
        assert raw_secret not in res_upsert.text
        assert "masked_value" not in res_upsert.text
        status_payload = next(
            s for s in upsert_body["secrets"] if s["secret_key"] == "github_token"
        )
        assert status_payload["configured"] is True
        assert status_payload["storage_target"] == "firestore_aes256_gcm"
        assert upsert_body["readiness"]["github_ready"] is True
        assert status_payload["fingerprint_sha256"].startswith("hmac-sha256:")

        vault: SecretVaultService = app.state.secret_vault_service
        envelope = vault._entries[SecretProviderKey.GITHUB_TOKEN]
        assert raw_secret not in envelope.ciphertext_b64
        assert envelope.nonce_b64 != ""
        assert (
            vault._decrypt(
                envelope.ciphertext_b64,
                envelope.nonce_b64,
                SecretProviderKey.GITHUB_TOKEN.value,
            )
            == raw_secret
        )
        assert settings.github_token is None
        assert vault.get_secret_value(SecretProviderKey.GITHUB_TOKEN) == raw_secret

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
        assert "github_token" in after_body["purged_expired_keys"]
        gh_after = next(
            s for s in after_body["secrets"] if s["secret_key"] == "github_token"
        )
        assert gh_after["configured"] is False
        assert SecretProviderKey.GITHUB_TOKEN not in vault._entries
        assert settings.github_token is None
        assert vault.get_secret_value(SecretProviderKey.GITHUB_TOKEN) is None


def test_independent_named_connections_crud_duplicate_and_unified_telegram() -> None:
    """Verify independent Creation/Web/Decision connections, unique names (409), Clef-only CF, and unified Telegram."""
    settings = Settings(
        secret_vault_key="vault-key-connections-1234567890!",
        gemini_api_key=None,
    )
    app = create_app(settings)
    headers: dict[str, str] = {}

    with TestClient(app) as client:
        # 1. Creation connection with Gemini AI Studio Key A + thinking model effort
        c1 = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Gemini Creación Personal",
                "role": "creation",
                "provider": "gemini_ai_studio",
                "model_name": "gemini-4-hydrogen",
                "reasoning_effort": "high",
                "api_key": "test-key-aaaa-0000000000",  # gitleaks:allow
            },
        )
        assert c1.status_code == 200
        assert "test-key-aaaa-0000000000" not in c1.text  # gitleaks:allow
        assert "masked_value" not in c1.text
        conn1 = c1.json()["connections"][0]
        assert conn1["name"] == "Gemini Creación Personal"
        assert conn1["configured"] is True
        assert conn1["reasoning_effort"] == "high"
        assert "xhigh" in conn1["supported_efforts"]

        # 2. Separate Web connection with DIFFERENT Gemini AI Studio Key B
        c2 = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Gemini Webs Visitantes",
                "role": "web",
                "provider": "gemini_ai_studio",
                "model_name": "gemini-4-hydrogen",
                "reasoning_effort": "low",
                "api_key": "test-key-bbbb-0000000000",  # gitleaks:allow
            },
        )
        assert c2.status_code == 200
        assert "test-key-bbbb-0000000000" not in c2.text  # gitleaks:allow
        conn2 = next(
            c for c in c2.json()["connections"] if c["name"] == "Gemini Webs Visitantes"
        )
        assert conn2["configured"] is True

        # Verify distinct decrypted keys inside vault
        vault: SecretVaultService = app.state.secret_vault_service
        dec1 = vault.resolve_connection(conn1["connection_id"])
        dec2 = vault.resolve_connection(conn2["connection_id"])
        assert dec1 is not None and dec2 is not None
        assert dec1.api_key == "test-key-aaaa-0000000000"  # gitleaks:allow
        assert dec2.api_key == "test-key-bbbb-0000000000"  # gitleaks:allow

        # 3. Duplicate name (case-insensitive across roles) returns 409
        dup = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "gemini creación personal",
                "role": "decision",
                "provider": "gemini_decisions",
                "model_name": "gemini-decision-1",
                "api_key": "test-key-cccc-0000000000",  # gitleaks:allow
            },
        )
        assert dup.status_code == 409
        assert dup.json()["error"] == "duplicate_connection_name"

        # 4. Cloudflare Workers AI (Clef) inside Decision section holds Account ID + API Token exclusively
        c_clef = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Clef Edge Guardrail",
                "role": "decision",
                "provider": "cloudflare_clef",
                "model_name": "@cf/cloudflare/clef-flash",
                "cloudflare_account_id": "cf-acct-exclusivo-001",
                "api_key": "cf-token-exclusivo-999",
            },
        )
        assert c_clef.status_code == 200
        assert "cf-acct-exclusivo-001" not in c_clef.text
        assert "cf-token-exclusivo-999" not in c_clef.text
        clef_item = next(
            c for c in c_clef.json()["connections"] if c["name"] == "Clef Edge Guardrail"
        )
        assert clef_item["configured"] is True
        assert clef_item["has_cloudflare_account_id"] is True
        assert clef_item["supported_efforts"] == []
        assert clef_item["reasoning_effort"] is None

        # 5. Unified Telegram save + delete
        tg_save = client.post(
            "/api/v1/admin/settings/integrations/telegram",
            headers=headers,
            json={"bot_token": "123456:TelegramBotTokenXYZ", "chat_id": "-10099887766"},
        )
        assert tg_save.status_code == 200
        assert "123456:TelegramBotTokenXYZ" not in tg_save.text
        assert tg_save.json()["readiness"]["telegram_ready"] is True
        assert settings.telegram_bot_token is None
        assert settings.telegram_chat_id is None
        assert (
            vault.get_secret_value(SecretProviderKey.TELEGRAM_BOT_TOKEN)
            == "123456:TelegramBotTokenXYZ"
        )
        assert vault.get_secret_value(SecretProviderKey.TELEGRAM_CHAT_ID) == "-10099887766"

        tg_del = client.delete("/api/v1/admin/settings/integrations/telegram", headers=headers)
        assert tg_del.status_code == 200
        assert tg_del.json()["readiness"]["telegram_ready"] is False
        assert settings.telegram_bot_token is None
        assert settings.telegram_chat_id is None
        assert vault.get_secret_value(SecretProviderKey.TELEGRAM_BOT_TOKEN) is None
        assert vault.get_secret_value(SecretProviderKey.TELEGRAM_CHAT_ID) is None

        # 6. Update connection model & preserve encrypted API key when omitted on PUT
        c_upd = client.put(
            f"/api/v1/admin/settings/connections/{conn2['connection_id']}",
            headers=headers,
            json={
                "name": "Gemini Webs Visitantes",
                "role": "web",
                "provider": "gemini_ai_studio",
                "model_name": "gemini-4-argon",
                "reasoning_effort": "medium",
            },
        )
        assert c_upd.status_code == 200
        dec2_after = vault.resolve_connection(conn2["connection_id"])
        assert dec2_after is not None and dec2_after.api_key == "test-key-bbbb-0000000000"  # gitleaks:allow

        c_del = client.delete(
            f"/api/v1/admin/settings/connections/{clef_item['connection_id']}",
            headers=headers,
        )
        assert c_del.status_code == 200
        assert all(
            c["connection_id"] != clef_item["connection_id"]
            for c in c_del.json()["connections"]
        )


def test_dynamic_effort_support_per_model_and_endpoint() -> None:
    """Verify effort options are empty by default unless model+endpoint actually supports reasoning."""
    assert supported_efforts_for_model("", provider="gemini_ai_studio") == []
    assert supported_efforts_for_model(None, provider="ollama_local") == []
    assert supported_efforts_for_model("gemma3:4b", provider="ollama_local") == []
    assert supported_efforts_for_model("llama3.2:3b", provider="ollama_local") == []
    assert supported_efforts_for_model("gpt-4o-mini", provider="byok_openai_compatible") == []
    assert supported_efforts_for_model("gemini-decision-1", provider="gemini_decisions") == []
    assert len(supported_efforts_for_model("qwen3:8b", provider="ollama_local")) == 4
    assert len(supported_efforts_for_model("o3-mini", provider="byok_openai_compatible")) == 3


def test_plan_and_build_multimedia_integration_and_named_connections() -> None:
    """Verify MEDIA_ASSET sources, named connections propagation, and per-site rate limit without Cloudflare keys."""
    settings = Settings(
        secret_vault_key="vault-key-plan-build-1234567890!",
        gemini_api_key=None,
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    headers: dict[str, str] = {}

    with TestClient(app) as client:
        c_create = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Creation Conn",
                "role": "creation",
                "provider": "gemini_ai_studio",
                "model_name": "gemini-4-hydrogen",
                "api_key": "test-key-create-00000000",  # gitleaks:allow
            },
        ).json()["connections"]
        create_id = c_create[0]["connection_id"]

        c_web = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Web Conn",
                "role": "web",
                "provider": "gemini_ai_studio",
                "model_name": "gemini-4-hydrogen",
                "api_key": "test-key-web-00000000000",  # gitleaks:allow
            },
        ).json()["connections"]
        web_id = next(c["connection_id"] for c in c_web if c["name"] == "Web Conn")

        c_dec = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Guardrail Heuristic",
                "role": "decision",
                "provider": "calibrated_fallback",
                "model_name": "calibrated-rubric-heuristic-v1",
            },
        ).json()["connections"]
        dec_id = next(
            c["connection_id"] for c in c_dec if c["name"] == "Guardrail Heuristic"
        )

        # HYBRID_LOAD_BALANCED works cleanly WITHOUT any Cloudflare API keys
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
                "creation_connection_id": create_id,
                "web_connection_id": web_id,
                "decision_connection_id": dec_id,
                "guardrail_connection_id": dec_id,
                "visitor_rate_limit_per_min": 15,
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
        assert blueprint["creation_connection_id"] == create_id
        assert blueprint["web_connection_id"] == web_id
        assert blueprint["guardrail_connection_id"] == dec_id
        assert blueprint["visitor_rate_limit_per_min"] == 15

        section_ids = [s["section_id"] for s in blueprint["sections"]]
        assert "sec-catalog" in section_ids
        assert "sec-rag" in section_ids
        assert "sec-media" in section_ids

        for sec in blueprint["sections"]:
            if sec["section_id"] == "sec-rag":
                sec["enabled"] = False

        build_res = client.post(
            "/api/v1/admin/sites/build",
            headers=headers,
            json={"blueprint": blueprint, "publish_immediately": True},
        )
        assert build_res.status_code == 200
        site_spec = build_res.json()["site_spec"]
        assert site_spec["deployment_target"] == "hybrid_load_balanced"
        assert site_spec["visitor_rate_limit_per_min"] == 15
        assert site_spec["guardrail_connection_name"] == "Guardrail Heuristic"
        assert len(site_spec["media_catalogue"]) == 1
        assert site_spec["media_catalogue"][0]["asset_id"] == "asset_demo_video"
        assert site_spec["media_catalogue"][0]["mime_type"] == "video/mp4"

        built_section_ids = [
            s["section_id"] for s in site_spec["pages"][0]["sections"]
        ]
        assert "sec-catalog" in built_section_ids
        assert "sec-media" in built_section_ids
        assert "sec-rag" not in built_section_ids

        # Execute database action via public /ai-action
        pub_res = client.post(
            "/api/v1/sites/portfolio/ai-action",
            json={"widget_id": "catalog-grid", "locale": "es", "input_text": "ver"},
        )
        assert pub_res.status_code == 200
        assert pub_res.json()["output_tokens"] == 0


def test_endpoint_probe_route_discovers_models_and_checks_fallback(monkeypatch) -> None:
    """Verify POST /api/v1/admin/endpoints/probe discovers Ollama/BYOK models and tests fallback."""
    settings = Settings()
    app = create_app(settings)
    headers: dict[str, str] = {}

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


def test_gemini_decisions_connection_does_not_require_manual_model_name(
    monkeypatch,
) -> None:
    """Gemini Decisions API auto-assigns gemini-decision-1 when model_name is omitted and on probe."""
    settings = Settings(
        secret_vault_key="gd-vault-key-1234567890123456!",
        gemini_api_key=None,
    )
    app = create_app(settings)
    headers: dict[str, str] = {}

    class _FakeGeminiResp:
        def __init__(self, status_code: int, payload: dict) -> None:
            self.status_code = status_code
            self._payload = payload
            self.text = str(payload)

        def json(self) -> dict:
            return self._payload

    class _FakeGeminiProbeClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def get(self, url: str, headers: dict | None = None):
            # Real Google /v1beta/models returns generative models without decision model entries
            return _FakeGeminiResp(
                200,
                {
                    "models": [
                        {
                            "name": "models/gemini-2.5-flash",
                            "displayName": "Gemini 2.5 Flash",
                            "supportedGenerationMethods": ["generateContent"],
                        }
                    ]
                },
            )

    monkeypatch.setattr(
        "app.services.endpoint_catalog_service.httpx.AsyncClient",
        _FakeGeminiProbeClient,
    )

    with TestClient(app) as client:
        # 1. Probing gemini_decisions returns gemini-decision-1 even if /v1beta/models lists only generative models
        probe_res = client.post(
            "/api/v1/admin/endpoints/probe",
            headers=headers,
            json={
                "provider": "gemini_decisions",
                "api_key_override": "test-key-decision-000000",  # gitleaks:allow
            },
        )
        assert probe_res.status_code == 200
        probe_body = probe_res.json()
        assert probe_body["reachable"] is True
        assert probe_body["models"][0]["model_id"] == "gemini-decision-1"

        # 2. Creating gemini_decisions connection WITHOUT model_name succeeds and auto-assigns gemini-decision-1
        create_res = client.post(
            "/api/v1/admin/settings/connections",
            headers=headers,
            json={
                "name": "Gemini Decisions Auto",
                "role": "decision",
                "provider": "gemini_decisions",
                "api_key": "test-key-decision-000000",  # gitleaks:allow
            },
        )
        assert create_res.status_code == 200
        conns = create_res.json()["connections"]
        created = next(c for c in conns if c["name"] == "Gemini Decisions Auto")
        assert created["model_name"] == "gemini-decision-1"
        assert created["configured"] is True
        assert created["supported_efforts"] == []


def test_firestore_legacy_hydration_and_cors_on_unexpected_500() -> None:
    """Legacy/corrupt Firestore site docs never break /sites or /plans, and 500s keep CORS headers."""
    settings = Settings(
        secret_vault_key="legacy-vault-key-12345678901234!",
    )
    app = create_app(settings)
    headers: dict[str, str] = {}
    now_iso = datetime.now(UTC).isoformat()

    legacy_bp = {
        "blueprint_id": "bp-legacy-001",
        "site_id": "legacy-site",
        "subdomain": "legacy-site",
        "site_title": "Legacy Site",
        "site_description": "Legacy description",
        "recommended_theme": "bento",
        "deployment_target": "gcp_primary",
        "supported_locales": ["es", "en"],
        "default_locale": "es",
        "sources": [],
        "collections": [],
        "rag_indexes": [],
        "sections": [
            {
                "section_id": "sec-rag",
                "section_type": "rag_assistant",
                "order": 0,
                "title_es": "Asistente",
                "title_en": "Assistant",
                "layout_variant": "interactive-island",
                "storage_strategy": "firestore_vector_rag",
                "sandbox_html_allowed": True,
                "widgets": [
                    {
                        "widget_id": "rag-assistant",
                        "widget_type": "RagSynthesisBox",
                        "title_es": "RAG",
                        "title_en": "RAG",
                        "storage_strategy": "firestore_vector_rag",
                        "engine_type": "GENERATIVE_RAG",
                        "binding_id": "legacy-site-binding-rag",
                        "rationale": "Legacy rationale",
                    }
                ],
                "enabled": True,
                "recommended_by_ai": True,
            }
        ],
        "inference_bindings": [
            {
                "binding_id": "legacy-site-binding-rag",
                "widget_id": "rag-assistant",
                "plane": "data_plane",
                "engine_type": "GENERATIVE_RAG",
                "primary_provider": "ollama_local",
                "model_name": "gemma3:4b",
                "model_tier": "low",
                "reasoning_effort": "medium",
                "allow_visitor_byok": True,
            }
        ],
        "planner_rationale": "Legacy plan",
        "estimated_monthly_cost_usd": 0.0,
        "created_at": now_iso,
        "updated_at": now_iso,
    }
    legacy_spec = {
        "spec_id": "spec-legacy-site-v1",
        "site_id": "legacy-site",
        "blueprint_id": "bp-legacy-001",
        "version": 1,
        "status": "published",
        "subdomain": "legacy-site",
        "deployment_target": "gcp_primary",
        "supported_locales": ["es", "en"],
        "default_locale": "es",
        "pages": [],
        "collections": [],
        "rag_indexes": [],
        "inference_bindings": legacy_bp["inference_bindings"],
        "media_catalogue": [],
        "i18n_dictionary": {"es": {"site_title": "Legacy Site"}, "en": {"site_title": "Legacy Site"}},
        "export_config": {
            "zip_export_enabled": True,
            "cloudflare_pages_ready": True,
            "github_pages_ready": True,
            "deployment_target": "gcp_primary",
            "obsolete_flag": True,
        },
        "published_at": now_iso,
    }

    class _LegacyFirestoreRepo:
        def is_remote_enabled(self) -> bool:
            return True

        async def list_documents(self, collection_path: str, page_size: int = 100):
            if collection_path == "sites":
                return [
                    {
                        "site_id": "legacy-site",
                        "blueprint": legacy_bp,
                        "site_spec": legacy_spec,
                    },
                    {
                        "site_id": "corrupt-site",
                        "blueprint": {"broken": True},
                        "site_spec": {"bad": True},
                    },
                ]
            if collection_path == "_admin_plans":
                return [legacy_bp, {"blueprint_id": "bp-corrupt", "broken": True}]
            return []

        async def get_document(self, doc_path: str):
            return None

        async def upsert_document(self, doc_path: str, data: dict):
            return True

        async def delete_document(self, doc_path: str):
            return True

    app.state.site_service.firestore = _LegacyFirestoreRepo()

    @app.get("/_test_unhandled_500")
    async def _raise_unhandled_500() -> dict[str, str]:
        raise RuntimeError("boom unexpected")

    with TestClient(app, raise_server_exceptions=False) as client:
        res_sites = client.get("/api/v1/admin/sites", headers=headers)
        assert res_sites.status_code == 200
        sites_body = res_sites.json()
        assert sites_body["total"] == 1
        assert sites_body["sites"][0]["site_id"] == "legacy-site"
        migrated_binding = app.state.site_registry.specs["legacy-site"].inference_bindings[0]
        assert migrated_binding.reasoning_effort is None

        res_plans = client.get("/api/v1/admin/plans", headers=headers)
        assert res_plans.status_code == 200
        plans_body = res_plans.json()
        assert plans_body["total"] == 1
        assert plans_body["plans"][0]["blueprint_id"] == "bp-legacy-001"

        res_500 = client.get("/_test_unhandled_500")
        assert res_500.status_code == 500
        assert "access-control-allow-origin" not in res_500.headers
        body_500 = res_500.json()
        assert body_500["error"] == "internal_server_error"
        assert body_500["message"] == "Internal server error."
        assert "boom unexpected" not in res_500.text
        assert body_500["details"].get("request_id")



