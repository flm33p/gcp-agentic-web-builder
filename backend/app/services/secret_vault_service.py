"""AES-256-GCM Secret Vault and Independent Named Connections Manager.

Security guarantees:
- API keys and connection credentials entered from the Control Plane Admin are encrypted
  at rest using authenticated AES-256-GCM with a PBKDF2-HMAC-SHA256 derived master key
  (seeded from GCP Secret Manager) and a fresh 96-bit cryptographic nonce per encryption.
- Plaintext API keys and masked previews are NEVER returned in any REST/MCP response or
  written to logs.
- Persisted exclusively in encrypted Firestore (`firestore_aes256_gcm`) with automatic
  expiration (`expires_at`) purging expired secrets and connections from runtime and storage.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import logging
import os
import time
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

from app.core.config import Settings
from app.core.exceptions import DomainError, ResourceNotFoundError
from app.schemas.api import (
    AdminSettingsPayload,
    AdminSettingsResponse,
    CapabilityReadiness,
    InferenceConnectionItem,
    SecretStatusItem,
    UpsertConnectionRequest,
    UpsertSecretRequest,
    UpsertTelegramRequest,
)
from app.schemas.common import (
    ConnectionRole,
    DecisionProvider,
    GenerativeProvider,
    ReasoningEffort,
    SecretProviderKey,
    SecretStorageTarget,
)
from app.schemas.inference import supported_efforts_for_model
from app.services.readiness import check_connection_ready
from app.services.site_service import FirestoreRepository

logger = logging.getLogger(__name__)

_VAULT_SALT_PREFIX = b"ai-web-portfolio-engine-vault-v1:"
_FIRESTORE_CONFIG_DOC = "_admin_config/runtime_settings"
_FIRESTORE_VAULT_COLLECTION = "_admin_vault"
_FIRESTORE_CONNECTIONS_COLLECTION = "_admin_connections"

SECRET_LABELS: dict[SecretProviderKey, str] = {
    SecretProviderKey.GEMINI_API_KEY: "Google AI Studio / Gemini API Key",
    SecretProviderKey.CLOUDFLARE_ACCOUNT_ID: "Cloudflare Account ID (Workers AI Clef)",
    SecretProviderKey.CLOUDFLARE_API_TOKEN: "Cloudflare API Token (Workers AI Clef)",
    SecretProviderKey.JEV_API_KEY: "Jev Decision Model API Key",
    SecretProviderKey.BYOK_API_KEY: "OpenAI-Compatible (BYOK) API Key",
    SecretProviderKey.GITHUB_TOKEN: "GitHub Token (Opcional · Repos privados o >60 req/h)",
    SecretProviderKey.TELEGRAM_BOT_TOKEN: "Telegram Bot Token (Auditoría & Alertas)",
    SecretProviderKey.TELEGRAM_CHAT_ID: "Telegram Chat ID",
}


@dataclass
class _EncryptedSecretEntry:
    secret_key: SecretProviderKey
    ciphertext_b64: str
    nonce_b64: str
    fingerprint_sha256: str
    storage_target: SecretStorageTarget
    updated_at: datetime
    expires_at: datetime | None = None


@dataclass
class _EncryptedConnectionEntry:
    connection_id: str
    name: str
    role: ConnectionRole
    provider: str
    endpoint_url: str | None
    model_name: str
    reasoning_effort: ReasoningEffort | None
    api_key_ciphertext_b64: str
    api_key_nonce_b64: str
    cf_account_ciphertext_b64: str
    cf_account_nonce_b64: str
    gcp_project_id: str | None
    gcp_region: str | None
    updated_at: datetime
    expires_at: datetime | None = None


@dataclass(frozen=True)
class ResolvedConnectionCredentials:
    """Internal-only decrypted connection configuration for Gateways and Probe Service."""

    connection_id: str
    name: str
    role: ConnectionRole
    provider: str
    endpoint_url: str | None
    model_name: str
    reasoning_effort: ReasoningEffort | None
    api_key: str | None
    cloudflare_account_id: str | None
    gcp_project_id: str | None
    gcp_region: str | None

    @property
    def use_vertex_ai(self) -> bool:
        """Whether this named connection targets Vertex AI."""
        return self.provider == GenerativeProvider.VERTEX_AI.value


class SecretVaultService:
    """Encrypted API key vault, named connection store, and technical config manager."""

    def __init__(
        self,
        settings: Settings,
        firestore: FirestoreRepository | None = None,
        style_service: Any | None = None,
    ) -> None:
        self.settings = settings
        self.firestore = firestore or FirestoreRepository(settings)
        self.style_service = style_service
        self._aes_key = self._derive_aes256_key(settings)
        self._entries: dict[SecretProviderKey, _EncryptedSecretEntry] = {}
        self._connections: dict[str, _EncryptedConnectionEntry] = {}
        self._revoked_runtime_keys: set[SecretProviderKey] = set()
        self._hydration_ttl_seconds: float = 60.0
        self._last_hydrated_mono: float | None = None
        self._admin_payload = AdminSettingsPayload(
            default_secret_storage=SecretStorageTarget.FIRESTORE_AES256_GCM,
            use_vertex_ai=settings.use_vertex_ai,
            data_plane_rate_limit_per_min=settings.data_plane_rate_limit_per_min,
            harness_max_total_tokens=settings.harness_default_max_total_tokens,
            harness_max_output_tokens=settings.harness_max_output_tokens,
            harness_max_duration_seconds=settings.harness_default_max_duration_seconds,
            harness_stream_slice_max_seconds=settings.harness_stream_slice_max_seconds,
            harness_max_repair_attempts=settings.harness_default_max_repair_attempts,
            request_timeout_seconds=settings.request_timeout_seconds,
            control_plane_stream_inactivity_timeout_seconds=(
                settings.control_plane_stream_inactivity_timeout_seconds
            ),
        )
        self._updated_at = datetime.now(UTC)
        self._seed_from_initial_settings()

    def _fingerprint(self, raw: str | None) -> str:
        """Compute keyed HMAC-SHA256 fingerprint so leaked digests resist offline brute-force."""
        if not raw or not raw.strip():
            return ""
        digest = hmac.new(
            self._aes_key,
            raw.strip().encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()
        return f"hmac-sha256:{digest[:12]}"

    @staticmethod
    def _derive_aes256_key(settings: Settings) -> bytes:
        """Derive a 256-bit AES-GCM key using PBKDF2-HMAC-SHA256."""
        master_material = (
            f"{settings.secret_vault_key}:{settings.gcp_project_id}"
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
                    fingerprint_sha256=self._fingerprint(cleaned),
                    storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
                    updated_at=now,
                    expires_at=None,
                )

    def _apply_payload_to_runtime_settings(self, payload: AdminSettingsPayload) -> None:
        """Sync non-secret technical presets into the live Settings instance when explicitly set."""
        self.settings.use_vertex_ai = payload.use_vertex_ai
        self.settings.creation_default_provider = payload.default_creation_provider
        if payload.default_creation_model.strip():
            self.settings.creation_default_model = payload.default_creation_model.strip()
        self.settings.creation_default_effort = payload.default_creation_effort
        self.settings.rag_default_provider = payload.default_rag_provider
        if payload.default_rag_model.strip():
            self.settings.rag_default_model = payload.default_rag_model.strip()
        self.settings.rag_default_effort = payload.default_rag_effort
        self.settings.generative_default_provider = payload.default_rag_provider
        self.settings.decision_default_provider = payload.default_decision_provider
        if payload.default_decision_model.strip():
            self.settings.decision_default_model = payload.default_decision_model.strip()
        self.settings.data_plane_rate_limit_per_min = payload.data_plane_rate_limit_per_min
        self.settings.harness_default_max_total_tokens = payload.harness_max_total_tokens
        self.settings.harness_max_output_tokens = payload.harness_max_output_tokens
        self.settings.harness_default_max_duration_seconds = (
            payload.harness_max_duration_seconds
        )
        self.settings.harness_stream_slice_max_seconds = (
            payload.harness_stream_slice_max_seconds
        )
        self.settings.harness_default_max_repair_attempts = (
            payload.harness_max_repair_attempts
        )
        self.settings.request_timeout_seconds = payload.request_timeout_seconds
        self.settings.control_plane_stream_inactivity_timeout_seconds = (
            payload.control_plane_stream_inactivity_timeout_seconds
        )
        if payload.ollama_base_url.strip():
            self.settings.ollama_base_url = payload.ollama_base_url.strip()
        if payload.ollama_default_model.strip():
            self.settings.ollama_default_model = payload.ollama_default_model.strip()
        if payload.byok_openai_base_url.strip():
            self.settings.byok_openai_base_url = payload.byok_openai_base_url.strip()
        if payload.byok_default_model.strip():
            self.settings.byok_openai_model = payload.byok_default_model.strip()
        if payload.jev_api_url.strip():
            self.settings.jev_api_url = payload.jev_api_url.strip()

    @staticmethod
    def _sanitize_hydrated_settings(raw_settings: dict[str, Any]) -> dict[str, Any]:
        """Migrate legacy v1/v2 settings fields cleanly without validation failures."""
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

    @staticmethod
    def _parse_utc_iso(raw_val: Any) -> datetime | None:
        if isinstance(raw_val, datetime):
            return raw_val if raw_val.tzinfo is not None else raw_val.replace(tzinfo=UTC)
        if not isinstance(raw_val, str) or not raw_val.strip():
            return None
        try:
            parsed = datetime.fromisoformat(raw_val)
            return parsed if parsed.tzinfo is not None else parsed.replace(tzinfo=UTC)
        except ValueError:
            return None

    def has_fresh_hydration(self) -> bool:
        """Return True when remote hydration is unnecessary or within the 60s TTL window."""
        if not self.firestore.is_remote_enabled():
            return True
        if self._last_hydrated_mono is None:
            return False
        return (time.monotonic() - self._last_hydrated_mono) < self._hydration_ttl_seconds

    async def ensure_hydrated(self, *, force: bool = False) -> None:
        """Hydrate admin settings, vault secrets, and encrypted connections with a 60s TTL."""
        if not self.firestore.is_remote_enabled():
            return
        now_mono = time.monotonic()
        if (
            not force
            and self._last_hydrated_mono is not None
            and (now_mono - self._last_hydrated_mono) < self._hydration_ttl_seconds
        ):
            return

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
                self._revoked_runtime_keys.add(key)
                continue

            expires_at = self._parse_utc_iso(doc.get("expires_at") or doc.get("expire_at"))
            if expires_at is not None and expires_at <= now:
                self._entries.pop(key, None)
                self._revoked_runtime_keys.add(key)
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

            updated_at = self._parse_utc_iso(doc.get("updated_at")) or now
            self._revoked_runtime_keys.discard(key)
            self._entries[key] = _EncryptedSecretEntry(
                secret_key=key,
                ciphertext_b64=ciphertext_b64,
                nonce_b64=nonce_b64,
                fingerprint_sha256=str(
                    doc.get("fingerprint_sha256") or self._fingerprint(plaintext)
                ),
                storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
                updated_at=updated_at,
                expires_at=expires_at,
            )

        conn_docs = await self.firestore.list_documents(_FIRESTORE_CONNECTIONS_COLLECTION)
        for doc in conn_docs:
            if not isinstance(doc, dict):
                continue
            cid = str(doc.get("connection_id") or "").strip()
            if not cid:
                continue
            if doc.get("deleted"):
                self._connections.pop(cid, None)
                continue
            expires_at = self._parse_utc_iso(doc.get("expires_at") or doc.get("expire_at"))
            if expires_at is not None and expires_at <= now:
                self._connections.pop(cid, None)
                continue
            try:
                role = ConnectionRole(str(doc.get("role") or "").strip())
            except ValueError:
                continue

            raw_effort = doc.get("reasoning_effort")
            effort: ReasoningEffort | None = None
            if isinstance(raw_effort, str) and raw_effort.strip():
                try:
                    effort = ReasoningEffort(raw_effort.strip())
                except ValueError:
                    effort = None

            api_ct = str(doc.get("api_key_ciphertext_b64") or "").strip()
            api_nonce = str(doc.get("api_key_nonce_b64") or "").strip()
            cf_ct = str(doc.get("cf_account_ciphertext_b64") or "").strip()
            cf_nonce = str(doc.get("cf_account_nonce_b64") or "").strip()
            if api_ct and api_nonce:
                try:
                    self._decrypt(api_ct, api_nonce, f"conn:{cid}:api_key")
                except Exception as exc:
                    logger.warning("Failed to decrypt API key for connection '%s': %s", cid, exc)
                    continue
            if cf_ct and cf_nonce:
                try:
                    self._decrypt(cf_ct, cf_nonce, f"conn:{cid}:cf_account_id")
                except Exception as exc:
                    logger.warning(
                        "Failed to decrypt Cloudflare account for connection '%s': %s", cid, exc
                    )
                    continue

            updated_at = self._parse_utc_iso(doc.get("updated_at")) or now
            self._connections[cid] = _EncryptedConnectionEntry(
                connection_id=cid,
                name=str(doc.get("name") or cid).strip(),
                role=role,
                provider=str(doc.get("provider") or "").strip(),
                endpoint_url=(str(doc.get("endpoint_url")).strip() or None)
                if doc.get("endpoint_url") is not None
                else None,
                model_name=str(doc.get("model_name") or "").strip(),
                reasoning_effort=effort,
                api_key_ciphertext_b64=api_ct,
                api_key_nonce_b64=api_nonce,
                cf_account_ciphertext_b64=cf_ct,
                cf_account_nonce_b64=cf_nonce,
                gcp_project_id=(str(doc.get("gcp_project_id")).strip() or None)
                if doc.get("gcp_project_id") is not None
                else None,
                gcp_region=(str(doc.get("gcp_region")).strip() or None)
                if doc.get("gcp_region") is not None
                else None,
                updated_at=updated_at,
                expires_at=expires_at,
            )

        self._last_hydrated_mono = time.monotonic()

    async def _delete_secret_record(self, secret_key: SecretProviderKey) -> None:
        self._entries.pop(secret_key, None)
        self._revoked_runtime_keys.add(secret_key)
        self._updated_at = datetime.now(UTC)
        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(
                f"{_FIRESTORE_VAULT_COLLECTION}/{secret_key.value}"
            )

    async def purge_expired_secrets(
        self, *, now: datetime | None = None
    ) -> list[SecretProviderKey]:
        """Automatically purge any API key or connection whose `expires_at` timestamp has passed."""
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
                    await self._delete_secret_record(key)
                    logger.info(
                        "Purged expired secret '%s' (expired at %s)",
                        key.value,
                        exp.isoformat(),
                    )

        for cid, conn in list(self._connections.items()):
            if conn.expires_at is not None:
                exp = (
                    conn.expires_at
                    if conn.expires_at.tzinfo is not None
                    else conn.expires_at.replace(tzinfo=UTC)
                )
                if exp <= current:
                    await self._remove_connection_record(cid)
                    logger.info(
                        "Purged expired connection '%s' (%s)",
                        conn.name,
                        cid,
                    )
        return purged

    async def _remove_connection_record(self, connection_id: str) -> None:
        self._connections.pop(connection_id, None)
        self._updated_at = datetime.now(UTC)
        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(
                f"{_FIRESTORE_CONNECTIONS_COLLECTION}/{connection_id}"
            )

    async def _store_secret_entry(
        self,
        body: UpsertSecretRequest,
        *,
        now: datetime,
    ) -> bool:
        """Persist one encrypted secret entry; returns False when already expired and deleted."""
        cleaned = body.secret_value.strip()
        expires_at = body.expires_at
        if expires_at is not None and expires_at.tzinfo is None:
            expires_at = expires_at.replace(tzinfo=UTC)

        if expires_at is not None and expires_at <= now:
            await self._delete_secret_record(body.secret_key)
            return False

        ct_b64, nonce_b64 = self._encrypt(cleaned, body.secret_key.value)
        entry = _EncryptedSecretEntry(
            secret_key=body.secret_key,
            ciphertext_b64=ct_b64,
            nonce_b64=nonce_b64,
            fingerprint_sha256=self._fingerprint(cleaned),
            storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
            updated_at=now,
            expires_at=expires_at,
        )
        self._entries[body.secret_key] = entry
        self._revoked_runtime_keys.discard(body.secret_key)
        self._updated_at = now

        if self.firestore.is_remote_enabled():
            encrypted_record = {
                "secret_key": entry.secret_key.value,
                "ciphertext_b64": entry.ciphertext_b64,
                "nonce_b64": entry.nonce_b64,
                "fingerprint_sha256": entry.fingerprint_sha256,
                "storage_target": SecretStorageTarget.FIRESTORE_AES256_GCM.value,
                "updated_at": entry.updated_at,
                "expires_at": entry.expires_at,
                "expire_at": entry.expires_at,
            }
            await self.firestore.upsert_document(
                f"{_FIRESTORE_VAULT_COLLECTION}/{body.secret_key.value}",
                encrypted_record,
            )
        return True

    async def upsert_secret(
        self, body: UpsertSecretRequest
    ) -> AdminSettingsResponse:
        """Encrypt and store an API key in Firestore AES-256-GCM with optional expiration."""
        purged = await self.purge_expired_secrets()
        now = datetime.now(UTC)
        stored = await self._store_secret_entry(body, now=now)
        if not stored and body.secret_key not in purged:
            purged.append(body.secret_key)
        return await self._build_admin_settings_response(already_purged=purged)

    async def delete_secret(self, secret_key: SecretProviderKey) -> AdminSettingsResponse:
        """Physically delete an API key from runtime memory and GCP Firestore vault."""
        purged = await self.purge_expired_secrets()
        await self._delete_secret_record(secret_key)
        return await self._build_admin_settings_response(already_purged=purged)

    async def upsert_telegram(self, body: UpsertTelegramRequest) -> AdminSettingsResponse:
        """Encrypt and persist Telegram Bot Token and Chat ID together in one operation."""
        purged = await self.purge_expired_secrets()
        bot_token = (body.bot_token or "").strip()
        chat_id = (body.chat_id or "").strip()
        has_existing_token = bool((self.get_secret_value(SecretProviderKey.TELEGRAM_BOT_TOKEN) or "").strip())
        has_existing_chat = bool((self.get_secret_value(SecretProviderKey.TELEGRAM_CHAT_ID) or "").strip())
        if not bot_token and not chat_id and not (has_existing_token or has_existing_chat):
            raise DomainError(
                "Introduce al menos Telegram Bot Token o Chat ID.",
                status_code=422,
                error_code="telegram_credentials_required",
            )
        now = datetime.now(UTC)
        if bot_token:
            stored_tok = await self._store_secret_entry(
                UpsertSecretRequest(
                    secret_key=SecretProviderKey.TELEGRAM_BOT_TOKEN,
                    secret_value=bot_token,
                    expires_at=body.expires_at,
                ),
                now=now,
            )
            if not stored_tok and SecretProviderKey.TELEGRAM_BOT_TOKEN not in purged:
                purged.append(SecretProviderKey.TELEGRAM_BOT_TOKEN)
        if chat_id:
            stored_chat = await self._store_secret_entry(
                UpsertSecretRequest(
                    secret_key=SecretProviderKey.TELEGRAM_CHAT_ID,
                    secret_value=chat_id,
                    expires_at=body.expires_at,
                ),
                now=now,
            )
            if not stored_chat and SecretProviderKey.TELEGRAM_CHAT_ID not in purged:
                purged.append(SecretProviderKey.TELEGRAM_CHAT_ID)
        return await self._build_admin_settings_response(already_purged=purged)

    async def delete_telegram(self) -> AdminSettingsResponse:
        """Physically delete both Telegram Bot Token and Chat ID."""
        purged = await self.purge_expired_secrets()
        await self._delete_secret_record(SecretProviderKey.TELEGRAM_BOT_TOKEN)
        await self._delete_secret_record(SecretProviderKey.TELEGRAM_CHAT_ID)
        return await self._build_admin_settings_response(already_purged=purged)

    async def upsert_connection(
        self,
        body: UpsertConnectionRequest,
        *,
        connection_id: str | None = None,
    ) -> AdminSettingsResponse:
        """Create or update an independent named connection encrypted at rest."""
        purged = await self.purge_expired_secrets()
        clean_name = body.name.strip()
        existing: _EncryptedConnectionEntry | None = None
        if connection_id is not None:
            existing = self._connections.get(connection_id)
            if existing is None:
                raise ResourceNotFoundError(
                    f"Connection '{connection_id}' was not found."
                )

        # Enforce global unique connection name (case-insensitive)
        lowered_name = clean_name.lower()
        for cid, other in self._connections.items():
            if cid != connection_id and other.name.strip().lower() == lowered_name:
                raise DomainError(
                    f"Ya existe una conexión con el nombre '{clean_name}'.",
                    status_code=409,
                    error_code="duplicate_connection_name",
                )

        now = datetime.now(UTC)
        expires_at = body.expires_at
        if expires_at is not None and expires_at.tzinfo is None:
            expires_at = expires_at.replace(tzinfo=UTC)

        target_id = connection_id or f"conn-{uuid.uuid4().hex[:12]}"
        if expires_at is not None and expires_at <= now:
            if existing is not None:
                await self._remove_connection_record(target_id)
            return await self._build_admin_settings_response(already_purged=purged)

        raw_api_key = (body.api_key or "").strip()
        if raw_api_key:
            api_ct, cipher_nonce_b64 = self._encrypt(raw_api_key, f"conn:{target_id}:api_key")
        elif existing is not None and existing.provider == body.provider:
            api_ct = existing.api_key_ciphertext_b64
            cipher_nonce_b64 = existing.api_key_nonce_b64  # gitleaks:allow
        else:
            api_ct = ""
            cipher_nonce_b64 = ""

        raw_cf_acct = (body.cloudflare_account_id or "").strip()
        if raw_cf_acct:
            cf_ct, cf_nonce = self._encrypt(raw_cf_acct, f"conn:{target_id}:cf_account_id")
        elif existing is not None and existing.provider == body.provider:
            cf_ct = existing.cf_account_ciphertext_b64
            cf_nonce = existing.cf_account_nonce_b64
        else:
            cf_ct = ""
            cf_nonce = ""

        endpoint_url = (body.endpoint_url or "").strip() or None
        gcp_project = (body.gcp_project_id or "").strip() or None
        gcp_region = (body.gcp_region or "").strip() or None

        entry = _EncryptedConnectionEntry(
            connection_id=target_id,
            name=clean_name,
            role=body.role,
            provider=body.provider,
            endpoint_url=endpoint_url,
            model_name=body.model_name.strip(),
            reasoning_effort=body.reasoning_effort,
            api_key_ciphertext_b64=api_ct,
            api_key_nonce_b64=cipher_nonce_b64,
            cf_account_ciphertext_b64=cf_ct,
            cf_account_nonce_b64=cf_nonce,
            gcp_project_id=gcp_project,
            gcp_region=gcp_region,
            updated_at=now,
            expires_at=expires_at,
        )
        self._connections[target_id] = entry
        self._updated_at = now

        if self.firestore.is_remote_enabled():
            record = {
                "connection_id": entry.connection_id,
                "name": entry.name,
                "role": entry.role.value,
                "provider": entry.provider,
                "endpoint_url": entry.endpoint_url,
                "model_name": entry.model_name,
                "reasoning_effort": (
                    entry.reasoning_effort.value if entry.reasoning_effort else None
                ),
                "api_key_ciphertext_b64": entry.api_key_ciphertext_b64,
                "api_key_nonce_b64": entry.api_key_nonce_b64,
                "cf_account_ciphertext_b64": entry.cf_account_ciphertext_b64,
                "cf_account_nonce_b64": entry.cf_account_nonce_b64,
                "gcp_project_id": entry.gcp_project_id,
                "gcp_region": entry.gcp_region,
                "updated_at": entry.updated_at,
                "expires_at": entry.expires_at,
                "expire_at": entry.expires_at,
            }
            await self.firestore.upsert_document(
                f"{_FIRESTORE_CONNECTIONS_COLLECTION}/{target_id}",
                record,
            )

        return await self._build_admin_settings_response(already_purged=purged)

    async def delete_connection(self, connection_id: str) -> AdminSettingsResponse:
        """Delete an independent named connection permanently."""
        purged = await self.purge_expired_secrets()
        if connection_id not in self._connections:
            raise ResourceNotFoundError(f"Connection '{connection_id}' was not found.")
        await self._remove_connection_record(connection_id)
        return await self._build_admin_settings_response(already_purged=purged)

    def resolve_connection(self, connection_id: str) -> ResolvedConnectionCredentials | None:
        """Internal-only decryption returning credentials for a saved connection ID."""
        entry = self._connections.get(connection_id)
        if entry is None:
            return None
        if entry.expires_at is not None:
            now = datetime.now(UTC)
            exp = (
                entry.expires_at
                if entry.expires_at.tzinfo is not None
                else entry.expires_at.replace(tzinfo=UTC)
            )
            if exp <= now:
                self._connections.pop(connection_id, None)
                return None
        api_key: str | None = None
        if entry.api_key_ciphertext_b64 and entry.api_key_nonce_b64:
            api_key = self._decrypt(
                entry.api_key_ciphertext_b64,
                entry.api_key_nonce_b64,
                f"conn:{entry.connection_id}:api_key",
            )
        cf_account_id: str | None = None
        if entry.cf_account_ciphertext_b64 and entry.cf_account_nonce_b64:
            cf_account_id = self._decrypt(
                entry.cf_account_ciphertext_b64,
                entry.cf_account_nonce_b64,
                f"conn:{entry.connection_id}:cf_account_id",
            )
        return ResolvedConnectionCredentials(
            connection_id=entry.connection_id,
            name=entry.name,
            role=entry.role,
            provider=entry.provider,
            endpoint_url=entry.endpoint_url,
            model_name=entry.model_name,
            reasoning_effort=entry.reasoning_effort,
            api_key=api_key,
            cloudflare_account_id=cf_account_id,
            gcp_project_id=entry.gcp_project_id,
            gcp_region=entry.gcp_region,
        )

    def resolve_connection_by_name(
        self,
        name: str,
        *,
        role: ConnectionRole | None = None,
    ) -> ResolvedConnectionCredentials | None:
        """Resolve decrypted connection credentials by unique connection name."""
        lowered = name.strip().lower()
        for cid, entry in self._connections.items():
            if role is not None and entry.role != role:
                continue
            if entry.name.strip().lower() == lowered:
                return self.resolve_connection(cid)
        return None

    def list_connections(
        self, *, role: ConnectionRole | None = None
    ) -> list[InferenceConnectionItem]:
        """Return safe non-secret descriptors for all named connections."""
        items: list[InferenceConnectionItem] = []
        now = datetime.now(UTC)
        for cid, entry in self._connections.items():
            if role is not None and entry.role != role:
                continue
            if entry.expires_at is not None:
                exp = (
                    entry.expires_at
                    if entry.expires_at.tzinfo is not None
                    else entry.expires_at.replace(tzinfo=UTC)
                )
                if exp <= now:
                    continue
            resolved = self.resolve_connection(cid)
            if resolved is None:
                continue
            configured, missing = check_connection_ready(
                resolved.provider,
                endpoint_url=resolved.endpoint_url,
                model_name=resolved.model_name,
                api_key=resolved.api_key,
                cloudflare_account_id=resolved.cloudflare_account_id,
                gcp_project_id=resolved.gcp_project_id,
                settings=self.settings,
            )
            efforts = supported_efforts_for_model(
                entry.model_name, provider=entry.provider
            )
            items.append(
                InferenceConnectionItem(
                    connection_id=entry.connection_id,
                    name=entry.name,
                    role=entry.role,
                    provider=entry.provider,
                    endpoint_url=entry.endpoint_url,
                    model_name=entry.model_name,
                    reasoning_effort=(
                        entry.reasoning_effort
                        if entry.reasoning_effort in efforts
                        else None
                    ),
                    supported_efforts=efforts,
                    has_api_key=bool(entry.api_key_ciphertext_b64),
                    has_cloudflare_account_id=bool(entry.cf_account_ciphertext_b64),
                    gcp_project_id=entry.gcp_project_id,
                    gcp_region=entry.gcp_region,
                    configured=configured,
                    missing_requirements=missing,
                    updated_at=entry.updated_at,
                    expires_at=entry.expires_at,
                )
            )
        role_order = {
            ConnectionRole.CREATION: 0,
            ConnectionRole.WEB: 1,
            ConnectionRole.DECISION: 2,
        }
        items.sort(key=lambda item: (role_order[item.role], item.name.lower()))
        return items

    async def update_admin_settings(
        self, payload: AdminSettingsPayload
    ) -> AdminSettingsResponse:
        """Update global Control Plane technical presets."""
        purged = await self.purge_expired_secrets()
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
                    "updated_at": self._updated_at,
                },
            )
        return await self._build_admin_settings_response(already_purged=purged)

    def get_secret_value(self, secret_key: SecretProviderKey) -> str | None:
        """Resolve an internal decrypted secret or bootstrap setting without mutating Settings."""
        entry = self._entries.get(secret_key)
        if entry is None:
            if secret_key in self._revoked_runtime_keys:
                return None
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
                self._revoked_runtime_keys.add(secret_key)
                return None
        return self._decrypt(
            entry.ciphertext_b64,
            entry.nonce_b64,
            secret_key.value,
        )

    async def get_secret_value_async(self, secret_key: SecretProviderKey) -> str | None:
        """Ensure Firestore hydration (60s TTL) and resolve an internal decrypted secret."""
        await self.ensure_hydrated()
        return self.get_secret_value(secret_key)

    def resolve_decrypted_secret(self, secret_key: SecretProviderKey) -> str | None:
        """Backwards-compatible alias for `get_secret_value`."""
        return self.get_secret_value(secret_key)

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
            "fingerprint_sha256": entry.fingerprint_sha256,
            "storage_target": entry.storage_target.value,
        }

    def _has_legacy_generative_env(self) -> bool:
        return bool(
            (self.get_secret_value(SecretProviderKey.GEMINI_API_KEY) or "").strip()
            or (
                self.settings.use_vertex_ai
                and (self.settings.gcp_project_id or "").strip()
                not in {"", "local-dev-project"}
            )
        )

    def _has_legacy_decision_env(self) -> bool:
        return bool(
            (self.get_secret_value(SecretProviderKey.GEMINI_API_KEY) or "").strip()
            or (
                (self.get_secret_value(SecretProviderKey.CLOUDFLARE_ACCOUNT_ID) or "").strip()
                and (self.get_secret_value(SecretProviderKey.CLOUDFLARE_API_TOKEN) or "").strip()
            )
            or (self.get_secret_value(SecretProviderKey.JEV_API_KEY) or "").strip()
        )

    def compute_readiness(self) -> CapabilityReadiness:
        """Compute live readiness flags from independent connections and integrations."""
        conns = self.list_connections()
        creation_conns = [c for c in conns if c.role == ConnectionRole.CREATION]
        web_conns = [c for c in conns if c.role == ConnectionRole.WEB]
        dec_conns = [c for c in conns if c.role == ConnectionRole.DECISION]

        ready_creation = [c for c in creation_conns if c.configured]
        if ready_creation:
            first_c = ready_creation[0]
            creation_ready = True
            creation_provider = GenerativeProvider(first_c.provider)
            creation_model = first_c.model_name
            creation_missing: list[str] = []
        elif creation_conns:
            creation_ready = False
            creation_provider = GenerativeProvider(creation_conns[0].provider)
            creation_model = creation_conns[0].model_name
            creation_missing = list(creation_conns[0].missing_requirements)
        elif self._has_legacy_generative_env():
            creation_ready = True
            creation_provider = (
                GenerativeProvider.VERTEX_AI
                if self.settings.use_vertex_ai
                else self._admin_payload.default_creation_provider
            )
            creation_model = (
                self._admin_payload.default_creation_model
                or self.settings.creation_default_model
            )
            creation_missing = []
        else:
            creation_ready = False
            creation_provider = self._admin_payload.default_creation_provider
            creation_model = ""
            creation_missing = ["CONNECTION_CREATION"]

        ready_web = [c for c in web_conns if c.configured]
        if ready_web:
            first_w = ready_web[0]
            web_ready = True
            rag_provider = GenerativeProvider(first_w.provider)
            rag_model = first_w.model_name
            rag_missing: list[str] = []
        elif web_conns:
            web_ready = False
            rag_provider = GenerativeProvider(web_conns[0].provider)
            rag_model = web_conns[0].model_name
            rag_missing = list(web_conns[0].missing_requirements)
        elif self._has_legacy_generative_env():
            web_ready = True
            rag_provider = (
                GenerativeProvider.VERTEX_AI
                if self.settings.use_vertex_ai
                else self._admin_payload.default_rag_provider
            )
            rag_model = (
                self._admin_payload.default_rag_model
                or self.settings.rag_default_model
            )
            rag_missing = []
        else:
            web_ready = False
            rag_provider = self._admin_payload.default_rag_provider
            rag_model = ""
            rag_missing = ["CONNECTION_WEB"]

        ready_dec = [c for c in dec_conns if c.configured]
        if ready_dec:
            first_d = ready_dec[0]
            decision_ready = True
            decision_provider = DecisionProvider(first_d.provider)
            decision_model = first_d.model_name
            decision_missing: list[str] = []
        elif dec_conns:
            decision_ready = False
            decision_provider = DecisionProvider(dec_conns[0].provider)
            decision_model = dec_conns[0].model_name
            decision_missing = list(dec_conns[0].missing_requirements)
        elif self._has_legacy_decision_env():
            decision_ready = True
            decision_provider = self._admin_payload.default_decision_provider
            decision_model = (
                self._admin_payload.default_decision_model
                or self.settings.decision_default_model
            )
            decision_missing = []
        else:
            decision_ready = False
            decision_provider = self._admin_payload.default_decision_provider
            decision_model = ""
            decision_missing = ["CONNECTION_DECISION"]

        github_ready = bool(
            (self.get_secret_value(SecretProviderKey.GITHUB_TOKEN) or "").strip()
        )
        telegram_ready = bool(
            (self.get_secret_value(SecretProviderKey.TELEGRAM_BOT_TOKEN) or "").strip()
            and (self.get_secret_value(SecretProviderKey.TELEGRAM_CHAT_ID) or "").strip()
        )
        return CapabilityReadiness(
            creation_ready=creation_ready,
            creation_connections_count=len(creation_conns),
            creation_provider=creation_provider,
            creation_model=creation_model,
            creation_missing=creation_missing,
            web_ready=web_ready,
            web_connections_count=len(web_conns),
            rag_ready=web_ready,
            rag_provider=rag_provider,
            rag_model=rag_model,
            rag_missing=rag_missing,
            decision_ready=decision_ready,
            decision_connections_count=len(dec_conns),
            decision_provider=decision_provider,
            decision_model=decision_model,
            decision_missing=decision_missing,
            github_ready=github_ready,
            telegram_ready=telegram_ready,
            public_base_domain=(self.settings.public_base_domain or "").strip() or None,
            web_engine_public_url=(self.settings.web_engine_public_url or "").strip() or None,
        )

    async def _build_admin_settings_response(
        self, *, already_purged: list[SecretProviderKey] | None = None
    ) -> AdminSettingsResponse:
        purged = list(already_purged or [])
        statuses: list[SecretStatusItem] = []
        for key in SecretProviderKey:
            entry = self._entries.get(key)
            if entry is not None:
                statuses.append(
                    SecretStatusItem(
                        secret_key=key,
                        label=SECRET_LABELS[key],
                        configured=True,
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
                        fingerprint_sha256="",
                        storage_target=SecretStorageTarget.FIRESTORE_AES256_GCM,
                        updated_at=None,
                        expires_at=None,
                        expired=key in purged,
                    )
                )

        custom_styles = []
        if self.style_service is not None:
            styles_resp = await self.style_service.list_styles()
            custom_styles = [s for s in styles_resp.styles if not s.is_builtin]

        return AdminSettingsResponse(
            settings=self._admin_payload,
            connections=self.list_connections(),
            secrets=statuses,
            custom_styles=custom_styles,
            readiness=self.compute_readiness(),
            purged_expired_keys=purged,
            updated_at=self._updated_at,
        )

    async def get_admin_settings(
        self, *, already_purged: list[SecretProviderKey] | None = None
    ) -> AdminSettingsResponse:
        """Return technical settings, named connections, readiness, and non-plaintext vault status."""
        newly_purged = await self.purge_expired_secrets()
        purged = list(already_purged or [])
        for key in newly_purged:
            if key not in purged:
                purged.append(key)
        return await self._build_admin_settings_response(already_purged=purged)

    def get_settings_payload(self) -> AdminSettingsPayload:
        """Return the current hydrated AdminSettingsPayload synchronously."""
        return self._admin_payload
