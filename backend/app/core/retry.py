"""Bounded exponential-backoff retry helpers for transient remote HTTP calls."""

from __future__ import annotations

import logging
from collections.abc import Awaitable, Callable
from typing import Any

import httpx
from tenacity import AsyncRetrying, retry_if_exception, stop_after_attempt, wait_exponential

from app.core.exceptions import ProviderExecutionError

logger = logging.getLogger(__name__)
RETRYABLE_HTTP_STATUS_CODES: frozenset[int] = frozenset({429, 502, 503, 504})


def is_transient_httpx_exception(
    exc: BaseException,
    *,
    retry_on_timeout: bool = True,
) -> bool:
    """Return True only for transient network failures or 429/502/503/504 status errors."""
    if isinstance(
        exc,
        (
            httpx.ConnectError,
            httpx.ConnectTimeout,
            httpx.ReadError,
            httpx.WriteError,
            httpx.RemoteProtocolError,
        ),
    ):
        return True
    if retry_on_timeout and isinstance(exc, httpx.TimeoutException):
        return True
    if isinstance(exc, httpx.HTTPStatusError):
        return exc.response.status_code in RETRYABLE_HTTP_STATUS_CODES
    return False


async def execute_with_retry(
    request_fn: Callable[[], Awaitable[httpx.Response]],
    *,
    max_attempts: int = 3,
    base_wait_seconds: float = 0.15,
    max_wait_seconds: float = 1.0,
    retry_on_timeout: bool = True,
) -> httpx.Response:
    """Execute an async httpx request with up to max_attempts-1 retries on transient failures."""
    bounded_attempts = max(1, int(max_attempts))
    async for attempt in AsyncRetrying(
        stop=stop_after_attempt(bounded_attempts),
        wait=wait_exponential(
            multiplier=base_wait_seconds,
            min=base_wait_seconds,
            max=max_wait_seconds,
        ),
        retry=retry_if_exception(
            lambda exc: is_transient_httpx_exception(
                exc, retry_on_timeout=retry_on_timeout
            )
        ),
        reraise=True,
    ):
        with attempt:
            resp = await request_fn()
            status_code = getattr(resp, "status_code", None)
            if (
                isinstance(status_code, int)
                and status_code in RETRYABLE_HTTP_STATUS_CODES
                and attempt.retry_state.attempt_number < bounded_attempts
            ):
                raise httpx.HTTPStatusError(
                    f"Transient HTTP {status_code}",
                    request=getattr(resp, "request", None),
                    response=resp,
                )
            return resp
    raise RuntimeError("execute_with_retry exhausted without returning a response")


def format_httpx_error(exc: Exception, url: str, timeout_s: float) -> str:
    """Format an httpx exception into a concise log-safe summary."""
    if isinstance(exc, httpx.TimeoutException):
        logger.warning(
            "Upstream provider HTTP timeout (%s) after %.0fs waiting for %s",
            type(exc).__name__,
            timeout_s,
            url,
        )
        return f"{type(exc).__name__} after {timeout_s:.0f}s"
    if isinstance(exc, httpx.HTTPStatusError):
        try:
            body = exc.response.text[:240].strip()
        except httpx.ResponseNotRead:
            body = ""
        logger.warning(
            "Upstream provider HTTP %s from %s: %s",
            exc.response.status_code,
            url,
            body,
        )
        return f"HTTP {exc.response.status_code}"
    logger.warning(
        "Upstream provider HTTP error (%s) connecting to %s: %s",
        type(exc).__name__,
        url,
        exc,
    )
    return f"{type(exc).__name__}"


async def post_json_with_retry(
    url: str,
    headers: dict[str, str],
    payload: dict[str, Any],
    *,
    provider_label: str,
    timeout_seconds: float,
    active_client: httpx.AsyncClient | None = None,
    retry_on_timeout: bool = True,
) -> dict[str, Any]:
    """POST JSON payload with bounded retry, trust_env=False fallback, and ProviderExecutionError wrapping."""
    req_headers = {
        "User-Agent": "AWB-ControlPlane/1.0",
        "Accept": "application/json",
        **headers,
    }
    client_timeout = httpx.Timeout(timeout_seconds, connect=15.0)
    try:
        if active_client is not None:
            resp = await execute_with_retry(
                lambda: active_client.post(
                    url,
                    headers=req_headers,
                    json=payload,
                    timeout=timeout_seconds,
                ),
                retry_on_timeout=retry_on_timeout,
            )
        else:
            try:
                async with httpx.AsyncClient(timeout=client_timeout) as client:
                    resp = await execute_with_retry(
                        lambda: client.post(url, headers=req_headers, json=payload),
                        retry_on_timeout=retry_on_timeout,
                    )
            except httpx.InvalidURL:
                async with httpx.AsyncClient(
                    timeout=client_timeout,
                    trust_env=False,
                ) as client:
                    resp = await execute_with_retry(
                        lambda: client.post(url, headers=req_headers, json=payload),
                        retry_on_timeout=retry_on_timeout,
                    )
        resp.raise_for_status()
        return dict(resp.json())
    except Exception as exc:
        err_details: dict[str, Any] = {"provider": provider_label}
        if isinstance(exc, httpx.HTTPStatusError):
            err_details["status_code"] = exc.response.status_code
        raise ProviderExecutionError(
            f"{provider_label} HTTP call failed: "
            f"{format_httpx_error(exc, url, timeout_seconds)}",
            details=err_details,
        ) from exc
