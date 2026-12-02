"""System 1 Decision Gateway: Gemini Decisions API (gemini-decision-1), Clef, Jev, and Calibrated Fallback."""

from __future__ import annotations

import base64
import hashlib
import json
import logging
import math
import re
from collections import OrderedDict
from typing import TYPE_CHECKING, Any

import httpx
from google import genai
from google.genai import types as genai_types

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.core.retry import execute_with_retry
from app.gateways.generative_gateway import (
    _format_httpx_error,
    _normalize_ollama_base_url,
    resolve_image_attachments,
)
from app.schemas.common import (
    DecisionCriterionRole,
    DecisionProvider,
    DecisionQuestionType,
    SecretProviderKey,
    SemaphoreLevel,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    DecisionEvaluationRequest,
    DecisionOptionProbability,
    DecisionQuestionSpec,
    GlobalDecisionScore,
)

logger = logging.getLogger(__name__)
_DEFAULT_HTTPX_ASYNC_CLIENT = httpx.AsyncClient

if TYPE_CHECKING:
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )


_NATIVE_OLLAMA_DECISION_BASES: frozenset[str] = frozenset(
    {"clef", "nimble", "tev1", "systemone"}
)
_NATIVE_OLLAMA_DECISION_PREFIXES: tuple[str, ...] = (
    "clef-",
    "clef_",
    "nimble-",
    "tev1-",
    "systemone-",
)


def _is_native_ollama_decision_model(model_name: str) -> bool:
    """Return True for dedicated Ollama System One models (Clef, Nimble, Tev1)."""
    cleaned = (model_name or "").strip().lower()
    if not cleaned:
        return False
    base_name = cleaned.rsplit("/", 1)[-1].split(":", 1)[0].strip()
    return (
        base_name in _NATIVE_OLLAMA_DECISION_BASES
        or base_name.startswith(_NATIVE_OLLAMA_DECISION_PREFIXES)
        or "/clef" in cleaned
        or "clef-" in cleaned
    )


def score_to_semaphore(normalized_score: float) -> SemaphoreLevel:
    """Map a [0, 1] score into green (strong), amber (medium), or red (weak)."""
    if normalized_score >= 0.70:
        return SemaphoreLevel.STRONG
    if normalized_score >= 0.40:
        return SemaphoreLevel.MEDIUM
    return SemaphoreLevel.WEAK


def compute_global_decision_score(
    questions: list[DecisionQuestionSpec],
    answers: dict[str, DecisionAnswerResult],
) -> GlobalDecisionScore | None:
    """Compute weighted average global score and calibrated semaphore across scored criteria.

    When any answered criterion carries `criterion_role == COMPONENT` alongside `ALERT` or
    `VERDICT`, the weighted percentage aggregates only the `COMPONENT` criteria so alerts
    and categorical verdict questions do not distort the component fit percentage.
    """
    if not answers:
        return None
    role_by_id = {q.question_id: q.criterion_role for q in questions}
    component_ids = [
        qid
        for qid in answers
        if role_by_id.get(qid, DecisionCriterionRole.COMPONENT)
        == DecisionCriterionRole.COMPONENT
    ]
    target_ids = component_ids if component_ids else list(answers.keys())

    weight_by_id = {q.question_id: max(0.0, float(q.weight)) for q in questions}
    raw_weights = [weight_by_id.get(qid, 1.0) for qid in target_ids]
    total_weight = sum(raw_weights)
    if total_weight <= 0.0:
        effective_weights = [1.0] * len(target_ids)
        total_weight = float(len(target_ids))
    else:
        effective_weights = raw_weights

    weighted_sum = sum(
        answers[qid].normalized_score * w
        for qid, w in zip(target_ids, effective_weights, strict=True)
    )
    weighted_score = max(0.0, min(1.0, weighted_sum / total_weight))
    return GlobalDecisionScore(
        weighted_score=round(weighted_score, 4),
        percentage=round(weighted_score * 100),
        semaphore=score_to_semaphore(weighted_score),
        total_weight=round(total_weight, 4),
        criteria_count=len(target_ids),
    )


def _softmax(logits: list[float]) -> list[float]:
    """Numerically stable softmax returning calibrated probabilities summing to 1.0."""
    max_logit = max(logits)
    exps = [math.exp(val - max_logit) for val in logits]
    total = sum(exps)
    return [val / total for val in exps]


def _tokenize_sequence(text: str) -> list[str]:
    return re.findall(r"[a-z0-9áéíóúñ]+", text.lower())


def _extract_features(text: str) -> tuple[set[str], set[str]]:
    tokens = _tokenize_sequence(text)
    bigrams = {f"{tokens[i]} {tokens[i + 1]}" for i in range(len(tokens) - 1)}
    return set(tokens), bigrams


def _criteria_match_score(
    input_tokens: set[str], input_bigrams: set[str], criteria_text: str
) -> float:
    """Domain-agnostic lexical + bigram similarity normalized by rubric length."""
    if not criteria_text.strip():
        return 0.0
    crit_tokens, crit_bigrams = _extract_features(criteria_text)
    if not crit_tokens:
        return 0.0
    unigram_overlap = len(input_tokens & crit_tokens)
    bigram_overlap = len(input_bigrams & crit_bigrams)
    return (unigram_overlap + 1.5 * bigram_overlap) / math.sqrt(len(crit_tokens))


class DecisionGateway:
    """Executes single-pass, zero-output-token System 1 decision evaluations."""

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
        self._genai_clients: OrderedDict[tuple[str, int], genai.Client] = OrderedDict()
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

    def _build_genai_client(self, *, api_key: str) -> genai.Client:
        timeout_ms = max(1000, int(self._settings.request_timeout_seconds * 1000))
        key_digest = hashlib.sha256(api_key.encode("utf-8")).hexdigest()
        cache_key = (key_digest, timeout_ms)
        cached = self._genai_clients.get(cache_key)
        if cached is not None:
            self._genai_clients.move_to_end(cache_key)
            return cached
        client = genai.Client(
            api_key=api_key,
            http_options=genai_types.HttpOptions(api_version="v1beta", timeout=timeout_ms),
        )
        self._genai_clients[cache_key] = client
        self._genai_clients.move_to_end(cache_key)
        while len(self._genai_clients) > self._genai_client_cache_maxsize:
            self._genai_clients.popitem(last=False)
        return client

    def _secret(self, key: SecretProviderKey) -> str | None:
        if self._vault_service is not None:
            return self._vault_service.get_secret_value(key)
        return getattr(self._settings, key.value, None)

    def is_configured(self, provider: DecisionProvider) -> bool:
        """Check whether credentials or local execution are available for a provider."""
        if provider == DecisionProvider.GEMINI_DECISIONS:
            return bool(self._secret(SecretProviderKey.GEMINI_API_KEY))
        if provider == DecisionProvider.CLOUDFLARE_CLEF:
            return bool(
                self._secret(SecretProviderKey.CLOUDFLARE_ACCOUNT_ID)
                and self._secret(SecretProviderKey.CLOUDFLARE_API_TOKEN)
            )
        if provider == DecisionProvider.JEV_API:
            return bool(
                self._secret(SecretProviderKey.JEV_API_KEY)
                and self._settings.jev_api_url
            )
        if provider == DecisionProvider.OLLAMA_LOCAL:
            return bool(self._settings.ollama_base_url)
        return provider == DecisionProvider.CALIBRATED_FALLBACK

    def default_model_for(self, provider: DecisionProvider) -> str:
        """Return default model identifier for a System 1 provider."""
        if provider == DecisionProvider.GEMINI_DECISIONS:
            return self._settings.gemini_decision_model
        if provider == DecisionProvider.CLOUDFLARE_CLEF:
            return self._settings.cf_clef_model
        if provider == DecisionProvider.JEV_API:
            return self._settings.jev_default_model
        if provider == DecisionProvider.OLLAMA_LOCAL:
            return self._settings.ollama_decision_model or self._settings.ollama_default_model
        return "calibrated-rubric-heuristic-v1"

    async def evaluate(
        self,
        request: DecisionEvaluationRequest,
        provider: DecisionProvider,
        model_name: str,
        *,
        connection: ResolvedConnectionCredentials | None = None,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        """Run decision evaluation on a specific System 1 provider.

        Returns (answers_by_question_id, input_tokens). Output tokens are always 0.
        """
        if provider == DecisionProvider.GEMINI_DECISIONS:
            return await self._evaluate_gemini_decisions(
                request,
                model_name,
                api_key=connection.api_key if connection else None,
            )
        if provider == DecisionProvider.CLOUDFLARE_CLEF:
            return await self._evaluate_cloudflare_clef(
                request,
                model_name,
                account_id=connection.cloudflare_account_id if connection else None,
                api_token=connection.api_key if connection else None,
            )
        if provider == DecisionProvider.JEV_API:
            return await self._evaluate_jev_api(
                request,
                model_name,
                api_key=connection.api_key if connection else None,
                jev_url=connection.endpoint_url if connection else None,
            )
        if provider == DecisionProvider.OLLAMA_LOCAL:
            return await self._evaluate_ollama(
                request,
                model_name,
                base_url=connection.endpoint_url if connection else None,
            )
        return self._evaluate_calibrated_fallback(request), max(
            1, len(request.input_text) // 4
        )

    async def _evaluate_gemini_decisions(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
        *,
        api_key: str | None = None,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        effective_key = api_key or self._secret(SecretProviderKey.GEMINI_API_KEY)
        if not effective_key:
            raise ProviderExecutionError(
                "GEMINI_API_KEY is not configured for Gemini Decisions API.",
                details={"provider": DecisionProvider.GEMINI_DECISIONS.value},
            )

        client = self._build_genai_client(api_key=effective_key)
        questions_payload: dict[str, dict[str, Any]] = {}
        for q in request.questions:
            questions_payload[q.question_id] = self._to_gemini_question_param(q)

        resolved_images = (
            await resolve_image_attachments(
                request.multimodal_refs,
                http_client=self._active_http_client(),
                gcs_emulator_host=self._settings.gcs_emulator_host,
            )
            if request.multimodal_refs
            else []
        )
        decision_input: Any = request.input_text
        if resolved_images:
            decision_input = [
                request.input_text,
                *[
                    genai_types.Part.from_bytes(data=img_bytes, mime_type=mime)
                    for img_bytes, mime in resolved_images
                ],
            ]

        try:
            response = await client.aio.decisions.create(
                model=model_name,
                input=decision_input,
                questions=questions_payload,
            )
        except Exception as exc:
            if resolved_images:
                logger.warning(
                    "Gemini Decisions multimodal call failed (%s); retrying text-only input.",
                    type(exc).__name__,
                )
                try:
                    response = await client.aio.decisions.create(
                        model=model_name,
                        input=request.input_text,
                        questions=questions_payload,
                    )
                except Exception as text_exc:
                    logger.warning(
                        "Gemini Decisions API call failed on text fallback: %s",
                        text_exc,
                    )
                    raise ProviderExecutionError(
                        f"Gemini Decisions API call failed ({type(text_exc).__name__}).",
                        details={"provider": DecisionProvider.GEMINI_DECISIONS.value},
                    ) from text_exc
            else:
                logger.warning("Gemini Decisions API call failed: %s", exc)
                raise ProviderExecutionError(
                    f"Gemini Decisions API call failed ({type(exc).__name__}).",
                    details={"provider": DecisionProvider.GEMINI_DECISIONS.value},
                ) from exc

        answers: dict[str, DecisionAnswerResult] = {}
        raw_answers = getattr(response, "answers", None) or {}
        for q in request.questions:
            raw = raw_answers.get(q.question_id)
            if raw is None:
                raise ProviderExecutionError(
                    f"Missing decision answer for question '{q.question_id}'.",
                    details={"provider": DecisionProvider.GEMINI_DECISIONS.value},
                )
            answers[q.question_id] = self._parse_gemini_answer(q, raw)

        usage = getattr(response, "usage", None)
        input_tokens = int(getattr(usage, "total_input_tokens", 0) or 0)
        return answers, input_tokens

    @staticmethod
    def _to_gemini_question_param(q: DecisionQuestionSpec) -> dict[str, Any]:
        if q.type == DecisionQuestionType.NOUL:
            payload: dict[str, Any] = {
                "type": "noul",
                "instructions": q.instructions,
            }
            if q.noul_true_description or q.noul_false_description:
                criteria: dict[str, str] = {}
                if q.noul_true_description:
                    criteria["true_description"] = q.noul_true_description
                if q.noul_false_description:
                    criteria["false_description"] = q.noul_false_description
                payload["criteria"] = criteria
            return payload

        if q.type == DecisionQuestionType.CHOICE:
            return {
                "type": "choice",
                "instructions": q.instructions,
                "criteria": dict(q.choice_criteria or {}),
            }

        return {
            "type": "score",
            "instructions": q.instructions,
            "criteria": list(q.score_criteria or []),
        }

    @staticmethod
    def _parse_gemini_answer(
        q: DecisionQuestionSpec, raw: Any
    ) -> DecisionAnswerResult:
        confidence = float(getattr(raw, "confidence", 0.5))
        if q.type == DecisionQuestionType.NOUL:
            prob_true = float(getattr(raw, "noul", 0.5))
            winning = "true" if prob_true >= 0.5 else "false"
            return DecisionAnswerResult(
                question_id=q.question_id,
                type=q.type,
                winning_option=winning,
                noul_probability=round(prob_true, 4),
                normalized_score=round(prob_true, 4),
                confidence=round(confidence, 4),
                semaphore=score_to_semaphore(prob_true),
                probabilities=[
                    DecisionOptionProbability(
                        option_id="true",
                        label=q.noul_true_description or "true",
                        probability=round(prob_true, 4),
                    ),
                    DecisionOptionProbability(
                        option_id="false",
                        label=q.noul_false_description or "false",
                        probability=round(1.0 - prob_true, 4),
                    ),
                ],
            )

        raw_probs: dict[str, float] = dict(getattr(raw, "probabilities", {}) or {})
        if q.type == DecisionQuestionType.CHOICE:
            choice_id = str(getattr(raw, "choice", ""))
            criteria = q.choice_criteria or {}
            probs = [
                DecisionOptionProbability(
                    option_id=opt_id,
                    label=criteria.get(opt_id, opt_id),
                    probability=round(float(raw_probs.get(opt_id, 0.0)), 4),
                )
                for opt_id in criteria
            ]
            # Derive normalized ordinal score strictly from option order without hardcoded names
            opt_keys = list(criteria.keys())
            if choice_id in opt_keys and len(opt_keys) > 1:
                idx = opt_keys.index(choice_id)
                norm = idx / (len(opt_keys) - 1)
            else:
                norm = confidence
            return DecisionAnswerResult(
                question_id=q.question_id,
                type=q.type,
                winning_option=choice_id,
                normalized_score=round(max(0.0, min(1.0, norm)), 4),
                confidence=round(confidence, 4),
                semaphore=score_to_semaphore(norm),
                probabilities=probs,
            )

        # Score question
        expected_score = float(getattr(raw, "score", 0.0))
        levels = q.score_criteria or ["0", "1"]
        max_level = max(1, len(levels) - 1)
        norm = max(0.0, min(1.0, expected_score / max_level))
        probs = [
            DecisionOptionProbability(
                option_id=str(idx),
                label=desc,
                probability=round(float(raw_probs.get(str(idx), 0.0)), 4),
            )
            for idx, desc in enumerate(levels)
        ]
        best_idx = max(probs, key=lambda item: item.probability).option_id if probs else "0"
        return DecisionAnswerResult(
            question_id=q.question_id,
            type=q.type,
            winning_option=best_idx,
            expected_score=round(expected_score, 4),
            normalized_score=round(norm, 4),
            confidence=round(confidence, 4),
            semaphore=score_to_semaphore(norm),
            probabilities=probs,
        )

    async def _evaluate_cloudflare_clef(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
        *,
        account_id: str | None = None,
        api_token: str | None = None,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        effective_account = account_id or self._secret(
            SecretProviderKey.CLOUDFLARE_ACCOUNT_ID
        )
        effective_token = api_token or self._secret(
            SecretProviderKey.CLOUDFLARE_API_TOKEN
        )
        if not (effective_account and effective_token):
            raise ProviderExecutionError(
                "Cloudflare Workers AI credentials are not configured for Clef.",
                details={"provider": DecisionProvider.CLOUDFLARE_CLEF.value},
            )

        url = (
            "https://api.cloudflare.com/client/v4/accounts/"
            f"{effective_account}/ai/run/{model_name}"
        )
        headers = {"Authorization": f"Bearer {effective_token}"}
        payload = {
            "input": request.input_text,
            "questions": [q.model_dump(mode="json") for q in request.questions],
        }
        data = await self._post_json(
            url, headers, payload, DecisionProvider.CLOUDFLARE_CLEF
        )
        result_node = data.get("result", data)
        return self._normalize_external_decision_payload(
            request.questions, result_node, DecisionProvider.CLOUDFLARE_CLEF
        )

    async def _evaluate_jev_api(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
        *,
        api_key: str | None = None,
        jev_url: str | None = None,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        effective_key = api_key or self._secret(SecretProviderKey.JEV_API_KEY)
        effective_url = jev_url or self._settings.jev_api_url
        if not effective_key:
            raise ProviderExecutionError(
                "JEV_API_KEY is not configured for Jev Decision API.",
                details={"provider": DecisionProvider.JEV_API.value},
            )

        headers = {"Authorization": f"Bearer {effective_key}"}
        payload = {
            "model": model_name,
            "input": request.input_text,
            "questions": [q.model_dump(mode="json") for q in request.questions],
        }
        data = await self._post_json(
            effective_url, headers, payload, DecisionProvider.JEV_API
        )
        return self._normalize_external_decision_payload(
            request.questions, data, DecisionProvider.JEV_API
        )

    async def _evaluate_ollama(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
        *,
        base_url: str | None = None,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        effective_base = _normalize_ollama_base_url(
            base_url or self._settings.ollama_base_url or ""
        )
        if not effective_base:
            raise ProviderExecutionError(
                "OLLAMA_BASE_URL is not configured for local System 1 decisions.",
                details={"provider": DecisionProvider.OLLAMA_LOCAL.value},
            )

        if _is_native_ollama_decision_model(model_name):
            try:
                return await self._evaluate_ollama_systemone(
                    request, model_name, effective_base
                )
            except ProviderExecutionError as exc:
                err_lower = str(exc).lower()
                cause_text = (
                    exc.__cause__.response.text.lower()
                    if isinstance(exc.__cause__, httpx.HTTPStatusError)
                    else ""
                )
                combined_err = f"{err_lower} {cause_text}"
                if not any(
                    marker in combined_err
                    for marker in ("404", "does not support", "not found")
                ):
                    raise

        try:
            return await self._evaluate_ollama_generate(
                request, model_name, effective_base
            )
        except ProviderExecutionError as exc:
            cause_text = (
                exc.__cause__.response.text.lower()
                if isinstance(exc.__cause__, httpx.HTTPStatusError)
                else ""
            )
            if (
                "does not support generate" in str(exc).lower()
                or "does not support generate" in cause_text
            ):
                return await self._evaluate_ollama_systemone(
                    request, model_name, effective_base
                )
            raise

    @staticmethod
    def _to_ollama_systemone_question(q: DecisionQuestionSpec) -> dict[str, Any]:
        if q.type == DecisionQuestionType.NOUL:
            payload: dict[str, Any] = {
                "type": "noul",
                "instructions": q.instructions,
            }
            if q.noul_true_description or q.noul_false_description:
                payload["criteria"] = {
                    "true": q.noul_true_description or "true",
                    "false": q.noul_false_description or "false",
                }
            return payload

        if q.type == DecisionQuestionType.CHOICE:
            return {
                "type": "choice",
                "instructions": q.instructions,
                "criteria": dict(q.choice_criteria or {}),
            }

        return {
            "type": "score",
            "instructions": q.instructions,
            "criteria": list(q.score_criteria or []),
        }

    async def _evaluate_ollama_systemone(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
        effective_base: str,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        """Call Ollama native System One endpoint (/v1/systemone) for Clef/decision models."""
        url = f"{effective_base}/v1/systemone"
        payload: dict[str, Any] = {
            "model": model_name,
            "state": request.input_text,
            "questions": {
                q.question_id: self._to_ollama_systemone_question(q)
                for q in request.questions
            },
        }
        if request.multimodal_refs:
            resolved_images = await resolve_image_attachments(
                request.multimodal_refs,
                http_client=self._active_http_client(),
                gcs_emulator_host=self._settings.gcs_emulator_host,
            )
            if resolved_images:
                payload["images"] = [
                    base64.b64encode(img_bytes).decode("ascii")
                    for img_bytes, _ in resolved_images
                ]

        try:
            data = await self._post_json(url, {}, payload, DecisionProvider.OLLAMA_LOCAL)
        except ProviderExecutionError as exc:
            if "images" in payload and "400" in str(exc):
                logger.warning(
                    "Ollama System One model '%s' rejected 'images' with HTTP 400; retrying without images.",
                    model_name,
                )
                payload.pop("images", None)
                data = await self._post_json(url, {}, payload, DecisionProvider.OLLAMA_LOCAL)
            else:
                raise

        answers = self._parse_ollama_systemone_payload(request.questions, data)
        usage = data.get("usage") if isinstance(data.get("usage"), dict) else {}
        input_tokens = int(
            usage.get("input_tokens") or data.get("prompt_eval_count") or 0
        )
        return answers, input_tokens

    async def _evaluate_ollama_generate(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
        effective_base: str,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        url = f"{effective_base}/api/generate"
        questions_spec = [q.model_dump(mode="json") for q in request.questions]
        prompt = (
            "You are a System 1 calibrated decision evaluator. Analyze the input and return ONLY "
            "valid JSON with key 'answers' mapping each question_id to its evaluation:\n"
            "- For type='noul': {\"noul\": <float probability 0..1 for true>, \"confidence\": <float 0..1>}\n"
            "- For type='choice': {\"choice\": \"<option_id>\", \"confidence\": <float 0..1>, "
            "\"probabilities\": {\"<opt_id>\": <float prob summing to 1.0>}}\n"
            "- For type='score': {\"score\": <float expected score 0..N-1>, \"confidence\": <float 0..1>, "
            "\"probabilities\": {\"0\": <prob>, ...}}\n\n"
            f"Questions:\n{json.dumps(questions_spec, ensure_ascii=False)}\n\n"
            f"Input:\n{request.input_text}"
        )
        payload: dict[str, Any] = {
            "model": model_name,
            "prompt": prompt,
            "format": "json",
            "stream": False,
            "keep_alive": "10m",
            "think": False,
            "options": {
                "temperature": 0.0,
                "num_predict": 512,
                "num_ctx": 4096,
            },
        }
        try:
            data = await self._post_json(url, {}, payload, DecisionProvider.OLLAMA_LOCAL)
        except ProviderExecutionError as exc:
            err_lower = str(exc).lower()
            cause_text = (
                exc.__cause__.response.text.lower()
                if isinstance(exc.__cause__, httpx.HTTPStatusError)
                else ""
            )
            combined_err = f"{err_lower} {cause_text}"
            if (
                "think" in payload
                and "400" in err_lower
                and "does not support generate" not in combined_err
            ):
                logger.warning(
                    "Ollama decision model '%s' rejected 'think' with HTTP 400; retrying without think.",
                    model_name,
                )
                payload.pop("think", None)
                data = await self._post_json(url, {}, payload, DecisionProvider.OLLAMA_LOCAL)
            else:
                raise
        answers = self._parse_ollama_decision_payload(request.questions, data)
        input_tokens = int(data.get("prompt_eval_count", 0) or 0)
        return answers, input_tokens

    @classmethod
    def _parse_ollama_systemone_payload(
        cls,
        questions: list[DecisionQuestionSpec],
        payload: dict[str, Any],
    ) -> dict[str, DecisionAnswerResult]:
        raw_answers = payload.get("answers")
        if not isinstance(raw_answers, dict):
            raise ProviderExecutionError(
                "Malformed Ollama /v1/systemone answers object.",
                details={"provider": DecisionProvider.OLLAMA_LOCAL.value},
            )
        return cls._build_answers_from_raw_map(questions, raw_answers)

    @classmethod
    def _parse_ollama_decision_payload(
        cls,
        questions: list[DecisionQuestionSpec],
        payload: dict[str, Any],
    ) -> dict[str, DecisionAnswerResult]:
        if "answers" in payload and isinstance(payload["answers"], dict):
            raw_answers = payload["answers"]
        else:
            raw_text = str(payload.get("response", "")).strip()
            if raw_text.startswith("```"):
                raw_text = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw_text).strip()
            try:
                parsed = json.loads(raw_text)
            except json.JSONDecodeError as exc:
                raise ProviderExecutionError(
                    f"Ollama System 1 response was not valid JSON: {exc}",
                    details={"provider": DecisionProvider.OLLAMA_LOCAL.value},
                ) from exc
            raw_answers = parsed.get("answers", parsed) if isinstance(parsed, dict) else {}

        if not isinstance(raw_answers, dict):
            raise ProviderExecutionError(
                "Malformed Ollama System 1 answers object.",
                details={"provider": DecisionProvider.OLLAMA_LOCAL.value},
            )

        return cls._build_answers_from_raw_map(questions, raw_answers)

    @classmethod
    def _build_answers_from_raw_map(
        cls,
        questions: list[DecisionQuestionSpec],
        raw_answers: dict[str, Any],
    ) -> dict[str, DecisionAnswerResult]:
        answers: dict[str, DecisionAnswerResult] = {}
        for q in questions:
            item = raw_answers.get(q.question_id)
            if not isinstance(item, dict):
                raise ProviderExecutionError(
                    f"Missing Ollama System 1 answer for '{q.question_id}'.",
                    details={"provider": DecisionProvider.OLLAMA_LOCAL.value},
                )
            if q.type == DecisionQuestionType.NOUL:
                answers[q.question_id] = cls._build_noul_answer(q, item)
            elif q.type == DecisionQuestionType.CHOICE:
                answers[q.question_id] = cls._build_choice_answer(q, item)
            else:
                answers[q.question_id] = cls._build_score_answer(q, item)
        return answers

    @staticmethod
    def _build_noul_answer(
        q: DecisionQuestionSpec, item: dict[str, Any]
    ) -> DecisionAnswerResult:
        raw_probs = item.get("probabilities") if isinstance(item.get("probabilities"), dict) else {}
        raw_noul = item.get("noul")
        if isinstance(raw_noul, bool):
            prob_true = (
                float(raw_probs["true"])
                if "true" in raw_probs
                else (1.0 if raw_noul else 0.0)
            )
        elif isinstance(raw_noul, (int, float)):
            prob_true = float(raw_noul)
        elif "true" in raw_probs:
            prob_true = float(raw_probs["true"])
        else:
            prob_true = 0.5
        prob_true = max(0.0, min(1.0, prob_true))
        raw_conf = item.get("confidence")
        confidence = max(
            prob_true,
            1.0 - prob_true,
            float(raw_conf) if raw_conf is not None else 0.5,
        )
        confidence = max(0.0, min(1.0, confidence))
        return DecisionAnswerResult(
            question_id=q.question_id,
            type=q.type,
            winning_option="true" if prob_true >= 0.5 else "false",
            noul_probability=round(prob_true, 4),
            normalized_score=round(prob_true, 4),
            confidence=round(confidence, 4),
            semaphore=score_to_semaphore(prob_true),
            probabilities=[
                DecisionOptionProbability(
                    option_id="true",
                    label=q.noul_true_description or "true",
                    probability=round(prob_true, 4),
                ),
                DecisionOptionProbability(
                    option_id="false",
                    label=q.noul_false_description or "false",
                    probability=round(1.0 - prob_true, 4),
                ),
            ],
        )

    @staticmethod
    def _build_choice_answer(
        q: DecisionQuestionSpec, item: dict[str, Any]
    ) -> DecisionAnswerResult:
        raw_probs = item.get("probabilities") if isinstance(item.get("probabilities"), dict) else {}
        criteria = q.choice_criteria or {}
        opt_keys = list(criteria.keys())
        raw_weights = [max(0.0, float(raw_probs.get(k, 0.0))) for k in opt_keys]
        total_w = sum(raw_weights)
        if total_w > 0:
            norm_weights = [w / total_w for w in raw_weights]
        else:
            chosen = str(item.get("choice", opt_keys[0] if opt_keys else ""))
            norm_weights = [
                0.85 if k == chosen else 0.15 / max(1, len(opt_keys) - 1)
                for k in opt_keys
            ]
        best_idx = (
            max(range(len(opt_keys)), key=lambda i: norm_weights[i]) if opt_keys else 0
        )
        choice_id = str(item.get("choice", opt_keys[best_idx] if opt_keys else ""))
        if choice_id not in opt_keys and opt_keys:
            choice_id = opt_keys[best_idx]
        denom = max(1, len(opt_keys) - 1)
        norm = sum((i / denom) * p for i, p in enumerate(norm_weights))
        confidence = max(
            0.0,
            min(
                1.0,
                float(
                    item.get(
                        "confidence",
                        norm_weights[best_idx] if opt_keys else 0.5,
                    )
                ),
            ),
        )
        return DecisionAnswerResult(
            question_id=q.question_id,
            type=q.type,
            winning_option=choice_id,
            normalized_score=round(max(0.0, min(1.0, norm)), 4),
            confidence=round(confidence, 4),
            semaphore=score_to_semaphore(norm),
            probabilities=[
                DecisionOptionProbability(
                    option_id=k,
                    label=criteria.get(k, k),
                    probability=round(norm_weights[i], 4),
                )
                for i, k in enumerate(opt_keys)
            ],
        )

    @staticmethod
    def _build_score_answer(
        q: DecisionQuestionSpec, item: dict[str, Any]
    ) -> DecisionAnswerResult:
        raw_probs = item.get("probabilities") if isinstance(item.get("probabilities"), dict) else {}
        levels = q.score_criteria or ["0", "1"]
        n_levels = len(levels)
        max_level = max(1, n_levels - 1)
        raw_weights = [
            max(0.0, float(raw_probs.get(str(idx), 0.0))) for idx in range(n_levels)
        ]
        total_w = sum(raw_weights)
        raw_score = item.get("score")
        if total_w > 0:
            norm_weights = [w / total_w for w in raw_weights]
            fallback_score = sum(i * p for i, p in enumerate(norm_weights))
            expected_score = (
                float(raw_score)
                if isinstance(raw_score, (int, float))
                else fallback_score
            )
            expected_score = max(0.0, min(float(max_level), expected_score))
        else:
            expected_score = (
                float(raw_score)
                if isinstance(raw_score, (int, float))
                else (max_level / 2.0)
            )
            expected_score = max(0.0, min(float(max_level), expected_score))
            logits = [-abs(i - expected_score) * 2.0 for i in range(n_levels)]
            norm_weights = _softmax(logits)
        norm = max(0.0, min(1.0, expected_score / max_level))
        best_i = max(range(n_levels), key=lambda i: norm_weights[i])
        confidence = max(
            0.0,
            min(1.0, float(item.get("confidence", norm_weights[best_i]))),
        )
        return DecisionAnswerResult(
            question_id=q.question_id,
            type=q.type,
            winning_option=str(best_i),
            expected_score=round(expected_score, 4),
            normalized_score=round(norm, 4),
            confidence=round(confidence, 4),
            semaphore=score_to_semaphore(norm),
            probabilities=[
                DecisionOptionProbability(
                    option_id=str(i),
                    label=levels[i],
                    probability=round(norm_weights[i], 4),
                )
                for i in range(n_levels)
            ],
        )

    async def _post_json(
        self,
        url: str,
        headers: dict[str, str],
        payload: dict[str, Any],
        provider: DecisionProvider,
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

    @staticmethod
    def _normalize_external_decision_payload(
        questions: list[DecisionQuestionSpec],
        payload: dict[str, Any],
        provider: DecisionProvider,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        raw_answers = payload.get("answers", {})
        answers: dict[str, DecisionAnswerResult] = {}
        for q in questions:
            item = raw_answers.get(q.question_id)
            if not isinstance(item, dict):
                raise ProviderExecutionError(
                    f"Malformed {provider.value} answer for '{q.question_id}'.",
                    details={"provider": provider.value},
                )
            raw_probs = item.get("probabilities", {})
            probs = [
                DecisionOptionProbability(
                    option_id=str(k),
                    label=str(k),
                    probability=round(float(v), 4),
                )
                for k, v in raw_probs.items()
            ]
            norm_score = float(item.get("normalized_score", item.get("confidence", 0.5)))
            norm_score = max(0.0, min(1.0, norm_score))
            answers[q.question_id] = DecisionAnswerResult(
                question_id=q.question_id,
                type=q.type,
                winning_option=str(item.get("winning_option", item.get("choice", "0"))),
                noul_probability=item.get("noul"),
                expected_score=item.get("score"),
                normalized_score=round(norm_score, 4),
                confidence=round(float(item.get("confidence", norm_score)), 4),
                semaphore=score_to_semaphore(norm_score),
                probabilities=probs,
            )
        input_tokens = int(payload.get("input_tokens", 0) or 0)
        return answers, input_tokens

    def _evaluate_calibrated_fallback(
        self, request: DecisionEvaluationRequest
    ) -> dict[str, DecisionAnswerResult]:
        """Domain-agnostic, zero-token-cost calibrated rubric evaluator."""
        input_tokens, input_bigrams = _extract_features(request.input_text)

        answers: dict[str, DecisionAnswerResult] = {}
        for q in request.questions:
            if q.type == DecisionQuestionType.NOUL:
                if q.noul_true_description or q.noul_false_description:
                    score_true = _criteria_match_score(
                        input_tokens, input_bigrams, q.noul_true_description or ""
                    )
                    score_false = _criteria_match_score(
                        input_tokens, input_bigrams, q.noul_false_description or ""
                    )
                    logit = 2.2 * (score_true - score_false)
                else:
                    score_instr = _criteria_match_score(
                        input_tokens, input_bigrams, q.instructions
                    )
                    logit = 1.5 * (score_instr - 0.5) if score_instr > 0 else 0.0

                prob_true = max(0.01, min(0.99, 1.0 / (1.0 + math.exp(-logit))))
                confidence = max(prob_true, 1.0 - prob_true)
                answers[q.question_id] = DecisionAnswerResult(
                    question_id=q.question_id,
                    type=q.type,
                    winning_option="true" if prob_true >= 0.5 else "false",
                    noul_probability=round(prob_true, 4),
                    normalized_score=round(prob_true, 4),
                    confidence=round(confidence, 4),
                    semaphore=score_to_semaphore(prob_true),
                    probabilities=[
                        DecisionOptionProbability(
                            option_id="true",
                            label=q.noul_true_description or "true",
                            probability=round(prob_true, 4),
                        ),
                        DecisionOptionProbability(
                            option_id="false",
                            label=q.noul_false_description or "false",
                            probability=round(1.0 - prob_true, 4),
                        ),
                    ],
                )
                continue

            if q.type == DecisionQuestionType.CHOICE:
                criteria = q.choice_criteria or {}
                opt_ids = list(criteria.keys())
                logits: list[float] = []
                for idx, opt_id in enumerate(opt_ids):
                    match_score = _criteria_match_score(
                        input_tokens, input_bigrams, f"{opt_id} {criteria[opt_id]}"
                    )
                    logits.append(2.5 * match_score + 0.001 * idx)
                probs_vec = _softmax(logits)
                best_i = max(range(len(opt_ids)), key=lambda i: probs_vec[i])
                winning = opt_ids[best_i]
                confidence = probs_vec[best_i]
                denom = max(1, len(opt_ids) - 1)
                norm = sum((i / denom) * p for i, p in enumerate(probs_vec))
                answers[q.question_id] = DecisionAnswerResult(
                    question_id=q.question_id,
                    type=q.type,
                    winning_option=winning,
                    normalized_score=round(max(0.0, min(1.0, norm)), 4),
                    confidence=round(confidence, 4),
                    semaphore=score_to_semaphore(norm),
                    probabilities=[
                        DecisionOptionProbability(
                            option_id=opt_id,
                            label=criteria[opt_id],
                            probability=round(probs_vec[i], 4),
                        )
                        for i, opt_id in enumerate(opt_ids)
                    ],
                )
                continue

            # SCORE rubric
            levels = q.score_criteria or ["0", "1"]
            n_levels = len(levels)
            logits = []
            for idx, desc in enumerate(levels):
                match_score = _criteria_match_score(input_tokens, input_bigrams, desc)
                logits.append(2.5 * match_score + 0.001 * idx)
            probs_vec = _softmax(logits)
            expected_score = sum(i * p for i, p in enumerate(probs_vec))
            norm = expected_score / max(1, n_levels - 1)
            best_i = max(range(n_levels), key=lambda i: probs_vec[i])
            answers[q.question_id] = DecisionAnswerResult(
                question_id=q.question_id,
                type=q.type,
                winning_option=str(best_i),
                expected_score=round(expected_score, 4),
                normalized_score=round(max(0.0, min(1.0, norm)), 4),
                confidence=round(probs_vec[best_i], 4),
                semaphore=score_to_semaphore(norm),
                probabilities=[
                    DecisionOptionProbability(
                        option_id=str(i),
                        label=levels[i],
                        probability=round(probs_vec[i], 4),
                    )
                    for i in range(n_levels)
                ],
            )
        return answers
