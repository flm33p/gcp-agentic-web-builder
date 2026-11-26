"""Authentication (Cloud Run IAM / Google OIDC) and client IP extraction utilities."""

from __future__ import annotations

import hmac
from typing import Annotated

from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import Settings, get_settings
from app.core.exceptions import UnauthorizedAdminError
from app.services.gcp_auth import GoogleOidcTokenVerifier

_bearer_scheme = HTTPBearer(auto_error=False)


def _build_expected_audiences(
    settings: Settings,
    *,
    proto: str,
    host: str,
    path: str,
) -> set[str]:
    """Build valid Google OIDC audience strings for the current backend endpoint."""
    audiences: set[str] = set(settings.backend_oidc_audiences_set)
    for configured in (
        settings.scheduler_oidc_audience,
        settings.google_oauth_client_id,
    ):
        if configured and configured.strip():
            audiences.add(configured.strip().rstrip("/"))

    if not settings.is_production_runtime:
        clean_host = host.strip()
        clean_proto = proto.split(",")[0].strip() or "https"
        if clean_host:
            audiences.add(f"{clean_proto}://{clean_host}".rstrip("/"))
            audiences.add(f"{clean_proto}://{clean_host}{path}".rstrip("/"))
    return audiences


async def verify_control_plane_oidc_token(
    settings: Settings,
    auth_header: str | None,
    *,
    proto: str,
    host: str,
    path: str,
    verifier: GoogleOidcTokenVerifier | None = None,
    allow_scheduler: bool = False,
    allow_mcp_client: bool = False,
    allow_pubsub_push: bool = False,
) -> str:
    """Verify Google OIDC ID tokens for Control Plane REST & FastMCP endpoints.

    In local development/testing without OIDC principals configured, requests run
    openly on localhost without static bearer tokens. Once OIDC enforcement is
    active (production, Cloud Run, or configured SA/admin emails), only verified
    RS256 Google OIDC tokens for authorized identities are accepted.
    """
    if not settings.oidc_enforcement_enabled:
        return "local-dev"

    if not auth_header:
        raise UnauthorizedAdminError("Valid Google OIDC ID token required.")
    parts = auth_header.split(None, 1)
    if len(parts) != 2 or parts[0].lower() != "bearer":
        raise UnauthorizedAdminError("Valid Google OIDC ID token required.")

    token = parts[1].strip()
    if token.count(".") != 2:
        raise UnauthorizedAdminError("Valid Google OIDC ID token required.")

    allowed_emails: set[str] = set(settings.allowed_admin_emails_set)
    if settings.admin_panel_service_account_email and settings.admin_panel_service_account_email.strip():
        allowed_emails.add(settings.admin_panel_service_account_email.strip().lower())
    if (
        allow_scheduler
        and settings.scheduler_service_account_email
        and settings.scheduler_service_account_email.strip()
    ):
        allowed_emails.add(settings.scheduler_service_account_email.strip().lower())
    if (
        allow_mcp_client
        and settings.mcp_client_service_account_email
        and settings.mcp_client_service_account_email.strip()
    ):
        allowed_emails.add(settings.mcp_client_service_account_email.strip().lower())
    if allow_pubsub_push:
        for sa_email in (
            settings.pubsub_push_service_account_email,
            settings.scheduler_service_account_email,
        ):
            if sa_email and sa_email.strip():
                allowed_emails.add(sa_email.strip().lower())

    if not allowed_emails:
        raise UnauthorizedAdminError("No authorized Control Plane OIDC principals configured.")

    expected_audiences = _build_expected_audiences(
        settings,
        proto=proto,
        host=host,
        path=path,
    )
    resolved_verifier = verifier or GoogleOidcTokenVerifier(settings)
    claims = await resolved_verifier.verify_google_id_token(
        token,
        allowed_emails=allowed_emails,
        expected_audiences=expected_audiences,
    )
    return f"oidc:{claims['email']}"


async def verify_admin_oidc_token(
    request: Request,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)
    ],
) -> str:
    """Validate Google OIDC ID token for Control Plane Admin endpoints."""
    settings = getattr(request.app.state, "settings", None) or get_settings()
    verifier = getattr(request.app.state, "oidc_verifier", None)
    auth_header = (
        f"{credentials.scheme} {credentials.credentials}"
        if credentials is not None
        else request.headers.get("authorization")
    )
    return await verify_control_plane_oidc_token(
        settings,
        auth_header,
        proto=request.headers.get("x-forwarded-proto") or request.url.scheme or "https",
        host=request.headers.get("host") or request.url.netloc or "",
        path=request.url.path,
        verifier=verifier,
        allow_scheduler=False,
    )


async def verify_admin_or_scheduler_oidc_token(
    request: Request,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)
    ],
) -> str:
    """Validate Admin OIDC token or Cloud Scheduler Google OIDC ID token on /sync."""
    settings = getattr(request.app.state, "settings", None) or get_settings()
    verifier = getattr(request.app.state, "oidc_verifier", None)
    auth_header = (
        f"{credentials.scheme} {credentials.credentials}"
        if credentials is not None
        else request.headers.get("authorization")
    )
    return await verify_control_plane_oidc_token(
        settings,
        auth_header,
        proto=request.headers.get("x-forwarded-proto") or request.url.scheme or "https",
        host=request.headers.get("host") or request.url.netloc or "",
        path=request.url.path,
        verifier=verifier,
        allow_scheduler=True,
    )


async def verify_admin_or_pubsub_oidc_token(
    request: Request,
    credentials: Annotated[
        HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)
    ],
) -> str:
    """Validate Admin OIDC token or Cloud Pub/Sub Push OIDC ID token on ops alerts."""
    settings = getattr(request.app.state, "settings", None) or get_settings()
    verifier = getattr(request.app.state, "oidc_verifier", None)
    auth_header = (
        f"{credentials.scheme} {credentials.credentials}"
        if credentials is not None
        else request.headers.get("authorization")
    )
    return await verify_control_plane_oidc_token(
        settings,
        auth_header,
        proto=request.headers.get("x-forwarded-proto") or request.url.scheme or "https",
        host=request.headers.get("host") or request.url.netloc or "",
        path=request.url.path,
        verifier=verifier,
        allow_pubsub_push=True,
    )


def extract_client_ip(request: Request) -> str:
    """Resolve visitor client IP safely without trusting spoofable headers in production."""
    app_obj = request.scope.get("app")
    app_state = getattr(app_obj, "state", None)
    settings = getattr(app_state, "settings", None) or get_settings()
    cf_ip = request.headers.get("CF-Connecting-IP")
    if cf_ip:
        origin_secret = (settings.origin_verify_secret or "").strip()
        if not settings.is_production_runtime and not origin_secret:
            return cf_ip.strip()
        provided_secret = (request.headers.get("X-AWB-Origin-Verify") or "").strip()
        if (
            origin_secret
            and provided_secret
            and hmac.compare_digest(provided_secret, origin_secret)
        ):
            return cf_ip.strip()

    forwarded_for = request.headers.get("X-Forwarded-For")
    if forwarded_for:
        hops = [hop.strip() for hop in forwarded_for.split(",") if hop.strip()]
        if hops:
            return hops[-1]
    if request.client and request.client.host:
        return request.client.host
    return "unknown"
