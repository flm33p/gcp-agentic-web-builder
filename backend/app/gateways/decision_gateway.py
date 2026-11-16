"""System 1 Decision Gateway: Gemini Decisions API (gemini-decision-1), Clef, Jev, and Calibrated Fallback."""

from __future__ import annotations

import math
import re
from typing import Any

import httpx
from google import genai

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.schemas.common import (
    DecisionProvider,
    DecisionQuestionType,
    SemaphoreLevel,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    DecisionEvaluationRequest,
    DecisionOptionProbability,
    DecisionQuestionSpec,
)

_POSITIVE_HINTS = {
    "rtx",
    "oled",
    "nvme",
    "ssd",
    "32gb",
    "64gb",
    "m3",
    "m4",
    "ryzen 9",
    "core i9",
    "ultra 9",
    "strong",
    "fuerte",
    "excelente",
    "alto",
    "alta",
    "pro",
    "fast",
    "dedicated",
    "dedicada",
}
_NEGATIVE_HINTS = {
    "4gb",
    "8gb",
    "hdd",
    "celeron",
    "pentium",
    "integrated",
    "integrada",
    "weak",
    "flojo",
    "bajo",
    "baja",
    "slow",
    "lento",
    "tn panel",
}


def score_to_semaphore(normalized_score: float) -> SemaphoreLevel:
    """Map a [0, 1] score into green (strong), amber (medium), or red (weak)."""
    if normalized_score >= 0.70:
        return SemaphoreLevel.STRONG
    if normalized_score >= 0.40:
        return SemaphoreLevel.MEDIUM
    return SemaphoreLevel.WEAK


def _softmax(logits: list[float]) -> list[float]:
    """Numerically stable softmax returning calibrated probabilities summing to 1.0."""
    max_logit = max(logits)
    exps = [math.exp(val - max_logit) for val in logits]
    total = sum(exps)
    return [val / total for val in exps]


def _tokenize(text: str) -> set[str]:
    return set(re.findall(r"[a-z0-9áéíóúñ]+", text.lower()))


class DecisionGateway:
    """Executes single-pass, zero-output-token System 1 decision evaluations."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client

    def is_configured(self, provider: DecisionProvider) -> bool:
        """Check whether credentials or local execution are available for a provider."""
        if provider == DecisionProvider.GEMINI_DECISIONS:
            return bool(self._settings.gemini_api_key)
        if provider == DecisionProvider.CLOUDFLARE_CLEF:
            return bool(
                self._settings.cloudflare_account_id
                and self._settings.cloudflare_api_token
            )
        if provider == DecisionProvider.JEV_API:
            return bool(self._settings.jev_api_key and self._settings.jev_api_url)
        return provider == DecisionProvider.CALIBRATED_FALLBACK

    def default_model_for(self, provider: DecisionProvider) -> str:
        """Return default model identifier for a System 1 provider."""
        if provider == DecisionProvider.GEMINI_DECISIONS:
            return self._settings.gemini_decision_model
        if provider == DecisionProvider.CLOUDFLARE_CLEF:
            return self._settings.cf_clef_model
        if provider == DecisionProvider.JEV_API:
            return "jev-decision-v1"
        return "calibrated-rubric-heuristic-v1"

    async def evaluate(
        self,
        request: DecisionEvaluationRequest,
        provider: DecisionProvider,
        model_name: str,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        """Run decision evaluation on a specific System 1 provider.

        Returns (answers_by_question_id, input_tokens). Output tokens are always 0.
        """
        if provider == DecisionProvider.GEMINI_DECISIONS:
            return await self._evaluate_gemini_decisions(request, model_name)
        if provider == DecisionProvider.CLOUDFLARE_CLEF:
            return await self._evaluate_cloudflare_clef(request, model_name)
        if provider == DecisionProvider.JEV_API:
            return await self._evaluate_jev_api(request, model_name)
        return self._evaluate_calibrated_fallback(request), max(
            1, len(request.input_text) // 4
        )

    async def _evaluate_gemini_decisions(
        self,
        request: DecisionEvaluationRequest,
        model_name: str,
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        if not self._settings.gemini_api_key:
            raise ProviderExecutionError(
                "GEMINI_API_KEY is not configured for Gemini Decisions API.",
                details={"provider": DecisionProvider.GEMINI_DECISIONS.value},
            )

        client = genai.Client(
            api_key=self._settings.gemini_api_key,
            http_options={"api_version": "v1beta"},
        )
        questions_payload: dict[str, dict[str, Any]] = {}
        for q in request.questions:
            questions_payload[q.question_id] = self._to_gemini_question_param(q)

        try:
            response = await client.aio.decisions.create(
                model=model_name,
                input=request.input_text,
                questions=questions_payload,
            )
        except Exception as exc:
            raise ProviderExecutionError(
                f"Gemini Decisions API call failed: {exc}",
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
            # Derive normalized quality score from option ordering or winning confidence
            opt_keys = list(criteria.keys())
            if choice_id in opt_keys and len(opt_keys) > 1:
                idx = opt_keys.index(choice_id)
                norm = idx / (len(opt_keys) - 1) if choice_id not in {"strong", "medium", "weak"} else {
                    "strong": 0.9,
                    "medium": 0.55,
                    "weak": 0.2,
                }[choice_id]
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
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        if not (
            self._settings.cloudflare_account_id
            and self._settings.cloudflare_api_token
        ):
            raise ProviderExecutionError(
                "Cloudflare Workers AI credentials are not configured for Clef.",
                details={"provider": DecisionProvider.CLOUDFLARE_CLEF.value},
            )

        url = (
            "https://api.cloudflare.com/client/v4/accounts/"
            f"{self._settings.cloudflare_account_id}/ai/run/{model_name}"
        )
        headers = {"Authorization": f"Bearer {self._settings.cloudflare_api_token}"}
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
    ) -> tuple[dict[str, DecisionAnswerResult], int]:
        if not self._settings.jev_api_key:
            raise ProviderExecutionError(
                "JEV_API_KEY is not configured for Jev Decision API.",
                details={"provider": DecisionProvider.JEV_API.value},
            )

        headers = {"Authorization": f"Bearer {self._settings.jev_api_key}"}
        payload = {
            "model": model_name,
            "input": request.input_text,
            "questions": [q.model_dump(mode="json") for q in request.questions],
        }
        data = await self._post_json(
            self._settings.jev_api_url, headers, payload, DecisionProvider.JEV_API
        )
        return self._normalize_external_decision_payload(
            request.questions, data, DecisionProvider.JEV_API
        )

    async def _post_json(
        self,
        url: str,
        headers: dict[str, str],
        payload: dict[str, Any],
        provider: DecisionProvider,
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
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds
                ) as client:
                    resp = await client.post(url, headers=headers, json=payload)
            resp.raise_for_status()
            return dict(resp.json())
        except Exception as exc:
            raise ProviderExecutionError(
                f"{provider.value} HTTP call failed: {exc}",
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
        """Deterministic, zero-token-cost calibrated rubric evaluator."""
        input_tokens = _tokenize(request.input_text)
        pos_hits = len(input_tokens & _POSITIVE_HINTS)
        neg_hits = len(input_tokens & _NEGATIVE_HINTS)
        base_sentiment = max(-2.0, min(2.0, (pos_hits - neg_hits) * 0.6))

        answers: dict[str, DecisionAnswerResult] = {}
        for q in request.questions:
            if q.type == DecisionQuestionType.NOUL:
                true_tokens = _tokenize(
                    f"{q.instructions} {q.noul_true_description or ''}"
                )
                false_tokens = _tokenize(q.noul_false_description or "")
                overlap_true = len(input_tokens & true_tokens)
                overlap_false = len(input_tokens & false_tokens)
                logit = 0.35 * (overlap_true - overlap_false) + 0.45 * base_sentiment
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
                    opt_tokens = _tokenize(f"{opt_id} {criteria[opt_id]}")
                    overlap = len(input_tokens & opt_tokens)
                    bias = 0.0
                    if opt_id.lower() in {"strong", "fuerte", "high"}:
                        bias = 0.5 * base_sentiment
                    elif opt_id.lower() in {"weak", "flojo", "low"}:
                        bias = -0.5 * base_sentiment
                    logits.append(1.1 * overlap + bias + 0.01 * (len(opt_ids) - idx))
                probs_vec = _softmax(logits)
                best_i = max(range(len(opt_ids)), key=lambda i: probs_vec[i])
                winning = opt_ids[best_i]
                confidence = probs_vec[best_i]
                if winning.lower() in {"strong", "fuerte"}:
                    norm = max(0.72, confidence)
                elif winning.lower() in {"medium", "medio"}:
                    norm = 0.55
                elif winning.lower() in {"weak", "flojo"}:
                    norm = min(0.32, 1.0 - confidence)
                else:
                    norm = (len(opt_ids) - 1 - best_i) / max(1, len(opt_ids) - 1)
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
            levels = q.score_criteria or ["weak", "medium", "strong"]
            n_levels = len(levels)
            logits = []
            for idx, desc in enumerate(levels):
                level_tokens = _tokenize(desc)
                overlap = len(input_tokens & level_tokens)
                center = (idx / max(1, n_levels - 1)) - 0.5
                logits.append(1.1 * overlap + 1.4 * center * base_sentiment)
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
