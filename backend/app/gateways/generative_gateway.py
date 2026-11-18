"""System 2 Generative & Embedding Gateway: google-genai (AI Studio / Vertex), Ollama, and BYOK."""

from __future__ import annotations

import hashlib
import math
from typing import Any

import httpx
from google import genai
from google.genai import types as genai_types

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.schemas.common import (
    GenerativeProvider,
    InferencePlane,
    ModelTier,
    ReasoningEffort,
)
from app.schemas.inference import (
    EmbeddingRequest,
    GenerativeSynthesisRequest,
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


class GenerativeGateway:
    """Executes System 2 text synthesis and RAG vector embeddings."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client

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
            and not self._settings.gemini_api_key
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
            return bool(self._settings.gemini_api_key)
        if provider == GenerativeProvider.VERTEX_AI:
            return bool(self._settings.use_vertex_ai and self._settings.gcp_project_id)
        if provider == GenerativeProvider.OLLAMA_LOCAL:
            return bool(self._settings.ollama_base_url)
        return True  # BYOK depends on per-request visitor/admin key

    async def synthesize(
        self,
        request: GenerativeSynthesisRequest,
        provider: GenerativeProvider,
        model_name: str,
    ) -> tuple[str, int, int]:
        """Generate open-ended text or RAG synthesis.

        Returns (output_text, input_tokens, output_tokens).
        """
        full_prompt = self._compose_prompt(request)
        if provider == GenerativeProvider.GEMINI_AI_STUDIO:
            return await self._synthesize_google_genai(
                full_prompt,
                model_name=model_name,
                use_vertex_ai=False,
                system_instruction=request.system_instruction,
                temperature=request.temperature,
                max_output_tokens=request.max_output_tokens,
                reasoning_effort=request.reasoning_effort,
                api_key=request.byok_api_key or self._settings.gemini_api_key,
            )
        if provider == GenerativeProvider.VERTEX_AI:
            return await self._synthesize_google_genai(
                full_prompt,
                model_name=model_name,
                use_vertex_ai=True,
                system_instruction=request.system_instruction,
                temperature=request.temperature,
                max_output_tokens=request.max_output_tokens,
                reasoning_effort=request.reasoning_effort,
                api_key=None,
            )
        if provider == GenerativeProvider.OLLAMA_LOCAL:
            return await self._synthesize_ollama(
                full_prompt,
                model_name=model_name,
                system_instruction=request.system_instruction,
                temperature=request.temperature,
                max_output_tokens=request.max_output_tokens,
                reasoning_effort=request.reasoning_effort,
            )
        return await self._synthesize_byok_openai(
            full_prompt,
            model_name=model_name,
            system_instruction=request.system_instruction,
            temperature=request.temperature,
            max_output_tokens=request.max_output_tokens,
            reasoning_effort=request.reasoning_effort,
            byok_api_key=request.byok_api_key,
        )

    async def embed_texts(
        self, request: EmbeddingRequest
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        """Generate dense embedding vectors via Gemini, Ollama, or deterministic fallback."""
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
            if provider == GenerativeProvider.GEMINI_AI_STUDIO and not self._settings.gemini_api_key:
                # Try Ollama before deterministic dev fallback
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
                    api_key=self._settings.gemini_api_key,
                )
                result = await client.aio.models.embed_content(
                    model=model_name,
                    contents=request.texts,
                )
                vectors = [list(e.values) for e in (result.embeddings or [])]
                if len(vectors) == len(request.texts):
                    return provider, model_name, vectors
            except Exception as exc:
                raise ProviderExecutionError(
                    f"Embedding call failed on {provider.value}: {exc}",
                    details={"provider": provider.value},
                ) from exc

        if provider == GenerativeProvider.OLLAMA_LOCAL:
            vecs = await self._embed_ollama(request.texts, model_name=request.model_name)
            return (
                GenerativeProvider.OLLAMA_LOCAL,
                request.model_name or self._settings.ollama_default_model,
                vecs,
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
        context_block = "\n\n---\n\n".join(request.rag_context)
        return (
            f"RAG Context:\n{context_block}\n\n"
            f"Target Language: {request.response_locale.value}\n\n"
            f"User Request:\n{request.prompt}"
        )

    def _build_genai_client(
        self, *, use_vertex_ai: bool, api_key: str | None
    ) -> genai.Client:
        if use_vertex_ai:
            return genai.Client(
                vertexai=True,
                project=self._settings.gcp_project_id,
                location=self._settings.gcp_region,
            )
        if not api_key:
            raise ProviderExecutionError(
                "GEMINI_API_KEY is not configured for Google AI Studio.",
                details={"provider": GenerativeProvider.GEMINI_AI_STUDIO.value},
            )
        return genai.Client(api_key=api_key, vertexai=False)

    async def _synthesize_google_genai(
        self,
        prompt: str,
        *,
        model_name: str,
        use_vertex_ai: bool,
        system_instruction: str | None,
        temperature: float,
        max_output_tokens: int,
        reasoning_effort: ReasoningEffort,
        api_key: str | None,
    ) -> tuple[str, int, int]:
        provider = (
            GenerativeProvider.VERTEX_AI
            if use_vertex_ai
            else GenerativeProvider.GEMINI_AI_STUDIO
        )
        client = self._build_genai_client(use_vertex_ai=use_vertex_ai, api_key=api_key)
        thinking_level = getattr(
            genai_types.ThinkingLevel,
            reasoning_effort.name,
            genai_types.ThinkingLevel.MEDIUM,
        )
        config = genai_types.GenerateContentConfig(
            system_instruction=system_instruction,
            temperature=temperature,
            max_output_tokens=max_output_tokens,
            thinking_config=genai_types.ThinkingConfig(thinking_level=thinking_level),
        )
        try:
            response = await client.aio.models.generate_content(
                model=model_name,
                contents=prompt,
                config=config,
            )
        except Exception as exc:
            raise ProviderExecutionError(
                f"google-genai call failed ({provider.value}): {exc}",
                details={"provider": provider.value},
            ) from exc

        text = getattr(response, "text", None) or ""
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
        reasoning_effort: ReasoningEffort = ReasoningEffort.MEDIUM,
    ) -> tuple[str, int, int]:
        url = f"{self._settings.ollama_base_url.rstrip('/')}/api/generate"
        payload: dict[str, Any] = {
            "model": model_name,
            "prompt": prompt,
            "stream": False,
            "options": {
                "temperature": temperature,
                "num_predict": max_output_tokens,
            },
        }
        lower_model = model_name.lower()
        if any(kw in lower_model for kw in ("qwen3", "deepseek-r1", "qwq", "gpt-oss", "thinking")):
            payload["think"] = reasoning_effort != ReasoningEffort.MINIMAL
        if system_instruction:
            payload["system"] = system_instruction

        data = await self._post_json(url, {}, payload, GenerativeProvider.OLLAMA_LOCAL)
        text = str(data.get("response", ""))
        input_tokens = int(data.get("prompt_eval_count", 0) or 0)
        output_tokens = int(data.get("eval_count", 0) or 0)
        return text, input_tokens, output_tokens

    async def _embed_ollama(
        self, texts: list[str], *, model_name: str | None = None
    ) -> list[list[float]]:
        url = f"{self._settings.ollama_base_url.rstrip('/')}/api/embeddings"
        model = model_name or self._settings.ollama_default_model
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

    async def _synthesize_byok_openai(
        self,
        prompt: str,
        *,
        model_name: str,
        system_instruction: str | None,
        temperature: float,
        max_output_tokens: int,
        reasoning_effort: ReasoningEffort = ReasoningEffort.MEDIUM,
        byok_api_key: str | None,
    ) -> tuple[str, int, int]:
        effective_key = byok_api_key or self._settings.byok_api_key
        if not effective_key:
            raise ProviderExecutionError(
                "BYOK provider selected without a user-supplied API key.",
                details={"provider": GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value},
            )
        messages: list[dict[str, str]] = []
        if system_instruction:
            messages.append({"role": "system", "content": system_instruction})
        messages.append({"role": "user", "content": prompt})

        payload: dict[str, Any] = {
            "model": model_name,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": max_output_tokens,
        }
        lower_model = model_name.lower()
        if any(
            kw in lower_model
            for kw in ("gpt-5", "gpt-6", "o1", "o3", "o4", "deepseek-r1", "qwq", "thinking")
        ):
            payload["reasoning_effort"] = reasoning_effort.value
        headers = {"Authorization": f"Bearer {effective_key}"}
        data = await self._post_json(
            self._settings.byok_openai_base_url,
            headers,
            payload,
            GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        )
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
        try:
            if self._http_client is not None:
                resp = await self._http_client.post(
                    url,
                    headers=headers,
                    json=payload,
                    timeout=self._settings.request_timeout_seconds,
                )
            else:
                try:
                    async with httpx.AsyncClient(
                        timeout=self._settings.request_timeout_seconds
                    ) as client:
                        resp = await client.post(url, headers=headers, json=payload)
                except httpx.InvalidURL:
                    async with httpx.AsyncClient(
                        timeout=self._settings.request_timeout_seconds,
                        trust_env=False,
                    ) as client:
                        resp = await client.post(url, headers=headers, json=payload)
            resp.raise_for_status()
            return dict(resp.json())
        except Exception as exc:
            raise ProviderExecutionError(
                f"{provider.value} HTTP call failed: {exc}",
                details={"provider": provider.value},
            ) from exc
