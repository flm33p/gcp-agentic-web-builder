"""Keyless GCP authentication helpers using Cloud Run Metadata Server & IAM signBlob."""

from __future__ import annotations

import base64
import hmac
import json
import os
from datetime import UTC, datetime, timedelta
from typing import Any
from urllib.parse import quote

import httpx
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa

from app.core.config import Settings
from app.core.exceptions import DomainError, UnauthorizedAdminError
from app.core.retry import execute_with_retry


class GcpMetadataTokenProvider:
    """Fetches and caches short-lived OAuth2 access tokens from the GCP Metadata Server."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._cached_token: str | None = None
        self._expires_at: datetime = datetime.min.replace(tzinfo=UTC)

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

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
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.get(url, headers=headers)
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await execute_with_retry(
                        lambda: client.get(url, headers=headers)
                    )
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
            resp = await execute_with_retry(
                lambda: http_client.post(url, json=body, headers=headers)
            )
        else:
            async with httpx.AsyncClient(
                timeout=timeout_seconds,
                trust_env=False,
            ) as client:
                resp = await execute_with_retry(
                    lambda: client.post(url, json=body, headers=headers)
                )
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


def _b64url_decode(segment: str) -> bytes:
    """Decode an unpadded base64url JWT/JWK segment."""
    padded = segment + "=" * (-len(segment) % 4)
    return base64.urlsafe_b64decode(padded.encode("ascii"))


def _rsa_public_key_from_jwk(jwk: dict[str, Any]) -> rsa.RSAPublicKey:
    """Construct an RSA public key from a Google OIDC JWK dict."""
    n = int.from_bytes(_b64url_decode(str(jwk["n"])), "big")
    e = int.from_bytes(_b64url_decode(str(jwk["e"])), "big")
    return rsa.RSAPublicNumbers(e, n).public_key()


class GoogleOidcTokenVerifier:
    """Verifies RS256 Google OIDC ID tokens issued for Cloud Run, Studio, MCP, and Scheduler."""

    _ALLOWED_ISSUERS = frozenset({"https://accounts.google.com", "accounts.google.com"})

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._jwks_cache: dict[str, rsa.RSAPublicKey] = {}
        self._jwks_expires_at: datetime = datetime.min.replace(tzinfo=UTC)

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    async def _fetch_jwks(self, *, force_refresh: bool = False) -> dict[str, rsa.RSAPublicKey]:
        """Fetch and cache Google's RSA public keys (JWKS)."""
        now = datetime.now(UTC)
        if not force_refresh and self._jwks_cache and self._jwks_expires_at > now:
            return self._jwks_cache

        url = self._settings.google_oidc_certs_url
        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(lambda: active_client.get(url))
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await execute_with_retry(lambda: client.get(url))
        except httpx.HTTPError as exc:
            raise UnauthorizedAdminError(
                f"Failed to fetch Google OIDC JWKS certificates: {exc}"
            ) from exc

        if resp.status_code >= 400:
            raise UnauthorizedAdminError(
                f"Google OIDC JWKS endpoint returned HTTP {resp.status_code}."
            )

        payload = resp.json()
        keys: dict[str, rsa.RSAPublicKey] = {}
        for jwk in payload.get("keys", []):
            if (
                isinstance(jwk, dict)
                and jwk.get("kty") == "RSA"
                and isinstance(jwk.get("kid"), str)
                and jwk.get("n")
                and jwk.get("e")
            ):
                keys[jwk["kid"]] = _rsa_public_key_from_jwk(jwk)

        if not keys:
            raise UnauthorizedAdminError("Google OIDC JWKS response contained no RSA keys.")

        self._jwks_cache = keys
        self._jwks_expires_at = now + timedelta(seconds=3600)
        return keys

    async def verify_google_id_token(
        self,
        token: str,
        *,
        allowed_emails: set[str],
        expected_audiences: set[str],
        now: datetime | None = None,
    ) -> dict[str, Any]:
        """Verify RS256 signature, issuer, expiry, audience, and authorized email."""
        parts = token.split(".")
        if len(parts) != 3:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")
        header_b64, payload_b64, sig_b64 = parts

        try:
            header = json.loads(_b64url_decode(header_b64).decode("utf-8"))
            claims = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
            signature = _b64url_decode(sig_b64)
        except (ValueError, UnicodeDecodeError) as exc:
            raise UnauthorizedAdminError("Invalid Google OIDC token.") from exc

        if not isinstance(header, dict) or not isinstance(claims, dict):
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        kid = str(header.get("kid") or "").strip()
        if header.get("alg") != "RS256" or not kid:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        jwks = await self._fetch_jwks()
        public_key = jwks.get(kid)
        if public_key is None:
            jwks = await self._fetch_jwks(force_refresh=True)
            public_key = jwks.get(kid)
        if public_key is None:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
        try:
            public_key.verify(
                signature,
                signing_input,
                padding.PKCS1v15(),
                hashes.SHA256(),
            )
        except (InvalidSignature, ValueError) as exc:
            raise UnauthorizedAdminError("Invalid Google OIDC token.") from exc

        now_ts = (now or datetime.now(UTC)).timestamp()
        issuer = str(claims.get("iss") or "").strip()
        if issuer not in self._ALLOWED_ISSUERS:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        raw_exp = claims.get("exp")
        if not isinstance(raw_exp, (int, float)) or float(raw_exp) <= now_ts - 30:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        raw_iat = claims.get("iat")
        if raw_iat is not None and (
            not isinstance(raw_iat, (int, float)) or float(raw_iat) > now_ts + 30
        ):
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        raw_verified = claims.get("email_verified")
        email_verified = (
            raw_verified is True
            or (isinstance(raw_verified, str) and raw_verified.strip().lower() == "true")
        )
        token_email = str(claims.get("email") or "").strip().lower()
        normalized_emails = {e.strip().lower() for e in allowed_emails if e and e.strip()}
        email_matched = any(
            hmac.compare_digest(token_email, allowed_email)
            for allowed_email in normalized_emails
        )
        if not email_verified or not token_email or not email_matched:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        normalized_audiences = {a.strip().rstrip("/") for a in expected_audiences if a and a.strip()}
        token_aud = str(claims.get("aud") or "").strip().rstrip("/")
        if not normalized_audiences or not token_aud or token_aud not in normalized_audiences:
            raise UnauthorizedAdminError("Invalid Google OIDC token.")

        return claims

    async def verify_scheduler_id_token(
        self,
        token: str,
        *,
        expected_email: str,
        expected_audiences: set[str],
        now: datetime | None = None,
    ) -> dict[str, Any]:
        """Verify RS256 signature, issuer, expiry, audience, and Cloud Scheduler SA email."""
        return await self.verify_google_id_token(
            token,
            allowed_emails={expected_email.strip().lower()} if expected_email else set(),
            expected_audiences=expected_audiences,
            now=now,
        )
