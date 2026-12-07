"""System 2 Generative & Embedding Gateway: google-genai (AI Studio / Vertex), Ollama, and BYOK."""

from __future__ import annotations

import asyncio
import base64
import binascii
import hashlib
import ipaddress
import json
import logging
import math
import re
import time
from collections import OrderedDict
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from typing import TYPE_CHECKING, Any, Literal, NoReturn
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
_STREAM_EMIT_INTERVAL_SECONDS = 1.2
_INLINE_THINK_BLOCK_RE = re.compile(r"<think>.*?</think>", re.IGNORECASE | re.DOTALL)


@dataclass(frozen=True)
class StreamProgressUpdate:
    """Real-time progress snapshot emitted while a Control Plane LLM call streams."""

    phase: Literal["waiting", "thinking", "generating", "retrying"]
    output_tokens_estimate: int
    thinking_tokens_estimate: int
    elapsed_seconds: float
    tokens_per_second: float
    message: str | None = None


StreamProgressCallback = Callable[[StreamProgressUpdate], Awaitable[None]]


class _StreamProgressTracker:
    """Throttled progress tracker for thinking/output tokens and tok/s across streaming providers."""

    def __init__(
        self,
        callback: StreamProgressCallback | None,
        *,
        emit_interval_seconds: float = _STREAM_EMIT_INTERVAL_SECONDS,
    ) -> None:
        self._callback = callback
        self._emit_interval = emit_interval_seconds
        self._started_mono = time.perf_counter()
        self._last_emit_mono = 0.0
        self._last_phase: str | None = None
        self.thinking_chars = 0
        self.output_chars = 0
        self.thinking_chunks = 0
        self.output_chunks = 0

    def _estimate_tokens(self, chars: int, chunks: int) -> int:
        if chars <= 0 and chunks <= 0:
            return 0
        return max(chunks, chars // 4)

    async def emit_phase(
        self,
        phase: Literal["waiting", "thinking", "generating", "retrying"],
        *,
        force: bool = False,
        message: str | None = None,
    ) -> None:
        if self._callback is None:
            return
        now = time.perf_counter()
        if (
            not force
            and phase == self._last_phase
            and (now - self._last_emit_mono) < self._emit_interval
        ):
            return
        elapsed = max(0.001, now - self._started_mono)
        out_tok = self._estimate_tokens(self.output_chars, self.output_chunks)
        think_tok = self._estimate_tokens(self.thinking_chars, self.thinking_chunks)
        total_tok = out_tok + think_tok
        tok_s = total_tok / elapsed if elapsed >= 0.25 and total_tok > 0 else 0.0
        self._last_emit_mono = now
        self._last_phase = phase
        await self._callback(
            StreamProgressUpdate(
                phase=phase,
                output_tokens_estimate=out_tok,
                thinking_tokens_estimate=think_tok,
                elapsed_seconds=elapsed,
                tokens_per_second=tok_s,
                message=message,
            )
        )

    async def record_thinking(self, text: str) -> None:
        if not text:
            return
        self.thinking_chars += len(text)
        self.thinking_chunks += 1
        await self.emit_phase("thinking", force=(self._last_phase != "thinking"))

    async def record_output(self, text: str) -> None:
        if not text:
            return
        self.output_chars += len(text)
        self.output_chunks += 1
        await self.emit_phase("generating", force=(self._last_phase != "generating"))


class _StreamNotSupported(Exception):
    """Internal sentinel raised when an injected test HTTP client lacks .stream()."""


def _strip_inline_think_blocks(raw_text: str) -> str:
    """Remove <think>...</think> wrappers if meaningful content remains outside them."""
    if "<think>" not in raw_text.lower():
        return raw_text.strip()
    stripped = _INLINE_THINK_BLOCK_RE.sub("", raw_text).strip()
    return stripped if stripped else raw_text.strip()


def _normalize_finish_reason(raw: Any) -> str | None:
    """Normalize provider finish_reason/done_reason values (e.g. 'FinishReason.MAX_TOKENS' -> 'max_tokens')."""
    if raw is None:
        return None
    text = str(raw).strip()
    if not text:
        return None
    if "." in text:
        text = text.rsplit(".", 1)[-1].strip()
    lowered = text.lower()
    return lowered or None


def _is_byok_thinking_model(model_name: str) -> bool:
    """Return True for BYOK reasoning/thinking models where response_format can conflict with <think>."""
    lower = (model_name or "").strip().lower()
    return any(
        kw in lower
        for kw in ("qwen3", "deepseek-r1", "qwq", "thinking", "o1", "o3", "o4")
    )


def _build_empty_output_error(
    *,
    provider: GenerativeProvider,
    model_name: str,
    finish_reason: str | None,
    thinking_tokens: int,
    completion_tokens: int,
    max_output_tokens: int,
    streaming: bool,
    thinking_preview: str = "",
    sse_chunks: int | None = None,
    delta_keys: list[str] | None = None,
) -> ProviderExecutionError:
    """Log server-side reasoning diagnostics and return an actionable ProviderExecutionError."""
    reason_label = finish_reason or "unknown"
    logger.warning(
        "Empty visible output from %s (%s) streaming=%s finish_reason=%s thinking_tok=%s completion_tok=%s max_tokens=%s sse_chunks=%s delta_keys=%s preview=%r",
        provider.value,
        model_name,
        streaming,
        reason_label,
        thinking_tokens,
        completion_tokens,
        max_output_tokens,
        sse_chunks,
        delta_keys,
        thinking_preview[:200],
    )
    prefix = (
        "BYOK"
        if provider == GenerativeProvider.BYOK_OPENAI_COMPATIBLE
        else provider.value
    )
    if reason_label == "length" and thinking_tokens > 0:
        msg = (
            f"{prefix} ({model_name}) agotó max_tokens={max_output_tokens} durante el razonamiento "
            f"(finish_reason=length, ~{thinking_tokens} tok thinking, 0 tok salida visible). "
            "Reduce el presupuesto de razonamiento en el servidor o desactiva thinking."
        )
    else:
        mode_tag = " en streaming" if streaming else ""
        extra_parts: list[str] = []
        if sse_chunks is not None:
            extra_parts.append(f"sse_chunks={sse_chunks}")
        if delta_keys:
            extra_parts.append(f"delta_keys={','.join(delta_keys)}")
        extra_str = f", {', '.join(extra_parts)}" if extra_parts else ""
        msg = (
            f"{prefix} ({model_name}) devolvió salida visible vacía{mode_tag} "
            f"(finish_reason={reason_label}, thinking_tok~={thinking_tokens}, "
            f"completion_tok={completion_tokens}, max_tokens={max_output_tokens}{extra_str})."
        )
    return ProviderExecutionError(
        msg,
        details={
            "provider": provider.value,
            "model": model_name,
            "finish_reason": reason_label,
            "thinking_tokens": thinking_tokens,
            "completion_tokens": completion_tokens,
            "max_output_tokens": max_output_tokens,
            **({"sse_chunks": sse_chunks} if sse_chunks is not None else {}),
            **({"delta_keys": delta_keys} if delta_keys else {}),
        },
    )


class _InlineThinkSplitter:
    """Routes streaming content chunks into thinking vs visible output across <think> boundaries."""

    def __init__(self, tracker: _StreamProgressTracker) -> None:
        self._tracker = tracker
        self._in_think = False
        self._buffer = ""
        self.visible_parts: list[str] = []

    async def feed(self, chunk: str) -> None:
        if not chunk:
            return
        self._buffer += chunk
        while self._buffer:
            lower = self._buffer.lower()
            if self._in_think:
                end_idx = lower.find("</think>")
                if end_idx != -1:
                    if end_idx > 0:
                        await self._tracker.record_thinking(self._buffer[:end_idx])
                    self._buffer = self._buffer[end_idx + len("</think>") :]
                    self._in_think = False
                    continue
                # Hold back partial suffix that could be "</think>"
                safe_len = max(0, len(self._buffer) - 8)
                if safe_len > 0:
                    await self._tracker.record_thinking(self._buffer[:safe_len])
                    self._buffer = self._buffer[safe_len:]
                break
            start_idx = lower.find("<think>")
            if start_idx != -1:
                if start_idx > 0:
                    visible = self._buffer[:start_idx]
                    self.visible_parts.append(visible)
                    await self._tracker.record_output(visible)
                self._buffer = self._buffer[start_idx + len("<think>") :]
                self._in_think = True
                continue
            safe_len = max(0, len(self._buffer) - 7)
            if safe_len > 0:
                visible = self._buffer[:safe_len]
                self.visible_parts.append(visible)
                await self._tracker.record_output(visible)
                self._buffer = self._buffer[safe_len:]
            break

    async def finish(self) -> str:
        if self._buffer:
            if self._in_think:
                await self._tracker.record_thinking(self._buffer)
            else:
                self.visible_parts.append(self._buffer)
                await self._tracker.record_output(self._buffer)
            self._buffer = ""
        return "".join(self.visible_parts).strip()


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
        on_stream_progress: StreamProgressCallback | None = None,
    ) -> tuple[str, int, int, str | None]:
        """Generate open-ended text or RAG synthesis.

        Returns (output_text, input_tokens, output_tokens, finish_reason).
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
                on_stream_progress=on_stream_progress,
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
                on_stream_progress=on_stream_progress,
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
                on_stream_progress=on_stream_progress,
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
            on_stream_progress=on_stream_progress,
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
        timeout_seconds: float | None = None,
    ) -> genai.Client:
        effective_timeout = (
            timeout_seconds
            if timeout_seconds is not None
            else self._settings.request_timeout_seconds
        )
        timeout_ms = max(1000, int(effective_timeout * 1000))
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
        on_stream_progress: StreamProgressCallback | None = None,
    ) -> tuple[str, int, int, str | None]:
        provider = (
            GenerativeProvider.VERTEX_AI
            if use_vertex_ai
            else GenerativeProvider.GEMINI_AI_STUDIO
        )
        inactivity_timeout = (
            self._settings.control_plane_stream_inactivity_timeout_seconds
            if on_stream_progress is not None
            else self._settings.request_timeout_seconds
        )
        client = self._build_genai_client(
            use_vertex_ai=use_vertex_ai,
            api_key=api_key,
            gcp_project_id=gcp_project_id,
            gcp_region=gcp_region,
            timeout_seconds=inactivity_timeout,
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

        if on_stream_progress is not None and hasattr(
            client.aio.models, "generate_content_stream"
        ):
            return await self._synthesize_google_genai_stream(
                client=client,
                provider=provider,
                model_name=model_name,
                contents_payload=contents_payload,
                prompt=prompt,
                config=config,
                multimodal_images=multimodal_images,
                inactivity_timeout=inactivity_timeout,
                on_stream_progress=on_stream_progress,
            )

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
        finish_reason: str | None = None
        candidates = getattr(response, "candidates", None) or []
        if candidates:
            finish_reason = _normalize_finish_reason(
                getattr(candidates[0], "finish_reason", None)
            )
        try:
            text = (getattr(response, "text", None) or "").strip()
        except Exception:
            text = ""
        if not text and candidates:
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
        return text, input_tokens, output_tokens, finish_reason

    async def _synthesize_google_genai_stream(
        self,
        *,
        client: genai.Client,
        provider: GenerativeProvider,
        model_name: str,
        contents_payload: Any,
        prompt: str,
        config: genai_types.GenerateContentConfig,
        multimodal_images: list[tuple[bytes, str]] | None,
        inactivity_timeout: float,
        on_stream_progress: StreamProgressCallback,
    ) -> tuple[str, int, int, str | None]:
        import inspect

        tracker = _StreamProgressTracker(on_stream_progress)
        await tracker.emit_phase("waiting", force=True)

        async def _consume(active_contents: Any) -> tuple[str, int, int]:
            stream_obj = client.aio.models.generate_content_stream(
                model=model_name,
                contents=active_contents,
                config=config,
            )
            if inspect.isawaitable(stream_obj):
                stream_obj = await asyncio.wait_for(stream_obj, timeout=inactivity_timeout)
            aiter = stream_obj.__aiter__()
            text_parts: list[str] = []
            input_tokens = 0
            output_tokens = 0
            finish_reason: str | None = None
            while True:
                try:
                    chunk = await asyncio.wait_for(anext(aiter), timeout=inactivity_timeout)
                except StopAsyncIteration:
                    break
                usage = getattr(chunk, "usage_metadata", None)
                if usage is not None:
                    p_tok = int(getattr(usage, "prompt_token_count", 0) or 0)
                    c_tok = int(getattr(usage, "candidates_token_count", 0) or 0)
                    if p_tok:
                        input_tokens = p_tok
                    if c_tok:
                        output_tokens = c_tok

                chunk_handled_parts = False
                candidates = getattr(chunk, "candidates", None) or []
                if candidates:
                    cand_reason = getattr(candidates[0], "finish_reason", None)
                    if cand_reason is not None:
                        finish_reason = str(cand_reason).lower()
                    content = getattr(candidates[0], "content", None)
                    parts = getattr(content, "parts", None) or []
                    for part in parts:
                        part_text = str(getattr(part, "text", "") or "")
                        if not part_text:
                            continue
                        chunk_handled_parts = True
                        if getattr(part, "thought", False):
                            await tracker.record_thinking(part_text)
                        else:
                            text_parts.append(part_text)
                            await tracker.record_output(part_text)
                if not chunk_handled_parts:
                    raw_text = ""
                    try:
                        raw_text = str(getattr(chunk, "text", "") or "")
                    except Exception:
                        raw_text = ""
                    if raw_text:
                        text_parts.append(raw_text)
                        await tracker.record_output(raw_text)

            joined = "".join(text_parts).strip()
            if not joined:
                thinking_tok = tracker._estimate_tokens(
                    tracker.thinking_chars, tracker.thinking_chunks
                )
                raise _build_empty_output_error(
                    provider=provider,
                    model_name=model_name,
                    finish_reason=finish_reason,
                    thinking_tokens=thinking_tok,
                    completion_tokens=output_tokens,
                    max_output_tokens=int(getattr(config, "max_output_tokens", 0) or 0),
                    streaming=True,
                )
            if not output_tokens and joined:
                output_tokens = tracker._estimate_tokens(
                    tracker.output_chars, tracker.output_chunks
                )
            return joined, input_tokens, output_tokens, _normalize_finish_reason(finish_reason)

        try:
            return await _consume(contents_payload)
        except ProviderExecutionError:
            raise
        except Exception as exc:
            if multimodal_images:
                logger.warning(
                    "google-genai multimodal stream failed (%s); degrading to text-only prompt: %s",
                    provider.value,
                    type(exc).__name__,
                )
                try:
                    return await _consume(prompt)
                except Exception as text_exc:
                    raise ProviderExecutionError(
                        f"google-genai call failed ({provider.value}: {type(text_exc).__name__}).",
                        details={"provider": provider.value},
                    ) from text_exc
            raise ProviderExecutionError(
                f"google-genai call failed ({provider.value}: {type(exc).__name__}).",
                details={"provider": provider.value},
            ) from exc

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
        on_stream_progress: StreamProgressCallback | None = None,
    ) -> tuple[str, int, int, str | None]:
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

        if on_stream_progress is not None:
            return await self._synthesize_ollama_stream(
                effective_base=effective_base,
                url=url,
                payload=payload,
                prompt=prompt,
                model_name=model_name,
                system_instruction=system_instruction,
                temperature=temperature,
                max_output_tokens=max_output_tokens,
                response_mime_type=response_mime_type,
                on_stream_progress=on_stream_progress,
            )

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
        return text, input_tokens, output_tokens, _normalize_finish_reason(data.get("done_reason"))

    async def _synthesize_ollama_stream(
        self,
        *,
        effective_base: str,
        url: str,
        payload: dict[str, Any],
        prompt: str,
        model_name: str,
        system_instruction: str | None,
        temperature: float,
        max_output_tokens: int,
        response_mime_type: str | None,
        on_stream_progress: StreamProgressCallback,
    ) -> tuple[str, int, int, str | None]:
        inactivity_timeout = self._settings.control_plane_stream_inactivity_timeout_seconds
        tracker = _StreamProgressTracker(on_stream_progress)
        await tracker.emit_phase("waiting", force=True)

        async def _consume_ndjson(resp: httpx.Response, *, is_chat: bool = False) -> dict[str, Any]:
            content_type = str(resp.headers.get("content-type", "")).lower()
            if "application/json" in content_type and "ndjson" not in content_type:
                raw_bytes = await resp.aread()
                return dict(json.loads(raw_bytes.decode("utf-8")))
            splitter = _InlineThinkSplitter(tracker)
            thinking_parts: list[str] = []
            last_meta: dict[str, Any] = {}
            async for raw_line in resp.aiter_lines():
                line = raw_line.strip()
                if not line:
                    continue
                try:
                    chunk = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if not isinstance(chunk, dict):
                    continue
                last_meta = chunk
                if is_chat:
                    msg = chunk.get("message") if isinstance(chunk.get("message"), dict) else {}
                    delta_think = str(msg.get("thinking") or chunk.get("thinking") or "")
                    delta_text = str(msg.get("content") or chunk.get("response") or "")
                else:
                    delta_think = str(chunk.get("thinking") or "")
                    delta_text = str(chunk.get("response") or "")
                if delta_think:
                    thinking_parts.append(delta_think)
                    await tracker.record_thinking(delta_think)
                if delta_text:
                    await splitter.feed(delta_text)
            final_text = await splitter.finish()
            return {
                **last_meta,
                "response": _strip_inline_think_blocks(final_text),
                "thinking": "".join(thinking_parts),
            }

        stream_payload = {**payload, "stream": True}

        async def _call_ollama(target_url: str, body: dict[str, Any], *, is_chat: bool = False) -> dict[str, Any]:
            try:
                return await self._post_stream_and_consume(
                    target_url,
                    {},
                    body,
                    GenerativeProvider.OLLAMA_LOCAL,
                    inactivity_timeout,
                    lambda r: _consume_ndjson(r, is_chat=is_chat),
                )
            except _StreamNotSupported:
                return await self._post_json(
                    target_url,
                    {},
                    {**body, "stream": False},
                    GenerativeProvider.OLLAMA_LOCAL,
                    timeout_seconds=inactivity_timeout,
                    retry_on_timeout=False,
                )

        try:
            data = await _call_ollama(url, stream_payload)
        except ProviderExecutionError as exc:
            if "images" in stream_payload and "400" in str(exc):
                stream_payload.pop("images", None)
                data = await _call_ollama(url, stream_payload)
            elif "think" in stream_payload and "400" in str(exc):
                stream_payload.pop("think", None)
                data = await _call_ollama(url, stream_payload)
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
                "stream": True,
                "keep_alive": "10m",
                "options": {
                    "temperature": temperature,
                    "num_predict": max(max_output_tokens, 1024),
                    "num_ctx": 4096,
                },
            }
            chat_data = await _call_ollama(chat_url, chat_payload, is_chat=True)
            text = str(chat_data.get("response") or "").strip()
            if not text:
                msg = chat_data.get("message")
                if isinstance(msg, dict):
                    text = str(msg.get("content") or "").strip()
            if not text:
                chat_thinking = str(chat_data.get("thinking") or "").strip()
                if response_mime_type != "application/json" or "{" in chat_thinking:
                    text = chat_thinking
            input_tokens = int(chat_data.get("prompt_eval_count", input_tokens) or input_tokens)
            output_tokens = int(chat_data.get("eval_count", output_tokens) or output_tokens)
            data = chat_data

        if not text:
            done_reason = data.get("done_reason")
            has_thinking = bool(str(data.get("thinking") or "").strip())
            raise ProviderExecutionError(
                f"Ollama ({model_name}) returned empty output after /api/generate and /api/chat "
                f"(done_reason={done_reason}, eval_count={output_tokens}, has_thinking={has_thinking}).",
                details={"provider": GenerativeProvider.OLLAMA_LOCAL.value, "model": model_name},
            )
        if not output_tokens and text:
            output_tokens = tracker._estimate_tokens(tracker.output_chars, tracker.output_chunks)
        return text, input_tokens, output_tokens, _normalize_finish_reason(data.get("done_reason"))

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

    @staticmethod
    def _raise_explicit_byok_multimodal_error(
        exc: Exception,
        *,
        model_name: str,
        status_code: int | None,
        images_count: int,
    ) -> NoReturn:
        raise ProviderExecutionError(
            f"El modelo '{model_name}' devolvió HTTP {status_code or 'error'} al enviar "
            f"{images_count} imagen(es) adjunta(s). "
            "Comprueba si el modelo/endpoint tiene soporte multimodal activo o quita las imágenes manualmente para ejecutar en modo solo texto.",
            details={
                "provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value,
                "status_code": status_code,
                "multimodal_rejected": True,
                "images_count": images_count,
            },
        ) from exc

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
        on_stream_progress: StreamProgressCallback | None = None,
    ) -> tuple[str, int, int, str | None]:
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
        if response_mime_type == "application/json" and not _is_byok_thinking_model(
            model_name
        ):
            payload["response_format"] = {"type": "json_object"}
        allowed_efforts = supported_efforts_for_model(
            model_name, provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value
        )
        if (
            reasoning_effort is not None
            and allowed_efforts
            and reasoning_effort in allowed_efforts
        ):
            if (
                reasoning_effort == ReasoningEffort.MINIMAL
                and "qwen3" in model_name.lower()
            ):
                payload["chat_template_kwargs"] = {"enable_thinking": False}
            else:
                payload["reasoning_effort"] = reasoning_effort.value

        headers = {"Authorization": f"Bearer {effective_key}"}
        if on_stream_progress is not None:
            return await self._synthesize_byok_openai_stream(
                chat_url=chat_url,
                headers=headers,
                payload=payload,
                prompt=prompt,
                model_name=model_name,
                system_instruction=system_instruction,
                multimodal_images=multimodal_images,
                on_stream_progress=on_stream_progress,
            )

        has_images_non_stream = bool(multimodal_images)
        images_count = len(multimodal_images or [])
        while True:
            try:
                data = await self._post_json(
                    chat_url,
                    headers,
                    payload,
                    GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                )
                break
            except ProviderExecutionError as exc:
                err_str = str(exc)
                status_code = exc.details.get("status_code") if isinstance(exc.details, dict) else None
                is_client_reject = status_code in {400, 422} or "400" in err_str or "422" in err_str
                is_multimodal_server_reject = has_images_non_stream and (
                    status_code == 500 or "500" in err_str
                )
                if is_multimodal_server_reject:
                    self._raise_explicit_byok_multimodal_error(
                        exc,
                        model_name=model_name,
                        status_code=status_code or 500,
                        images_count=images_count,
                    )
                if not is_client_reject:
                    raise
                if "chat_template_kwargs" in payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'chat_template_kwargs' with HTTP %s; retrying without it.",
                        model_name,
                        status_code or "400",
                    )
                    payload.pop("chat_template_kwargs", None)
                    continue
                if "reasoning_effort" in payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'reasoning_effort' with HTTP %s; retrying without it.",
                        model_name,
                        status_code or "400",
                    )
                    payload.pop("reasoning_effort", None)
                    continue
                if "response_format" in payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'response_format' with HTTP %s; retrying without response_format.",
                        model_name,
                        status_code or "400",
                    )
                    payload.pop("response_format", None)
                    continue
                if has_images_non_stream:
                    self._raise_explicit_byok_multimodal_error(
                        exc,
                        model_name=model_name,
                        status_code=status_code or (422 if "422" in err_str else 400),
                        images_count=images_count,
                    )
                raise
        choices = data.get("choices") or []
        if not choices:
            raise ProviderExecutionError(
                "BYOK completion returned empty choices.",
                details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
            )
        choice_msg = choices[0].get("message") or {}
        raw_content = str(choice_msg.get("content") or "")
        text = _strip_inline_think_blocks(raw_content)
        usage = data.get("usage") or {}
        in_tok = int(usage.get("prompt_tokens", 0) or 0)
        out_tok = int(usage.get("completion_tokens", 0) or 0)
        if not text:
            reasoning_raw = str(
                choice_msg.get("reasoning_content") or choice_msg.get("reasoning") or ""
            )
            details_usage = usage.get("completion_tokens_details") or {}
            reasoning_tok = int(
                (details_usage.get("reasoning_tokens") if isinstance(details_usage, dict) else 0)
                or (len(reasoning_raw) // 4 if reasoning_raw else 0)
            )
            if not reasoning_tok and "<think>" in raw_content.lower():
                reasoning_tok = max(1, len(raw_content) // 4)
            raise _build_empty_output_error(
                provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_name=model_name,
                finish_reason=(
                    str(choices[0].get("finish_reason"))
                    if choices[0].get("finish_reason") is not None
                    else None
                ),
                thinking_tokens=reasoning_tok,
                completion_tokens=out_tok,
                max_output_tokens=max_output_tokens,
                streaming=False,
                thinking_preview=reasoning_raw or raw_content,
            )
        return text, in_tok, out_tok, _normalize_finish_reason(choices[0].get("finish_reason"))

    async def _synthesize_byok_openai_stream(
        self,
        *,
        chat_url: str,
        headers: dict[str, str],
        payload: dict[str, Any],
        prompt: str,
        model_name: str,
        system_instruction: str | None,
        multimodal_images: list[tuple[bytes, str]] | None,
        on_stream_progress: StreamProgressCallback,
    ) -> tuple[str, int, int, str | None]:
        inactivity_timeout = self._settings.control_plane_stream_inactivity_timeout_seconds
        tracker = _StreamProgressTracker(on_stream_progress)
        await tracker.emit_phase("waiting", force=True)

        async def _consume_sse(resp: httpx.Response) -> tuple[str, int, int, str | None]:
            content_type = str(resp.headers.get("content-type", "")).lower()
            if "application/json" in content_type and "text/event-stream" not in content_type:
                raw_bytes = await resp.aread()
                data = dict(json.loads(raw_bytes.decode("utf-8")))
                choices = data.get("choices") or []
                if not choices:
                    raise ProviderExecutionError(
                        "BYOK completion returned empty choices.",
                        details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
                    ) from None
                text = _strip_inline_think_blocks(
                    str(choices[0].get("message", {}).get("content", ""))
                )
                usage = data.get("usage") or {}
                return (
                    text,
                    int(usage.get("prompt_tokens", 0) or 0),
                    int(usage.get("completion_tokens", 0) or 0),
                    _normalize_finish_reason(choices[0].get("finish_reason")),
                )

            splitter = _InlineThinkSplitter(tracker)
            input_tokens = 0
            output_tokens = 0
            reasoning_tokens_usage = 0
            finish_reason: str | None = None
            thinking_preview_parts: list[str] = []
            thinking_preview_len = 0
            sse_chunks = 0
            seen_delta_keys: set[str] = set()
            async for raw_line in resp.aiter_lines():
                line = raw_line.strip()
                if not line or line.startswith(":"):
                    continue
                if not line.startswith("data:"):
                    continue
                data_str = line[5:].strip()
                if not data_str:
                    continue
                if data_str == "[DONE]":
                    break
                try:
                    chunk = json.loads(data_str)
                except json.JSONDecodeError:
                    continue
                if not isinstance(chunk, dict):
                    continue
                sse_chunks += 1
                if "error" in chunk and chunk["error"] is not None:
                    err_obj = chunk["error"]
                    err_msg = (
                        err_obj.get("message")
                        if isinstance(err_obj, dict)
                        else str(err_obj)
                    )
                    raise ProviderExecutionError(
                        f"BYOK ({model_name}) error en stream SSE: {str(err_msg)[:240]}",
                        details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
                    )
                usage = chunk.get("usage")
                if isinstance(usage, dict):
                    p_tok = int(usage.get("prompt_tokens", 0) or 0)
                    c_tok = int(usage.get("completion_tokens", 0) or 0)
                    if p_tok:
                        input_tokens = p_tok
                    if c_tok:
                        output_tokens = c_tok
                    comp_details = usage.get("completion_tokens_details")
                    if isinstance(comp_details, dict):
                        r_tok = int(comp_details.get("reasoning_tokens", 0) or 0)
                        if r_tok:
                            reasoning_tokens_usage = r_tok
                choices = chunk.get("choices") or []
                if not choices or not isinstance(choices[0], dict):
                    continue
                cand_reason = choices[0].get("finish_reason")
                if cand_reason is not None:
                    finish_reason = str(cand_reason)
                delta = choices[0].get("delta")
                if not isinstance(delta, dict):
                    msg = choices[0].get("message")
                    delta = msg if isinstance(msg, dict) else {}
                for k in delta:
                    seen_delta_keys.add(str(k))
                reasoning_chunk = str(
                    delta.get("reasoning_content")
                    or delta.get("reasoning")
                    or delta.get("thinking")
                    or delta.get("thought")
                    or ""
                )
                if reasoning_chunk:
                    if thinking_preview_len < 200:
                        snippet = reasoning_chunk[: 200 - thinking_preview_len]
                        thinking_preview_parts.append(snippet)
                        thinking_preview_len += len(snippet)
                    await tracker.record_thinking(reasoning_chunk)
                content_chunk = delta.get("content")
                if isinstance(content_chunk, str) and content_chunk:
                    if thinking_preview_len < 200 and splitter._in_think:
                        snippet = content_chunk[: 200 - thinking_preview_len]
                        thinking_preview_parts.append(snippet)
                        thinking_preview_len += len(snippet)
                    await splitter.feed(content_chunk)

            final_text = _strip_inline_think_blocks(await splitter.finish())
            if not final_text:
                thinking_tok = reasoning_tokens_usage or tracker._estimate_tokens(
                    tracker.thinking_chars, tracker.thinking_chunks
                )
                raise _build_empty_output_error(
                    provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                    model_name=model_name,
                    finish_reason=finish_reason,
                    thinking_tokens=thinking_tok,
                    completion_tokens=output_tokens,
                    max_output_tokens=int(payload.get("max_tokens", 0) or 0),
                    streaming=True,
                    thinking_preview="".join(thinking_preview_parts),
                    sse_chunks=sse_chunks,
                    delta_keys=sorted(seen_delta_keys),
                )
            if not output_tokens:
                output_tokens = tracker._estimate_tokens(
                    tracker.output_chars, tracker.output_chunks
                )
            return (
                final_text,
                input_tokens,
                output_tokens,
                _normalize_finish_reason(finish_reason),
            )

        stream_payload: dict[str, Any] = {
            **payload,
            "stream": True,
            "stream_options": {"include_usage": True},
        }
        has_images = bool(multimodal_images)

        while True:
            try:
                return await self._post_stream_and_consume(
                    chat_url,
                    headers,
                    stream_payload,
                    GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                    inactivity_timeout,
                    _consume_sse,
                )
            except _StreamNotSupported:
                non_stream_payload = dict(stream_payload)
                non_stream_payload.pop("stream", None)
                non_stream_payload.pop("stream_options", None)
                data = await self._post_json(
                    chat_url,
                    headers,
                    non_stream_payload,
                    GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                    timeout_seconds=inactivity_timeout,
                    retry_on_timeout=False,
                )
                choices = data.get("choices") or []
                if not choices:
                    raise ProviderExecutionError(
                        "BYOK completion returned empty choices.",
                        details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
                    ) from None
                text = _strip_inline_think_blocks(
                    str(choices[0].get("message", {}).get("content", ""))
                )
                usage = data.get("usage") or {}
                return (
                    text,
                    int(usage.get("prompt_tokens", 0) or 0),
                    int(usage.get("completion_tokens", 0) or 0),
                    _normalize_finish_reason(choices[0].get("finish_reason")),
                )
            except ProviderExecutionError as exc:
                err_str = str(exc)
                status_code = exc.details.get("status_code") if isinstance(exc.details, dict) else None
                is_client_reject = status_code in {400, 422} or "400" in err_str or "422" in err_str
                is_multimodal_server_reject = has_images and (
                    status_code == 500 or "500" in err_str
                )
                if is_multimodal_server_reject:
                    self._raise_explicit_byok_multimodal_error(
                        exc,
                        model_name=model_name,
                        status_code=status_code or 500,
                        images_count=len(multimodal_images or []),
                    )
                if not is_client_reject:
                    raise
                err_lower = err_str.lower()
                if "chat_template_kwargs" in stream_payload and "chat_template_kwargs" in err_lower:
                    logger.warning(
                        "BYOK model '%s' rejected 'chat_template_kwargs' with HTTP %s; retrying without it.",
                        model_name,
                        status_code or "400",
                    )
                    stream_payload.pop("chat_template_kwargs", None)
                    continue
                if "reasoning_effort" in stream_payload and "reasoning_effort" in err_lower:
                    logger.warning(
                        "BYOK model '%s' rejected 'reasoning_effort' with HTTP %s; retrying without it.",
                        model_name,
                        status_code or "400",
                    )
                    stream_payload.pop("reasoning_effort", None)
                    continue
                if "stream_options" in stream_payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'stream_options' with HTTP %s; retrying without stream_options.",
                        model_name,
                        status_code or "400",
                    )
                    stream_payload.pop("stream_options", None)
                    continue
                if "chat_template_kwargs" in stream_payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'chat_template_kwargs' with HTTP %s; retrying without it.",
                        model_name,
                        status_code or "400",
                    )
                    stream_payload.pop("chat_template_kwargs", None)
                    continue
                if "reasoning_effort" in stream_payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'reasoning_effort' with HTTP %s; retrying without it.",
                        model_name,
                        status_code or "400",
                    )
                    stream_payload.pop("reasoning_effort", None)
                    continue
                if "response_format" in stream_payload:
                    logger.warning(
                        "BYOK model '%s' rejected 'response_format' with HTTP %s; retrying without response_format.",
                        model_name,
                        status_code or "400",
                    )
                    stream_payload.pop("response_format", None)
                    continue
                if has_images:
                    self._raise_explicit_byok_multimodal_error(
                        exc,
                        model_name=model_name,
                        status_code=status_code or (422 if "422" in err_str else 400),
                        images_count=len(multimodal_images or []),
                    )
                if stream_payload.get("stream"):
                    logger.warning(
                        "BYOK model '%s' rejected streaming with HTTP 400; retrying non-streaming.",
                        model_name,
                    )
                    non_stream_payload = dict(stream_payload)
                    non_stream_payload.pop("stream", None)
                    non_stream_payload.pop("stream_options", None)
                    data = await self._post_json(
                        chat_url,
                        headers,
                        non_stream_payload,
                        GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                        timeout_seconds=inactivity_timeout,
                        retry_on_timeout=False,
                    )
                    choices = data.get("choices") or []
                    if not choices:
                        raise ProviderExecutionError(
                            "BYOK completion returned empty choices.",
                            details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
                        ) from None
                    text = _strip_inline_think_blocks(
                        str(choices[0].get("message", {}).get("content", ""))
                    )
                    usage = data.get("usage") or {}
                    return (
                        text,
                        int(usage.get("prompt_tokens", 0) or 0),
                        int(usage.get("completion_tokens", 0) or 0),
                        _normalize_finish_reason(choices[0].get("finish_reason")),
                    )
                raise

    async def _post_stream_and_consume(
        self,
        url: str,
        headers: dict[str, str],
        payload: dict[str, Any],
        provider: GenerativeProvider,
        inactivity_timeout: float,
        consume_fn: Callable[[httpx.Response], Any],
    ) -> Any:
        req_headers = {
            "User-Agent": "AWB-ControlPlane/1.0",
            "Accept": "text/event-stream, application/x-ndjson, application/json",
            **headers,
        }
        stream_timeout = httpx.Timeout(inactivity_timeout, connect=15.0, read=inactivity_timeout)

        async def _run_with_client(client: httpx.AsyncClient) -> Any:
            if not hasattr(client, "stream"):
                raise _StreamNotSupported()
            async with client.stream(
                "POST",
                url,
                headers=req_headers,
                json=payload,
                timeout=stream_timeout,
            ) as resp:
                if resp.status_code >= 400:
                    err_bytes = await resp.aread()
                    if resp.status_code == 400:
                        err_body = err_bytes.decode("utf-8", errors="replace")[:240].strip()
                        logger.warning(
                            "Upstream provider HTTP 400 from %s: %s",
                            url,
                            err_body,
                        )
                        raise ProviderExecutionError(
                            f"{provider.value} HTTP call failed: HTTP 400 {err_body}".strip(),
                            details={"provider": provider.value, "status_code": 400},
                        )
                    resp.raise_for_status()
                return await consume_fn(resp)

        try:
            active_client = self._active_http_client()
            if active_client is not None:
                return await _run_with_client(active_client)
            try:
                async with httpx.AsyncClient(timeout=stream_timeout) as client:
                    return await _run_with_client(client)
            except httpx.InvalidURL:
                async with httpx.AsyncClient(
                    timeout=stream_timeout,
                    trust_env=False,
                ) as client:
                    return await _run_with_client(client)
        except (_StreamNotSupported, ProviderExecutionError):
            raise
        except Exception as exc:
            err_details: dict[str, Any] = {"provider": provider.value}
            if isinstance(exc, httpx.HTTPStatusError):
                err_details["status_code"] = exc.response.status_code
            raise ProviderExecutionError(
                f"{provider.value} HTTP call failed: "
                f"{_format_httpx_error(exc, url, inactivity_timeout)}",
                details=err_details,
            ) from exc

    async def _post_json(
        self,
        url: str,
        headers: dict[str, str],
        payload: dict[str, Any],
        provider: GenerativeProvider,
        *,
        timeout_seconds: float | None = None,
        retry_on_timeout: bool = True,
    ) -> dict[str, Any]:
        effective_timeout = (
            timeout_seconds
            if timeout_seconds is not None
            else self._settings.request_timeout_seconds
        )
        req_headers = {
            "User-Agent": "AWB-ControlPlane/1.0",
            "Accept": "application/json",
            **headers,
        }
        client_timeout = httpx.Timeout(effective_timeout, connect=15.0)
        try:
            active_client = self._active_http_client()
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.post(
                        url,
                        headers=req_headers,
                        json=payload,
                        timeout=effective_timeout,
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
            err_details: dict[str, Any] = {"provider": provider.value}
            if isinstance(exc, httpx.HTTPStatusError):
                err_details["status_code"] = exc.response.status_code
            raise ProviderExecutionError(
                f"{provider.value} HTTP call failed: "
                f"{_format_httpx_error(exc, url, effective_timeout)}",
                details=err_details,
            ) from exc
