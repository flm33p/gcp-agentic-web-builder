"""Zero-config WebAuthn (Passkey) cryptographic service backed by Firestore + Ed25519."""

from __future__ import annotations

import base64
import binascii
import hashlib
import hmac
import json
import logging
import re
import secrets
from datetime import UTC, datetime, timedelta
from typing import Any

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, padding, rsa
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

from app.core.config import Settings
from app.core.exceptions import DomainError, ResourceNotFoundError, UnauthorizedAdminError
from app.schemas.api import (
    DeleteResourceResponse,
    ListPasskeysResponse,
    PasskeyItem,
    PasskeyJwk,
    PasskeyLoginOptionsResponse,
    PasskeyLoginVerifyRequest,
    PasskeyLoginVerifyResponse,
    PasskeyRegisterOptionsRequest,
    PasskeyRegisterOptionsResponse,
    PasskeyRegisterVerifyRequest,
    PasskeyStatusResponse,
)
from app.services.site_service import FirestoreRepository

logger = logging.getLogger(__name__)

_PASSKEYS_COLLECTION = "_admin_passkeys"
_CHALLENGES_COLLECTION = "_admin_passkey_challenges"
_CHALLENGE_TTL_SECONDS = 120
_SESSION_TTL_SECONDS = 7200  # 2 hours

_FLAG_UP = 0x01
_FLAG_UV = 0x04
_FLAG_AT = 0x40
_FLAG_ED = 0x80

_COSE_ES256 = -7
_COSE_EDDSA = -8
_COSE_RS256 = -257

_PASSKEY_ISSUER = "awb-passkey"
_PASSKEY_AUDIENCE = "studio"
_PASSKEY_JWT_TYP = "awb-passkey+jwt"
_ED25519_SALT_PREFIX = b"ai-web-portfolio-engine-passkey-ed25519-v1:"
_ED25519_HKDF_INFO = b"awb-passkey-session-signing-v1"

_MAX_CBOR_BYTES = 65536
_MAX_CBOR_DEPTH = 8
_SAFE_TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{16,128}$")
_SAFE_PASSKEY_ID_RE = re.compile(r"^[0-9a-f]{32}$")


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64url_decode(raw: str, *, field_name: str = "payload") -> bytes:
    cleaned = raw.strip()
    if not cleaned:
        raise UnauthorizedAdminError(f"Missing {field_name}.")
    padded = cleaned + ("=" * ((-len(cleaned)) % 4))
    try:
        return base64.b64decode(padded.encode("ascii"), altchars=b"-_", validate=True)
    except (binascii.Error, ValueError, UnicodeEncodeError) as exc:
        raise UnauthorizedAdminError(f"Invalid base64url {field_name}.") from exc


def _parse_dt(value: Any) -> datetime | None:
    if isinstance(value, datetime):
        return value.astimezone(UTC) if value.tzinfo else value.replace(tzinfo=UTC)
    if isinstance(value, str) and value.strip():
        try:
            dt = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
            return dt.astimezone(UTC) if dt.tzinfo else dt.replace(tzinfo=UTC)
        except ValueError:
            return None
    return None


def _read_cbor_uint(data: bytes, offset: int, ai: int) -> tuple[int, int]:
    if ai < 24:
        return ai, offset
    width_map = {24: 1, 25: 2, 26: 4, 27: 8}
    width = width_map.get(ai)
    if width is None or offset + width > len(data):
        raise UnauthorizedAdminError("Invalid CBOR payload.")
    return int.from_bytes(data[offset : offset + width], "big"), offset + width


def _decode_cbor_item(data: bytes, offset: int = 0, depth: int = 0) -> tuple[Any, int]:
    """Decode a single canonical CBOR item with strict bounds and depth limits."""
    if len(data) > _MAX_CBOR_BYTES or depth > _MAX_CBOR_DEPTH or offset >= len(data):
        raise UnauthorizedAdminError("Invalid CBOR payload.")
    initial = data[offset]
    offset += 1
    mt = initial >> 5
    ai = initial & 0x1F
    if ai == 31:
        raise UnauthorizedAdminError("Indefinite-length CBOR is not allowed.")

    if mt in (0, 1):
        val, next_off = _read_cbor_uint(data, offset, ai)
        return (val if mt == 0 else -1 - val), next_off

    if mt == 2:
        length, next_off = _read_cbor_uint(data, offset, ai)
        if next_off + length > len(data):
            raise UnauthorizedAdminError("Truncated CBOR byte string.")
        return data[next_off : next_off + length], next_off + length

    if mt == 3:
        length, next_off = _read_cbor_uint(data, offset, ai)
        if next_off + length > len(data):
            raise UnauthorizedAdminError("Truncated CBOR text string.")
        try:
            return data[next_off : next_off + length].decode("utf-8"), next_off + length
        except UnicodeDecodeError as exc:
            raise UnauthorizedAdminError("Invalid UTF-8 in CBOR text.") from exc

    if mt == 4:
        count, next_off = _read_cbor_uint(data, offset, ai)
        if count > 1024:
            raise UnauthorizedAdminError("CBOR array too large.")
        items: list[Any] = []
        for _ in range(count):
            item, next_off = _decode_cbor_item(data, next_off, depth + 1)
            items.append(item)
        return items, next_off

    if mt == 5:
        count, next_off = _read_cbor_uint(data, offset, ai)
        if count > 1024:
            raise UnauthorizedAdminError("CBOR map too large.")
        mapping: dict[Any, Any] = {}
        for _ in range(count):
            key, next_off = _decode_cbor_item(data, next_off, depth + 1)
            if not isinstance(key, (int, str, bytes)):
                raise UnauthorizedAdminError("Unsupported CBOR map key type.")
            val, next_off = _decode_cbor_item(data, next_off, depth + 1)
            mapping[key] = val
        return mapping, next_off

    if mt == 7:
        if ai == 20:
            return False, offset
        if ai == 21:
            return True, offset
        if ai in (22, 23):
            return None, offset
        raise UnauthorizedAdminError("Unsupported CBOR simple value.")

    raise UnauthorizedAdminError("Unsupported CBOR major type.")


def _cose_key_to_spki_der(cose_map: dict[Any, Any]) -> tuple[bytes, int]:
    """Validate a WebAuthn COSE_Key map and export canonical DER SPKI bytes."""
    if not isinstance(cose_map, dict):
        raise UnauthorizedAdminError("Invalid COSE public key.")
    kty = cose_map.get(1)
    alg = cose_map.get(3)

    public_key: Any
    if alg == _COSE_ES256:
        if kty != 2 or cose_map.get(-1) != 1:
            raise UnauthorizedAdminError("Invalid ES256 COSE key parameters.")
        x = cose_map.get(-2)
        y = cose_map.get(-3)
        if not (isinstance(x, bytes) and len(x) == 32 and isinstance(y, bytes) and len(y) == 32):
            raise UnauthorizedAdminError("Invalid ES256 curve coordinates.")
        try:
            public_key = ec.EllipticCurvePublicNumbers(
                int.from_bytes(x, "big"),
                int.from_bytes(y, "big"),
                ec.SECP256R1(),
            ).public_key()
        except ValueError as exc:
            raise UnauthorizedAdminError("ES256 point is not on P-256 curve.") from exc
    elif alg == _COSE_RS256:
        if kty != 3:
            raise UnauthorizedAdminError("Invalid RS256 COSE key type.")
        n_bytes = cose_map.get(-1)
        e_bytes = cose_map.get(-2)
        if not (
            isinstance(n_bytes, bytes)
            and isinstance(e_bytes, bytes)
            and len(n_bytes) >= 256
            and len(e_bytes) >= 1
        ):
            raise UnauthorizedAdminError("RS256 key size must be at least 2048 bits.")
        n = int.from_bytes(n_bytes, "big")
        e = int.from_bytes(e_bytes, "big")
        if n.bit_length() < 2048 or e < 3 or e % 2 == 0:
            raise UnauthorizedAdminError("Invalid RS256 modulus or exponent.")
        try:
            public_key = rsa.RSAPublicNumbers(e, n).public_key()
        except ValueError as exc:
            raise UnauthorizedAdminError("Invalid RS256 public key.") from exc
    elif alg == _COSE_EDDSA:
        if kty != 1 or cose_map.get(-1) != 6:
            raise UnauthorizedAdminError("Invalid EdDSA COSE key parameters.")
        x = cose_map.get(-2)
        if not (isinstance(x, bytes) and len(x) == 32):
            raise UnauthorizedAdminError("Invalid Ed25519 public key length.")
        try:
            public_key = Ed25519PublicKey.from_public_bytes(x)
        except ValueError as exc:
            raise UnauthorizedAdminError("Invalid Ed25519 public key.") from exc
    else:
        raise UnauthorizedAdminError("Unsupported passkey algorithm.")

    spki_der = public_key.public_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    return spki_der, int(alg)


def _derive_ed25519_key(settings: Settings) -> tuple[Ed25519PrivateKey, PasskeyJwk]:
    salt = hashlib.sha256(
        _ED25519_SALT_PREFIX + settings.gcp_project_id.encode("utf-8")
    ).digest()
    seed = HKDF(
        algorithm=hashes.SHA256(),
        length=32,
        salt=salt,
        info=_ED25519_HKDF_INFO,
    ).derive(settings.secret_vault_key.encode("utf-8"))
    private_key = Ed25519PrivateKey.from_private_bytes(seed)
    raw_pub = private_key.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    kid = _b64url_encode(hashlib.sha256(raw_pub).digest()[:12])
    jwk = PasskeyJwk(
        kty="OKP",
        crv="Ed25519",
        alg="EdDSA",
        use="sig",
        kid=kid,
        x=_b64url_encode(raw_pub),
    )
    return private_key, jwk


class PasskeyService:
    """Manages WebAuthn Passkey registration, verification, and Ed25519 session tokens."""

    def __init__(
        self,
        settings: Settings,
        firestore: FirestoreRepository | None = None,
    ) -> None:
        self.settings = settings
        self.firestore = firestore or FirestoreRepository(settings)
        self._signing_key, self._public_jwk = _derive_ed25519_key(settings)
        self._memory_passkeys: dict[str, dict[str, Any]] = {}
        self._memory_challenges: dict[str, dict[str, Any]] = {}

    def _check_email_allowed(self, email: str) -> str:
        clean = email.strip().lower()
        if not clean or "@" not in clean:
            raise UnauthorizedAdminError("Valid admin email required.")
        if self.settings.oidc_enforcement_enabled:
            allowed = self.settings.allowed_admin_emails_set
            if not allowed:
                raise UnauthorizedAdminError("ADMIN_ALLOWED_EMAILS must be configured.")
            if not any(hmac.compare_digest(clean, candidate) for candidate in allowed):
                raise UnauthorizedAdminError("Email is not authorized for Control Plane access.")
        return clean

    def resolve_rp_context(
        self,
        *,
        local_host: str | None = None,
        local_proto: str | None = None,
    ) -> tuple[str, str] | None:
        """Return pinned `(rp_id, origin)` or `None` when not safely configured."""
        explicit_rp = (self.settings.passkey_rp_id or "").strip().lower()
        if explicit_rp:
            rp_id = explicit_rp.split(":")[0]
            explicit_origin = (self.settings.passkey_origin or "").strip().rstrip("/")
            origin = explicit_origin or f"https://{explicit_rp}"
            return rp_id, origin

        raw_domain = (self.settings.public_base_domain or "").strip().lower()
        if raw_domain:
            cleaned = re.sub(r"^https?://", "", raw_domain).strip("/")
            cleaned = cleaned.split("/")[0].split(":")[0]
            if cleaned.startswith("studio."):
                rp_id = cleaned
            elif cleaned:
                rp_id = f"studio.{cleaned}"
            else:
                rp_id = ""
            if rp_id:
                return rp_id, f"https://{rp_id}"

        if not self.settings.is_production_runtime:
            host_clean = (local_host or "").split(",")[0].strip().lower()
            host_no_port = host_clean.split(":")[0]
            if host_no_port in {"localhost", "127.0.0.1"}:
                proto = "https" if (local_proto or "").strip().lower() == "https" else "http"
                return host_no_port, f"{proto}://{host_clean}"
            return "localhost", "http://localhost:8080"

        return None

    def _require_rp_context(
        self,
        *,
        local_host: str | None = None,
        local_proto: str | None = None,
    ) -> tuple[str, str]:
        ctx = self.resolve_rp_context(local_host=local_host, local_proto=local_proto)
        if ctx is None:
            raise DomainError(
                "Passkey authentication requires PUBLIC_BASE_DOMAIN or PASSKEY_RP_ID.",
                status_code=403,
                error_code="passkey_unconfigured",
            )
        return ctx

    async def _list_passkey_docs(self) -> list[dict[str, Any]]:
        if self.firestore.is_remote_enabled():
            return await self.firestore.list_documents(_PASSKEYS_COLLECTION)
        return [dict(doc) for doc in self._memory_passkeys.values()]

    async def _get_passkey_doc(self, passkey_id: str) -> dict[str, Any] | None:
        if not _SAFE_PASSKEY_ID_RE.fullmatch(passkey_id):
            return None
        if self.firestore.is_remote_enabled():
            return await self.firestore.get_document(f"{_PASSKEYS_COLLECTION}/{passkey_id}")
        doc = self._memory_passkeys.get(passkey_id)
        return dict(doc) if doc is not None else None

    async def _save_passkey_doc(self, passkey_id: str, doc: dict[str, Any]) -> None:
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(f"{_PASSKEYS_COLLECTION}/{passkey_id}", doc)
        else:
            self._memory_passkeys[passkey_id] = dict(doc)

    async def _delete_passkey_doc(self, passkey_id: str) -> None:
        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(f"{_PASSKEYS_COLLECTION}/{passkey_id}")
        else:
            self._memory_passkeys.pop(passkey_id, None)

    async def _create_challenge(
        self,
        *,
        purpose: str,
        rp_id: str,
        origin: str,
        email: str = "",
    ) -> tuple[str, str]:
        now = datetime.now(UTC)
        challenge_id = secrets.token_urlsafe(24)
        challenge = _b64url_encode(secrets.token_bytes(32))
        doc: dict[str, Any] = {
            "challenge_id": challenge_id,
            "purpose": purpose,
            "challenge": challenge,
            "rp_id": rp_id,
            "origin": origin,
            "email": email,
            "created_at": now,
            "expire_at": now + timedelta(seconds=_CHALLENGE_TTL_SECONDS),
        }
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_CHALLENGES_COLLECTION}/{challenge_id}",
                doc,
            )
        else:
            self._memory_challenges[challenge_id] = doc
        return challenge_id, challenge

    async def _consume_challenge(
        self,
        challenge_id: str,
        expected_purpose: str,
    ) -> dict[str, Any]:
        cleaned = challenge_id.strip()
        if not _SAFE_TOKEN_RE.fullmatch(cleaned):
            raise UnauthorizedAdminError("Invalid WebAuthn challenge ID.")
        if self.firestore.is_remote_enabled():
            doc = await self.firestore.consume_document(f"{_CHALLENGES_COLLECTION}/{cleaned}")
        else:
            doc = self._memory_challenges.pop(cleaned, None)
        if not doc:
            raise UnauthorizedAdminError("WebAuthn challenge is missing or already used.")
        if doc.get("purpose") != expected_purpose:
            raise UnauthorizedAdminError("WebAuthn challenge purpose mismatch.")
        expire_at = _parse_dt(doc.get("expire_at"))
        if expire_at is None or expire_at <= datetime.now(UTC):
            raise UnauthorizedAdminError("WebAuthn challenge expired.")
        return doc

    @staticmethod
    def _verify_client_data(
        client_data_b64: str,
        *,
        expected_type: str,
        expected_challenge: str,
        expected_origin: str,
    ) -> bytes:
        raw_bytes = _b64url_decode(client_data_b64, field_name="client_data_json")
        try:
            payload = json.loads(raw_bytes.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise UnauthorizedAdminError("Invalid clientDataJSON.") from exc
        if not isinstance(payload, dict):
            raise UnauthorizedAdminError("Invalid clientDataJSON structure.")
        if payload.get("type") != expected_type:
            raise UnauthorizedAdminError("Wrong WebAuthn ceremony type.")
        challenge_val = payload.get("challenge")
        if not isinstance(challenge_val, str) or not hmac.compare_digest(
            challenge_val, expected_challenge
        ):
            raise UnauthorizedAdminError("WebAuthn challenge mismatch.")
        if payload.get("origin") != expected_origin:
            raise UnauthorizedAdminError("WebAuthn origin mismatch.")
        if payload.get("crossOrigin") is True:
            raise UnauthorizedAdminError("Cross-origin WebAuthn assertions are not allowed.")
        return raw_bytes

    @staticmethod
    def _verify_auth_data_header(
        auth_data: bytes,
        *,
        expected_rp_id: str,
        require_at: bool,
    ) -> tuple[int, int]:
        min_len = 55 if require_at else 37
        if len(auth_data) < min_len:
            raise UnauthorizedAdminError("Truncated WebAuthn authenticatorData.")
        expected_hash = hashlib.sha256(expected_rp_id.encode("utf-8")).digest()
        if not hmac.compare_digest(auth_data[:32], expected_hash):
            raise UnauthorizedAdminError("WebAuthn RP ID hash mismatch.")
        flags = auth_data[32]
        if not (flags & _FLAG_UP) or not (flags & _FLAG_UV):
            raise UnauthorizedAdminError("Passkey must verify user presence and user identity.")
        if require_at and not (flags & _FLAG_AT):
            raise UnauthorizedAdminError("Attested credential data flag is missing.")
        sign_count = int.from_bytes(auth_data[33:37], "big")
        return flags, sign_count

    @staticmethod
    def _doc_to_item(doc: dict[str, Any]) -> PasskeyItem:
        return PasskeyItem(
            passkey_id=str(doc["passkey_id"]),
            email=str(doc["email"]),
            label=str(doc.get("label") or "Passkey"),
            alg=int(doc["alg"]),
            created_at=_parse_dt(doc.get("created_at")) or datetime.now(UTC),
            last_used_at=_parse_dt(doc.get("last_used_at")),
        )

    async def get_status(
        self,
        *,
        local_host: str | None = None,
        local_proto: str | None = None,
    ) -> PasskeyStatusResponse:
        ctx = self.resolve_rp_context(local_host=local_host, local_proto=local_proto)
        if ctx is None:
            return PasskeyStatusResponse(
                enabled=False,
                has_credentials=False,
                rp_id="",
                jwks=[],
                active_credential_hashes=[],
            )
        if self.settings.oidc_enforcement_enabled and not self.settings.allowed_admin_emails_set:
            return PasskeyStatusResponse(
                enabled=False,
                has_credentials=False,
                rp_id=ctx[0],
                jwks=[],
                active_credential_hashes=[],
            )
        docs = await self._list_passkey_docs()
        allowed = self.settings.allowed_admin_emails_set
        active_hashes: list[str] = []
        for doc in docs:
            email = str(doc.get("email") or "").strip().lower()
            pid = str(doc.get("passkey_id") or "").strip()
            if not pid or not _SAFE_PASSKEY_ID_RE.fullmatch(pid):
                continue
            if self.settings.oidc_enforcement_enabled and not any(
                hmac.compare_digest(email, candidate) for candidate in allowed
            ):
                continue
            active_hashes.append(pid)
        return PasskeyStatusResponse(
            enabled=True,
            has_credentials=bool(active_hashes),
            rp_id=ctx[0],
            jwks=[self._public_jwk],
            active_credential_hashes=active_hashes,
        )

    async def list_passkeys(
        self,
        *,
        local_host: str | None = None,
        local_proto: str | None = None,
    ) -> ListPasskeysResponse:
        ctx = self.resolve_rp_context(local_host=local_host, local_proto=local_proto)
        docs = await self._list_passkey_docs()
        items = [
            self._doc_to_item(doc)
            for doc in docs
            if _SAFE_PASSKEY_ID_RE.fullmatch(str(doc.get("passkey_id") or ""))
        ]
        items.sort(key=lambda item: item.created_at, reverse=True)
        return ListPasskeysResponse(passkeys=items, rp_id=ctx[0] if ctx else "")

    async def register_options(
        self,
        *,
        email: str,
        request: PasskeyRegisterOptionsRequest,
        local_host: str | None = None,
        local_proto: str | None = None,
    ) -> PasskeyRegisterOptionsResponse:
        clean_email = self._check_email_allowed(email)
        rp_id, origin = self._require_rp_context(local_host=local_host, local_proto=local_proto)
        challenge_id, challenge = await self._create_challenge(
            purpose="register",
            rp_id=rp_id,
            origin=origin,
            email=clean_email,
        )
        docs = await self._list_passkey_docs()
        exclude = [
            str(doc["credential_id"])
            for doc in docs
            if str(doc.get("email") or "").strip().lower() == clean_email
            and isinstance(doc.get("credential_id"), str)
        ]
        _ = request.label
        user_handle = _b64url_encode(hashlib.sha256(clean_email.encode("utf-8")).digest())
        return PasskeyRegisterOptionsResponse(
            challenge_id=challenge_id,
            challenge=challenge,
            rp_id=rp_id,
            rp_name="AI Web Studio",
            user_id=user_handle,
            user_name=clean_email,
            exclude_credentials=exclude,
            timeout_ms=60000,
        )

    async def register_verify(
        self,
        *,
        email: str,
        request: PasskeyRegisterVerifyRequest,
    ) -> PasskeyItem:
        clean_email = self._check_email_allowed(email)
        challenge_doc = await self._consume_challenge(request.challenge_id, "register")
        if not hmac.compare_digest(str(challenge_doc.get("email") or ""), clean_email):
            raise UnauthorizedAdminError("Passkey registration email mismatch.")

        rp_id = str(challenge_doc["rp_id"])
        origin = str(challenge_doc["origin"])
        self._verify_client_data(
            request.client_data_json,
            expected_type="webauthn.create",
            expected_challenge=str(challenge_doc["challenge"]),
            expected_origin=origin,
        )

        attestation_bytes = _b64url_decode(
            request.attestation_object, field_name="attestation_object"
        )
        attestation_obj, end_off = _decode_cbor_item(attestation_bytes)
        if end_off != len(attestation_bytes) or not isinstance(attestation_obj, dict):
            raise UnauthorizedAdminError("Malformed attestationObject.")
        auth_data = attestation_obj.get("authData")
        if not isinstance(auth_data, bytes):
            raise UnauthorizedAdminError("Missing authData in attestationObject.")

        flags, sign_count = self._verify_auth_data_header(
            auth_data, expected_rp_id=rp_id, require_at=True
        )
        cred_id_len = int.from_bytes(auth_data[53:55], "big")
        if cred_id_len < 1 or cred_id_len > 1023 or 55 + cred_id_len >= len(auth_data):
            raise UnauthorizedAdminError("Invalid credential ID length in authData.")
        cred_id_bytes = auth_data[55 : 55 + cred_id_len]
        credential_id = _b64url_encode(cred_id_bytes)
        if request.id.strip() and not hmac.compare_digest(request.id.strip(), credential_id):
            raise UnauthorizedAdminError("Credential ID does not match attested data.")

        cose_offset = 55 + cred_id_len
        cose_map, cose_end = _decode_cbor_item(auth_data, cose_offset)
        if not (flags & _FLAG_ED) and cose_end != len(auth_data):
            raise UnauthorizedAdminError("Unexpected trailing bytes after COSE public key.")

        spki_der, alg = _cose_key_to_spki_der(cose_map)
        passkey_id = hashlib.sha256(credential_id.encode("utf-8")).hexdigest()[:32]
        now = datetime.now(UTC)
        clean_label = request.label.strip()[:80] or "Passkey"
        doc: dict[str, Any] = {
            "passkey_id": passkey_id,
            "credential_id": credential_id,
            "email": clean_email,
            "label": clean_label,
            "alg": alg,
            "public_key_spki_b64": _b64url_encode(spki_der),
            "sign_count": sign_count,
            "transports": [str(t)[:32] for t in request.transports[:8]],
            "created_at": now,
            "last_used_at": None,
        }
        await self._save_passkey_doc(passkey_id, doc)
        return self._doc_to_item(doc)

    async def login_options(
        self,
        *,
        local_host: str | None = None,
        local_proto: str | None = None,
    ) -> PasskeyLoginOptionsResponse:
        rp_id, origin = self._require_rp_context(local_host=local_host, local_proto=local_proto)
        challenge_id, challenge = await self._create_challenge(
            purpose="login",
            rp_id=rp_id,
            origin=origin,
        )
        return PasskeyLoginOptionsResponse(
            challenge_id=challenge_id,
            challenge=challenge,
            rp_id=rp_id,
            timeout_ms=60000,
        )

    def _mint_session_jwt(self, *, email: str, passkey_id: str) -> str:
        now_sec = int(datetime.now(UTC).timestamp())
        header = {"alg": "EdDSA", "typ": _PASSKEY_JWT_TYP, "kid": self._public_jwk.kid}
        payload = {
            "iss": _PASSKEY_ISSUER,
            "aud": _PASSKEY_AUDIENCE,
            "email": email,
            "cid": passkey_id,
            "jti": secrets.token_hex(16),
            "iat": now_sec,
            "exp": now_sec + _SESSION_TTL_SECONDS,
        }
        h_b64 = _b64url_encode(json.dumps(header, separators=(",", ":")).encode("utf-8"))
        p_b64 = _b64url_encode(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
        signing_input = f"{h_b64}.{p_b64}".encode("ascii")
        sig = self._signing_key.sign(signing_input)
        return f"{h_b64}.{p_b64}.{_b64url_encode(sig)}"

    async def login_verify(self, request: PasskeyLoginVerifyRequest) -> PasskeyLoginVerifyResponse:
        challenge_doc = await self._consume_challenge(request.challenge_id, "login")
        rp_id = str(challenge_doc["rp_id"])
        origin = str(challenge_doc["origin"])

        raw_client_data = self._verify_client_data(
            request.client_data_json,
            expected_type="webauthn.get",
            expected_challenge=str(challenge_doc["challenge"]),
            expected_origin=origin,
        )
        auth_data = _b64url_decode(
            request.authenticator_data, field_name="authenticator_data"
        )
        _flags, new_sign_count = self._verify_auth_data_header(
            auth_data, expected_rp_id=rp_id, require_at=False
        )

        cred_id = request.id.strip()
        passkey_id = hashlib.sha256(cred_id.encode("utf-8")).hexdigest()[:32]
        doc = await self._get_passkey_doc(passkey_id)
        if not doc or not hmac.compare_digest(str(doc.get("credential_id") or ""), cred_id):
            raise UnauthorizedAdminError("Unknown passkey credential.")

        email = self._check_email_allowed(str(doc.get("email") or ""))
        stored_alg = int(doc["alg"])
        spki_der = _b64url_decode(
            str(doc.get("public_key_spki_b64") or ""), field_name="stored_public_key"
        )
        public_key = serialization.load_der_public_key(spki_der)
        signed_data = auth_data + hashlib.sha256(raw_client_data).digest()
        signature = _b64url_decode(request.signature, field_name="signature")

        try:
            if stored_alg == _COSE_ES256:
                if not (
                    isinstance(public_key, ec.EllipticCurvePublicKey)
                    and isinstance(public_key.curve, ec.SECP256R1)
                ):
                    raise UnauthorizedAdminError("Passkey key type mismatch.")
                public_key.verify(signature, signed_data, ec.ECDSA(hashes.SHA256()))
            elif stored_alg == _COSE_RS256:
                if not (isinstance(public_key, rsa.RSAPublicKey) and public_key.key_size >= 2048):
                    raise UnauthorizedAdminError("Passkey key type mismatch.")
                public_key.verify(signature, signed_data, padding.PKCS1v15(), hashes.SHA256())
            elif stored_alg == _COSE_EDDSA:
                if not isinstance(public_key, Ed25519PublicKey):
                    raise UnauthorizedAdminError("Passkey key type mismatch.")
                public_key.verify(signature, signed_data)
            else:
                raise UnauthorizedAdminError("Unsupported passkey algorithm.")
        except InvalidSignature as exc:
            raise UnauthorizedAdminError("Invalid passkey signature.") from exc

        stored_sign_count = int(doc.get("sign_count") or 0)
        if (stored_sign_count > 0 or new_sign_count > 0) and new_sign_count <= stored_sign_count:
            raise UnauthorizedAdminError("Passkey sign count regression detected.")

        now = datetime.now(UTC)
        doc["sign_count"] = new_sign_count
        doc["last_used_at"] = now
        await self._save_passkey_doc(passkey_id, doc)

        session_token = self._mint_session_jwt(email=email, passkey_id=passkey_id)
        return PasskeyLoginVerifyResponse(
            session_token=session_token,
            email=email,
            expires_in=_SESSION_TTL_SECONDS,
            passkey_id=passkey_id,
        )

    async def delete_passkey(
        self,
        *,
        passkey_id: str,
        caller_email: str,
    ) -> DeleteResourceResponse:
        if self.settings.oidc_enforcement_enabled:
            self._check_email_allowed(caller_email)
        clean_id = passkey_id.strip()
        if not _SAFE_PASSKEY_ID_RE.fullmatch(clean_id):
            raise ResourceNotFoundError(f"Passkey '{passkey_id}' not found.")
        doc = await self._get_passkey_doc(clean_id)
        if doc is None:
            raise ResourceNotFoundError(f"Passkey '{passkey_id}' not found.")

        owner_email = str(doc.get("email") or "").strip().lower()
        clean_caller = caller_email.strip().lower()
        is_owner = bool(clean_caller) and hmac.compare_digest(owner_email, clean_caller)
        is_allowed_admin = (
            self.settings.oidc_enforcement_enabled
            and any(
                hmac.compare_digest(clean_caller, candidate)
                for candidate in self.settings.allowed_admin_emails_set
            )
        )
        if self.settings.oidc_enforcement_enabled and not (is_owner or is_allowed_admin):
            raise UnauthorizedAdminError("Not authorized to revoke this passkey.")

        await self._delete_passkey_doc(clean_id)
        return DeleteResourceResponse(
            deleted=True,
            resource_id=clean_id,
            resource_type="passkey",
            message="Passkey revoked.",
        )
