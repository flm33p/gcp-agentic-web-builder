"""Authentication and client IP extraction utilities."""

import hmac
from typing import Annotated

from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import get_settings
from app.core.exceptions import UnauthorizedAdminError
from app.services.gcp_auth import GoogleOidcTokenVerifier

_bearer_scheme = HTTPBearer(auto_error=False)


def verify_admin_bearer_token(
    request: Request,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)
    ],
) -> str:
    """Validate Authorization: Bearer <MCP_ADMIN_TOKEN> for Control Plane endpoints."""
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise UnauthorizedAdminError()
    settings = getattr(request.app.state, "settings", None) or get_settings()
    expected = settings.mcp_admin_token
    if not expected or not hmac.compare_digest(credentials.credentials, expected):
        raise UnauthorizedAdminError()
    return credentials.credentials


async def verify_admin_or_scheduler_token(
    request: Request,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)
    ],
) -> str:
    """Validate either Admin Bearer token or Cloud Scheduler Google OIDC ID token."""
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise UnauthorizedAdminError()
    settings = getattr(request.app.state, "settings", None) or get_settings()
    expected = settings.mcp_admin_token
    if expected and hmac.compare_digest(credentials.credentials, expected):
        return credentials.credentials

    scheduler_email = (settings.scheduler_service_account_email or "").strip()
    if scheduler_email and credentials.credentials.count(".") == 2:
        expected_audiences: set[str] = set()
        if settings.scheduler_oidc_audience:
            expected_audiences.add(settings.scheduler_oidc_audience.rstrip("/"))
        proto = (
            request.headers.get("x-forwarded-proto") or request.url.scheme or "https"
        ).split(",")[0].strip()
        host = (request.headers.get("host") or request.url.netloc or "").strip()
        if host:
            expected_audiences.add(f"{proto}://{host}".rstrip("/"))
            expected_audiences.add(f"{proto}://{host}{request.url.path}".rstrip("/"))

        verifier = getattr(request.app.state, "oidc_verifier", None) or GoogleOidcTokenVerifier(
            settings
        )
        claims = await verifier.verify_scheduler_id_token(
            credentials.credentials,
            expected_email=scheduler_email,
            expected_audiences=expected_audiences,
        )
        return f"oidc:{claims['email']}"

    raise UnauthorizedAdminError()


def extract_client_ip(request: Request) -> str:
    """Resolve visitor client IP respecting Cloudflare and reverse-proxy headers."""
    cf_ip = request.headers.get("CF-Connecting-IP")
    if cf_ip:
        return cf_ip.strip()
    forwarded_for = request.headers.get("X-Forwarded-For")
    if forwarded_for:
        return forwarded_for.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"
