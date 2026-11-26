"""System 2 Generative & Embedding Gateway: google-genai (AI Studio / Vertex), Ollama, and BYOK."""

from __future__ import annotations

import base64
import binascii
import hashlib
import ipaddress
import logging
import math
from collections import OrderedDict
from typing import TYPE_CHECKING, Any
from urllib.parse import urlparse

import httpx
from google import genai
from google.genai import types as genai_types

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.core.retry import execute_with_retry
from app.schemas.common import (
    GenerativeProvider,
    InferencePlane,
    ModelTier,
    ReasoningEffort,
    SecretProviderKey,
)
from app.schemas.inference import (
    EmbeddingRequest,
    GenerativeSynthesisRequest,
    MultimodalAttachment,
    supported_efforts_for_model,
)

logger = logging.getLogger(__name__)
_DEFAULT_HTTPX_ASYNC_CLIENT = httpx.AsyncClient

_MAX_IMAGE_BYTES = 4 * 1024 * 1024
_MAX_MULTIMODAL_IMAGES = 6


def _is_safe_public_image_url(raw_url: str, *, gcs_emulator_host: str | None = None) -> bool:
    try:
        parsed = urlparse(raw_url.strip())
    except ValueError:
        return False
    scheme = parsed.scheme.lower()
    host = (parsed.hostname or "").strip().lower()
    if not host:
        return False
    if gcs_emulator_host and raw_url.strip().startswith(("http://", "https://")):
        emu_host = urlparse(
            gcs_emulator_host
            if gcs_emulator_host.startswith(("http://", "https://"))
            else f"http://{gcs_emulator_host}"
        ).hostname
        if emu_host and host == emu_host.lower():
            return True
    if scheme != "https":
        return False
    if host in {"localhost", "metadata.google.internal"} or host.endswith(
        (".local", ".internal")
    ):
        return False
    try:
        ip_obj = ipaddress.ip_address(host)
        if (
            ip_obj.is_private
            or ip_obj.is_loopback
            or ip_obj.is_link_local
            or ip_obj.is_reserved
            or ip_obj.is_multicast
        ):
            return False
    except ValueError:
        pass
    return True


async def resolve_image_attachments(
    attachments: list[MultimodalAttachment],
    *,
    http_client: httpx.AsyncClient | None = None,
    gcs_emulator_host: str | None = None,
) -> list[tuple[bytes, str]]:
    """Decode inline base64 or safely fetch public HTTPS image attachments (max 6, 4 MB each)."""
    loaded: list[tuple[bytes, str]] = []
    for att in attachments:
        if len(loaded) >= _MAX_MULTIMODAL_IMAGES:
            break
        mime = (att.mime_type or "").strip().lower()
        if not mime.startswith("image/"):
            continue
        if att.inline_base64:
            raw_b64 = att.inline_base64.split(",", 1)[-1].strip()
            try:
                decoded = base64.b64decode(raw_b64, validate=True)
            except (binascii.Error, ValueError):
                continue
            if 0 < len(decoded) <= _MAX_IMAGE_BYTES:
                loaded.append((decoded, mime))
            continue
        if att.cdn_url and _is_safe_public_image_url(
            att.cdn_url, gcs_emulator_host=gcs_emulator_host
        ):
            try:
                active_client = http_client
                if active_client is not None:
                    resp = await execute_with_retry(
                        lambda c=active_client, url=att.cdn_url: c.get(url, timeout=10.0)
                    )
                else:
                    async with httpx.AsyncClient(timeout=10.0, trust_env=False) as client:
                        resp = await execute_with_retry(
                            lambda url=att.cdn_url: client.get(url)
                        )
                if resp.status_code < 400 and 0 < len(resp.content) <= _MAX_IMAGE_BYTES:
                    resp_mime = (
                        resp.headers.get("content-type", "").split(";", 1)[0].strip().lower()
                    )
                    loaded.append((resp.content, resp_mime if resp_mime.startswith("image/") else mime))
            except httpx.HTTPError:
                continue
    return loaded

if TYPE_CHECKING:
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )


def _deterministic_unit_embedding(text: str, dimensions: int = 768) -> list[float]:
    """Generate deterministic unit-norm embedding vector for offline/dev fallback."""
    seed = hashlib.sha256(text.encode("utf-8")).digest()
    values: list[float] = []
    counter = 0
    while len(values) < dimensions:
        chunk = hashlib.sha256(seed + counter.to_bytes(4, "big")).digest()
        for i in range(0, len(chunk), 2):
            if len(values) >= dimensions:
                break
            raw_int = int.from_bytes(chunk[i : i + 2], "big", signed=False)
            values.append((raw_int / 32767.5) - 1.0)
        counter += 1
    norm = math.sqrt(sum(v * v for v in values)) or 1.0
    return [round(v / norm, 6) for v in values]


def _normalize_ollama_base_url(raw_url: str) -> str:
    cleaned = raw_url.strip().rstrip("/")
    for suffix in (
        "/api/generate",
        "/api/chat",
        "/api/tags",
        "/api/embeddings",
        "/api/embed",
        "/api",
        "/v1/systemone",
        "/v1",
    ):
        if cleaned.lower().endswith(suffix):
            return cleaned[: -len(suffix)].rstrip("/")
    return cleaned


def _format_httpx_error(exc: Exception, url: str, timeout_s: float) -> str:
    if isinstance(exc, httpx.TimeoutException):
        logger.warning(
            "Upstream provider HTTP timeout (%s) after %.0fs waiting for %s",
            type(exc).__name__,
            timeout_s,
            url,
        )
        return f"{type(exc).__name__} after {timeout_s:.0f}s"
    if isinstance(exc, httpx.HTTPStatusError):
        body = exc.response.text[:240].strip()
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


def _resolve_openai_chat_url(raw_url: str) -> str:
    cleaned = raw_url.strip().rstrip("/")
    if cleaned.endswith(("/chat/completions", "/completions", "/responses", "/messages")):
        return cleaned
    if cleaned.endswith("/v1"):
        return f"{cleaned}/chat/completions"
    return cleaned


def _resolve_openai_embeddings_url(raw_url: str) -> str:
    cleaned = raw_url.strip().rstrip("/")
    for suffix in ("/chat/completions", "/completions", "/responses", "/messages"):
        if cleaned.endswith(suffix):
            return cleaned[: -len(suffix)] + "/embeddings"
    if cleaned.endswith("/v1"):
        return f"{cleaned}/embeddings"
    return f"{cleaned}/v1/embeddings"


class GenerativeGateway:
    """Executes System 2 text synthesis and RAG vector embeddings."""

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
        self._genai_clients: OrderedDict[tuple[bool, str, str, str, int], genai.Client] = (
            OrderedDict()
        )
        self._genai_client_cache_maxsize = 16

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    def _active_http_client(self) -> httpx.AsyncClient | None:
        if self._http_client is not None:
            return self._http_client
        if httpx.AsyncClient is _DEFAULT_HTTPX_ASYNC_CLIENT:
            return self._shared_http_client
        return None

    def _secret(self, key: SecretProviderKey) -> str | None:
        if self._vault_service is not None:
            return self._vault_service.get_secret_value(key)
        return getattr(self._settings, key.value, None)

    def resolve_default_provider(
        self,
        *,
        plane: InferencePlane,
        use_vertex_override: bool | None = None,
    ) -> GenerativeProvider:
        """Select default System 2 provider respecting USE_VERTEX_AI toggle."""
        use_vertex = (
            self._settings.use_vertex_ai
            if use_vertex_override is None
            else use_vertex_override
        )
        if use_vertex:
            return GenerativeProvider.VERTEX_AI
        if (
            plane == InferencePlane.DATA_PLANE
            and not self._secret(SecretProviderKey.GEMINI_API_KEY)
            and self._settings.ollama_base_url
        ):
            return GenerativeProvider.OLLAMA_LOCAL
        return self._settings.generative_default_provider

    def default_model_for(
        self,
        provider: GenerativeProvider,
        plane: InferencePlane,
        model_tier: ModelTier = ModelTier.LOW,
    ) -> str:
        """Select model by provider and generic ModelTier (low/mid/high)."""
        if provider in {
            GenerativeProvider.GEMINI_AI_STUDIO,
            GenerativeProvider.VERTEX_AI,
        }:
            return self._settings.resolve_gemini_model(model_tier)
        if provider == GenerativeProvider.OLLAMA_LOCAL:
            return self._settings.ollama_default_model
        return self._settings.byok_openai_model

    def is_configured(self, provider: GenerativeProvider) -> bool:
        """Report whether credentials/endpoints exist for a System 2 provider."""
        if provider == GenerativeProvider.GEMINI_AI_STUDIO:
            return bool(self._secret(SecretProviderKey.GEMINI_API_KEY))
        if provider == GenerativeProvider.VERTEX_AI:
            return bool(self._settings.use_vertex_ai and self._settings.gcp_project_id)
        if provider == GenerativeProvider.OLLAMA_LOCAL:
            return bool(self._settings.ollama_base_url)
        return True

    async def synthesize(
        self,
        request: GenerativeSynthesisRequest,
        provider: GenerativeProvider,
        model_name: str,
        *,
        connection: ResolvedConnectionCredentials | None = None,
    ) -> tuple[str, int, int]:
        """Generate open-ended text or RAG synthesis.

        Returns (output_text, input_tokens, output_tokens).
        """
        full_prompt = self._compose_prompt(request)
        resolved_images = (
            await resolve_image_attachments(
                request.multimodal_refs,
                http_client=self._active_http_client(),
                gcs_emulator_host=self._settings.gcs_emulator_host,
            )
            if request.multimodal_refs
            else []
        )
        if provider == GenerativeProvider.GEMINI_AI_STUDIO:
            return await self._synthesize_google_genai(
                full_prompt,
                model_name=model_name,
                use_vertex_ai=False,
                plane=request.plane,
                system_instruction=request.system_instruction,
                temperature=request.temperature,
                max_output_tokens=request.max_output_tokens,
                reasoning_effort=request.reasoning_effort,
                response_mime_type=request.response_mime_type,
                api_key=(
                    request.byok_api_key
                    or (connection.api_key if connection else None)
                    or self._secret(SecretProviderKey.GEMINI_API_KEY)
                ),
                multimodal_images=resolved_images,
            )
        if provider == GenerativeProvider.VERTEX_AI:
            return await self._synthesize_google_genai(
                full_prompt,
                model_name=model_name,
                use_vertex_ai=True,
                plane=request.plane,
                system_instruction=request.system_instruction,
                temperature=request.temperature,
                max_output_tokens=request.max_output_tokens,
                reasoning_effort=request.reasoning_effort,
                response_mime_type=request.response_mime_type,
                api_key=None,
                gcp_project_id=connection.gcp_project_id if connection else None,
                gcp_region=connection.gcp_region if connection else None,
                multimodal_images=resolved_images,
            )
        if provider == GenerativeProvider.OLLAMA_LOCAL:
            return await self._synthesize_ollama(
                full_prompt,
                model_name=model_name,
                system_instruction=request.system_instruction,
                temperature=request.temperature,
                max_output_tokens=request.max_output_tokens,
                reasoning_effort=request.reasoning_effort,
                response_mime_type=request.response_mime_type,
                base_url=connection.endpoint_url if connection else None,
                multimodal_images=resolved_images,
            )
        return await self._synthesize_byok_openai(
            full_prompt,
            model_name=model_name,
            system_instruction=request.system_instruction,
            temperature=request.temperature,
            max_output_tokens=request.max_output_tokens,
            reasoning_effort=request.reasoning_effort,
            response_mime_type=request.response_mime_type,
            byok_api_key=request.byok_api_key or (connection.api_key if connection else None),
            base_url=connection.endpoint_url if connection else None,
            multimodal_images=resolved_images,
        )

    async def embed_texts(
        self, request: EmbeddingRequest
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        """Generate dense embedding vectors via connection credentials, Gemini, Ollama, or deterministic fallback."""
        conn: ResolvedConnectionCredentials | None = None
        if request.connection_id and self._vault_service is not None:
            conn = self._vault_service.resolve_connection(request.connection_id)

        if conn is not None:
            provider = GenerativeProvider(conn.provider)
            if provider in {
                GenerativeProvider.GEMINI_AI_STUDIO,
                GenerativeProvider.VERTEX_AI,
            }:
                model_name = request.model_name or self._settings.gemini_embedding_model
                try:
                    client = self._build_genai_client(
                        use_vertex_ai=(provider == GenerativeProvider.VERTEX_AI),
                        api_key=conn.api_key,
                        gcp_project_id=conn.gcp_project_id,
                        gcp_region=conn.gcp_region,
                    )
                    result = await client.aio.models.embed_content(
                        model=model_name,
                        contents=request.texts,
                    )
                    vectors = [list(e.values) for e in (result.embeddings or [])]
                    if len(vectors) == len(request.texts):
                        return provider, model_name, vectors
                except Exception as exc:
                    logger.warning(
                        "Embedding call failed on %s: %s",
                        provider.value,
                        exc,
                    )
                    raise ProviderExecutionError(
                        f"Embedding call failed on {provider.value} ({type(exc).__name__}).",
                        details={"provider": provider.value},
                    ) from exc
            elif provider == GenerativeProvider.OLLAMA_LOCAL:
                emb_model = request.model_name or conn.model_name
                try:
                    vecs = await self._embed_ollama(
                        request.texts,
                        model_name=emb_model,
                        base_url=conn.endpoint_url,
                    )
                    return provider, emb_model, vecs
                except ProviderExecutionError:
                    return (
                        provider,
                        emb_model,
                        [_deterministic_unit_embedding(t) for t in request.texts],
                    )
            elif provider == GenerativeProvider.BYOK_OPENAI_COMPATIBLE:
                if conn.api_key and conn.endpoint_url:
                    try:
                        vecs = await self._embed_byok_openai(
                            request.texts,
                            endpoint_url=conn.endpoint_url,
                            api_key=conn.api_key,
                            model_name=request.model_name or conn.model_name,
                        )
                        return provider, request.model_name or conn.model_name, vecs
                    except ProviderExecutionError:
                        pass
                return (
                    provider,
                    request.model_name or conn.model_name,
                    [_deterministic_unit_embedding(t) for t in request.texts],
                )

        use_vertex = (
            self._settings.use_vertex_ai
            if request.use_vertex_ai is None
            else request.use_vertex_ai
        )
        provider = request.provider or (
            GenerativeProvider.VERTEX_AI
            if use_vertex
            else GenerativeProvider.GEMINI_AI_STUDIO
        )
        model_name = request.model_name or self._settings.gemini_embedding_model

        if provider in {
            GenerativeProvider.GEMINI_AI_STUDIO,
            GenerativeProvider.VERTEX_AI,
        }:
            gemini_key = self._secret(SecretProviderKey.GEMINI_API_KEY)
            if provider == GenerativeProvider.GEMINI_AI_STUDIO and not gemini_key:
                if self._settings.ollama_base_url:
                    try:
                        vecs = await self._embed_ollama(request.texts)
                        return (
                            GenerativeProvider.OLLAMA_LOCAL,
                            self._settings.ollama_default_model,
                            vecs,
                        )
                    except ProviderExecutionError:
                        pass
                return (
                    provider,
                    model_name,
                    [_deterministic_unit_embedding(t) for t in request.texts],
                )
            try:
                client = self._build_genai_client(
                    use_vertex_ai=(provider == GenerativeProvider.VERTEX_AI),
                    api_key=gemini_key,
                )
                result = await client.aio.models.embed_content(
                    model=model_name,
                    contents=request.texts,
                )
                vectors = [list(e.values) for e in (result.embeddings or [])]
                if len(vectors) == len(request.texts):
                    return provider, model_name, vectors
            except Exception as exc:
                logger.warning(
                    "Embedding call failed on %s: %s",
                    provider.value,
                    exc,
                )
                raise ProviderExecutionError(
                    f"Embedding call failed on {provider.value} ({type(exc).__name__}).",
                    details={"provider": provider.value},
                ) from exc

        if provider == GenerativeProvider.OLLAMA_LOCAL:
            emb_model = request.model_name or self._settings.ollama_default_model
            try:
                vecs = await self._embed_ollama(request.texts, model_name=request.model_name)
                return (
                    GenerativeProvider.OLLAMA_LOCAL,
                    emb_model,
                    vecs,
                )
            except ProviderExecutionError:
                return (
                    GenerativeProvider.OLLAMA_LOCAL,
                    emb_model,
                    [_deterministic_unit_embedding(t) for t in request.texts],
                )

        return (
            provider,
            model_name,
            [_deterministic_unit_embedding(t) for t in request.texts],
        )

    @staticmethod
    def _compose_prompt(request: GenerativeSynthesisRequest) -> str:
        if not request.rag_context:
            return request.prompt
        if "<visitor_input>" in request.prompt and "<rag_context>" in request.prompt:
            return request.prompt
        context_block = "\n\n---\n\n".join(request.rag_context)
        return (
            f"RAG Context:\n{context_block}\n\n"
            f"Target Language: {request.response_locale.value}\n\n"
            f"User Request:\n{request.prompt}"
        )

    def _build_genai_client(
        self,
        *,
        use_vertex_ai: bool,
        api_key: str | None,
        gcp_project_id: str | None = None,
        gcp_region: str | None = None,
    ) -> genai.Client:
        timeout_ms = max(1000, int(self._settings.request_timeout_seconds * 1000))
        if use_vertex_ai:
            project = gcp_project_id or self._settings.gcp_project_id
            location = gcp_region or self._settings.gcp_region
            cache_key = (True, "", project, location, timeout_ms)
            cached = self._genai_clients.get(cache_key)
            if cached is not None:
                self._genai_clients.move_to_end(cache_key)
                return cached
            client = genai.Client(
                vertexai=True,
                project=project,
                location=location,
                http_options=genai_types.HttpOptions(timeout=timeout_ms),
            )
        else:
            if not api_key:
                raise ProviderExecutionError(
                    "GEMINI_API_KEY is not configured for Google AI Studio.",
                    details={"provider": GenerativeProvider.GEMINI_AI_STUDIO.value},
                )
            key_digest = hashlib.sha256(api_key.encode("utf-8")).hexdigest()
            cache_key = (False, key_digest, "", "", timeout_ms)
            cached = self._genai_clients.get(cache_key)
            if cached is not None:
                self._genai_clients.move_to_end(cache_key)
                return cached
            client = genai.Client(
                api_key=api_key,
                vertexai=False,
                http_options=genai_types.HttpOptions(timeout=timeout_ms),
            )

        self._genai_clients[cache_key] = client
        self._genai_clients.move_to_end(cache_key)
        while len(self._genai_clients) > self._genai_client_cache_maxsize:
            self._genai_clients.popitem(last=False)
        return client

    async def _synthesize_google_genai(
        self,
        prompt: str,
        *,
        model_name: str,
        use_vertex_ai: bool,
        plane: InferencePlane,
        system_instruction: str | None,
        temperature: float,
        max_output_tokens: int,
        reasoning_effort: ReasoningEffort | None,
        response_mime_type: str | None,
        api_key: str | None,
        gcp_project_id: str | None = None,
        gcp_region: str | None = None,
        multimodal_images: list[tuple[bytes, str]] | None = None,
    ) -> tuple[str, int, int]:
        provider = (
            GenerativeProvider.VERTEX_AI
            if use_vertex_ai
            else GenerativeProvider.GEMINI_AI_STUDIO
        )
        client = self._build_genai_client(
            use_vertex_ai=use_vertex_ai,
            api_key=api_key,
            gcp_project_id=gcp_project_id,
            gcp_region=gcp_region,
        )
        allowed_efforts = supported_efforts_for_model(model_name, provider=provider.value)
        thinking_config: genai_types.ThinkingConfig | None = None
        if (
            reasoning_effort is not None
            and allowed_efforts
            and reasoning_effort in allowed_efforts
        ):
            thinking_level = getattr(
                genai_types.ThinkingLevel,
                reasoning_effort.name,
                genai_types.ThinkingLevel.MEDIUM,
            )
            thinking_config = genai_types.ThinkingConfig(thinking_level=thinking_level)
        elif (
            reasoning_effort is None
            and response_mime_type == "application/json"
            and allowed_efforts
        ):
            default_json_effort = (
                ReasoningEffort.MINIMAL
                if ReasoningEffort.MINIMAL in allowed_efforts
                else ReasoningEffort.LOW
            )
            thinking_level = getattr(
                genai_types.ThinkingLevel,
                default_json_effort.name,
                genai_types.ThinkingLevel.LOW,
            )
            thinking_config = genai_types.ThinkingConfig(thinking_level=thinking_level)

        safety_settings: list[genai_types.SafetySetting] | None = None
        if plane == InferencePlane.DATA_PLANE:
            safety_settings = [
                genai_types.SafetySetting(
                    category=cat,
                    threshold=genai_types.HarmBlockThreshold.BLOCK_MEDIUM_AND_ABOVE,
                )
                for cat in (
                    genai_types.HarmCategory.HARM_CATEGORY_HARASSMENT,
                    genai_types.HarmCategory.HARM_CATEGORY_HATE_SPEECH,
                    genai_types.HarmCategory.HARM_CATEGORY_SEXUALLY_EXPLICIT,
                    genai_types.HarmCategory.HARM_CATEGORY_DANGEROUS_CONTENT,
                )
            ]

        config_kwargs: dict[str, Any] = {
            "system_instruction": system_instruction,
            "temperature": temperature,
            "max_output_tokens": max_output_tokens,
        }
        if thinking_config is not None:
            config_kwargs["thinking_config"] = thinking_config
        if response_mime_type:
            config_kwargs["response_mime_type"] = response_mime_type
        if safety_settings is not None:
            config_kwargs["safety_settings"] = safety_settings
        config = genai_types.GenerateContentConfig(**config_kwargs)

        contents_payload: Any = prompt
        if multimodal_images:
            contents_payload = [
                prompt,
                *[
                    genai_types.Part.from_bytes(data=img_bytes, mime_type=mime)
                    for img_bytes, mime in multimodal_images
                ],
            ]

        try:
            response = await client.aio.models.generate_content(
                model=model_name,
                contents=contents_payload,
                config=config,
            )
        except Exception as exc:
            if multimodal_images:
                logger.warning(
                    "google-genai multimodal call failed (%s); degrading to text-only prompt: %s",
                    provider.value,
                    type(exc).__name__,
                )
                try:
                    response = await client.aio.models.generate_content(
                        model=model_name,
                        contents=prompt,
                        config=config,
                    )
                except Exception as text_exc:
                    logger.warning(
                        "google-genai call failed (%s) on text fallback: %s",
                        provider.value,
                        text_exc,
                    )
                    raise ProviderExecutionError(
                        f"google-genai call failed ({provider.value}: {type(text_exc).__name__}).",
                        details={"provider": provider.value},
                    ) from text_exc
            else:
                logger.warning(
                    "google-genai call failed (%s): %s",
                    provider.value,
                    exc,
                )
                raise ProviderExecutionError(
                    f"google-genai call failed ({provider.value}: {type(exc).__name__}).",
                    details={"provider": provider.value},
                ) from exc

        text = ""
        try:
            text = (getattr(response, "text", None) or "").strip()
        except Exception:
            text = ""
        if not text:
            candidates = getattr(response, "candidates", None) or []
            if candidates:
                content = getattr(candidates[0], "content", None)
                parts = getattr(content, "parts", None) or []
                non_thought_parts = [
                    str(getattr(part, "text", "") or "")
                    for part in parts
                    if not getattr(part, "thought", False) and getattr(part, "text", None)
                ]
                text = "".join(non_thought_parts).strip()
        usage = getattr(response, "usage_metadata", None)
        input_tokens = int(getattr(usage, "prompt_token_count", 0) or 0)
        output_tokens = int(getattr(usage, "candidates_token_count", 0) or 0)
        return text, input_tokens, output_tokens

    async def _synthesize_ollama(
        self,
        prompt: str,
        *,
        model_name: str,
        system_instruction: str | None,
        temperature: float,
        max_output_tokens: int,
        reasoning_effort: ReasoningEffort | None = None,
        response_mime_type: str | None = None,
        base_url: str | None = None,
        multimodal_images: list[tuple[bytes, str]] | None = None,
    ) -> tuple[str, int, int]:
        effective_base = _normalize_ollama_base_url(
            base_url or self._settings.ollama_base_url or ""
        )
        if not effective_base:
            raise ProviderExecutionError(
                "Ollama endpoint URL is not configured.",
                details={"provider": GenerativeProvider.OLLAMA_LOCAL.value},
            )
        url = f"{effective_base}/api/generate"
        encoded_images = [
            base64.b64encode(img_bytes).decode("ascii")
            for img_bytes, _ in (multimodal_images or [])
        ]
        payload: dict[str, Any] = {
            "model": model_name,
            "prompt": prompt,
            "stream": False,
            "keep_alive": "10m",
            "options": {
                "temperature": temperature,
                "num_predict": max_output_tokens,
                "num_ctx": 4096,
            },
        }
        if encoded_images:
            payload["images"] = encoded_images
        if response_mime_type == "application/json":
            payload["format"] = "json"
        allowed_efforts = supported_efforts_for_model(
            model_name, provider=GenerativeProvider.OLLAMA_LOCAL.value
        )
        if (
            allowed_efforts
            and reasoning_effort is not None
            and reasoning_effort in allowed_efforts
        ):
            payload["think"] = reasoning_effort != ReasoningEffort.MINIMAL
        elif response_mime_type == "application/json" and reasoning_effort in {
            None,
            ReasoningEffort.MINIMAL,
        }:
            payload["think"] = False
        if system_instruction:
            payload["system"] = system_instruction

        try:
            data = await self._post_json(url, {}, payload, GenerativeProvider.OLLAMA_LOCAL)
        except ProviderExecutionError as exc:
            if "images" in payload and "400" in str(exc):
                logger.warning(
                    "Ollama model '%s' rejected 'images' with HTTP 400; retrying without images.",
                    model_name,
                )
                payload.pop("images", None)
                data = await self._post_json(url, {}, payload, GenerativeProvider.OLLAMA_LOCAL)
            elif "think" in payload and "400" in str(exc):
                logger.warning(
                    "Ollama model '%s' rejected 'think' with HTTP 400; retrying without think.",
                    model_name,
                )
                payload.pop("think", None)
                data = await self._post_json(url, {}, payload, GenerativeProvider.OLLAMA_LOCAL)
            else:
                raise
        text = str(data.get("response") or "").strip()
        input_tokens = int(data.get("prompt_eval_count", 0) or 0)
        output_tokens = int(data.get("eval_count", 0) or 0)

        if not text:
            thinking_text = str(data.get("thinking") or "").strip()
            if response_mime_type == "application/json" and "{" in thinking_text:
                from app.services.json_utils import extract_json_object

                try:
                    extract_json_object(thinking_text)
                    text = thinking_text
                except ValueError:
                    text = ""

        if not text:
            chat_url = f"{effective_base}/api/chat"
            chat_messages: list[dict[str, str]] = []
            if system_instruction:
                chat_messages.append({"role": "system", "content": system_instruction})
            chat_messages.append({"role": "user", "content": prompt})
            chat_payload: dict[str, Any] = {
                "model": model_name,
                "messages": chat_messages,
                "stream": False,
                "keep_alive": "10m",
                "options": {
                    "temperature": temperature,
                    "num_predict": max(max_output_tokens, 1024),
                    "num_ctx": 4096,
                },
            }
            chat_data = await self._post_json(
                chat_url, {}, chat_payload, GenerativeProvider.OLLAMA_LOCAL
            )
            message_node = chat_data.get("message")
            if isinstance(message_node, dict):
                text = str(message_node.get("content") or "").strip()
                if not text:
                    chat_thinking = str(message_node.get("thinking") or "").strip()
                    if response_mime_type != "application/json" or "{" in chat_thinking:
                        text = chat_thinking
            else:
                text = str(chat_data.get("response") or "").strip()
            input_tokens = int(chat_data.get("prompt_eval_count", input_tokens) or input_tokens)
            output_tokens = int(chat_data.get("eval_count", output_tokens) or output_tokens)
            data = chat_data

        if not text:
            done_reason = data.get("done_reason")
            has_thinking = bool(
                str(data.get("thinking") or "").strip()
                or (
                    isinstance(data.get("message"), dict)
                    and str(data["message"].get("thinking") or "").strip()
                )
            )
            raise ProviderExecutionError(
                f"Ollama ({model_name}) returned empty output after /api/generate and /api/chat "
                f"(done_reason={done_reason}, eval_count={output_tokens}, has_thinking={has_thinking}).",
                details={"provider": GenerativeProvider.OLLAMA_LOCAL.value, "model": model_name},
            )
        return text, input_tokens, output_tokens

    async def _embed_ollama(
        self,
        texts: list[str],
        *,
        model_name: str | None = None,
        base_url: str | None = None,
    ) -> list[list[float]]:
        effective_base = _normalize_ollama_base_url(
            base_url or self._settings.ollama_base_url or ""
        )
        if not effective_base:
            raise ProviderExecutionError(
                "Ollama endpoint URL is not configured for embeddings.",
                details={"provider": GenerativeProvider.OLLAMA_LOCAL.value},
            )
        url = f"{effective_base}/api/embeddings"
        model = (model_name or self._settings.ollama_default_model or "").strip()
        if not model:
            raise ProviderExecutionError(
                "Ollama embedding model is not configured.",
                details={"provider": GenerativeProvider.OLLAMA_LOCAL.value},
            )
        vectors: list[list[float]] = []
        for text in texts:
            data = await self._post_json(
                url,
                {},
                {"model": model, "prompt": text},
                GenerativeProvider.OLLAMA_LOCAL,
            )
            emb = data.get("embedding")
            if not isinstance(emb, list) or not emb:
                raise ProviderExecutionError(
                    "Ollama embeddings response missing vector.",
                    details={"provider": GenerativeProvider.OLLAMA_LOCAL.value},
                )
            vectors.append([float(v) for v in emb])
        return vectors

    async def _embed_byok_openai(
        self,
        texts: list[str],
        *,
        endpoint_url: str,
        api_key: str,
        model_name: str,
    ) -> list[list[float]]:
        emb_url = _resolve_openai_embeddings_url(endpoint_url)
        headers = {"Authorization": f"Bearer {api_key}"}
        data = await self._post_json(
            emb_url,
            headers,
            {"model": model_name, "input": texts},
            GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        )
        rows = data.get("data")
        if not isinstance(rows, list) or len(rows) != len(texts):
            raise ProviderExecutionError(
                "BYOK embeddings response malformed.",
                details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
            )
        vectors: list[list[float]] = []
        for row in rows:
            emb = row.get("embedding") if isinstance(row, dict) else None
            if not isinstance(emb, list) or not emb:
                raise ProviderExecutionError(
                    "BYOK embeddings entry missing vector.",
                    details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
                )
            vectors.append([float(v) for v in emb])
        return vectors

    async def _synthesize_byok_openai(
        self,
        prompt: str,
        *,
        model_name: str,
        system_instruction: str | None,
        temperature: float,
        max_output_tokens: int,
        reasoning_effort: ReasoningEffort | None = None,
        response_mime_type: str | None = None,
        byok_api_key: str | None,
        base_url: str | None = None,
        multimodal_images: list[tuple[bytes, str]] | None = None,
    ) -> tuple[str, int, int]:
        effective_key = byok_api_key or self._secret(SecretProviderKey.BYOK_API_KEY)
        if not effective_key:
            raise ProviderExecutionError(
                "BYOK provider selected without a user-supplied API key.",
                details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
            )
        raw_url = (base_url or self._settings.byok_openai_base_url or "").strip()
        if not raw_url:
            raise ProviderExecutionError(
                "OpenAI-compatible endpoint URL is not configured.",
                details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
            )
        chat_url = _resolve_openai_chat_url(raw_url)
        messages: list[dict[str, Any]] = []
        if system_instruction:
            messages.append({"role": "system", "content": system_instruction})
        if multimodal_images:
            content_parts: list[dict[str, Any]] = [{"type": "text", "text": prompt}]
            for img_bytes, mime in multimodal_images:
                b64 = base64.b64encode(img_bytes).decode("ascii")
                content_parts.append(
                    {"type": "image_url", "image_url": {"url": f"data:{mime};base64,{b64}"}}
                )
            messages.append({"role": "user", "content": content_parts})
        else:
            messages.append({"role": "user", "content": prompt})

        payload: dict[str, Any] = {
            "model": model_name,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": max_output_tokens,
        }
        if response_mime_type == "application/json":
            payload["response_format"] = {"type": "json_object"}
        allowed_efforts = supported_efforts_for_model(
            model_name, provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value
        )
        if (
            reasoning_effort is not None
            and allowed_efforts
            and reasoning_effort in allowed_efforts
        ):
            payload["reasoning_effort"] = reasoning_effort.value

        headers = {"Authorization": f"Bearer {effective_key}"}
        try:
            data = await self._post_json(
                chat_url,
                headers,
                payload,
                GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            )
        except ProviderExecutionError as exc:
            if multimodal_images and "400" in str(exc):
                logger.warning(
                    "BYOK model '%s' rejected multimodal payload with HTTP 400; retrying text-only.",
                    model_name,
                )
                text_only_msgs: list[dict[str, Any]] = []
                if system_instruction:
                    text_only_msgs.append({"role": "system", "content": system_instruction})
                text_only_msgs.append({"role": "user", "content": prompt})
                payload["messages"] = text_only_msgs
                data = await self._post_json(
                    chat_url,
                    headers,
                    payload,
                    GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                )
            elif "response_format" in payload and "400" in str(exc):
                logger.warning(
                    "BYOK model '%s' rejected 'response_format' with HTTP 400; retrying without response_format.",
                    model_name,
                )
                payload.pop("response_format", None)
                data = await self._post_json(
                    chat_url,
                    headers,
                    payload,
                    GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                )
            else:
                raise
        choices = data.get("choices") or []
        if not choices:
            raise ProviderExecutionError(
                "BYOK completion returned empty choices.",
                details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
            )
        text = str(choices[0].get("message", {}).get("content", ""))
        usage = data.get("usage") or {}
        return (
            text,
            int(usage.get("prompt_tokens", 0) or 0),
            int(usage.get("completion_tokens", 0) or 0),
        )

    async def _post_json(
        self,
        url: str,
        headers: dict[str, str],
        payload: dict[str, Any],
        provider: GenerativeProvider,
    ) -> dict[str, Any]:
        req_headers = {
            "User-Agent": "AWB-ControlPlane/1.0",
            "Accept": "application/json",
            **headers,
        }
        client_timeout = httpx.Timeout(self._settings.request_timeout_seconds, connect=15.0)
        try:
            active_client = self._active_http_client()
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.post(
                        url,
                        headers=req_headers,
                        json=payload,
                        timeout=self._settings.request_timeout_seconds,
                    )
                )
            else:
                try:
                    async with httpx.AsyncClient(timeout=client_timeout) as client:
                        resp = await execute_with_retry(
                            lambda: client.post(url, headers=req_headers, json=payload)
                        )
                except httpx.InvalidURL:
                    async with httpx.AsyncClient(
                        timeout=client_timeout,
                        trust_env=False,
                    ) as client:
                        resp = await execute_with_retry(
                            lambda: client.post(url, headers=req_headers, json=payload)
                        )
            resp.raise_for_status()
            return dict(resp.json())
        except Exception as exc:
            raise ProviderExecutionError(
                f"{provider.value} HTTP call failed: "
                f"{_format_httpx_error(exc, url, self._settings.request_timeout_seconds)}",
                details={"provider": provider.value},
            ) from exc
