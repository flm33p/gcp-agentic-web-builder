"""AES-256-GCM Secret Vault and Control Plane Configuration Service.

Security guarantees:
- API keys entered from the Control Plane Admin are encrypted at rest using
  authenticated AES-256-GCM with a PBKDF2-HMAC-SHA256 derived master key
  (seeded from GCP Secret Manager) and a fresh 96-bit cryptographic nonce per encryption.
- Plaintext API keys are NEVER returned in any REST/MCP response or written to logs.
- Only masked previews (e.g. `AIza••••9f2a`) and a short SHA-256 fingerprint are exposed.
- Persisted exclusively in encrypted Firestore (`firestore_aes256_gcm`) with automatic
  expiration (`expires_at`) purging expired secrets from runtime and storage.
"""

from __future__ import annotations

import base64
import hashlib
import logging
import os
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

from app.core.config import Settings
from app.schemas.api import (
    AdminSettingsPayload,
    AdminSettingsResponse,
    CapabilityReadiness,
    SecretStatusItem,
    UpsertSecretRequest,
)
from app.schemas.common import SecretProviderKey, SecretStorageTarget
from app.services.readiness import (
    check_cloudflare_ready,
    check_decision_provider_ready,
    check_generative_provider_ready,
)
from app.services.site_service import FirestoreRepository

logger = logging.getLogger(__name__)

_VAULT_SALT_PREFIX = b"ai-web-portfolio-engine-vault-v1:"
_FIRESTORE_CONFIG_DOC = "_admin_config/runtime_settings"
_FIRESTORE_VAULT_COLLECTION = "_admin_vault"

SECRET_LABELS: dict[SecretProviderKey, str] = {
    SecretProviderKey.GEMINI_API_KEY: "Google AI Studio / Gemini API Key",
    SecretProviderKey.CLOUDFLARE_ACCOUNT_ID: "Cloudflare Account ID (Workers AI / KV)",
    SecretProviderKey.CLOUDFLARE_API_TOKEN: "Cloudflare API Token (Clef / Load Balancer)",
    SecretProviderKey.JEV_API_KEY: "Jev Decision Model API Key (System 1)",
    SecretProviderKey.BYOK_API_KEY: "BYOK OpenAI-Compatible API Key",
    SecretProviderKey.GITHUB_TOKEN: "GitHub Personal Access Token (RAG ETag Sync)",
    SecretProviderKey.TELEGRAM_BOT_TOKEN: "Telegram Bot Token (Auditoría & Alertas)",
    SecretProviderKey.TELEGRAM_CHAT_ID: "Telegram Chat ID",
}


def mask_secret_value(raw: str | None) -> str:
    """Return an irreversible masked preview of a secret value without leaking plaintext."""
    if not raw:
        return ""
    cleaned = raw.strip()
    if not cleaned:
        return ""
    if len(cleaned) <= 6:
        return "•" * len(cleaned)
    if len(cleaned) <= 10:
        return f"{cleaned[:2]}{'•' * (len(cleaned) - 4)}{cleaned[-2:]}"
    return f"{cleaned[:4]}••••••••{cleaned[-4:]}"


def secret_fingerprint(raw: str | None) -> str:
    """Return a 12-hex-char SHA-256 fingerprint for audit verification without plaintext exposure."""
    if not raw or not raw.strip():
        return ""
    digest = hashlib.sha256(raw.strip().encode("utf-8")).hexdigest()
    return f"sha256:{digest[:12]}"


@dataclass
class _EncryptedSecretEntry:
    secret_key: SecretProviderKey
    ciphertext_b64: str
    nonce_b64: str
    masked_value: str
    fingerprint_sha256: str
    storage_target: SecretStorageTarget
    updated_at: datetime
    expires_at: datetime | None = None


class SecretVaultService:
    """Encrypted API key vault and global technical configuration manager."""

    def __init__(
        self,
        settings: Settings,
        firestore: FirestoreRepository | None = None,
    ) -> None:
        self.settings = settings
        self.firestore = firestore or FirestoreRepository(settings)
        self._aes_key = self._derive_aes256_key(settings)
        self._entries: dict[SecretProviderKey, _EncryptedSecretEntry] = {}
        self._hydrated_from_firestore: bool = False
        self._admin_payload = AdminSettingsPayload(
            default_secret_storage=SecretStorageTarget.FIRESTORE_AES256_GCM,
            use_vertex_ai=settings.use_vertex_ai,
            default_creation_provider=settings.creation_default_provider,
            default_creation_model=settings.creation_default_model,
            default_creation_effort=settings.creation_default_effort,
            default_rag_provider=settings.rag_default_provider,
            default_rag_model=settings.rag_default_model,
            default_rag_effort=settings.rag_default_effort,
            default_decision_provider=settings.decision_default_provider,
            default_decision_model=settings.decision_default_model,
            data_plane_rate_limit_per_min=settings.data_plane_rate_limit_per_min,
            ollama_base_url=settings.ollama_base_url,
            ollama_default_model=settings.ollama_default_model,
            byok_openai_base_url=settings.byok_openai_base_url,
            byok_default_model=settings.byok_openai_model,
            jev_api_url=settings.jev_api_url,
        )
        self._updated_at = datetime.now(UTC)
        self._seed_from_initial_settings()

    @staticmethod
    def _derive_aes256_key(settings: Settings) -> bytes:
        """Derive a 256-bit AES-GCM key using PBKDF2-HMAC-SHA256."""
        master_material = (
            f"{settings.secret_vault_key}:{settings.mcp_admin_token}:{settings.gcp_project_id}"
        ).encode()
        salt = hashlib.sha256(
            _VAULT_SALT_PREFIX + settings.gcp_project_id.encode("utf-8")
        ).digest()[:16]
        kdf = PBKDF2HMAC(
            algorithm=hashes.SHA256(),
            length=32,
            salt=salt,
            iterations=120_000,
        )
        return kdf.derive(master_material)

    def _encrypt(self, plaintext: str, aad: str) -> tuple[str, str]:
        """Encrypt plaintext with AES-256-GCM and authenticated key identifier AAD."""
        nonce = os.urandom(12)
        aesgcm = AESGCM(self._aes_key)
        ct = aesgcm.encrypt(nonce, plaintext.encode("utf-8"), aad.encode("utf-8"))
        return (
            base64.urlsafe_b64encode(ct).decode("ascii"),
            base64.urlsafe_b64encode(nonce).decode("ascii"),
        )

    def _decrypt(self, ciphertext_b64: str, nonce_b64: str, aad: str) -> str:
        """Decrypt AES-256-GCM ciphertext verifying authentication tag and AAD."""
        aesgcm = AESGCM(self._aes_key)
        ct = base64.urlsafe_b64decode(ciphertext_b64.encode("ascii"))
        nonce = base64.urlsafe_b64decode(nonce_b64.encode("ascii"))
        pt = aesgcm.decrypt(nonce, ct, aad.encode("utf-8"))
        return pt.decode("utf-8")

    def _seed_from_initial_settings(self) -> None:
        """Encrypt any bootstrap keys present in Settings at startup."""
        now = datetime.now(UTC)
        for key in SecretProviderKey:
            raw_val = getattr(self.settings, key.value, None)
            if isinstance(raw_val, str) and raw_val.strip():
                cleaned = raw_val.strip()
                ct_b64, nonce_b64 = self._encrypt(cleaned, key.value)
                self._entries[key] = _EncryptedSecretEntry(
                    secret_key=key,
                    ciphertext_b64=ct_b64,
                    nonce_b64=nonce_b64,
                    masked_value=mask_secret_value(cleaned),
                    fingerprint_sha256=secret_fingerprint(cleaned),
                    storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
                    updated_at=now,
                    expires_at=None,
                )

    def _apply_secret_to_runtime_settings(
        self, secret_key: SecretProviderKey, value: str | None
    ) -> None:
        """Update in-memory Settings singleton so Gateways and Services pick up live changes."""
        setattr(self.settings, secret_key.value, value)

    def _apply_payload_to_runtime_settings(self, payload: AdminSettingsPayload) -> None:
        """Sync non-secret technical presets into the live Settings instance."""
        self.settings.use_vertex_ai = payload.use_vertex_ai
        self.settings.creation_default_provider = payload.default_creation_provider
        self.settings.creation_default_model = payload.default_creation_model
        self.settings.creation_default_effort = payload.default_creation_effort
        self.settings.rag_default_provider = payload.default_rag_provider
        self.settings.rag_default_model = payload.default_rag_model
        self.settings.rag_default_effort = payload.default_rag_effort
        self.settings.generative_default_provider = payload.default_rag_provider
        self.settings.decision_default_provider = payload.default_decision_provider
        self.settings.decision_default_model = payload.default_decision_model
        self.settings.data_plane_rate_limit_per_min = payload.data_plane_rate_limit_per_min
        self.settings.ollama_base_url = payload.ollama_base_url
        self.settings.ollama_default_model = payload.ollama_default_model
        self.settings.byok_openai_base_url = payload.byok_openai_base_url
        self.settings.byok_openai_model = payload.byok_default_model
        self.settings.jev_api_url = payload.jev_api_url

    @staticmethod
    def _sanitize_hydrated_settings(raw_settings: dict[str, Any]) -> dict[str, Any]:
        """Migrate legacy v1 settings fields to v2 3-engine schema without validation failures."""
        cleaned = dict(raw_settings)
        legacy_provider = cleaned.get("default_generative_provider")
        if "default_rag_provider" not in cleaned and isinstance(legacy_provider, str):
            cleaned["default_rag_provider"] = legacy_provider
        if "default_creation_provider" not in cleaned and isinstance(legacy_provider, str):
            cleaned["default_creation_provider"] = legacy_provider
        for legacy_key in (
            "default_deployment_target",
            "portfolio_deployment_target",
            "default_generative_provider",
            "default_model_tier",
            "default_reasoning_effort",
        ):
            cleaned.pop(legacy_key, None)
        cleaned["default_secret_storage"] = SecretStorageTarget.FIRESTORE_AES256_GCM.value
        cleaned["demo_panel_isolated_network"] = True
        return cleaned

    async def ensure_hydrated(self) -> None:
        """Hydrate persisted admin settings and encrypted vault secrets from Firestore on cold start."""
        if self._hydrated_from_firestore or not self.firestore.is_remote_enabled():
            return
        self._hydrated_from_firestore = True

        cfg_doc = await self.firestore.get_document(_FIRESTORE_CONFIG_DOC)
        if isinstance(cfg_doc, dict) and isinstance(cfg_doc.get("settings"), dict):
            try:
                sanitized = self._sanitize_hydrated_settings(cfg_doc["settings"])
                loaded_payload = AdminSettingsPayload.model_validate(sanitized)
                self._admin_payload = loaded_payload
                self._apply_payload_to_runtime_settings(loaded_payload)
            except Exception as exc:
                logger.warning("Failed to hydrate admin settings from Firestore: %s", exc)

        now = datetime.now(UTC)
        vault_docs = await self.firestore.list_documents(_FIRESTORE_VAULT_COLLECTION)
        for doc in vault_docs:
            if not isinstance(doc, dict):
                continue
            raw_key = str(doc.get("secret_key") or "").strip()
            try:
                key = SecretProviderKey(raw_key)
            except ValueError:
                continue

            if doc.get("deleted"):
                self._entries.pop(key, None)
                self._apply_secret_to_runtime_settings(key, None)
                continue

            expires_at: datetime | None = None
            raw_exp = doc.get("expires_at")
            if isinstance(raw_exp, str) and raw_exp.strip():
                try:
                    parsed_exp = datetime.fromisoformat(raw_exp)
                    expires_at = (
                        parsed_exp
                        if parsed_exp.tzinfo is not None
                        else parsed_exp.replace(tzinfo=UTC)
                    )
                except ValueError:
                    expires_at = None

            if expires_at is not None and expires_at <= now:
                continue

            ciphertext_b64 = str(doc.get("ciphertext_b64") or "").strip()
            nonce_b64 = str(doc.get("nonce_b64") or "").strip()
            if not ciphertext_b64 or not nonce_b64:
                continue
            try:
                plaintext = self._decrypt(ciphertext_b64, nonce_b64, key.value)
            except Exception as exc:
                logger.warning("Failed to decrypt vaulted secret '%s': %s", key.value, exc)
                continue

            storage_target = SecretStorageTarget.FIRESTORE_AES256_GCM

            updated_at = now
            raw_updated = doc.get("updated_at")
            if isinstance(raw_updated, str) and raw_updated.strip():
                try:
                    parsed_upd = datetime.fromisoformat(raw_updated)
                    updated_at = (
                        parsed_upd
                        if parsed_upd.tzinfo is not None
                        else parsed_upd.replace(tzinfo=UTC)
                    )
                except ValueError:
                    updated_at = now

            self._entries[key] = _EncryptedSecretEntry(
                secret_key=key,
                ciphertext_b64=ciphertext_b64,
                nonce_b64=nonce_b64,
                masked_value=str(doc.get("masked_value") or mask_secret_value(plaintext)),
                fingerprint_sha256=str(
                    doc.get("fingerprint_sha256") or secret_fingerprint(plaintext)
                ),
                storage_target=storage_target,
                updated_at=updated_at,
                expires_at=expires_at,
            )
            self._apply_secret_to_runtime_settings(key, plaintext)

    async def purge_expired_secrets(
        self, *, now: datetime | None = None
    ) -> list[SecretProviderKey]:
        """Automatically purge any API key whose `expires_at` timestamp has passed."""
        await self.ensure_hydrated()
        current = now or datetime.now(UTC)
        purged: list[SecretProviderKey] = []
        for key, entry in list(self._entries.items()):
            if entry.expires_at is not None:
                exp = (
                    entry.expires_at
                    if entry.expires_at.tzinfo is not None
                    else entry.expires_at.replace(tzinfo=UTC)
                )
                if exp <= current:
                    purged.append(key)
                    await self.delete_secret(key)
                    logger.info(
                        "Purged expired secret '%s' (expired at %s)",
                        key.value,
                        exp.isoformat(),
                    )
        return purged

    async def upsert_secret(
        self, body: UpsertSecretRequest
    ) -> AdminSettingsResponse:
        """Encrypt and store an API key in the selected backend target with optional expiration."""
        await self.purge_expired_secrets()
        cleaned = body.secret_value.strip()
        now = datetime.now(UTC)
        expires_at = body.expires_at
        if expires_at is not None and expires_at.tzinfo is None:
            expires_at = expires_at.replace(tzinfo=UTC)

        # If already expired on submission, purge immediately and do not activate
        if expires_at is not None and expires_at <= now:
            await self.delete_secret(body.secret_key)
            return await self.get_admin_settings(already_purged=[body.secret_key])

        ct_b64, nonce_b64 = self._encrypt(cleaned, body.secret_key.value)
        entry = _EncryptedSecretEntry(
            secret_key=body.secret_key,
            ciphertext_b64=ct_b64,
            nonce_b64=nonce_b64,
            masked_value=mask_secret_value(cleaned),
            fingerprint_sha256=secret_fingerprint(cleaned),
            storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
            updated_at=now,
            expires_at=expires_at,
        )
        self._entries[body.secret_key] = entry
        self._apply_secret_to_runtime_settings(body.secret_key, cleaned)
        self._updated_at = now

        encrypted_record = {
            "secret_key": entry.secret_key.value,
            "ciphertext_b64": entry.ciphertext_b64,
            "nonce_b64": entry.nonce_b64,
            "masked_value": entry.masked_value,
            "fingerprint_sha256": entry.fingerprint_sha256,
            "storage_target": SecretStorageTarget.FIRESTORE_AES256_GCM.value,
            "updated_at": entry.updated_at.isoformat(),
            "expires_at": entry.expires_at.isoformat() if entry.expires_at else None,
        }

        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_FIRESTORE_VAULT_COLLECTION}/{body.secret_key.value}",
                encrypted_record,
            )

        return await self.get_admin_settings()

    async def delete_secret(self, secret_key: SecretProviderKey) -> AdminSettingsResponse:
        """Delete an API key from runtime memory and GCP Firestore vault."""
        await self.ensure_hydrated()
        self._entries.pop(secret_key, None)
        self._apply_secret_to_runtime_settings(secret_key, None)
        self._updated_at = datetime.now(UTC)

        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_FIRESTORE_VAULT_COLLECTION}/{secret_key.value}",
                {
                    "secret_key": secret_key.value,
                    "deleted": True,
                    "updated_at": self._updated_at.isoformat(),
                },
            )
        return await self.get_admin_settings()

    async def update_admin_settings(
        self, payload: AdminSettingsPayload
    ) -> AdminSettingsResponse:
        """Update global Control Plane technical presets and 3-engine defaults."""
        await self.purge_expired_secrets()
        enforced_payload = payload.model_copy(
            update={
                "demo_panel_isolated_network": True,
                "default_secret_storage": SecretStorageTarget.FIRESTORE_AES256_GCM,
            }
        )
        self._admin_payload = enforced_payload
        self._apply_payload_to_runtime_settings(enforced_payload)
        self._updated_at = datetime.now(UTC)

        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                _FIRESTORE_CONFIG_DOC,
                {
                    "settings": enforced_payload.model_dump(mode="json"),
                    "updated_at": self._updated_at.isoformat(),
                },
            )
        return await self.get_admin_settings()

    def resolve_decrypted_secret(self, secret_key: SecretProviderKey) -> str | None:
        """Internal-only decryption for backend runtime services after expiration check."""
        entry = self._entries.get(secret_key)
        if entry is None:
            return getattr(self.settings, secret_key.value, None)
        if entry.expires_at is not None:
            now = datetime.now(UTC)
            exp = (
                entry.expires_at
                if entry.expires_at.tzinfo is not None
                else entry.expires_at.replace(tzinfo=UTC)
            )
            if exp <= now:
                self._entries.pop(secret_key, None)
                self._apply_secret_to_runtime_settings(secret_key, None)
                return None
        return self._decrypt(
            entry.ciphertext_b64,
            entry.nonce_b64,
            secret_key.value,
        )

    def get_encrypted_entry_metadata(
        self, secret_key: SecretProviderKey
    ) -> dict[str, str] | None:
        """Diagnostic accessor for tests verifying AES-256-GCM ciphertext at rest."""
        entry = self._entries.get(secret_key)
        if entry is None:
            return None
        return {
            "ciphertext_b64": entry.ciphertext_b64,
            "nonce_b64": entry.nonce_b64,
            "masked_value": entry.masked_value,
            "fingerprint_sha256": entry.fingerprint_sha256,
            "storage_target": entry.storage_target.value,
        }

    def compute_readiness(self) -> CapabilityReadiness:
        """Compute live readiness flags for Creation, RAG, Decision, Cloudflare, GitHub, and Telegram."""
        creation_ready, creation_missing = check_generative_provider_ready(
            self.settings, self._admin_payload.default_creation_provider
        )
        rag_ready, rag_missing = check_generative_provider_ready(
            self.settings, self._admin_payload.default_rag_provider
        )
        decision_ready, decision_missing = check_decision_provider_ready(
            self.settings, self._admin_payload.default_decision_provider
        )
        cf_ready, cf_missing = check_cloudflare_ready(self.settings)
        github_ready = bool((self.settings.github_token or "").strip())
        telegram_ready = bool(
            (self.settings.telegram_bot_token or "").strip()
            and (self.settings.telegram_chat_id or "").strip()
        )
        return CapabilityReadiness(
            creation_ready=creation_ready,
            creation_provider=self._admin_payload.default_creation_provider,
            creation_model=self._admin_payload.default_creation_model,
            creation_missing=creation_missing,
            rag_ready=rag_ready,
            rag_provider=self._admin_payload.default_rag_provider,
            rag_model=self._admin_payload.default_rag_model,
            rag_missing=rag_missing,
            decision_ready=decision_ready,
            decision_provider=self._admin_payload.default_decision_provider,
            decision_model=self._admin_payload.default_decision_model,
            decision_missing=decision_missing,
            cloudflare_ready=cf_ready,
            cloudflare_missing=cf_missing,
            github_ready=github_ready,
            telegram_ready=telegram_ready,
            public_base_domain=(self.settings.public_base_domain or "").strip() or None,
            web_engine_public_url=(self.settings.web_engine_public_url or "").strip() or None,
        )

    async def get_admin_settings(
        self, *, already_purged: list[SecretProviderKey] | None = None
    ) -> AdminSettingsResponse:
        """Return current technical settings, readiness, and masked status of all managed secrets."""
        await self.ensure_hydrated()
        purged = list(already_purged or [])
        newly_purged = await self.purge_expired_secrets()
        for key in newly_purged:
            if key not in purged:
                purged.append(key)

        statuses: list[SecretStatusItem] = []
        for key in SecretProviderKey:
            entry = self._entries.get(key)
            if entry is not None:
                statuses.append(
                    SecretStatusItem(
                        secret_key=key,
                        label=SECRET_LABELS[key],
                        configured=True,
                        masked_value=entry.masked_value,
                        fingerprint_sha256=entry.fingerprint_sha256,
                        storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
                        updated_at=entry.updated_at,
                        expires_at=entry.expires_at,
                        expired=False,
                    )
                )
            else:
                statuses.append(
                    SecretStatusItem(
                        secret_key=key,
                        label=SECRET_LABELS[key],
                        configured=False,
                        masked_value="",
                        fingerprint_sha256="",
                        storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
                        updated_at=None,
                        expires_at=None,
                        expired=key in purged,
                    )
                )

        return AdminSettingsResponse(
            settings=self._admin_payload,
            secrets=statuses,
            readiness=self.compute_readiness(),
            purged_expired_keys=purged,
            updated_at=self._updated_at,
        )
