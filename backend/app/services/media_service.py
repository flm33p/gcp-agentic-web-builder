"""Google Cloud Storage V4 Signed URL service for direct multimedia uploads."""

from __future__ import annotations

import hashlib
import logging
import re
import time
import uuid
from collections import OrderedDict
from datetime import UTC, datetime
from functools import lru_cache
from typing import NamedTuple
from urllib.parse import quote, urlparse

import httpx
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

from app.core.config import Settings
from app.core.exceptions import DomainError
from app.core.retry import execute_with_retry
from app.schemas.api import (
    SignedUrlRequest,
    SignedUrlResponse,
    SignedUrlUploadTarget,
)
from app.services.gcp_auth import (
    GcpMetadataTokenProvider,
    sign_blob_via_iam_credentials,
)

logger = logging.getLogger(__name__)

_ALLOWED_UPLOAD_MIME_PREFIXES = ("image/", "video/", "application/pdf")
_SIGNED_URL_EXPIRES_SECONDS = 900
_SIGNED_GET_EXPIRES_SECONDS = 3600
_SIGNED_DOWNLOAD_EXPIRES_SECONDS = 300
_STRICT_HEX_ASSET_ID_RE = re.compile(r"^[a-f0-9]{12}$")
_SAFE_MEDIA_ASSET_ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$")
_LEADING_ASSET_PREFIX_RE = re.compile(r"^[a-f0-9]{12}-", re.IGNORECASE)
_SAFE_HEADER_FILENAME_RE = re.compile(r"[^A-Za-z0-9._-]+")

_EXT_MIME_MAP: dict[str, str] = {
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".webp": "image/webp",
    ".svg": "image/svg+xml",
    ".mp4": "video/mp4",
    ".webm": "video/webm",
    ".mov": "video/quicktime",
    ".pdf": "application/pdf",
}


class GcsObjectDownload(NamedTuple):
    """Result of an authenticated GCS object download."""

    content: bytes
    etag: str | None
    content_type: str
    not_modified: bool = False


def is_valid_media_asset_id(asset_id: str) -> bool:
    """Validate that an asset_id is a safe identifier without traversal or wildcards."""
    clean = asset_id.strip()
    if not clean or ".." in clean or "/" in clean or "\\" in clean:
        return False
    return bool(_SAFE_MEDIA_ASSET_ID_RE.match(clean))


def is_strict_hex_asset_id(asset_id: str) -> bool:
    """Return True only for canonical 12-char lowercase hex asset IDs generated on upload."""
    return bool(_STRICT_HEX_ASSET_ID_RE.match(asset_id.strip()))


def extract_clean_media_filename(
    object_path: str,
    asset_id: str = "",
    *,
    fallback_mime: str | None = None,
) -> str:
    """Extract a clean, header-safe download filename without internal GCS/asset-id prefixes."""
    raw_name = object_path.strip().rstrip("/").rsplit("/", 1)[-1]
    clean_asset = asset_id.strip()
    if clean_asset and raw_name.lower().startswith(f"{clean_asset.lower()}-"):
        raw_name = raw_name[len(clean_asset) + 1 :]
    else:
        raw_name = _LEADING_ASSET_PREFIX_RE.sub("", raw_name, count=1)
    safe_name = _SAFE_HEADER_FILENAME_RE.sub("_", raw_name).strip("._-")
    if not safe_name:
        ext = ".pdf" if (fallback_mime or "").lower() == "application/pdf" else ".bin"
        safe_name = f"document{ext}"
    return safe_name[:180]


def validate_upload_content_type(content_type: str) -> None:
    """Reject uploads outside the image/video/PDF media allowlist."""
    if not (content_type or "").strip().startswith(_ALLOWED_UPLOAD_MIME_PREFIXES):
        raise DomainError(
            f"Unsupported media MIME type: {content_type}",
            status_code=415,
            error_code="unsupported_media_type",
        )


def infer_mime_type_from_path(object_path: str) -> str:
    """Infer a safe image/video/pdf MIME type from a GCS object path suffix."""
    lower = object_path.strip().lower()
    for ext, mime in _EXT_MIME_MAP.items():
        if lower.endswith(ext):
            return mime
    return "image/webp"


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
        token_provider: GcpMetadataTokenProvider | None = None,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._token_provider = token_provider or GcpMetadataTokenProvider(
            settings, http_client=http_client
        )
        raw_pem = private_key_pem or settings.gcs_signing_private_key
        self._has_explicit_private_key = bool(raw_pem)
        if raw_pem:
            normalized_pem = raw_pem.replace("\\n", "\n").encode("utf-8")
            loaded = serialization.load_pem_private_key(normalized_pem, password=None)
            if not isinstance(loaded, rsa.RSAPrivateKey):
                raise ValueError("GCS signing private key must be an RSA private key.")
            self._private_key = loaded
        else:
            self._private_key = _default_local_rsa_key()
        self._signed_get_cache: OrderedDict[
            tuple[str, int, str], tuple[float, str]
        ] = OrderedDict()
        self._signed_get_cache_maxsize = 512

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client
        self._token_provider.set_shared_http_client(client)

    @property
    def public_key_pem(self) -> str:
        """Return PEM-encoded public key matching the active signing key."""
        pub_bytes = self._private_key.public_key().public_bytes(
            encoding=serialization.Encoding.PEM,
            format=serialization.PublicFormat.SubjectPublicKeyInfo,
        )
        return pub_bytes.decode("utf-8")

    def _should_use_iam_sign_blob(self) -> bool:
        """Use keyless IAM Credentials signBlob on Cloud Run when no PEM key or emulator is set."""
        return (
            not self._has_explicit_private_key
            and not self._settings.gcs_emulator_host
            and self._token_provider.is_enabled()
        )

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

    def _build_v4_signing_context(
        self,
        *,
        bucket: str,
        object_path: str,
        content_type: str,
        expires_in_seconds: int = _SIGNED_URL_EXPIRES_SECONDS,
        now: datetime | None = None,
    ) -> tuple[str, str, str, str, str]:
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
        if self._settings.gcs_public_cdn_base_url:
            cdn_base = self._settings.gcs_public_cdn_base_url.rstrip("/")
            public_cdn_url = f"{cdn_base}/{object_path}"
        else:
            public_cdn_url = f"{base_origin}{canonical_uri}"
        return base_origin, canonical_uri, canonical_query, string_to_sign, public_cdn_url

    def _sign_locally(self, string_to_sign: str) -> str:
        return self._private_key.sign(
            string_to_sign.encode("utf-8"),
            padding.PKCS1v15(),
            hashes.SHA256(),
        ).hex()

    def _sign_v4_put_url(
        self,
        *,
        bucket: str,
        object_path: str,
        content_type: str,
        expires_in_seconds: int = _SIGNED_URL_EXPIRES_SECONDS,
        now: datetime | None = None,
    ) -> tuple[str, str]:
        base_origin, canonical_uri, canonical_query, string_to_sign, public_cdn_url = (
            self._build_v4_signing_context(
                bucket=bucket,
                object_path=object_path,
                content_type=content_type,
                expires_in_seconds=expires_in_seconds,
                now=now,
            )
        )
        signature = self._sign_locally(string_to_sign)
        signed_url = f"{base_origin}{canonical_uri}?{canonical_query}&X-Goog-Signature={signature}"
        return signed_url, public_cdn_url

    async def _sign_v4_put_url_async(
        self,
        *,
        bucket: str,
        object_path: str,
        content_type: str,
        expires_in_seconds: int = _SIGNED_URL_EXPIRES_SECONDS,
        now: datetime | None = None,
    ) -> tuple[str, str]:
        if not self._should_use_iam_sign_blob():
            return self._sign_v4_put_url(
                bucket=bucket,
                object_path=object_path,
                content_type=content_type,
                expires_in_seconds=expires_in_seconds,
                now=now,
            )

        base_origin, canonical_uri, canonical_query, string_to_sign, public_cdn_url = (
            self._build_v4_signing_context(
                bucket=bucket,
                object_path=object_path,
                content_type=content_type,
                expires_in_seconds=expires_in_seconds,
                now=now,
            )
        )
        access_token = await self._token_provider.get_access_token()
        signature_bytes = await sign_blob_via_iam_credentials(
            service_account_email=self._settings.gcs_signing_service_account_email,
            payload_bytes=string_to_sign.encode("utf-8"),
            access_token=access_token,
            iam_credentials_base_url=self._settings.iam_credentials_base_url,
            timeout_seconds=self._settings.request_timeout_seconds,
            http_client=self._http_client or self._shared_http_client,
        )
        signature = signature_bytes.hex()
        signed_url = f"{base_origin}{canonical_uri}?{canonical_query}&X-Goog-Signature={signature}"
        return signed_url, public_cdn_url

    def _build_v4_get_signing_context(
        self,
        *,
        bucket: str,
        object_path: str,
        expires_in_seconds: int = _SIGNED_GET_EXPIRES_SECONDS,
        response_content_disposition: str | None = None,
        now: datetime | None = None,
    ) -> tuple[str, str, str, str]:
        current_time = now or datetime.now(UTC)
        datestamp = current_time.strftime("%Y%m%d")
        timestamp = current_time.strftime("%Y%m%dT%H%M%SZ")
        credential_scope = f"{datestamp}/auto/storage/goog4_request"
        credential = f"{self._settings.gcs_signing_service_account_email}/{credential_scope}"

        base_origin, host_header = self._resolve_origin_and_host()
        clean_object = object_path.lstrip("/")
        canonical_uri = f"/{quote(bucket, safe='')}/{quote(clean_object, safe='/~._-')}"
        canonical_headers = f"host:{host_header}\n"
        signed_headers = "host"

        query_params = {
            "X-Goog-Algorithm": "GOOG4-RSA-SHA256",
            "X-Goog-Credential": credential,
            "X-Goog-Date": timestamp,
            "X-Goog-Expires": str(expires_in_seconds),
            "X-Goog-SignedHeaders": signed_headers,
        }
        if response_content_disposition and response_content_disposition.strip():
            query_params["response-content-disposition"] = response_content_disposition.strip()
        canonical_query = "&".join(
            f"{quote(k, safe='')}={quote(v, safe='')}" for k, v in sorted(query_params.items())
        )
        canonical_request = "\n".join(
            [
                "GET",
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
        return base_origin, canonical_uri, canonical_query, string_to_sign

    def generate_signed_get_url(
        self,
        object_path: str,
        *,
        expires_in_seconds: int = _SIGNED_GET_EXPIRES_SECONDS,
        response_content_disposition: str | None = None,
        now: datetime | None = None,
    ) -> str:
        """Generate a renewable GOOG4-RSA-SHA256 V4 Signed GET URL for a private GCS object."""
        base_origin, canonical_uri, canonical_query, string_to_sign = (
            self._build_v4_get_signing_context(
                bucket=self._settings.gcs_media_bucket,
                object_path=object_path,
                expires_in_seconds=expires_in_seconds,
                response_content_disposition=response_content_disposition,
                now=now,
            )
        )
        signature = self._sign_locally(string_to_sign)
        return f"{base_origin}{canonical_uri}?{canonical_query}&X-Goog-Signature={signature}"

    async def generate_signed_get_url_async(
        self,
        object_path: str,
        *,
        expires_in_seconds: int = _SIGNED_GET_EXPIRES_SECONDS,
        response_content_disposition: str | None = None,
        now: datetime | None = None,
    ) -> str:
        """Generate a renewable V4 Signed GET URL (supports keyless IAM signBlob on Cloud Run)."""
        clean_disp = (response_content_disposition or "").strip()
        cache_key = (object_path.lstrip("/"), int(expires_in_seconds), clean_disp)
        use_cache = now is None
        if use_cache:
            now_mono = time.monotonic()
            cached_entry = self._signed_get_cache.get(cache_key)
            if cached_entry is not None:
                expires_mono, cached_url = cached_entry
                if now_mono < expires_mono:
                    self._signed_get_cache.move_to_end(cache_key)
                    return cached_url
                self._signed_get_cache.pop(cache_key, None)

        if not self._should_use_iam_sign_blob():
            signed_url = self.generate_signed_get_url(
                object_path,
                expires_in_seconds=expires_in_seconds,
                response_content_disposition=clean_disp or None,
                now=now,
            )
        else:
            base_origin, canonical_uri, canonical_query, string_to_sign = (
                self._build_v4_get_signing_context(
                    bucket=self._settings.gcs_media_bucket,
                    object_path=object_path,
                    expires_in_seconds=expires_in_seconds,
                    response_content_disposition=clean_disp or None,
                    now=now,
                )
            )
            access_token = await self._token_provider.get_access_token()
            signature_bytes = await sign_blob_via_iam_credentials(
                service_account_email=self._settings.gcs_signing_service_account_email,
                payload_bytes=string_to_sign.encode("utf-8"),
                access_token=access_token,
                iam_credentials_base_url=self._settings.iam_credentials_base_url,
                timeout_seconds=self._settings.request_timeout_seconds,
                http_client=self._http_client or self._shared_http_client,
            )
            signature = signature_bytes.hex()
            signed_url = f"{base_origin}{canonical_uri}?{canonical_query}&X-Goog-Signature={signature}"

        if use_cache:
            ttl_seconds = max(60.0, float(expires_in_seconds) * 0.75)
            self._signed_get_cache[cache_key] = (time.monotonic() + ttl_seconds, signed_url)
            self._signed_get_cache.move_to_end(cache_key)
            while len(self._signed_get_cache) > self._signed_get_cache_maxsize:
                self._signed_get_cache.popitem(last=False)

        return signed_url

    async def find_object_path_by_asset_id_async(
        self,
        site_id: str,
        asset_id: str,
        *,
        blueprint_id: str | None = None,
    ) -> str | None:
        """Look up a GCS object path by canonical 12-hex asset_id prefix for legacy assets."""
        clean_site = site_id.strip()
        clean_asset = asset_id.strip()
        if not clean_site or not is_strict_hex_asset_id(clean_asset):
            return None
        if self._settings.gcs_emulator_host:
            return None
        if not self._token_provider.is_enabled() and self._http_client is None:
            return None

        prefixes: list[str] = [
            f"sites/{clean_site}/media/{clean_asset}-",
        ]
        if blueprint_id and blueprint_id.strip():
            safe_bp = re.sub(r"[^a-zA-Z0-9_-]", "-", blueprint_id.strip()).strip("-")[:128]
            if safe_bp:
                prefixes.append(f"drafts/{safe_bp}/{clean_asset}-")

        bucket = self._settings.gcs_media_bucket
        list_url = f"https://storage.googleapis.com/storage/v1/b/{quote(bucket, safe='')}/o"
        try:
            access_token = await self._token_provider.get_access_token()
        except (DomainError, httpx.HTTPError) as exc:
            logger.debug("Skipping GCS prefix lookup for %s/%s: %s", clean_site, clean_asset, exc)
            return None

        headers = {"Authorization": f"Bearer {access_token}"}
        for prefix in prefixes:
            params = {"prefix": prefix, "maxResults": "1"}
            try:
                active_client = self._http_client or self._shared_http_client
                if active_client is not None:
                    resp = await execute_with_retry(
                        lambda c=active_client, p=params: c.get(list_url, params=p, headers=headers)
                    )
                else:
                    async with httpx.AsyncClient(
                        timeout=self._settings.request_timeout_seconds,
                        trust_env=False,
                    ) as client:
                        resp = await execute_with_retry(
                            lambda p=params: client.get(list_url, params=p, headers=headers)
                        )
                if resp.status_code == 200:
                    payload = resp.json()
                    items = payload.get("items")
                    if isinstance(items, list) and items:
                        name = str(items[0].get("name") or "").strip()
                        if name:
                            return name
            except (httpx.HTTPError, ValueError) as exc:
                logger.debug("GCS prefix lookup failed for prefix %s: %s", prefix, exc)
        return None

    async def download_object_async(
        self,
        object_ref: str,
        *,
        if_none_match: str | None = None,
        max_bytes: int = 20 * 1024 * 1024,
    ) -> GcsObjectDownload | None:
        """Download a private GCS object via JSON API (Metadata token / emulator) or Signed GET."""
        raw_ref = object_ref.strip()
        if not raw_ref:
            return None

        if raw_ref.startswith("gs://"):
            remainder = raw_ref[len("gs://") :].lstrip("/")
            if "/" not in remainder:
                return None
            bucket, path = remainder.split("/", 1)
        elif raw_ref.startswith("https://storage.googleapis.com/"):
            parsed = urlparse(raw_ref)
            remainder = parsed.path.lstrip("/")
            if "/" not in remainder:
                return None
            bucket, path = remainder.split("/", 1)
        else:
            bucket = self._settings.gcs_media_bucket
            path = raw_ref.lstrip("/")

        path = path.lstrip("/")
        if not bucket or not path:
            return None

        headers: dict[str, str] = {}
        if if_none_match:
            headers["If-None-Match"] = if_none_match

        try:
            if self._settings.gcs_emulator_host:
                origin, _ = self._resolve_origin_and_host()
                url = (
                    f"{origin}/storage/v1/b/{quote(bucket, safe='')}/o/"
                    f"{quote(path, safe='')}?alt=media"
                )
            elif self._token_provider.is_enabled():
                url = (
                    f"https://storage.googleapis.com/storage/v1/b/"
                    f"{quote(bucket, safe='')}/o/{quote(path, safe='')}?alt=media"
                )
                access_token = await self._token_provider.get_access_token()
                headers["Authorization"] = f"Bearer {access_token}"
            elif bucket == self._settings.gcs_media_bucket:
                url = await self.generate_signed_get_url_async(path)
            else:
                return None

            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.get(url, headers=headers)
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds
                ) as client:
                    resp = await execute_with_retry(
                        lambda: client.get(url, headers=headers)
                    )
        except (DomainError, httpx.HTTPError) as exc:
            logger.warning("GCS object download failed for '%s': %s", path, exc)
            return None

        if resp.status_code == 304:
            return GcsObjectDownload(b"", if_none_match, "", not_modified=True)
        if resp.status_code >= 400:
            logger.warning(
                "GCS object download returned HTTP %s for '%s'", resp.status_code, path
            )
            return None
        if len(resp.content) > max_bytes:
            logger.warning(
                "GCS object '%s' exceeds max_bytes (%d > %d)",
                path,
                len(resp.content),
                max_bytes,
            )
            return None
        return GcsObjectDownload(
            resp.content,
            resp.headers.get("ETag"),
            resp.headers.get("Content-Type", "").lower(),
        )

    def _prepare_upload_items(
        self, body: SignedUrlRequest
    ) -> list[tuple[str, str, str, str]]:
        prepared: list[tuple[str, str, str, str]] = []
        safe_bp_id = ""
        if body.is_draft and body.blueprint_id:
            safe_bp_id = re.sub(r"[^a-zA-Z0-9_-]", "-", body.blueprint_id).strip("-")[:128]
        for item in body.files:
            validate_upload_content_type(item.content_type)
            asset_id = uuid.uuid4().hex[:12]
            safe_name = item.filename.replace("/", "_").replace("\\", "_").replace("..", "_")
            if safe_bp_id:
                object_path = f"drafts/{safe_bp_id}/{asset_id}-{safe_name}"
            else:
                object_path = f"sites/{body.site_id}/media/{asset_id}-{safe_name}"
            prepared.append((asset_id, safe_name, object_path, item.content_type))
        return prepared

    async def generate_signed_urls_async(self, body: SignedUrlRequest) -> SignedUrlResponse:
        """Validate MIME types and generate GCS PUT Signed URLs (supports keyless IAM signBlob)."""
        targets: list[SignedUrlUploadTarget] = []
        bucket = self._settings.gcs_media_bucket

        for asset_id, safe_name, object_path, content_type in self._prepare_upload_items(body):
            upload_url, public_cdn_url = await self._sign_v4_put_url_async(
                bucket=bucket,
                object_path=object_path,
                content_type=content_type,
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

    async def generate_replace_signed_url_async(
        self, object_path: str, content_type: str
    ) -> tuple[str, int]:
        """Generate a PUT Signed URL overwriting an existing GCS object in place."""
        validate_upload_content_type(content_type)
        upload_url, _public_cdn_url = await self._sign_v4_put_url_async(
            bucket=self._settings.gcs_media_bucket,
            object_path=object_path.lstrip("/"),
            content_type=content_type,
            expires_in_seconds=_SIGNED_URL_EXPIRES_SECONDS,
        )
        return upload_url, _SIGNED_URL_EXPIRES_SECONDS

    def invalidate_signed_get_cache(self, object_path: str) -> None:
        """Drop cached Signed GET URLs for an object (e.g. after in-place replacement)."""
        clean = object_path.lstrip("/")
        for key in [k for k in self._signed_get_cache if k[0] == clean]:
            self._signed_get_cache.pop(key, None)

    async def copy_object_async(
        self, source_path: str, destination_path: str
    ) -> bool:
        """Copy an object within the media bucket via GCS JSON API (used to promote drafts/)."""
        src = source_path.lstrip("/")
        dst = destination_path.lstrip("/")
        if not src or not dst:
            return False
        if src == dst:
            return True
        bucket = self._settings.gcs_media_bucket
        enc_bucket = quote(bucket, safe="")
        enc_src = quote(src, safe="")
        enc_dst = quote(dst, safe="")
        headers: dict[str, str] = {"Content-Length": "0"}
        if self._settings.gcs_emulator_host:
            origin, _host = self._resolve_origin_and_host()
            url = (
                f"{origin}/storage/v1/b/{enc_bucket}/o/{enc_src}"
                f"/copyTo/b/{enc_bucket}/o/{enc_dst}"
            )
        elif self._token_provider.is_enabled():
            url = (
                f"https://storage.googleapis.com/storage/v1/b/{enc_bucket}/o/{enc_src}"
                f"/copyTo/b/{enc_bucket}/o/{enc_dst}"
            )
            try:
                headers["Authorization"] = f"Bearer {await self._token_provider.get_access_token()}"
            except (DomainError, httpx.HTTPError) as exc:
                logger.warning("GCS object copy skipped for '%s' -> '%s': %s", src, dst, exc)
                return False
        else:
            return False

        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda c=active_client: c.post(url, headers=headers)
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await execute_with_retry(lambda: client.post(url, headers=headers))
        except (DomainError, httpx.HTTPError) as exc:
            logger.warning("GCS object copy failed for '%s' -> '%s': %s", src, dst, exc)
            return False
        if resp.status_code in (200, 201):
            self.invalidate_signed_get_cache(src)
            return True
        logger.warning(
            "GCS object copy returned HTTP %s for '%s' -> '%s'",
            resp.status_code,
            src,
            dst,
        )
        return False

    async def delete_object_async(self, object_path: str) -> bool:
        """Best-effort GCS object deletion via the JSON API (metadata token or emulator)."""
        clean = object_path.lstrip("/")
        if not clean:
            return False
        bucket = self._settings.gcs_media_bucket
        encoded = quote(clean, safe="")
        headers: dict[str, str] = {}
        if self._settings.gcs_emulator_host:
            origin, _host = self._resolve_origin_and_host()
            url = f"{origin}/storage/v1/b/{quote(bucket, safe='')}/o/{encoded}"
        elif self._token_provider.is_enabled():
            url = f"https://storage.googleapis.com/storage/v1/b/{quote(bucket, safe='')}/o/{encoded}"
            try:
                headers["Authorization"] = f"Bearer {await self._token_provider.get_access_token()}"
            except (DomainError, httpx.HTTPError) as exc:
                logger.warning("GCS object delete skipped for '%s': %s", clean, exc)
                return False
        else:
            return False

        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda c=active_client: c.delete(url, headers=headers)
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await execute_with_retry(lambda: client.delete(url, headers=headers))
        except (DomainError, httpx.HTTPError) as exc:
            logger.warning("GCS object delete failed for '%s': %s", clean, exc)
            return False
        return resp.status_code in (200, 204, 404)
