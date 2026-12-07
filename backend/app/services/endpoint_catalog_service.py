"""Endpoint probing, connectivity verification, and per-endpoint model/effort discovery."""

from __future__ import annotations

import logging
import time
from typing import TYPE_CHECKING, Any
from urllib.parse import urlparse

import httpx

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.core.retry import execute_with_retry
from app.gateways.decision_gateway import DecisionGateway, _is_native_ollama_decision_model
from app.gateways.generative_gateway import (
    GenerativeGateway,
    _format_httpx_error,
    _normalize_ollama_base_url,
)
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
    ReasoningEffort,
    SecretProviderKey,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    supported_efforts_for_model,
)

if TYPE_CHECKING:
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )

_DEFAULT_HTTPX_ASYNC_CLIENT = httpx.AsyncClient
logger = logging.getLogger(__name__)


def _unpack_synth_result(raw: tuple[Any, ...]) -> tuple[str, int, int]:
    return str(raw[0]), int(raw[1]), int(raw[2])


def _derive_openai_models_url(endpoint_url: str) -> str:
    cleaned = endpoint_url.strip().rstrip("/")
    for suffix in ("/chat/completions", "/completions", "/responses", "/messages"):
        if cleaned.endswith(suffix):
            return cleaned[: -len(suffix)] + "/models"
    if cleaned.endswith("/models"):
        return cleaned
    if cleaned.endswith("/v1"):
        return f"{cleaned}/models"
    return f"{cleaned}/v1/models"


def _derive_jev_models_url(jev_api_url: str) -> str:
    cleaned = jev_api_url.strip().rstrip("/")
    if cleaned.endswith("/decide"):
        return cleaned[: -len("/decide")] + "/models"
    return f"{cleaned}/models"


def _is_valid_http_url(url: str) -> bool:
    parsed = urlparse(url.strip())
    return parsed.scheme in {"http", "https"} and bool(parsed.netloc)


def _pick_default_effort(efforts: list[ReasoningEffort]) -> ReasoningEffort | None:
    if not efforts:
        return None
    if ReasoningEffort.MEDIUM in efforts:
        return ReasoningEffort.MEDIUM
    if ReasoningEffort.LOW in efforts:
        return ReasoningEffort.LOW
    return efforts[0]


def _resolve_smoke_effort(
    requested: ReasoningEffort | None,
    model_name: str,
    provider: str,
) -> ReasoningEffort | None:
    allowed = supported_efforts_for_model(model_name, provider=provider)
    if not allowed:
        return None
    if requested is not None and requested in allowed:
        return requested
    return _pick_default_effort(allowed)


class EndpointCatalogService:
    """Probes AI endpoints and discovers available models + supported reasoning efforts."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
        vault_service: SecretVaultService | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._vault_service = vault_service

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    def _secret(self, key: SecretProviderKey) -> str | None:
        if self._vault_service is not None:
            return self._vault_service.get_secret_value(key)
        return getattr(self._settings, key.value, None)

    async def probe_endpoint(self, req: EndpointProbeRequest) -> EndpointProbeResponse:
        """Probe connectivity, discover models, and optionally run a quick smoke test."""
        conn: ResolvedConnectionCredentials | None = None
        if req.connection_id and self._vault_service is not None:
            conn = self._vault_service.resolve_connection(req.connection_id)

        provider = (req.provider or (conn.provider if conn else "")).strip().lower()
        started = time.perf_counter()

        if provider == DecisionProvider.CALIBRATED_FALLBACK.value:
            return self._probe_calibrated_fallback(req, started)
        if provider == GenerativeProvider.OLLAMA_LOCAL.value:
            return await self._probe_ollama(req, conn, started)
        if provider == GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value:
            return await self._probe_byok_openai(req, conn, started)
        if provider in {
            GenerativeProvider.GEMINI_AI_STUDIO.value,
            DecisionProvider.GEMINI_DECISIONS.value,
        }:
            return await self._probe_gemini_api(req, conn, provider, started)
        if provider == GenerativeProvider.VERTEX_AI.value:
            return await self._probe_vertex_ai(req, conn, started)
        if provider == DecisionProvider.CLOUDFLARE_CLEF.value:
            return await self._probe_cloudflare_clef(req, conn, started)
        if provider == DecisionProvider.JEV_API.value:
            return await self._probe_jev_api(req, conn, started)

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
                    display_name="Heurístico Calibrado (Local · 0 Tokens)",
                    supports_generative=False,
                    supports_decision=True,
                    supported_efforts=efforts,
                    default_effort=_pick_default_effort(efforts),
                )
            ],
        )

    async def _probe_ollama(
        self,
        req: EndpointProbeRequest,
        conn: ResolvedConnectionCredentials | None,
        started: float,
    ) -> EndpointProbeResponse:
        base_url = _normalize_ollama_base_url(
            req.endpoint_url or (conn.endpoint_url if conn else None) or ""
        )
        if not _is_valid_http_url(base_url):
            return EndpointProbeResponse(
                provider=GenerativeProvider.OLLAMA_LOCAL.value,
                endpoint_url=base_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Introduce una URL válida de Ollama (ej. https://ollama.tu-dominio.com).",
                models=[],
            )

        tags_url = f"{base_url}/api/tags"
        status_code, data, err = await self._http_get_json(tags_url, {})
        if err is not None or data is None:
            logger.warning(
                "Endpoint probe failed (%s): status=%s err=%s",
                GenerativeProvider.OLLAMA_LOCAL.value,
                status_code,
                err,
            )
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
        native_decision_models: set[str] = set()
        for entry in raw_models:
            if not isinstance(entry, dict):
                continue
            model_id = str(entry.get("name") or entry.get("model") or "").strip()
            if not model_id:
                continue
            details = entry.get("details") if isinstance(entry.get("details"), dict) else {}
            param_size = details.get("parameter_size")
            family = str(details.get("family") or "").strip().lower()
            families = [
                str(f).strip().lower()
                for f in (details.get("families") or [])
                if f
            ]
            capabilities = [
                str(c).strip().lower()
                for c in (entry.get("capabilities") or [])
                if c
            ]
            is_native_decision = (
                ("decision" in capabilities and "completion" not in capabilities)
                or family in {"clef", "nimble", "tev1", "systemone"}
                or any(f in {"clef", "nimble", "tev1", "systemone"} for f in families)
                or _is_native_ollama_decision_model(model_id)
            )
            if is_native_decision:
                native_decision_models.add(model_id)
            efforts = supported_efforts_for_model(
                model_id, provider=GenerativeProvider.OLLAMA_LOCAL.value
            )
            models.append(
                DiscoveredModelInfo(
                    model_id=model_id,
                    display_name=f"{model_id} ({param_size})" if param_size else model_id,
                    supports_generative=not is_native_decision,
                    supports_decision=True,
                    supported_efforts=efforts,
                    default_effort=_pick_default_effort(efforts),
                    parameter_size=str(param_size) if param_size else None,
                )
            )

        smoke_output: str | None = None
        if req.test_prompt and req.test_prompt.strip():
            chosen_model = (
                (req.model_name or "").strip()
                or (conn.model_name if conn else "").strip()
                or (models[0].model_id if models else "")
            )
            if not chosen_model:
                smoke_output = "Selecciona o introduce un modelo de Ollama para probar inferencia."
            else:
                gen_settings = self._settings.model_copy(update={"ollama_base_url": base_url})
                if (
                    chosen_model in native_decision_models
                    or _is_native_ollama_decision_model(chosen_model)
                ):
                    smoke_output = await self._run_ollama_decision_smoke(
                        gen_settings, chosen_model, req.test_prompt.strip()
                    )
                else:
                    chosen_effort = _resolve_smoke_effort(
                        req.reasoning_effort,
                        chosen_model,
                        GenerativeProvider.OLLAMA_LOCAL.value,
                    )
                    gw = GenerativeGateway(gen_settings, http_client=self._http_client)
                    if self._shared_http_client is not None:
                        gw.set_shared_http_client(self._shared_http_client)
                    try:
                        text, in_tok, out_tok = _unpack_synth_result(
                            await gw.synthesize(
                                GenerativeSynthesisRequest(
                                    plane=InferencePlane.CONTROL_PLANE,
                                    provider=GenerativeProvider.OLLAMA_LOCAL,
                                    model_name=chosen_model,
                                    reasoning_effort=chosen_effort,
                                    prompt=req.test_prompt.strip(),
                                    max_output_tokens=256,
                                    use_cache=False,
                                ),
                                GenerativeProvider.OLLAMA_LOCAL,
                                chosen_model,
                            )
                        )
                        smoke_output = f"[{chosen_model}] {text.strip()} (in={in_tok}, out={out_tok})"
                    except ProviderExecutionError as smoke_exc:
                        if "does not support generate" in str(smoke_exc).lower():
                            smoke_output = await self._run_ollama_decision_smoke(
                                gen_settings, chosen_model, req.test_prompt.strip()
                            )
                        else:
                            logger.warning(
                                "Endpoint smoke test failed (%s / %s): %s",
                                GenerativeProvider.OLLAMA_LOCAL.value,
                                chosen_model,
                                smoke_exc,
                            )
                            smoke_output = f"Smoke test error: {smoke_exc}"
                    except Exception as smoke_exc:
                        logger.exception(
                            "Unexpected smoke test failure (%s / %s): %s",
                            GenerativeProvider.OLLAMA_LOCAL.value,
                            chosen_model,
                            smoke_exc,
                        )
                        smoke_output = f"Smoke test error: {type(smoke_exc).__name__}"

        return EndpointProbeResponse(
            provider=GenerativeProvider.OLLAMA_LOCAL.value,
            endpoint_url=base_url,
            reachable=True,
            configured=True,
            status_code=status_code or 200,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=f"Ollama accesible · {len(models)} modelo(s) detectado(s).",
            smoke_test_output=smoke_output,
            models=models,
        )

    async def _run_ollama_decision_smoke(
        self,
        settings: Settings,
        model_name: str,
        prompt_text: str,
    ) -> str:
        """Run a System 1 smoke check against native Ollama decision models (e.g., clef-flash)."""
        dec_gw = DecisionGateway(settings, http_client=self._http_client)
        try:
            answers, in_tok = await dec_gw.evaluate(
                DecisionEvaluationRequest(
                    plane=InferencePlane.CONTROL_PLANE,
                    provider=DecisionProvider.OLLAMA_LOCAL,
                    model_name=model_name,
                    input_text=prompt_text,
                    questions=[
                        DecisionQuestionSpec(
                            question_id="smoke_probe",
                            type=DecisionQuestionType.SCORE,
                            instructions="Evaluate clarity and technical quality.",
                            score_criteria=[
                                "Weak / vague",
                                "Balanced specification",
                                "Strong / production ready",
                            ],
                        )
                    ],
                    fallback_providers=[],
                    use_cache=False,
                ),
                DecisionProvider.OLLAMA_LOCAL,
                model_name,
            )
            res = answers["smoke_probe"]
            return (
                f"[{model_name}] system1 -> semaphore={res.semaphore.value}, "
                f"score={res.normalized_score:.2f} (in={in_tok}, out=0)"
            )
        except ProviderExecutionError as exc:
            return f"Smoke test error: {exc}"

    async def _probe_byok_openai(
        self,
        req: EndpointProbeRequest,
        conn: ResolvedConnectionCredentials | None,
        started: float,
    ) -> EndpointProbeResponse:
        endpoint_url = (
            req.endpoint_url
            or (conn.endpoint_url if conn else None)
            or ""
        ).strip()
        if not _is_valid_http_url(endpoint_url):
            return EndpointProbeResponse(
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                endpoint_url=endpoint_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Introduce la URL del endpoint OpenAI-Compatible (https://...).",
                models=[],
            )

        effective_key = (
            req.api_key_override
            or (conn.api_key if conn else None)
            or ""
        ).strip()
        models_url = _derive_openai_models_url(endpoint_url)
        headers = {"Authorization": f"Bearer {effective_key}"} if effective_key else {}

        status_code, data, err = await self._http_get_json(models_url, headers)
        if err is not None or data is None:
            logger.warning(
                "Endpoint probe failed (%s): status=%s err=%s",
                GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                status_code,
                err,
            )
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
            chosen_model = (
                (req.model_name or "").strip()
                or (conn.model_name if conn else "").strip()
                or (models[0].model_id if models else "")
            )
            if not effective_key:
                smoke_output = "Introduce la API Key para ejecutar el smoke test."
            elif not chosen_model:
                smoke_output = "Selecciona o introduce un modelo para ejecutar el smoke test."
            else:
                chosen_effort = _resolve_smoke_effort(
                    req.reasoning_effort,
                    chosen_model,
                    GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                )
                temp_settings = self._settings.model_copy(
                    update={"byok_openai_base_url": endpoint_url, "byok_api_key": effective_key}
                )
                gw = GenerativeGateway(temp_settings, http_client=self._http_client)
                if self._shared_http_client is not None:
                    gw.set_shared_http_client(self._shared_http_client)
                try:
                    text, in_tok, out_tok = _unpack_synth_result(
                        await gw.synthesize(
                            GenerativeSynthesisRequest(
                                plane=InferencePlane.CONTROL_PLANE,
                                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                                model_name=chosen_model,
                                reasoning_effort=chosen_effort,
                                prompt=req.test_prompt.strip(),
                                max_output_tokens=256,
                                use_cache=False,
                            ),
                            GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                            chosen_model,
                        )
                    )
                    smoke_output = f"[{chosen_model}] {text.strip()} (in={in_tok}, out={out_tok})"
                except ProviderExecutionError as smoke_exc:
                    logger.warning(
                        "Endpoint smoke test failed (%s / %s): %s",
                        GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                        chosen_model,
                        smoke_exc,
                    )
                    smoke_output = f"Smoke test error: {smoke_exc}"
                except Exception as smoke_exc:
                    logger.exception(
                        "Unexpected smoke test failure (%s / %s): %s",
                        GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                        chosen_model,
                        smoke_exc,
                    )
                    smoke_output = f"Smoke test error: {type(smoke_exc).__name__}"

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
        self,
        req: EndpointProbeRequest,
        conn: ResolvedConnectionCredentials | None,
        provider: str,
        started: float,
    ) -> EndpointProbeResponse:
        effective_key = (
            req.api_key_override
            or (conn.api_key if conn else None)
            or self._secret(SecretProviderKey.GEMINI_API_KEY)
            or ""
        ).strip()
        base_models_url = (
            req.endpoint_url
            or (conn.endpoint_url if conn else None)
            or "https://generativelanguage.googleapis.com/v1beta/models"
        ).strip()
        if not effective_key:
            return EndpointProbeResponse(
                provider=provider,
                endpoint_url=base_models_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Introduce una Google Gemini API Key para consultar modelos disponibles.",
                models=[],
            )

        sep = "&" if "?" in base_models_url else "?"
        probe_url = f"{base_models_url}{sep}key={effective_key}"
        status_code, data, err = await self._http_get_json(probe_url, {})
        if err is not None or data is None:
            logger.warning(
                "Endpoint probe failed (%s): status=%s err=%s",
                provider,
                status_code,
                err,
            )
            return EndpointProbeResponse(
                provider=provider,
                endpoint_url=base_models_url,
                reachable=False,
                configured=True,
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"Error al probar Gemini API: {err}",
                models=[],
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

        if is_decision_provider and not models:
            models.append(
                DiscoveredModelInfo(
                    model_id=self._settings.gemini_decision_model,
                    display_name=(
                        f"{self._settings.gemini_decision_model} "
                        "(Gemini Decisions API · 0 Output Tokens)"
                    ),
                    supports_generative=False,
                    supports_decision=True,
                    supported_efforts=[],
                    default_effort=None,
                )
            )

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

    async def _probe_vertex_ai(
        self,
        req: EndpointProbeRequest,
        conn: ResolvedConnectionCredentials | None,
        started: float,
    ) -> EndpointProbeResponse:
        project_id = (
            (conn.gcp_project_id if conn else None)
            or self._settings.gcp_project_id
            or ""
        ).strip()
        region = (
            (conn.gcp_region if conn else None)
            or self._settings.gcp_region
            or "us-central1"
        ).strip()
        endpoint = f"https://{region}-aiplatform.googleapis.com"
        configured = bool(project_id and project_id != "local-dev-project")

        smoke_output: str | None = None
        chosen_model = (
            (req.model_name or "").strip()
            or (conn.model_name if conn else "").strip()
        )
        if req.test_prompt and req.test_prompt.strip():
            if not configured:
                smoke_output = "Falta GCP_PROJECT_ID válido para probar Vertex AI IAM."
            elif not chosen_model:
                smoke_output = "Introduce el ID de modelo de Vertex AI (ej. gemini-2.5-flash) para probar inferencia."
            else:
                temp_settings = self._settings.model_copy(
                    update={"gcp_project_id": project_id, "gcp_region": region}
                )
                gw = GenerativeGateway(temp_settings, http_client=self._http_client)
                if self._shared_http_client is not None:
                    gw.set_shared_http_client(self._shared_http_client)
                chosen_effort = _resolve_smoke_effort(
                    req.reasoning_effort,
                    chosen_model,
                    GenerativeProvider.VERTEX_AI.value,
                )
                try:
                    text, in_tok, out_tok = _unpack_synth_result(
                        await gw.synthesize(
                            GenerativeSynthesisRequest(
                                plane=InferencePlane.CONTROL_PLANE,
                                provider=GenerativeProvider.VERTEX_AI,
                                model_name=chosen_model,
                                reasoning_effort=chosen_effort,
                                prompt=req.test_prompt.strip(),
                                max_output_tokens=256,
                                use_cache=False,
                            ),
                            GenerativeProvider.VERTEX_AI,
                            chosen_model,
                        )
                    )
                    smoke_output = f"[{chosen_model}] {text.strip()} (in={in_tok}, out={out_tok})"
                except ProviderExecutionError as smoke_exc:
                    logger.warning(
                        "Endpoint smoke test failed (%s / %s): %s",
                        GenerativeProvider.VERTEX_AI.value,
                        chosen_model,
                        smoke_exc,
                    )
                    smoke_output = f"Smoke test error: {smoke_exc}"
                except Exception as smoke_exc:
                    logger.exception(
                        "Unexpected smoke test failure (%s / %s): %s",
                        GenerativeProvider.VERTEX_AI.value,
                        chosen_model,
                        smoke_exc,
                    )
                    smoke_output = f"Smoke test error: {type(smoke_exc).__name__}"

        return EndpointProbeResponse(
            provider=GenerativeProvider.VERTEX_AI.value,
            endpoint_url=endpoint,
            reachable=configured,
            configured=configured,
            status_code=200 if configured else None,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
            message=(
                f"Vertex AI IAM listo ({project_id} · {region}). Introduce el ID de modelo manualmente."
                if configured
                else "Falta GCP_PROJECT_ID válido para usar Vertex AI IAM Keyless."
            ),
            smoke_test_output=smoke_output,
            models=[],
        )

    async def _probe_cloudflare_clef(
        self,
        req: EndpointProbeRequest,
        conn: ResolvedConnectionCredentials | None,
        started: float,
    ) -> EndpointProbeResponse:
        account_id = (
            req.cloudflare_account_id
            or (conn.cloudflare_account_id if conn else None)
            or self._secret(SecretProviderKey.CLOUDFLARE_ACCOUNT_ID)
            or ""
        ).strip()
        token = (
            req.api_key_override
            or (conn.api_key if conn else None)
            or self._secret(SecretProviderKey.CLOUDFLARE_API_TOKEN)
            or ""
        ).strip()
        default_url = (
            f"https://api.cloudflare.com/client/v4/accounts/{account_id or '<account_id>'}/ai/models/search"
        )
        probe_url = (req.endpoint_url or default_url).strip()

        if not (account_id and token):
            return EndpointProbeResponse(
                provider=DecisionProvider.CLOUDFLARE_CLEF.value,
                endpoint_url=probe_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Introduce Cloudflare Account ID y Cloudflare API Token en esta conexión Clef.",
                models=[],
            )

        status_code, data, err = await self._http_get_json(
            probe_url, {"Authorization": f"Bearer {token}"}
        )
        if err is not None or data is None:
            logger.warning(
                "Endpoint probe failed (%s): status=%s err=%s",
                DecisionProvider.CLOUDFLARE_CLEF.value,
                status_code,
                err,
            )
            return EndpointProbeResponse(
                provider=DecisionProvider.CLOUDFLARE_CLEF.value,
                endpoint_url=probe_url,
                reachable=False,
                configured=True,
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"Error al probar Cloudflare Workers AI (Clef): {err}",
                models=[],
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
        self,
        req: EndpointProbeRequest,
        conn: ResolvedConnectionCredentials | None,
        started: float,
    ) -> EndpointProbeResponse:
        jev_url = (
            req.endpoint_url
            or (conn.endpoint_url if conn else None)
            or ""
        ).strip()
        if not _is_valid_http_url(jev_url):
            return EndpointProbeResponse(
                provider=DecisionProvider.JEV_API.value,
                endpoint_url=jev_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Introduce una URL válida para Jev Decision API.",
                models=[],
            )
        token = (
            req.api_key_override
            or (conn.api_key if conn else None)
            or self._secret(SecretProviderKey.JEV_API_KEY)
            or ""
        ).strip()
        if not token:
            return EndpointProbeResponse(
                provider=DecisionProvider.JEV_API.value,
                endpoint_url=jev_url,
                reachable=False,
                configured=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message="Introduce JEV_API_KEY para probar el endpoint.",
                models=[],
            )

        models_url = _derive_jev_models_url(jev_url)
        status_code, data, err = await self._http_get_json(
            models_url, {"Authorization": f"Bearer {token}"}
        )
        if err is not None or data is None:
            logger.warning(
                "Endpoint probe failed (%s): status=%s err=%s",
                DecisionProvider.JEV_API.value,
                status_code,
                err,
            )
            return EndpointProbeResponse(
                provider=DecisionProvider.JEV_API.value,
                endpoint_url=jev_url,
                reachable=False,
                configured=True,
                status_code=status_code,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 2),
                message=f"No se pudo conectar con Jev ({models_url}): {err}",
                models=[],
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
            message=f"Jev Decision API conectado ({len(discovered)} modelo(s)).",
            models=discovered,
        )

    async def _http_get_json(
        self, url: str, headers: dict[str, str]
    ) -> tuple[int | None, dict[str, Any] | None, str | None]:
        req_headers = {
            "User-Agent": "AWB-ControlPlane/1.0",
            "Accept": "application/json",
            **headers,
        }
        client_timeout = httpx.Timeout(self._settings.request_timeout_seconds, connect=15.0)
        try:
            active_client = self._http_client or (
                self._shared_http_client
                if httpx.AsyncClient is _DEFAULT_HTTPX_ASYNC_CLIENT
                else None
            )
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.get(
                        url, headers=req_headers, timeout=self._settings.request_timeout_seconds
                    )
                )
            else:
                try:
                    async with httpx.AsyncClient(timeout=client_timeout) as client:
                        resp = await execute_with_retry(
                            lambda: client.get(url, headers=req_headers)
                        )
                except httpx.InvalidURL:
                    async with httpx.AsyncClient(
                        timeout=client_timeout,
                        trust_env=False,
                    ) as client:
                        resp = await execute_with_retry(
                            lambda: client.get(url, headers=req_headers)
                        )
            if resp.status_code >= 400:
                return resp.status_code, None, f"HTTP {resp.status_code}: {resp.text[:180]}"
            decoded = resp.json()
            if isinstance(decoded, dict):
                return resp.status_code, decoded, None
            return resp.status_code, {"data": decoded}, None
        except Exception as exc:
            return None, None, _format_httpx_error(
                exc, url, self._settings.request_timeout_seconds
            )
