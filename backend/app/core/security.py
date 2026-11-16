"""Authentication and client IP extraction utilities."""

import hmac
from typing import Annotated

from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import get_settings
from app.core.exceptions import UnauthorizedAdminError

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
