"""Endpoint probing, connectivity verification, and per-endpoint model/effort discovery."""

from __future__ import annotations

import time
from typing import Any
from urllib.parse import urlparse

import httpx

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.gateways.decision_gateway import DecisionGateway
from app.gateways.generative_gateway import GenerativeGateway
from app.schemas.api import (
    DiscoveredModelInfo,
    EndpointProbeRequest,
    EndpointProbeResponse,
)
from app.schemas.common import (
    DecisionProvider,
    DecisionQuestionType,
    GenerativeProvider,
    InferencePlane,
    ModelTier,
    ReasoningEffort,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    supported_efforts_for_model,
)


def _derive_openai_models_url(endpoint_url: str) -> str:
    cleaned = endpoint_url.strip().rstrip("/")
    for suffix in ("/chat/completions", "/completions", "/responses", "/messages"):
        if cleaned.endswith(suffix):
            return cleaned[: -len(suffix)] + "/models"
    if cleaned.endswith("/v1") or cleaned.endswith("/models"):
        return cleaned if cleaned.endswith("/models") else f"{cleaned}/models"
    return f"{cleaned}/v1/models"


def _derive_jev_models_url(jev_api_url: str) -> str:
    cleaned = jev_api_url.strip().rstrip("/")
    if cleaned.endswith("/decide"):
        return cleaned[: -len("/decide")] + "/models"
    return f"{cleaned}/models"


def _is_valid_http_url(url: str) -> bool:
    parsed = urlparse(url.strip())
    return parsed.scheme in {"http", "https"} and bool(parsed.netloc)


def _pick_default_effort(efforts: list[ReasoningEffort]) -> ReasoningEffort:
    if ReasoningEffort.MEDIUM in efforts:
        return ReasoningEffort.MEDIUM
    if ReasoningEffort.LOW in efforts:
        return ReasoningEffort.LOW
    return efforts[0] if efforts else ReasoningEffort.MEDIUM


class EndpointCatalogService:
    """Probes AI endpoints and discovers available models + supported reasoning efforts."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client

    async def probe_endpoint(self, req: EndpointProbeRequest) -> EndpointProbeResponse:
        """Probe connectivity, discover models, and optionally run a quick smoke test."""
        provider = req.provider.strip().lower()
        started = time.perf_counter()

        if provider == DecisionProvider.CALIBRATED_FALLBACK.value:
            return self._probe_calibrated_fallback(req, started)
        if provider == GenerativeProvider.OLLAMA_LOCAL.value:
            return await self._probe_ollama(req, started)
        if provider == GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value:
            return await self._probe_byok_openai(req, started)
        if provider in {
            GenerativeProvider.GEMINI_AI_STUDIO.value,
            DecisionProvider.GEMINI_DECISIONS.value,
        }:
            return await self._probe_gemini_api(req, provider, started)
        if provider == GenerativeProvider.VERTEX_AI.value:
            return await self._probe_vertex_ai(req, started)
        if provider == DecisionProvider.CLOUDFLARE_CLEF.value:
            return await self._probe_cloudflare_clef(req, started)
        if provider == DecisionProvider.JEV_API.value:
            return await self._probe_jev_api(req, started)

        return EndpointProbeResponse(
            provider=provider,
            endpoint_url=req.endpoint_url or "",
            reachable=False,
            configured=False,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Proveedor '{req.provider}' no reconocido para discovery.",
            models=[],
        )

    def _probe_calibrated_fallback(
        self, req: EndpointProbeRequest, started: float
    ) -> EndpointProbeResponse:
        model_id = "calibrated-rubric-heuristic-v1"
        efforts = supported_efforts_for_model(
            model_id, provider=DecisionProvider.CALIBRATED_FALLBACK.value
        )
        smoke_output: str | None = None
        if req.test_prompt and req.test_prompt.strip():
            gw = DecisionGateway(self._settings)
            answers = gw._evaluate_calibrated_fallback(
                DecisionEvaluationRequest(
                    provider=DecisionProvider.CALIBRATED_FALLBACK,
                    input_text=req.test_prompt.strip(),
                    questions=[
                        DecisionQuestionSpec(
                            question_id="smoke_probe",
                            type=DecisionQuestionType.SCORE,
                            instructions="Evaluate clarity and technical quality.",
                            score_criteria=[
                                "Weak / vague",
                                "Balanced specification",
                                "Strong / RTX 32GB production ready",
                            ],
                        )
                    ],
                )
            )
            res = answers["smoke_probe"]
            smoke_output = (
                f"calibrated_fallback -> semaphore={res.semaphore.value}, "
                f"score={res.normalized_score:.2f}, output_tokens=0"
            )
        return EndpointProbeResponse(
            provider=DecisionProvider.CALIBRATED_FALLBACK.value,
            endpoint_url="local://calibrated-rubric-heuristic-v1",
            reachable=True,
            configured=True,
            status_code=200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message="Motor heurístico calibrado local listo (0 tokens, sin red).",
            smoke_test_output=smoke_output,
            models=[
                DiscoveredModelInfo(
                    model_id=model_id,
                    display_name="Calibrated Rubric Heuristic v1 (Local 0 Tokens)",
                    supports_generative=False,
                    supports_decision=True,
                    supported_efforts=efforts,
                    default_effort=_pick_default_effort(efforts),
                )
            ],
        )

    async def _probe_ollama(
        self, req: EndpointProbeRequest, started: float
    ) -> EndpointProbeResponse:
        base_url = (req.endpoint_url or self._settings.ollama_base_url or "").strip().rstrip("/")
        if not _is_valid_http_url(base_url):
            return EndpointProbeResponse(
                provider=GenerativeProvider.OLLAMA_LOCAL.value,
                endpoint_url=base_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="URL de Ollama inválida. Usa http://... o https://...",
                models=[],
            )

        tags_url = f"{base_url}/api/tags"
        status_code, data, err = await self._http_get_json(tags_url, {})
        if err is not None or data is None:
            return EndpointProbeResponse(
                provider=GenerativeProvider.OLLAMA_LOCAL.value,
                endpoint_url=base_url,
                reachable=False,
                configured=bool(base_url),
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"No se pudo conectar a Ollama ({tags_url}): {err}",
                models=[],
            )

        raw_models = data.get("models") if isinstance(data.get("models"), list) else []
        models: list[DiscoveredModelInfo] = []
        for entry in raw_models:
            if not isinstance(entry, dict):
                continue
            model_id = str(entry.get("name") or entry.get("model") or "").strip()
            if not model_id:
                continue
            details = entry.get("details") if isinstance(entry.get("details"), dict) else {}
            param_size = details.get("parameter_size")
            efforts = supported_efforts_for_model(
                model_id, provider=GenerativeProvider.OLLAMA_LOCAL.value
            )
            models.append(
                DiscoveredModelInfo(
                    model_id=model_id,
                    display_name=f"{model_id} ({param_size})" if param_size else model_id,
                    supports_generative=True,
                    supports_decision=True,
                    supported_efforts=efforts,
                    default_effort=_pick_default_effort(efforts),
                    parameter_size=str(param_size) if param_size else None,
                )
            )

        smoke_output: str | None = None
        if req.test_prompt and req.test_prompt.strip():
            chosen_model = req.model_name or (
                models[0].model_id if models else self._settings.ollama_default_model
            )
            chosen_effort = req.reasoning_effort or ReasoningEffort.LOW
            gen_settings = self._settings.model_copy(update={"ollama_base_url": base_url})
            gw = GenerativeGateway(gen_settings, http_client=self._http_client)
            try:
                text, in_tok, out_tok = await gw.synthesize(
                    GenerativeSynthesisRequest(
                        plane=InferencePlane.CONTROL_PLANE,
                        provider=GenerativeProvider.OLLAMA_LOCAL,
                        model_name=chosen_model,
                        reasoning_effort=chosen_effort,
                        prompt=req.test_prompt.strip(),
                        max_output_tokens=64,
                        use_cache=False,
                    ),
                    GenerativeProvider.OLLAMA_LOCAL,
                    chosen_model,
                )
                smoke_output = f"[{chosen_model}] {text.strip()} (in={in_tok}, out={out_tok})"
            except ProviderExecutionError as smoke_exc:
                smoke_output = f"Smoke test error: {smoke_exc}"

        return EndpointProbeResponse(
            provider=GenerativeProvider.OLLAMA_LOCAL.value,
            endpoint_url=base_url,
            reachable=True,
            configured=True,
            status_code=status_code or 200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Ollama accesible · {len(models)} modelo(s) detectado(s) para System 1 y System 2.",
            smoke_test_output=smoke_output,
            models=models,
        )

    async def _probe_byok_openai(
        self, req: EndpointProbeRequest, started: float
    ) -> EndpointProbeResponse:
        endpoint_url = (req.endpoint_url or self._settings.byok_openai_base_url or "").strip()
        if not _is_valid_http_url(endpoint_url):
            return EndpointProbeResponse(
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                endpoint_url=endpoint_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="URL BYOK inválida. Usa https://... o http://...",
                models=[],
            )

        effective_key = (req.api_key_override or self._settings.byok_api_key or "").strip()
        models_url = _derive_openai_models_url(endpoint_url)
        headers = {"Authorization": f"Bearer {effective_key}"} if effective_key else {}

        status_code, data, err = await self._http_get_json(models_url, headers)
        if err is not None or data is None:
            return EndpointProbeResponse(
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                endpoint_url=endpoint_url,
                reachable=False,
                configured=bool(effective_key),
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"No se pudo consultar {models_url}: {err}",
                models=[],
            )

        raw_list = data.get("data") if isinstance(data.get("data"), list) else []
        models: list[DiscoveredModelInfo] = []
        for entry in raw_list:
            if not isinstance(entry, dict):
                continue
            model_id = str(entry.get("id") or "").strip()
            if not model_id:
                continue
            ctx = entry.get("context_length") or entry.get("context_window")
            efforts = supported_efforts_for_model(
                model_id, provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value
            )
            models.append(
                DiscoveredModelInfo(
                    model_id=model_id,
                    display_name=model_id,
                    supports_generative=True,
                    supports_decision=False,
                    supported_efforts=efforts,
                    default_effort=_pick_default_effort(efforts),
                    context_window=int(ctx) if isinstance(ctx, int) and ctx > 0 else None,
                )
            )

        smoke_output: str | None = None
        if req.test_prompt and req.test_prompt.strip():
            if not effective_key:
                smoke_output = "Omite smoke test: introduce o guarda BYOK API Key en la bóveda."
            else:
                chosen_model = req.model_name or (
                    models[0].model_id if models else self._settings.byok_openai_model
                )
                chosen_effort = req.reasoning_effort or _pick_default_effort(
                    supported_efforts_for_model(
                        chosen_model, provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value
                    )
                )
                temp_settings = self._settings.model_copy(
                    update={"byok_openai_base_url": endpoint_url, "byok_api_key": effective_key}
                )
                gw = GenerativeGateway(temp_settings, http_client=self._http_client)
                try:
                    text, in_tok, out_tok = await gw.synthesize(
                        GenerativeSynthesisRequest(
                            plane=InferencePlane.CONTROL_PLANE,
                            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                            model_name=chosen_model,
                            reasoning_effort=chosen_effort,
                            prompt=req.test_prompt.strip(),
                            max_output_tokens=64,
                            use_cache=False,
                        ),
                        GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                        chosen_model,
                    )
                    smoke_output = f"[{chosen_model}] {text.strip()} (in={in_tok}, out={out_tok})"
                except ProviderExecutionError as smoke_exc:
                    smoke_output = f"Smoke test error: {smoke_exc}"

        return EndpointProbeResponse(
            provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
            endpoint_url=endpoint_url,
            reachable=True,
            configured=bool(effective_key),
            status_code=status_code or 200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Endpoint OpenAI-compatible conectado · {len(models)} modelo(s) listado(s).",
            smoke_test_output=smoke_output,
            models=models,
        )

    async def _probe_gemini_api(
        self, req: EndpointProbeRequest, provider: str, started: float
    ) -> EndpointProbeResponse:
        effective_key = (req.api_key_override or self._settings.gemini_api_key or "").strip()
        base_models_url = (
            req.endpoint_url or "https://generativelanguage.googleapis.com/v1beta/models"
        ).strip()
        if not effective_key:
            fallback_models = self._default_gemini_catalog(provider)
            return EndpointProbeResponse(
                provider=provider,
                endpoint_url=base_models_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Falta GEMINI_API_KEY en la bóveda (mostrando catálogo preconfigurado).",
                models=fallback_models,
            )

        sep = "&" if "?" in base_models_url else "?"
        probe_url = f"{base_models_url}{sep}key={effective_key}"
        status_code, data, err = await self._http_get_json(probe_url, {})
        if err is not None or data is None:
            return EndpointProbeResponse(
                provider=provider,
                endpoint_url=base_models_url,
                reachable=False,
                configured=True,
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"Error al probar Gemini API: {err}",
                models=self._default_gemini_catalog(provider),
            )

        models: list[DiscoveredModelInfo] = []
        raw_models = data.get("models") if isinstance(data.get("models"), list) else []
        is_decision_provider = provider == DecisionProvider.GEMINI_DECISIONS.value
        for entry in raw_models:
            if not isinstance(entry, dict):
                continue
            raw_name = str(entry.get("name") or "").strip()
            model_id = raw_name.removeprefix("models/")
            if not model_id:
                continue
            methods = entry.get("supportedGenerationMethods") or []
            if is_decision_provider and "decision" not in model_id.lower():
                continue
            if not is_decision_provider and methods and "generateContent" not in methods:
                continue
            efforts = supported_efforts_for_model(model_id, provider=provider)
            models.append(
                DiscoveredModelInfo(
                    model_id=model_id,
                    display_name=str(entry.get("displayName") or model_id),
                    supports_generative=not is_decision_provider,
                    supports_decision=is_decision_provider or "decision" in model_id.lower(),
                    supported_efforts=efforts,
                    default_effort=_pick_default_effort(efforts),
                    context_window=(
                        int(entry["inputTokenLimit"])
                        if isinstance(entry.get("inputTokenLimit"), int)
                        else None
                    ),
                )
            )
        if not models:
            models = self._default_gemini_catalog(provider)

        return EndpointProbeResponse(
            provider=provider,
            endpoint_url=base_models_url,
            reachable=True,
            configured=True,
            status_code=status_code or 200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Google AI Studio conectado · {len(models)} modelo(s) disponible(s).",
            models=models,
        )

    def _default_gemini_catalog(self, provider: str) -> list[DiscoveredModelInfo]:
        if provider == DecisionProvider.GEMINI_DECISIONS.value:
            m = self._settings.gemini_decision_model
            eff = supported_efforts_for_model(m, provider=provider)
            return [
                DiscoveredModelInfo(
                    model_id=m,
                    display_name=f"{m} (System 1 · 0 Output Tokens)",
                    supports_generative=False,
                    supports_decision=True,
                    supported_efforts=eff,
                    default_effort=_pick_default_effort(eff),
                )
            ]
        return [
            DiscoveredModelInfo(
                model_id=model_id,
                display_name=f"{model_id} (Tier {tier.value})",
                supports_generative=True,
                supports_decision=False,
                supported_efforts=supported_efforts_for_model(model_id, tier, provider=provider),
                default_effort=_pick_default_effort(
                    supported_efforts_for_model(model_id, tier, provider=provider)
                ),
            )
            for tier, model_id in (
                (ModelTier.LOW, self._settings.gemini_model_low),
                (ModelTier.MID, self._settings.gemini_model_mid),
                (ModelTier.HIGH, self._settings.gemini_model_high),
            )
        ]

    async def _probe_vertex_ai(
        self, req: EndpointProbeRequest, started: float
    ) -> EndpointProbeResponse:
        endpoint = f"https://{self._settings.gcp_region}-aiplatform.googleapis.com"
        configured = bool(self._settings.gcp_project_id and self._settings.gcp_project_id != "local-dev-project")
        models = self._default_gemini_catalog(GenerativeProvider.VERTEX_AI.value)
        return EndpointProbeResponse(
            provider=GenerativeProvider.VERTEX_AI.value,
            endpoint_url=endpoint,
            reachable=self._settings.use_vertex_ai and bool(self._settings.gcp_project_id),
            configured=configured or self._settings.use_vertex_ai,
            status_code=200 if self._settings.use_vertex_ai else None,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=(
                f"Vertex AI IAM ({self._settings.gcp_project_id} · {self._settings.gcp_region}) activo."
                if self._settings.use_vertex_ai
                else "USE_VERTEX_AI está desactivado (usando AI Studio Free Tier)."
            ),
            models=models,
        )

    async def _probe_cloudflare_clef(
        self, req: EndpointProbeRequest, started: float
    ) -> EndpointProbeResponse:
        account_id = (self._settings.cloudflare_account_id or "").strip()
        token = (req.api_key_override or self._settings.cloudflare_api_token or "").strip()
        default_url = (
            f"https://api.cloudflare.com/client/v4/accounts/{account_id or '<account_id>'}/ai/models/search"
        )
        probe_url = (req.endpoint_url or default_url).strip()

        clef_efforts = supported_efforts_for_model(
            self._settings.cf_clef_model, provider=DecisionProvider.CLOUDFLARE_CLEF.value
        )
        default_models = [
            DiscoveredModelInfo(
                model_id=self._settings.cf_clef_model,
                display_name=f"{self._settings.cf_clef_model} (Workers AI System 1)",
                supports_generative=False,
                supports_decision=True,
                supported_efforts=clef_efforts,
                default_effort=_pick_default_effort(clef_efforts),
            )
        ]

        if not (account_id and token):
            return EndpointProbeResponse(
                provider=DecisionProvider.CLOUDFLARE_CLEF.value,
                endpoint_url=probe_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Faltan CLOUDFLARE_ACCOUNT_ID y CLOUDFLARE_API_TOKEN en la bóveda.",
                models=default_models,
            )

        status_code, data, err = await self._http_get_json(
            probe_url, {"Authorization": f"Bearer {token}"}
        )
        if err is not None or data is None:
            return EndpointProbeResponse(
                provider=DecisionProvider.CLOUDFLARE_CLEF.value,
                endpoint_url=probe_url,
                reachable=False,
                configured=True,
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"Error al probar Cloudflare Workers AI: {err}",
                models=default_models,
            )

        raw_results = data.get("result") if isinstance(data.get("result"), list) else []
        discovered: list[DiscoveredModelInfo] = []
        seen: set[str] = set()
        for entry in raw_results:
            if not isinstance(entry, dict):
                continue
            model_id = str(entry.get("name") or entry.get("id") or "").strip()
            if not model_id or model_id in seen:
                continue
            seen.add(model_id)
            eff = supported_efforts_for_model(
                model_id, provider=DecisionProvider.CLOUDFLARE_CLEF.value
            )
            discovered.append(
                DiscoveredModelInfo(
                    model_id=model_id,
                    display_name=model_id,
                    supports_generative=False,
                    supports_decision=True,
                    supported_efforts=eff,
                    default_effort=_pick_default_effort(eff),
                )
            )
        if self._settings.cf_clef_model not in seen:
            discovered = [*default_models, *discovered]

        return EndpointProbeResponse(
            provider=DecisionProvider.CLOUDFLARE_CLEF.value,
            endpoint_url=probe_url,
            reachable=True,
            configured=True,
            status_code=status_code or 200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Cloudflare Workers AI conectado · {len(discovered)} modelo(s).",
            models=discovered,
        )

    async def _probe_jev_api(
        self, req: EndpointProbeRequest, started: float
    ) -> EndpointProbeResponse:
        jev_url = (req.endpoint_url or self._settings.jev_api_url or "").strip()
        if not _is_valid_http_url(jev_url):
            return EndpointProbeResponse(
                provider=DecisionProvider.JEV_API.value,
                endpoint_url=jev_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="URL de Jev API inválida.",
                models=[],
            )
        token = (req.api_key_override or self._settings.jev_api_key or "").strip()
        jev_eff = supported_efforts_for_model(
            self._settings.jev_default_model, provider=DecisionProvider.JEV_API.value
        )
        default_models = [
            DiscoveredModelInfo(
                model_id=self._settings.jev_default_model,
                display_name=f"{self._settings.jev_default_model} (Jev System 1)",
                supports_generative=False,
                supports_decision=True,
                supported_efforts=jev_eff,
                default_effort=_pick_default_effort(jev_eff),
            )
        ]
        if not token:
            return EndpointProbeResponse(
                provider=DecisionProvider.JEV_API.value,
                endpoint_url=jev_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Falta JEV_API_KEY en la bóveda.",
                models=default_models,
            )

        models_url = _derive_jev_models_url(jev_url)
        status_code, data, err = await self._http_get_json(
            models_url, {"Authorization": f"Bearer {token}"}
        )
        if err is not None or data is None:
            return EndpointProbeResponse(
                provider=DecisionProvider.JEV_API.value,
                endpoint_url=jev_url,
                reachable=False,
                configured=True,
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"No se pudo conectar con Jev ({models_url}): {err}",
                models=default_models,
            )

        raw_list = data.get("data") or data.get("models") or []
        discovered: list[DiscoveredModelInfo] = []
        if isinstance(raw_list, list):
            for entry in raw_list:
                model_id = (
                    str(entry.get("id") or entry.get("name") or "").strip()
                    if isinstance(entry, dict)
                    else str(entry).strip()
                )
                if not model_id:
                    continue
                eff = supported_efforts_for_model(
                    model_id, provider=DecisionProvider.JEV_API.value
                )
                discovered.append(
                    DiscoveredModelInfo(
                        model_id=model_id,
                        display_name=model_id,
                        supports_generative=False,
                        supports_decision=True,
                        supported_efforts=eff,
                        default_effort=_pick_default_effort(eff),
                    )
                )

        return EndpointProbeResponse(
            provider=DecisionProvider.JEV_API.value,
            endpoint_url=jev_url,
            reachable=True,
            configured=True,
            status_code=status_code or 200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Jev Decision API conectado ({len(discovered or default_models)} modelo(s)).",
            models=discovered or default_models,
        )

    async def _http_get_json(
        self, url: str, headers: dict[str, str]
    ) -> tuple[int | None, dict[str, Any] | None, str | None]:
        try:
            if self._http_client is not None:
                resp = await self._http_client.get(
                    url, headers=headers, timeout=self._settings.request_timeout_seconds
                )
            else:
                try:
                    async with httpx.AsyncClient(
                        timeout=self._settings.request_timeout_seconds
                    ) as client:
                        resp = await client.get(url, headers=headers)
                except httpx.InvalidURL:
                    async with httpx.AsyncClient(
                        timeout=self._settings.request_timeout_seconds,
                        trust_env=False,
                    ) as client:
                        resp = await client.get(url, headers=headers)
            if resp.status_code >= 400:
                return resp.status_code, None, f"HTTP {resp.status_code}: {resp.text[:180]}"
            decoded = resp.json()
            if isinstance(decoded, dict):
                return resp.status_code, decoded, None
            return resp.status_code, {"data": decoded}, None
        except Exception as exc:
            return None, None, str(exc)
