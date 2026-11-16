"""Dual Inference Gateway: strict plane isolation, SHA-256 caching, rate limiting, and circuit breaker."""

from __future__ import annotations

import hashlib
import json
import time
import uuid
from collections import defaultdict, deque
from dataclasses import dataclass

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError, RateLimitExceededError
from app.gateways.decision_gateway import DecisionGateway
from app.gateways.generative_gateway import GenerativeGateway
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
    ) -> None:
        self._settings = settings
        self.decision_gateway = decision_gateway or DecisionGateway(settings)
        self.generative_gateway = generative_gateway or GenerativeGateway(settings)

        self._quotas: dict[InferencePlane, QuotaPlaneSnapshot] = {
            InferencePlane.CONTROL_PLANE: QuotaPlaneSnapshot(
                plane=InferencePlane.CONTROL_PLANE
            ),
            InferencePlane.DATA_PLANE: QuotaPlaneSnapshot(
                plane=InferencePlane.DATA_PLANE
            ),
        }
        self._rate_windows: dict[tuple[str, str], deque[float]] = defaultdict(deque)
        self._decision_cache: dict[str, DecisionEvaluationResponse] = {}
        self._generative_cache: dict[str, GenerativeSynthesisResponse] = {}
        self._circuits: dict[str, _CircuitState] = defaultdict(_CircuitState)

    @staticmethod
    def _compute_cache_key(payload: dict) -> str:
        canonical = json.dumps(payload, sort_keys=True, ensure_ascii=False)
        return hashlib.sha256(canonical.encode("utf-8")).hexdigest()

    def _enforce_data_plane_rate_limit(
        self, plane: InferencePlane, site_id: str, client_ip: str | None
    ) -> None:
        if plane != InferencePlane.DATA_PLANE:
            return
        ip_key = client_ip or "anonymous"
        bucket_key = (site_id, ip_key)
        now = time.monotonic()
        window = self._rate_windows[bucket_key]
        while window and now - window[0] >= 60.0:
            window.popleft()

        limit = self._settings.data_plane_rate_limit_per_min
        if len(window) >= limit:
            self._quotas[InferencePlane.DATA_PLANE].rate_limited_requests += 1
            raise RateLimitExceededError(
                f"Public Data Plane rate limit exceeded ({limit}/min) for site '{site_id}'.",
                details={"site_id": site_id, "limit_per_min": limit},
            )
        window.append(now)

    def _is_circuit_open(self, provider_id: str) -> bool:
        state = self._circuits[provider_id]
        if state.opened_until_monotonic <= 0.0:
            return False
        if time.monotonic() >= state.opened_until_monotonic:
            # Half-open probe allowed after cooldown expires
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
            request.plane, request.site_id, request.client_ip
        )

        primary = request.provider or self._settings.decision_default_provider
        cache_key = self._compute_cache_key(
            {
                "kind": "decision",
                "plane": request.plane.value,
                "provider": primary.value,
                "model": request.model_name or "",
                "input_text": request.input_text,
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
            if provider != DecisionProvider.CALIBRATED_FALLBACK and self._is_circuit_open(
                provider.value
            ):
                fallback_triggered = True
                continue
            model_name = (
                request.model_name
                if (idx == 0 and request.model_name)
                else self.decision_gateway.default_model_for(provider)
            )
            try:
                answers, input_tokens = await self.decision_gateway.evaluate(
                    request, provider, model_name
                )
                self._record_success(provider.value)
                latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
                quota.total_input_tokens += input_tokens
                response = DecisionEvaluationResponse(
                    request_id=str(uuid.uuid4()),
                    plane=request.plane,
                    provider_used=provider,
                    model_used=model_name,
                    answers=answers,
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
                self._record_failure(provider.value)
                fallback_triggered = True
                last_error = exc

        raise ProviderExecutionError(
            f"All System 1 decision providers failed: {last_error}",
            details={"plane": request.plane.value},
        )

    async def synthesize(
        self, request: GenerativeSynthesisRequest
    ) -> GenerativeSynthesisResponse:
        """Execute System 2 generative synthesis with strict plane isolation & circuit breaker."""
        quota = self._quotas[request.plane]
        quota.total_requests += 1
        self._enforce_data_plane_rate_limit(
            request.plane, request.site_id, request.client_ip
        )

        primary = request.provider or self.generative_gateway.resolve_default_provider(
            plane=request.plane,
            use_vertex_override=request.use_vertex_ai,
        )
        cache_key = self._compute_cache_key(
            {
                "kind": "generative",
                "plane": request.plane.value,
                "provider": primary.value,
                "model": request.model_name or "",
                "tier": request.model_tier.value,
                "effort": request.reasoning_effort.value,
                "system": request.system_instruction or "",
                "prompt": request.prompt,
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
            if self._is_circuit_open(provider.value):
                fallback_triggered = True
                continue
            model_name = (
                request.model_name
                if (idx == 0 and request.model_name)
                else self.generative_gateway.default_model_for(
                    provider, request.plane, request.model_tier
                )
            )
            try:
                text, in_tokens, out_tokens = await self.generative_gateway.synthesize(
                    request, provider, model_name
                )
                self._record_success(provider.value)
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
                    latency_ms=latency_ms,
                    cached=False,
                    cache_key_sha256=cache_key,
                    fallback_triggered=fallback_triggered or idx > 0,
                )
                if request.use_cache and not request.byok_api_key:
                    self._generative_cache[cache_key] = response
                return response
            except ProviderExecutionError as exc:
                self._record_failure(provider.value)
                fallback_triggered = True
                last_error = exc

        raise ProviderExecutionError(
            f"All System 2 generative providers failed: {last_error}",
            details={"plane": request.plane.value},
        )

    async def generate_embeddings(self, request: EmbeddingRequest) -> EmbeddingResponse:
        """Compute embedding vectors for site RAG indexing."""
        started = time.perf_counter()
        provider, model_name, vectors = await self.generative_gateway.embed_texts(
            request
        )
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
