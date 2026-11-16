"""Google Cloud Storage V4 Signed URL service for direct multimedia uploads."""

from __future__ import annotations

import hashlib
import uuid
from datetime import UTC, datetime
from functools import lru_cache
from urllib.parse import quote, urlparse

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

from app.core.config import Settings
from app.core.exceptions import DomainError
from app.schemas.api import (
    SignedUrlRequest,
    SignedUrlResponse,
    SignedUrlUploadTarget,
)

_ALLOWED_UPLOAD_MIME_PREFIXES = ("image/", "video/", "application/pdf")
_SIGNED_URL_EXPIRES_SECONDS = 900


@lru_cache(maxsize=1)
def _default_local_rsa_key() -> rsa.RSAPrivateKey:
    """Generate an ephemeral in-memory RSA-2048 key for local/emulator signing."""
    return rsa.generate_private_key(public_exponent=65537, key_size=2048)


class MediaService:
    """Generates cryptographic GCS V4 Signed URLs (GOOG4-RSA-SHA256)."""

    def __init__(
        self,
        settings: Settings,
        private_key_pem: str | None = None,
    ) -> None:
        self._settings = settings
        raw_pem = private_key_pem or settings.gcs_signing_private_key
        if raw_pem:
            normalized_pem = raw_pem.replace("\\n", "\n").encode("utf-8")
            loaded = serialization.load_pem_private_key(normalized_pem, password=None)
            if not isinstance(loaded, rsa.RSAPrivateKey):
                raise ValueError("GCS signing private key must be an RSA private key.")
            self._private_key = loaded
        else:
            self._private_key = _default_local_rsa_key()

    @property
    def public_key_pem(self) -> str:
        """Return PEM-encoded public key matching the active signing key."""
        pub_bytes = self._private_key.public_key().public_bytes(
            encoding=serialization.Encoding.PEM,
            format=serialization.PublicFormat.SubjectPublicKeyInfo,
        )
        return pub_bytes.decode("utf-8")

    def _resolve_origin_and_host(self) -> tuple[str, str]:
        emulator_host = self._settings.gcs_emulator_host
        if emulator_host:
            if emulator_host.startswith(("http://", "https://")):
                parsed = urlparse(emulator_host)
                scheme = parsed.scheme or "http"
                netloc = parsed.netloc
            else:
                scheme = "http"
                netloc = emulator_host.strip().rstrip("/")
            return f"{scheme}://{netloc}", netloc
        return "https://storage.googleapis.com", "storage.googleapis.com"

    def _sign_v4_put_url(
        self,
        *,
        bucket: str,
        object_path: str,
        content_type: str,
        expires_in_seconds: int = _SIGNED_URL_EXPIRES_SECONDS,
        now: datetime | None = None,
    ) -> tuple[str, str]:
        current_time = now or datetime.now(UTC)
        datestamp = current_time.strftime("%Y%m%d")
        timestamp = current_time.strftime("%Y%m%dT%H%M%SZ")
        credential_scope = f"{datestamp}/auto/storage/goog4_request"
        credential = f"{self._settings.gcs_signing_service_account_email}/{credential_scope}"

        base_origin, host_header = self._resolve_origin_and_host()
        canonical_uri = f"/{quote(bucket, safe='')}/{quote(object_path, safe='/~._-')}"
        canonical_headers = f"content-type:{content_type}\nhost:{host_header}\n"
        signed_headers = "content-type;host"

        query_params = {
            "X-Goog-Algorithm": "GOOG4-RSA-SHA256",
            "X-Goog-Credential": credential,
            "X-Goog-Date": timestamp,
            "X-Goog-Expires": str(expires_in_seconds),
            "X-Goog-SignedHeaders": signed_headers,
        }
        canonical_query = "&".join(
            f"{quote(k, safe='')}={quote(v, safe='')}" for k, v in sorted(query_params.items())
        )

        canonical_request = "\n".join(
            [
                "PUT",
                canonical_uri,
                canonical_query,
                canonical_headers,
                signed_headers,
                "UNSIGNED-PAYLOAD",
            ]
        )
        canonical_hash = hashlib.sha256(canonical_request.encode("utf-8")).hexdigest()
        string_to_sign = "\n".join(
            [
                "GOOG4-RSA-SHA256",
                timestamp,
                credential_scope,
                canonical_hash,
            ]
        )

        signature = self._private_key.sign(
            string_to_sign.encode("utf-8"),
            padding.PKCS1v15(),
            hashes.SHA256(),
        ).hex()

        signed_url = f"{base_origin}{canonical_uri}?{canonical_query}&X-Goog-Signature={signature}"
        if self._settings.gcs_public_cdn_base_url:
            cdn_base = self._settings.gcs_public_cdn_base_url.rstrip("/")
            public_cdn_url = f"{cdn_base}/{object_path}"
        else:
            public_cdn_url = f"{base_origin}{canonical_uri}"
        return signed_url, public_cdn_url

    def generate_signed_urls(self, body: SignedUrlRequest) -> SignedUrlResponse:
        """Validate MIME types and generate direct-to-GCS PUT Signed URLs."""
        targets: list[SignedUrlUploadTarget] = []
        bucket = self._settings.gcs_media_bucket

        for item in body.files:
            if not item.content_type.startswith(_ALLOWED_UPLOAD_MIME_PREFIXES):
                raise DomainError(
                    f"Unsupported media MIME type: {item.content_type}",
                    status_code=415,
                    error_code="unsupported_media_type",
                )
            asset_id = uuid.uuid4().hex[:12]
            safe_name = item.filename.replace("/", "_").replace("\\", "_").replace("..", "_")
            object_path = f"sites/{body.site_id}/media/{asset_id}-{safe_name}"
            upload_url, public_cdn_url = self._sign_v4_put_url(
                bucket=bucket,
                object_path=object_path,
                content_type=item.content_type,
                expires_in_seconds=_SIGNED_URL_EXPIRES_SECONDS,
            )
            targets.append(
                SignedUrlUploadTarget(
                    asset_id=asset_id,
                    filename=safe_name,
                    gcs_object_path=object_path,
                    upload_url=upload_url,
                    public_cdn_url=public_cdn_url,
                    expires_in_seconds=_SIGNED_URL_EXPIRES_SECONDS,
                )
            )
        return SignedUrlResponse(site_id=body.site_id, targets=targets)
