"""Dual Inference Gateway: strict plane isolation, SHA-256 caching, rate limiting, and circuit breaker."""

from __future__ import annotations

import hashlib
import json
import time
import uuid
from collections import OrderedDict, defaultdict, deque
from dataclasses import dataclass
from typing import TYPE_CHECKING, Any

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError, RateLimitExceededError
from app.gateways.decision_gateway import DecisionGateway, compute_global_decision_score
from app.gateways.generative_gateway import (
    GenerativeGateway,
    StreamProgressCallback,
    StreamProgressUpdate,
    StreamTextDeltaCallback,
)
from app.schemas.api import ProviderHealthStatus, QuotaPlaneSnapshot
from app.schemas.common import DecisionProvider, GenerativeProvider, InferencePlane
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionEvaluationResponse,
    EmbeddingRequest,
    EmbeddingResponse,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
)

if TYPE_CHECKING:
    import httpx

    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )

class _BoundedTTLCache[K, V]:
    """In-memory LRU + TTL cache bounding RAM usage on Cloud Run 512 MiB instances."""

    def __init__(self, *, maxsize: int, ttl_seconds: float) -> None:
        self._maxsize = max(1, int(maxsize))
        self._ttl_seconds = max(1.0, float(ttl_seconds))
        self._entries: OrderedDict[K, tuple[float, V]] = OrderedDict()

    def _purge_expired(self, now: float) -> None:
        cutoff = now - self._ttl_seconds
        expired = [k for k, (ts, _) in self._entries.items() if ts <= cutoff]
        for key in expired:
            self._entries.pop(key, None)

    def get(self, key: K) -> V | None:
        now = time.monotonic()
        entry = self._entries.get(key)
        if entry is None:
            return None
        ts, value = entry
        if now - ts > self._ttl_seconds:
            self._entries.pop(key, None)
            return None
        self._entries.move_to_end(key)
        return value

    def set(self, key: K, value: V) -> None:
        now = time.monotonic()
        self._purge_expired(now)
        self._entries[key] = (now, value)
        self._entries.move_to_end(key)
        while len(self._entries) > self._maxsize:
            self._entries.popitem(last=False)

    def __contains__(self, key: object) -> bool:
        entry = self._entries.get(key)  # type: ignore[arg-type]
        if entry is None:
            return False
        ts, _ = entry
        if time.monotonic() - ts > self._ttl_seconds:
            self._entries.pop(key, None)  # type: ignore[arg-type]
            return False
        return True

    def __getitem__(self, key: K) -> V:
        val = self.get(key)
        if val is None:
            raise KeyError(key)
        return val

    def __setitem__(self, key: K, value: V) -> None:
        self.set(key, value)

    def __len__(self) -> int:
        self._purge_expired(time.monotonic())
        return len(self._entries)

    def clear(self) -> None:
        self._entries.clear()


@dataclass
class _CircuitState:
    consecutive_failures: int = 0
    opened_until_monotonic: float = 0.0


class DualInferenceGateway:
    """Orchestrates Control Plane vs. Data Plane isolation across System 1 and System 2."""

    def __init__(
        self,
        settings: Settings,
        decision_gateway: DecisionGateway | None = None,
        generative_gateway: GenerativeGateway | None = None,
        vault_service: SecretVaultService | None = None,
    ) -> None:
        self._settings = settings
        self._vault_service = vault_service
        self.decision_gateway = decision_gateway or DecisionGateway(
            settings, vault_service=vault_service
        )
        self.generative_gateway = generative_gateway or GenerativeGateway(
            settings, vault_service=vault_service
        )

        self._quotas: dict[InferencePlane, QuotaPlaneSnapshot] = {
            InferencePlane.CONTROL_PLANE: QuotaPlaneSnapshot(
                plane=InferencePlane.CONTROL_PLANE
            ),
            InferencePlane.DATA_PLANE: QuotaPlaneSnapshot(
                plane=InferencePlane.DATA_PLANE
            ),
        }
        self._rate_windows: OrderedDict[tuple[str, str], deque[float]] = OrderedDict()
        self._global_data_plane_window: deque[float] = deque()
        self._decision_cache: _BoundedTTLCache[str, DecisionEvaluationResponse] = (
            _BoundedTTLCache(
                maxsize=settings.gateway_cache_max_entries,
                ttl_seconds=settings.gateway_cache_ttl_seconds,
            )
        )
        self._generative_cache: _BoundedTTLCache[str, GenerativeSynthesisResponse] = (
            _BoundedTTLCache(
                maxsize=settings.gateway_cache_max_entries,
                ttl_seconds=settings.gateway_cache_ttl_seconds,
            )
        )
        self._embedding_cache: _BoundedTTLCache[
            str, tuple[GenerativeProvider, str, list[list[float]]]
        ] = _BoundedTTLCache(
            maxsize=settings.gateway_cache_max_entries,
            ttl_seconds=settings.gateway_cache_ttl_seconds,
        )
        self._circuits: dict[str, _CircuitState] = defaultdict(_CircuitState)
        self._connection_rr_counters: dict[str, int] = defaultdict(int)

    @staticmethod
    def _build_connection_pool(
        connection_id: str | None,
        connection_ids: list[str] | tuple[str, ...],
    ) -> list[str]:
        candidates = [
            c.strip()
            for c in ([connection_id] if connection_id else []) + list(connection_ids)
            if c and c.strip()
        ]
        return DualInferenceGateway._unique_ordered(candidates)[:3]

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self.decision_gateway.set_shared_http_client(client)
        self.generative_gateway.set_shared_http_client(client)

    @staticmethod
    def _compute_cache_key(payload: dict) -> str:
        canonical = json.dumps(payload, sort_keys=True, ensure_ascii=False)
        return hashlib.sha256(canonical.encode("utf-8")).hexdigest()

    def _resolve_connection(
        self, connection_id: str | None
    ) -> ResolvedConnectionCredentials | None:
        if not connection_id:
            return None
        if self._vault_service is None:
            raise ProviderExecutionError(
                f"Connection '{connection_id}' cannot be resolved without SecretVaultService.",
                details={"connection_id": connection_id},
            )
        conn = self._vault_service.resolve_connection(connection_id)
        if conn is None:
            raise ProviderExecutionError(
                f"Connection '{connection_id}' was not found or has expired.",
                details={"connection_id": connection_id},
            )
        return conn

    def _prune_or_evict_rate_windows(self, now: float) -> None:
        max_keys = max(1, int(self._settings.gateway_rate_window_max_keys))
        while len(self._rate_windows) > max_keys:
            self._rate_windows.popitem(last=False)
        # Sweep stale empty windows from the head when nearing capacity
        if len(self._rate_windows) >= max_keys:
            for key in list(self._rate_windows.keys()):
                win = self._rate_windows[key]
                while win and now - win[0] >= 60.0:
                    win.popleft()
                if not win:
                    self._rate_windows.pop(key, None)
                if len(self._rate_windows) < max_keys:
                    break

    def _enforce_data_plane_rate_limit(
        self,
        plane: InferencePlane,
        site_id: str,
        client_ip: str | None,
        *,
        limit_override: int | None = None,
    ) -> None:
        if plane != InferencePlane.DATA_PLANE:
            return
        now = time.monotonic()

        while self._global_data_plane_window and now - self._global_data_plane_window[0] >= 60.0:
            self._global_data_plane_window.popleft()
        global_limit = self._settings.data_plane_global_rate_limit_per_min
        if len(self._global_data_plane_window) >= global_limit:
            self._quotas[InferencePlane.DATA_PLANE].rate_limited_requests += 1
            raise RateLimitExceededError(
                f"Global Data Plane rate limit exceeded ({global_limit}/min).",
                details={
                    "scope": "global_data_plane",
                    "site_id": site_id,
                    "limit_per_min": global_limit,
                },
            )

        ip_key = client_ip or "anonymous"
        bucket_key = (site_id, ip_key)
        window = self._rate_windows.get(bucket_key)
        if window is None:
            window = deque()
            self._rate_windows[bucket_key] = window
        self._rate_windows.move_to_end(bucket_key)
        self._prune_or_evict_rate_windows(now)

        while window and now - window[0] >= 60.0:
            window.popleft()

        limit = (
            limit_override
            if limit_override is not None
            else self._settings.data_plane_rate_limit_per_min
        )
        if len(window) >= limit:
            self._quotas[InferencePlane.DATA_PLANE].rate_limited_requests += 1
            raise RateLimitExceededError(
                f"Public Data Plane rate limit exceeded ({limit}/min) for site '{site_id}'.",
                details={
                    "scope": "client_site",
                    "site_id": site_id,
                    "limit_per_min": limit,
                },
            )
        self._global_data_plane_window.append(now)
        window.append(now)

    def _is_circuit_open(self, provider_id: str) -> bool:
        state = self._circuits[provider_id]
        if state.opened_until_monotonic <= 0.0:
            return False
        if time.monotonic() >= state.opened_until_monotonic:
            state.opened_until_monotonic = 0.0
            state.consecutive_failures = 0
            return False
        return True

    def _record_success(self, provider_id: str) -> None:
        state = self._circuits[provider_id]
        state.consecutive_failures = 0
        state.opened_until_monotonic = 0.0

    def _record_failure(self, provider_id: str) -> None:
        state = self._circuits[provider_id]
        state.consecutive_failures += 1
        if state.consecutive_failures >= self._settings.decision_circuit_breaker_threshold:
            state.opened_until_monotonic = (
                time.monotonic() + self._settings.circuit_breaker_cooldown_seconds
            )

    @staticmethod
    def _unique_ordered(items: list) -> list:
        seen = set()
        ordered = []
        for item in items:
            if item not in seen:
                seen.add(item)
                ordered.append(item)
        return ordered

    async def evaluate_decision(
        self, request: DecisionEvaluationRequest
    ) -> DecisionEvaluationResponse:
        """Execute System 1 decision evaluation with caching, rate limiting, and failover."""
        quota = self._quotas[request.plane]
        quota.total_requests += 1
        self._enforce_data_plane_rate_limit(
            request.plane,
            request.site_id,
            request.client_ip,
            limit_override=request.rate_limit_per_min_override,
        )

        conn = self._resolve_connection(request.connection_id)
        primary = (
            DecisionProvider(conn.provider)
            if conn is not None
            else (request.provider or self._settings.decision_default_provider)
        )
        effective_model_req = request.model_name or (conn.model_name if conn else None)
        cache_key = self._compute_cache_key(
            {
                "kind": "decision",
                "plane": request.plane.value,
                "connection_id": request.connection_id or "",
                "provider": primary.value,
                "model": effective_model_req or "",
                "input_text": request.input_text,
                "multimodal_ids": [m.source_id for m in request.multimodal_refs],
                "questions": [q.model_dump(mode="json") for q in request.questions],
            }
        )
        if request.use_cache and cache_key in self._decision_cache:
            quota.cache_hits += 1
            cached_resp = self._decision_cache[cache_key]
            return cached_resp.model_copy(
                update={
                    "request_id": str(uuid.uuid4()),
                    "cached": True,
                    "input_tokens": 0,
                    "output_tokens": 0,
                    "latency_ms": 0.0,
                }
            )

        candidates = self._unique_ordered(
            [primary, *request.fallback_providers, DecisionProvider.CALIBRATED_FALLBACK]
        )
        started = time.perf_counter()
        last_error: Exception | None = None
        fallback_triggered = False

        for idx, provider in enumerate(candidates):
            circuit_key = (
                f"{provider.value}:{conn.connection_id}"
                if idx == 0 and conn is not None
                else provider.value
            )
            if provider != DecisionProvider.CALIBRATED_FALLBACK and self._is_circuit_open(
                circuit_key
            ):
                fallback_triggered = True
                continue
            model_name = (
                effective_model_req
                if (idx == 0 and effective_model_req)
                else self.decision_gateway.default_model_for(provider)
            )
            try:
                answers, input_tokens = await self.decision_gateway.evaluate(
                    request,
                    provider,
                    model_name,
                    connection=(conn if idx == 0 else None),
                )
                self._record_success(circuit_key)
                latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
                quota.total_input_tokens += input_tokens
                response = DecisionEvaluationResponse(
                    request_id=str(uuid.uuid4()),
                    plane=request.plane,
                    provider_used=provider,
                    model_used=model_name,
                    answers=answers,
                    global_score=compute_global_decision_score(request.questions, answers),
                    input_tokens=input_tokens,
                    output_tokens=0,
                    latency_ms=latency_ms,
                    cached=False,
                    cache_key_sha256=cache_key,
                    fallback_triggered=fallback_triggered or idx > 0,
                )
                if request.use_cache:
                    self._decision_cache[cache_key] = response
                return response
            except ProviderExecutionError as exc:
                self._record_failure(circuit_key)
                fallback_triggered = True
                last_error = exc

        raise ProviderExecutionError(
            f"All System 1 decision providers failed: {last_error}",
            details={"plane": request.plane.value},
        )

    async def synthesize(
        self,
        request: GenerativeSynthesisRequest,
        *,
        on_stream_progress: StreamProgressCallback | None = None,
        on_text_delta: StreamTextDeltaCallback | None = None,
    ) -> GenerativeSynthesisResponse:
        """Execute System 2 generative synthesis with strict plane isolation & circuit breaker."""
        quota = self._quotas[request.plane]
        quota.total_requests += 1
        self._enforce_data_plane_rate_limit(
            request.plane,
            request.site_id,
            request.client_ip,
            limit_override=request.rate_limit_per_min_override,
        )

        pool = self._build_connection_pool(request.connection_id, request.connection_ids)
        if len(pool) > 1:
            cache_key = self._compute_cache_key(
                {
                    "kind": "generative",
                    "plane": request.plane.value,
                    "connection_pool": sorted(pool),
                    "model": request.model_name or "",
                    "tier": request.model_tier.value,
                    "effort": request.reasoning_effort.value if request.reasoning_effort else "",
                    "response_mime_type": request.response_mime_type or "",
                    "system": request.system_instruction or "",
                    "prompt": request.prompt,
                    "multimodal_ids": [m.source_id for m in request.multimodal_refs],
                    "rag_context": request.rag_context,
                    "locale": request.response_locale.value,
                    "temperature": request.temperature,
                }
            )
            if (
                request.use_cache
                and not request.byok_api_key
                and cache_key in self._generative_cache
            ):
                quota.cache_hits += 1
                cached_resp = self._generative_cache[cache_key]
                return cached_resp.model_copy(
                    update={
                        "request_id": str(uuid.uuid4()),
                        "cached": True,
                        "input_tokens": 0,
                        "output_tokens": 0,
                        "latency_ms": 0.0,
                    }
                )

            rr_key = f"{request.site_id}:{request.widget_id}"
            start_idx = self._connection_rr_counters[rr_key] % len(pool)
            self._connection_rr_counters[rr_key] += 1
            ordered_pool = pool[start_idx:] + pool[:start_idx]

            started = time.perf_counter()
            last_error: Exception | None = None
            fallback_triggered = False

            for pool_idx, conn_id in enumerate(ordered_pool):
                try:
                    conn = self._resolve_connection(conn_id)
                except ProviderExecutionError as exc:
                    fallback_triggered = True
                    last_error = exc
                    continue
                if conn is None:
                    fallback_triggered = True
                    continue
                provider = GenerativeProvider(conn.provider)
                circuit_key = f"{provider.value}:{conn.connection_id}"
                if self._is_circuit_open(circuit_key):
                    fallback_triggered = True
                    continue
                model_name = (conn.model_name or "").strip() or (request.model_name or "").strip()
                if not model_name:
                    model_name = self.generative_gateway.default_model_for(
                        provider, request.plane, request.model_tier
                    )
                if not (model_name or "").strip():
                    fallback_triggered = True
                    continue
                try:
                    synth_kwargs: dict[str, Any] = {
                        "connection": conn,
                        "on_stream_progress": on_stream_progress,
                    }
                    if on_text_delta is not None:
                        synth_kwargs["on_text_delta"] = on_text_delta
                    raw_result = await self.generative_gateway.synthesize(
                        request,
                        provider,
                        model_name,
                        **synth_kwargs,
                    )
                    if len(raw_result) == 4:
                        text, in_tokens, out_tokens, finish_reason = raw_result
                    else:
                        text, in_tokens, out_tokens = raw_result
                        finish_reason = None
                    self._record_success(circuit_key)
                    latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
                    quota.total_input_tokens += in_tokens
                    quota.total_output_tokens += out_tokens
                    response = GenerativeSynthesisResponse(
                        request_id=str(uuid.uuid4()),
                        plane=request.plane,
                        provider_used=provider,
                        model_used=model_name,
                        output_text=text,
                        input_tokens=in_tokens,
                        output_tokens=out_tokens,
                        finish_reason=finish_reason,
                        latency_ms=latency_ms,
                        cached=False,
                        cache_key_sha256=cache_key,
                        fallback_triggered=fallback_triggered or pool_idx > 0,
                    )
                    if request.use_cache and not request.byok_api_key:
                        self._generative_cache[cache_key] = response
                    return response
                except ProviderExecutionError as exc:
                    self._record_failure(circuit_key)
                    fallback_triggered = True
                    last_error = exc
                    if on_stream_progress is not None and pool_idx + 1 < len(ordered_pool):
                        await on_stream_progress(
                            StreamProgressUpdate(
                                phase="retrying",
                                output_tokens_estimate=0,
                                thinking_tokens_estimate=0,
                                elapsed_seconds=max(0.001, time.perf_counter() - started),
                                tokens_per_second=0.0,
                                message="failover",
                            )
                        )

            raise ProviderExecutionError(
                f"All System 2 pooled connections failed: {last_error}",
                details={"plane": request.plane.value, "connection_pool": ordered_pool},
            )

        conn = self._resolve_connection(pool[0] if pool else request.connection_id)
        primary = (
            GenerativeProvider(conn.provider)
            if conn is not None
            else (
                request.provider
                or self.generative_gateway.resolve_default_provider(
                    plane=request.plane,
                    use_vertex_override=request.use_vertex_ai,
                )
            )
        )
        effective_model_req = request.model_name or (conn.model_name if conn else None)
        cache_key = self._compute_cache_key(
            {
                "kind": "generative",
                "plane": request.plane.value,
                "connection_id": request.connection_id or "",
                "provider": primary.value,
                "model": effective_model_req or "",
                "tier": request.model_tier.value,
                "effort": request.reasoning_effort.value if request.reasoning_effort else "",
                "response_mime_type": request.response_mime_type or "",
                "system": request.system_instruction or "",
                "prompt": request.prompt,
                "multimodal_ids": [m.source_id for m in request.multimodal_refs],
                "rag_context": request.rag_context,
                "locale": request.response_locale.value,
                "temperature": request.temperature,
            }
        )
        if (
            request.use_cache
            and not request.byok_api_key
            and cache_key in self._generative_cache
        ):
            quota.cache_hits += 1
            cached_resp = self._generative_cache[cache_key]
            return cached_resp.model_copy(
                update={
                    "request_id": str(uuid.uuid4()),
                    "cached": True,
                    "input_tokens": 0,
                    "output_tokens": 0,
                    "latency_ms": 0.0,
                }
            )

        candidates = self._unique_ordered([primary, *request.fallback_providers])
        started = time.perf_counter()
        last_error: Exception | None = None
        fallback_triggered = False

        for idx, provider in enumerate(candidates):
            if idx > 0 and (
                not self.generative_gateway.is_configured(provider)
                or (
                    provider == GenerativeProvider.OLLAMA_LOCAL
                    and self._settings.ollama_base_url.strip().rstrip("/")
                    in {"", "http://localhost:11434"}
                )
            ):
                continue
            circuit_key = (
                f"{provider.value}:{conn.connection_id}"
                if idx == 0 and conn is not None
                else provider.value
            )
            if self._is_circuit_open(circuit_key):
                fallback_triggered = True
                continue
            model_name = (
                effective_model_req
                if (idx == 0 and effective_model_req)
                else self.generative_gateway.default_model_for(
                    provider, request.plane, request.model_tier
                )
            )
            if not (model_name or "").strip():
                raise DomainError(
                    "No generative model configured for provider. Select a named connection or specify model_name.",
                    status_code=422,
                    error_code="model_not_configured",
                    details={"provider": provider.value},
                )
            try:
                synth_kwargs = {
                    "connection": (conn if idx == 0 else None),
                    "on_stream_progress": on_stream_progress,
                }
                if on_text_delta is not None:
                    synth_kwargs["on_text_delta"] = on_text_delta
                raw_result = await self.generative_gateway.synthesize(
                    request,
                    provider,
                    model_name,
                    **synth_kwargs,
                )
                if len(raw_result) == 4:
                    text, in_tokens, out_tokens, finish_reason = raw_result
                else:
                    text, in_tokens, out_tokens = raw_result
                    finish_reason = None
                self._record_success(circuit_key)
                latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
                quota.total_input_tokens += in_tokens
                quota.total_output_tokens += out_tokens
                response = GenerativeSynthesisResponse(
                    request_id=str(uuid.uuid4()),
                    plane=request.plane,
                    provider_used=provider,
                    model_used=model_name,
                    output_text=text,
                    input_tokens=in_tokens,
                    output_tokens=out_tokens,
                    finish_reason=finish_reason,
                    latency_ms=latency_ms,
                    cached=False,
                    cache_key_sha256=cache_key,
                    fallback_triggered=fallback_triggered or idx > 0,
                )
                if request.use_cache and not request.byok_api_key:
                    self._generative_cache[cache_key] = response
                return response
            except ProviderExecutionError as exc:
                self._record_failure(circuit_key)
                fallback_triggered = True
                last_error = exc
                if on_stream_progress is not None and idx + 1 < len(candidates):
                    await on_stream_progress(
                        StreamProgressUpdate(
                            phase="retrying",
                            output_tokens_estimate=0,
                            thinking_tokens_estimate=0,
                            elapsed_seconds=max(0.001, time.perf_counter() - started),
                            tokens_per_second=0.0,
                            message="failover",
                        )
                    )

        raise ProviderExecutionError(
            f"All System 2 generative providers failed: {last_error}",
            details={"plane": request.plane.value},
        )

    async def generate_embeddings(self, request: EmbeddingRequest) -> EmbeddingResponse:
        """Compute embedding vectors with Data Plane rate limits, LRU cache, and circuit breaker."""
        self._enforce_data_plane_rate_limit(
            request.plane,
            request.site_id,
            request.client_ip,
        )
        pool = self._build_connection_pool(request.connection_id, request.connection_ids)
        if len(pool) > 1:
            cache_key = self._compute_cache_key(
                {
                    "kind": "embeddings",
                    "plane": request.plane.value,
                    "connection_pool": pool,
                    "model": request.model_name or "",
                    "texts": request.texts,
                    "use_vertex_ai": request.use_vertex_ai,
                }
            )
            cached = self._embedding_cache.get(cache_key)
            if cached is not None:
                cached_provider, cached_model, cached_vectors = cached
                dims = len(cached_vectors[0]) if cached_vectors else 0
                return EmbeddingResponse(
                    provider_used=cached_provider,
                    model_used=cached_model,
                    dimensions=dims,
                    vectors=cached_vectors,
                    latency_ms=0.0,
                )

            started = time.perf_counter()
            last_error: Exception | None = None
            for conn_id in pool:
                conn = (
                    self._vault_service.resolve_connection(conn_id)
                    if self._vault_service is not None
                    else None
                )
                if conn is None:
                    continue
                resolved_provider = GenerativeProvider(conn.provider)
                circuit_key = f"{resolved_provider.value}:{conn.connection_id}"
                if self._is_circuit_open(circuit_key):
                    continue
                try:
                    sub_req = request.model_copy(
                        update={
                            "connection_id": conn.connection_id,
                            "connection_ids": [conn.connection_id],
                            "model_name": request.model_name,
                        }
                    )
                    provider, model_name, vectors = await self.generative_gateway.embed_texts(
                        sub_req
                    )
                    self._record_success(circuit_key)
                    self._embedding_cache.set(cache_key, (provider, model_name, vectors))
                    latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
                    dimensions = len(vectors[0]) if vectors else 0
                    return EmbeddingResponse(
                        provider_used=provider,
                        model_used=model_name,
                        dimensions=dimensions,
                        vectors=vectors,
                        latency_ms=latency_ms,
                    )
                except ProviderExecutionError as exc:
                    self._record_failure(circuit_key)
                    last_error = exc
            raise ProviderExecutionError(
                f"All pooled embedding connections failed: {last_error}",
                details={"plane": request.plane.value, "connection_pool": pool},
            )

        conn = (
            self._vault_service.resolve_connection(request.connection_id)
            if (request.connection_id and self._vault_service is not None)
            else None
        )
        if conn is not None:
            resolved_provider = GenerativeProvider(conn.provider)
            circuit_key = f"{resolved_provider.value}:{conn.connection_id}"
            effective_model = request.model_name or conn.model_name
        else:
            use_vertex = (
                self._settings.use_vertex_ai
                if request.use_vertex_ai is None
                else request.use_vertex_ai
            )
            resolved_provider = request.provider or (
                GenerativeProvider.VERTEX_AI
                if use_vertex
                else GenerativeProvider.GEMINI_AI_STUDIO
            )
            circuit_key = resolved_provider.value
            effective_model = request.model_name or self._settings.gemini_embedding_model

        cache_key = self._compute_cache_key(
            {
                "kind": "embeddings",
                "plane": request.plane.value,
                "connection_id": request.connection_id or "",
                "provider": resolved_provider.value,
                "model": effective_model,
                "texts": request.texts,
                "use_vertex_ai": request.use_vertex_ai,
            }
        )
        cached = self._embedding_cache.get(cache_key)
        if cached is not None:
            cached_provider, cached_model, cached_vectors = cached
            dims = len(cached_vectors[0]) if cached_vectors else 0
            return EmbeddingResponse(
                provider_used=cached_provider,
                model_used=cached_model,
                dimensions=dims,
                vectors=cached_vectors,
                latency_ms=0.0,
            )

        if self._is_circuit_open(circuit_key):
            raise ProviderExecutionError(
                f"Circuit breaker open for embeddings provider '{resolved_provider.value}'.",
                details={"provider": resolved_provider.value},
            )

        started = time.perf_counter()
        try:
            provider, model_name, vectors = await self.generative_gateway.embed_texts(
                request
            )
        except ProviderExecutionError:
            self._record_failure(circuit_key)
            raise
        self._record_success(circuit_key)
        self._embedding_cache.set(cache_key, (provider, model_name, vectors))
        latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
        dimensions = len(vectors[0]) if vectors else 0
        return EmbeddingResponse(
            provider_used=provider,
            model_used=model_name,
            dimensions=dimensions,
            vectors=vectors,
            latency_ms=latency_ms,
        )

    def get_provider_health(self) -> list[ProviderHealthStatus]:
        """Return health and circuit-breaker state for every System 1 and System 2 provider."""
        statuses: list[ProviderHealthStatus] = []
        for dec_provider in DecisionProvider:
            state = self._circuits[dec_provider.value]
            statuses.append(
                ProviderHealthStatus(
                    provider_id=dec_provider.value,
                    system_tier="system_1_decision",
                    configured=self.decision_gateway.is_configured(dec_provider),
                    circuit_open=self._is_circuit_open(dec_provider.value),
                    consecutive_failures=state.consecutive_failures,
                )
            )
        for gen_provider in GenerativeProvider:
            state = self._circuits[gen_provider.value]
            statuses.append(
                ProviderHealthStatus(
                    provider_id=gen_provider.value,
                    system_tier="system_2_generative",
                    configured=self.generative_gateway.is_configured(gen_provider),
                    circuit_open=self._is_circuit_open(gen_provider.value),
                    consecutive_failures=state.consecutive_failures,
                )
            )
        return statuses

    def get_quota_snapshots(
        self,
    ) -> tuple[QuotaPlaneSnapshot, QuotaPlaneSnapshot]:
        """Return isolated quota telemetry for Control Plane and Data Plane."""
        return (
            self._quotas[InferencePlane.CONTROL_PLANE].model_copy(),
            self._quotas[InferencePlane.DATA_PLANE].model_copy(),
        )
