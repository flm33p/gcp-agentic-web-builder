"""Bounded exponential-backoff retry helpers for transient remote HTTP calls."""

from __future__ import annotations

from collections.abc import Awaitable, Callable

import httpx
from tenacity import AsyncRetrying, retry_if_exception, stop_after_attempt, wait_exponential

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
    if retry_on_timeout and isinstance(
        exc,
        (
            httpx.TimeoutException,
            httpx.PoolTimeout,
        ),
    ):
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
