"""Domain exceptions and uniform FastAPI JSON error handlers."""

import logging
import uuid
from typing import Any

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

logger = logging.getLogger(__name__)


class DomainError(Exception):
    """Base structured domain exception mapped cleanly to HTTP responses."""

    def __init__(
        self,
        message: str,
        *,
        status_code: int = 400,
        error_code: str = "domain_error",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        self.status_code = status_code
        self.error_code = error_code
        self.details = details or {}


class RateLimitExceededError(DomainError):
    """Raised when public Data Plane traffic exceeds per-IP or per-site limits."""

    def __init__(self, message: str, *, details: dict[str, Any] | None = None) -> None:
        super().__init__(
            message,
            status_code=429,
            error_code="rate_limit_exceeded",
            details=details,
        )


class QuotaExhaustedError(DomainError):
    """Raised when a plane or provider exhausts its configured daily quota."""

    def __init__(self, message: str, *, details: dict[str, Any] | None = None) -> None:
        super().__init__(
            message,
            status_code=429,
            error_code="quota_exhausted",
            details=details,
        )


class ProviderExecutionError(DomainError):
    """Raised when all primary and fallback AI providers fail or are unreachable."""

    def __init__(self, message: str, *, details: dict[str, Any] | None = None) -> None:
        super().__init__(
            message,
            status_code=503,
            error_code="provider_execution_failed",
            details=details,
        )


class UnauthorizedAdminError(DomainError):
    """Raised when an Admin or MCP request lacks valid Bearer credentials."""

    def __init__(self, message: str = "Invalid or missing Admin Bearer token.") -> None:
        super().__init__(
            message,
            status_code=401,
            error_code="unauthorized_admin",
        )


class ResourceNotFoundError(DomainError):
    """Raised when a requested site, blueprint, binding, or collection is missing."""

    def __init__(self, message: str, *, details: dict[str, Any] | None = None) -> None:
        super().__init__(
            message,
            status_code=404,
            error_code="resource_not_found",
            details=details,
        )


def register_exception_handlers(app: FastAPI) -> None:
    """Attach structured JSON exception handlers to the FastAPI application."""

    @app.exception_handler(DomainError)
    async def handle_domain_error(_request: Request, exc: DomainError) -> JSONResponse:
        headers: dict[str, str] = {}
        if exc.status_code == 429:
            headers["Retry-After"] = "60"
        return JSONResponse(
            status_code=exc.status_code,
            content={
                "error": exc.error_code,
                "message": exc.message,
                "details": exc.details,
            },
            headers=headers,
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(request: Request, exc: Exception) -> JSONResponse:
        request_id = (
            request.headers.get("x-request-id") or uuid.uuid4().hex[:12]
        ).strip()[:64]
        logger.exception(
            "Unhandled server exception [request_id=%s] on %s %s",
            request_id,
            request.method,
            request.url.path,
        )
        return JSONResponse(
            status_code=500,
            content={
                "error": "internal_server_error",
                "message": "Internal server error.",
                "details": {"request_id": request_id},
            },
        )
