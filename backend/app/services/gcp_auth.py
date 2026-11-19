"""Keyless GCP authentication helpers using Cloud Run Metadata Server & IAM signBlob."""

from __future__ import annotations

import base64
import os
from datetime import UTC, datetime, timedelta
from urllib.parse import quote

import httpx

from app.core.config import Settings
from app.core.exceptions import DomainError


class GcpMetadataTokenProvider:
    """Fetches and caches short-lived OAuth2 access tokens from the GCP Metadata Server."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._cached_token: str | None = None
        self._expires_at: datetime = datetime.min.replace(tzinfo=UTC)

    def is_enabled(self) -> bool:
        """Return True when keyless Metadata Server auth is enabled or running on Cloud Run."""
        return bool(self._settings.gcp_use_metadata_auth or os.environ.get("K_SERVICE"))

    def invalidate(self) -> None:
        """Clear cached token so the next call fetches a fresh token."""
        self._cached_token = None
        self._expires_at = datetime.min.replace(tzinfo=UTC)

    async def get_access_token(self) -> str:
        """Return a valid OAuth2 access token from the GCP Metadata Server."""
        now = datetime.now(UTC)
        if self._cached_token and self._expires_at > now + timedelta(seconds=60):
            return self._cached_token

        base_url = self._settings.gcp_metadata_server_url.rstrip("/")
        url = f"{base_url}/computeMetadata/v1/instance/service-accounts/default/token"
        headers = {"Metadata-Flavor": "Google"}

        try:
            if self._http_client is not None:
                resp = await self._http_client.get(url, headers=headers)
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await client.get(url, headers=headers)
        except httpx.HTTPError as exc:
            raise DomainError(
                f"Failed to query GCP Metadata Server for access token: {exc}",
                status_code=502,
                error_code="gcp_metadata_auth_failed",
            ) from exc

        if resp.status_code >= 400:
            raise DomainError(
                f"GCP Metadata Server returned HTTP {resp.status_code} when fetching token.",
                status_code=502,
                error_code="gcp_metadata_auth_failed",
            )

        payload = resp.json()
        token = str(payload.get("access_token") or "").strip()
        if not token:
            raise DomainError(
                "GCP Metadata Server response did not include an access_token.",
                status_code=502,
                error_code="gcp_metadata_auth_failed",
            )

        expires_in = int(payload.get("expires_in", 3600))
        self._cached_token = token
        self._expires_at = now + timedelta(seconds=max(60, expires_in))
        return token


async def sign_blob_via_iam_credentials(
    *,
    service_account_email: str,
    payload_bytes: bytes,
    access_token: str,
    iam_credentials_base_url: str = "https://iamcredentials.googleapis.com",
    timeout_seconds: float = 20.0,
    http_client: httpx.AsyncClient | None = None,
) -> bytes:
    """Sign raw bytes using IAM Credentials API (:signBlob) without static private keys."""
    encoded_sa = quote(service_account_email.strip(), safe="@.-_")
    url = (
        f"{iam_credentials_base_url.rstrip('/')}/v1/projects/-/serviceAccounts/"
        f"{encoded_sa}:signBlob"
    )
    body = {"payload": base64.b64encode(payload_bytes).decode("ascii")}
    headers = {
        "Authorization": f"Bearer {access_token}",
        "Content-Type": "application/json",
    }

    try:
        if http_client is not None:
            resp = await http_client.post(url, json=body, headers=headers)
        else:
            async with httpx.AsyncClient(
                timeout=timeout_seconds,
                trust_env=False,
            ) as client:
                resp = await client.post(url, json=body, headers=headers)
    except httpx.HTTPError as exc:
        raise DomainError(
            f"IAM Credentials signBlob request failed: {exc}",
            status_code=502,
            error_code="iam_sign_blob_failed",
        ) from exc

    if resp.status_code >= 400:
        raise DomainError(
            f"IAM Credentials signBlob returned HTTP {resp.status_code}.",
            status_code=502,
            error_code="iam_sign_blob_failed",
        )

    data = resp.json()
    signed_b64 = str(data.get("signedBlob") or "").strip()
    if not signed_b64:
        raise DomainError(
            "IAM Credentials signBlob response omitted signedBlob.",
            status_code=502,
            error_code="iam_sign_blob_failed",
        )
    return base64.b64decode(signed_b64)
