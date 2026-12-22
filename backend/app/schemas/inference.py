"""Inference configuration and Dual Gateway execution contracts (System 1 & System 2)."""

import ipaddress
import re
from typing import Literal

from pydantic import Field, field_validator, model_validator

from app.schemas.common import (
    DecisionCriterionRole,
    DecisionProvider,
    DecisionQuestionType,
    EvaluatorInputFieldType,
    GenerativeProvider,
    GuardrailFailurePolicy,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    ModelTier,
    RagMode,
    ReasoningEffort,
    SemaphoreLevel,
    StrictBaseModel,
    WebSourceMode,
    sync_connection_pool,
)


def supported_efforts_for_model(
    model_name: str | None,
    model_tier: ModelTier = ModelTier.LOW,
    provider: str | None = None,
) -> list[ReasoningEffort]:
    """Return allowed ReasoningEffort options tailored to a specific model & endpoint/provider.

    Returns an empty list when no model is specified or the selected model/provider
    does not expose reasoning/thinking effort controls.
    """
    lower = (model_name or "").strip().lower()
    provider_lower = (provider or "").strip().lower()

    if (
        "gemini-decision" in lower
        or "clef" in lower
        or "jev-decision" in lower
        or "calibrated-rubric" in lower
        or provider_lower in {"gemini_decisions", "cloudflare_clef", "jev_api", "calibrated_fallback"}
    ):
        return []

    if not lower:
        return []

    if "argon" in lower or "carbon" in lower:
        return [
            ReasoningEffort.LOW,
            ReasoningEffort.MEDIUM,
            ReasoningEffort.HIGH,
        ]

    if "hydrogen" in lower or (
        provider_lower in {"", "gemini_ai_studio", "vertex_ai"}
        and any(
            kw in lower
            for kw in ("gemini-2.5", "gemini-3", "gemini-4", "flash-thinking", "thinking")
        )
    ):
        return [
            ReasoningEffort.MINIMAL,
            ReasoningEffort.LOW,
            ReasoningEffort.MEDIUM,
            ReasoningEffort.HIGH,
            ReasoningEffort.XHIGH,
        ]

    if provider_lower == "ollama_local" or ":" in lower:
        if any(kw in lower for kw in ("qwen3", "deepseek-r1", "qwq", "gpt-oss", "thinking")):
            return [
                ReasoningEffort.MINIMAL,
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            ]
        return []

    if provider_lower in {"", "byok_openai_compatible"}:
        if any(kw in lower for kw in ("qwen3", "thinking")):
            return [
                ReasoningEffort.MINIMAL,
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            ]
        if any(kw in lower for kw in ("o1", "o3", "o4", "deepseek-r1", "qwq")):
            return [
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            ]
        if any(kw in lower for kw in ("gpt-5", "gpt-6")):
            return [
                ReasoningEffort.MINIMAL,
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
                ReasoningEffort.XHIGH,
            ]

    return []


def clamp_reasoning_effort(
    model_name: str | None,
    effort: ReasoningEffort | None,
    *,
    model_tier: ModelTier = ModelTier.LOW,
    provider: str | None = None,
    preferred_fallback: tuple[ReasoningEffort, ...] = (),
    default_if_none: bool = False,
) -> ReasoningEffort | None:
    """Clamp an optional ReasoningEffort to options supported by model_name/provider."""
    allowed = supported_efforts_for_model(
        model_name, model_tier=model_tier, provider=provider
    )
    if not allowed:
        return None
    if effort is not None and effort in allowed:
        return effort
    if effort is None and not default_if_none:
        return None
    for candidate in preferred_fallback:
        if candidate in allowed:
            return candidate
    return allowed[0]


def validate_model_and_effort(
    model_name: str | None,
    model_tier: ModelTier,
    reasoning_effort: ReasoningEffort | None,
    provider: str | None = None,
) -> None:
    """Validate that per-model reasoning effort is supported by the selected model/endpoint."""
    if reasoning_effort is None:
        return
    clean_model = (model_name or "").strip()
    provider_lower = (provider or "").strip().lower()
    if clean_model:
        allowed = supported_efforts_for_model(clean_model, model_tier, provider=provider)
        target = clean_model
        is_argon_or_carbon = "argon" in clean_model.lower() or "carbon" in clean_model.lower()
    else:
        if provider_lower in {
            "gemini_decisions",
            "cloudflare_clef",
            "jev_api",
            "calibrated_fallback",
        }:
            allowed = []
        elif model_tier in {ModelTier.MID, ModelTier.HIGH}:
            allowed = [
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            ]
        else:
            allowed = [
                ReasoningEffort.MINIMAL,
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
                ReasoningEffort.XHIGH,
            ]
        target = f"tier:{model_tier.value}"
        is_argon_or_carbon = model_tier in {ModelTier.MID, ModelTier.HIGH}

    if not allowed or reasoning_effort not in allowed:
        if is_argon_or_carbon:
            raise ValueError(
                f"Reasoning effort '{reasoning_effort.value}' is only supported on "
                f"hydrogen (low tier), not on '{target}'."
            )
        raise ValueError(
            f"Reasoning effort '{reasoning_effort.value}' is not supported on '{target}' "
            f"(allowed: {[e.value for e in allowed]})."
        )


class RateLimitPolicy(StrictBaseModel):
    """Per-IP and daily quota limits enforced on the public Data Plane."""

    requests_per_minute: int = Field(default=30, ge=1, le=600)
    requests_per_day: int = Field(default=500, ge=1, le=50000)
    burst_limit: int = Field(default=10, ge=1, le=100)


class CachePolicy(StrictBaseModel):
    """SHA-256 deterministic response cache settings."""

    enabled: bool = Field(default=True)
    ttl_seconds: int = Field(default=3600, ge=0, le=2592000)
    hash_algorithm: Literal["sha256"] = Field(default="sha256")


class FallbackPolicy(StrictBaseModel):
    """Circuit-breaker and failover policy across providers."""

    circuit_breaker_enabled: bool = Field(default=True)
    failure_threshold: int = Field(default=3, ge=1, le=20)
    cooldown_seconds: int = Field(default=60, ge=5, le=3600)
    fallback_providers: list[str] = Field(
        default_factory=list,
        description="Ordered list of fallback provider identifiers.",
    )


class MultimodalAttachment(StrictBaseModel):
    """Image reference attached to Control Plane prompts or optional Data Plane runtime."""

    source_id: str = Field(..., min_length=1, max_length=128)
    mime_type: str = Field(..., min_length=3, max_length=128)
    gcs_object_path: str | None = Field(default=None, max_length=512)
    cdn_url: str | None = Field(default=None, max_length=2048)
    inline_base64: str | None = Field(default=None, max_length=8000000, repr=False)
    alt_text: str = Field(default="", max_length=512)


class GlobalDecisionScore(StrictBaseModel):
    """Weighted global evaluation score computed across all Decision criteria."""

    weighted_score: float = Field(..., ge=0.0, le=1.0)
    percentage: int = Field(..., ge=0, le=100)
    semaphore: SemaphoreLevel
    total_weight: float = Field(..., ge=0.0)
    criteria_count: int = Field(..., ge=1)


class EvaluatorInputField(StrictBaseModel):
    """Single domain-tailored input field rendered inside the System 1 Evaluator."""

    field_id: str = Field(..., min_length=1, max_length=64, pattern=r"^[a-zA-Z0-9_-]+$")
    field_type: EvaluatorInputFieldType = Field(default=EvaluatorInputFieldType.TEXT)
    label_es: str = Field(..., min_length=1, max_length=200)
    label_en: str = Field(..., min_length=1, max_length=200)
    placeholder_es: str = Field(default="", max_length=300)
    placeholder_en: str = Field(default="", max_length=300)
    required: bool = Field(default=False)
    options: list[str] = Field(default_factory=list)
    options_es: list[str] = Field(default_factory=list)
    options_en: list[str] = Field(default_factory=list)
    min_value: float | None = None
    max_value: float | None = None
    unit: str | None = Field(default=None, max_length=32)


class EvaluatorInputSchema(StrictBaseModel):
    """Adaptive form & optional A/B comparison schema for System 1 Evaluator widgets."""

    fields: list[EvaluatorInputField] = Field(default_factory=list)
    supports_comparison: bool = Field(default=False)
    comparison_label_a_es: str = Field(default="Opción A", max_length=80)
    comparison_label_a_en: str = Field(default="Option A", max_length=80)
    comparison_label_b_es: str = Field(default="Opción B", max_length=80)
    comparison_label_b_en: str = Field(default="Option B", max_length=80)
    submit_label_es: str = Field(default="Evaluar", max_length=80)
    submit_label_en: str = Field(default="Evaluate", max_length=80)
    example_input_es: str | None = Field(default=None, max_length=1500)
    example_input_en: str | None = Field(default=None, max_length=1500)
    example_comparison_es: str | None = Field(default=None, max_length=1500)
    example_comparison_en: str | None = Field(default=None, max_length=1500)


_ALLOWED_DOMAIN_RE = re.compile(
    r"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$"
)
_BLOCKED_DOMAIN_SUFFIXES = (".local", ".internal", ".localhost", ".arpa", ".lan", ".home")


class WebContextSubmodulesConfig(StrictBaseModel):
    """Shared optional live web enrichment submodules for Evaluator and RAG sections."""

    enable_url_fetch: bool = Field(default=False)
    enable_web_search: bool = Field(default=False)
    completeness_check_enabled: bool = Field(default=True)
    allowed_domains: list[str] = Field(default_factory=list, max_length=25)
    cache_ttl_seconds: int = Field(default=900, ge=60, le=86400)

    @field_validator("allowed_domains", mode="before")
    @classmethod
    def _validate_allowed_domains(cls, raw_domains: object) -> list[str]:
        if raw_domains is None:
            return []
        if not isinstance(raw_domains, list):
            raise ValueError("allowed_domains must be a list of domain strings.")
        normalized: list[str] = []
        for entry in raw_domains:
            item = str(entry or "").strip().lower()
            if not item:
                continue
            item = re.sub(r"^https?://", "", item)
            item = item.split("/", 1)[0].split("?", 1)[0].split(":", 1)[0].strip(".")
            if not item:
                continue
            try:
                ipaddress.ip_address(item)
            except ValueError:
                pass
            else:
                raise ValueError(f"IP literals are not allowed in allowed_domains: '{item}'.")
            if (
                item in {"localhost", "metadata", "metadata.google.internal"}
                or any(item.endswith(sfx) for sfx in _BLOCKED_DOMAIN_SUFFIXES)
                or not _ALLOWED_DOMAIN_RE.match(item)
            ):
                raise ValueError(f"Invalid or unsafe public domain in allowed_domains: '{item}'.")
            if item not in normalized:
                normalized.append(item)
        return normalized


class RetrievedWebSource(StrictBaseModel):
    """Verified public web source fetched or grounded during a visitor action."""

    url: str = Field(..., min_length=8, max_length=2048)
    title: str = Field(default="", max_length=256)
    mode: WebSourceMode
    snippet: str = Field(default="", max_length=800)
    cached: bool = Field(default=False)


class DecisionQuestionSpec(StrictBaseModel):
    """Structured decision question compatible with gemini-decision-1, Clef, and Jev."""

    question_id: str = Field(
        ...,
        min_length=1,
        max_length=64,
        pattern=r"^[a-zA-Z0-9_-]+$",
    )
    type: DecisionQuestionType = Field(
        ...,
        description="Question mode: noul (boolean), choice (single-select), score (rubric).",
    )
    criterion_role: DecisionCriterionRole = Field(
        default=DecisionCriterionRole.COMPONENT,
        description="Presentation role: component (scored), alert (warning flag), or verdict (overall tier).",
    )
    instructions: str = Field(..., min_length=1, max_length=4000)
    label: str | None = Field(default=None, max_length=200)
    title_es: str | None = Field(default=None, max_length=200)
    title_en: str | None = Field(default=None, max_length=200)
    weight: float = Field(default=1.0, ge=0.0, le=100.0)
    noul_true_description: str | None = Field(
        default=None,
        description="Optional criteria description for true outcome when type='noul'.",
    )
    noul_false_description: str | None = Field(
        default=None,
        description="Optional criteria description for false outcome when type='noul'.",
    )
    choice_criteria: dict[str, str] | None = Field(
        default=None,
        description="Map of option_id -> rubric description (2..255 items) when type='choice'.",
    )
    score_criteria: list[str] | None = Field(
        default=None,
        description="Ordered rubric levels from lowest (0) to highest (N-1) when type='score'.",
    )

    @model_validator(mode="after")
    def validate_criteria_for_type(self) -> "DecisionQuestionSpec":
        """Ensure type-specific rubric or option criteria are well-formed."""
        if self.type == DecisionQuestionType.CHOICE:
            if not self.choice_criteria or not (2 <= len(self.choice_criteria) <= 255):
                raise ValueError("choice questions require between 2 and 255 choice_criteria items.")
            for opt_id in self.choice_criteria:
                if not opt_id.strip():
                    raise ValueError("choice_criteria option IDs must be non-empty.")
        elif self.type == DecisionQuestionType.SCORE:
            if not self.score_criteria or not (2 <= len(self.score_criteria) <= 255):
                raise ValueError("score questions require between 2 and 255 score_criteria levels.")
            for level_desc in self.score_criteria:
                if not level_desc.strip():
                    raise ValueError("score_criteria level descriptions must be non-empty.")
        return self


class InferenceBinding(StrictBaseModel):
    """Per-widget inference routing, quota, fallback, and cache specification."""

    binding_id: str = Field(..., min_length=1, max_length=128)
    widget_id: str = Field(..., min_length=1, max_length=128)
    plane: InferencePlane = Field(default=InferencePlane.DATA_PLANE)
    engine_type: InferenceEngineType
    connection_id: str | None = Field(default=None, max_length=128)
    connection_name: str | None = Field(default=None, max_length=128)
    connection_ids: list[str] = Field(default_factory=list, max_length=3)
    connection_names: list[str] = Field(default_factory=list, max_length=3)
    section_id: str | None = Field(default=None, max_length=128)
    primary_provider: DecisionProvider | GenerativeProvider | Literal["firestore_native"]
    model_name: str = Field(..., min_length=1, max_length=128)
    model_tier: ModelTier = Field(
        default=ModelTier.LOW,
        description="Model tier selector: low (hydrogen default), mid (argon), high (carbon).",
    )
    reasoning_effort: ReasoningEffort | None = Field(
        default=None,
        description="Optional per-model thinking effort applied only when the selected model supports it.",
    )
    use_vertex_ai: bool = Field(
        default=False,
        description="Toggle between Vertex AI (true) and Google AI Studio Free Tier (false).",
    )
    system_instructions: str | None = Field(default=None, max_length=4000)
    decision_questions: list[DecisionQuestionSpec] = Field(default_factory=list)
    evaluator_input_schema: EvaluatorInputSchema | None = Field(default=None)
    rag_mode: RagMode = Field(default=RagMode.MARKDOWN_ASSISTANT)
    latex_pdf_mode: bool = Field(default=False)
    latex_template: str = Field(default="", max_length=24000)
    reference_context_text: str | None = Field(default=None, max_length=16000)
    reference_images: list[MultimodalAttachment] = Field(default_factory=list)
    pass_images_at_runtime: bool = Field(default=False)
    task_guardrail_instructions: str | None = Field(default=None, max_length=4000)
    guardrail_system1_enabled: bool = Field(default=True)
    guardrail_connection_id: str | None = Field(default=None, max_length=128)
    guardrail_failure_policy: GuardrailFailurePolicy = Field(
        default=GuardrailFailurePolicy.FAIL_OPEN
    )
    web_context_config: WebContextSubmodulesConfig = Field(
        default_factory=WebContextSubmodulesConfig
    )
    include_sync_sources: bool = Field(
        default=False,
        description="When true, Data Plane RAG retrieval also includes chunks indexed by sync_sources sections on the same site (independent by default).",
    )
    rag_collection: str | None = Field(default=None, max_length=128)
    top_k: int = Field(default=4, ge=1, le=20)
    temperature: float = Field(default=0.2, ge=0.0, le=2.0)
    max_output_tokens: int = Field(default=8192, ge=0, le=32768)
    rate_limit: RateLimitPolicy = Field(default_factory=RateLimitPolicy)
    cache: CachePolicy = Field(default_factory=CachePolicy)
    fallback: FallbackPolicy = Field(default_factory=FallbackPolicy)

    @model_validator(mode="after")
    def validate_binding_effort(self) -> "InferenceBinding":
        """Ensure generative widget binding uses a valid effort and synchronized rag_mode."""
        if self.latex_pdf_mode and self.rag_mode != RagMode.LATEX_DOCUMENT:
            object.__setattr__(self, "rag_mode", RagMode.LATEX_DOCUMENT)
        elif self.rag_mode == RagMode.LATEX_DOCUMENT and not self.latex_pdf_mode:
            object.__setattr__(self, "latex_pdf_mode", True)
        if self.connection_ids or self.connection_id:
            cid, cname, cids, cnames = sync_connection_pool(
                self.connection_id,
                self.connection_name,
                self.connection_ids,
                self.connection_names,
            )
            object.__setattr__(self, "connection_id", cid)
            object.__setattr__(self, "connection_name", cname)
            object.__setattr__(self, "connection_ids", cids)
            object.__setattr__(self, "connection_names", cnames)
        if (
            self.reasoning_effort is not None
            and self.engine_type
            not in {
                InferenceEngineType.DATABASE_ONLY,
                InferenceEngineType.DECISION_MODEL,
            }
        ):
            validate_model_and_effort(
                self.model_name,
                self.model_tier,
                self.reasoning_effort,
                provider=str(self.primary_provider),
            )
        return self


class DecisionEvaluationRequest(StrictBaseModel):
    """Input payload for System 1 parallel decision evaluation."""

    site_id: str = Field(default="global", min_length=1, max_length=128)
    widget_id: str = Field(default="decision-widget", min_length=1, max_length=128)
    plane: InferencePlane = Field(default=InferencePlane.DATA_PLANE)
    connection_id: str | None = Field(default=None, max_length=128)
    provider: DecisionProvider | None = Field(
        default=None,
        description="Explicit System 1 provider override.",
    )
    model_name: str | None = Field(default=None, max_length=128)
    input_text: str = Field(
        ...,
        min_length=1,
        max_length=100000,
        description="Shared context evaluated once across all questions.",
    )
    multimodal_refs: list[MultimodalAttachment] = Field(default_factory=list)
    questions: list[DecisionQuestionSpec] = Field(..., min_length=1, max_length=1000)
    fallback_providers: list[DecisionProvider] = Field(
        default_factory=lambda: [
            DecisionProvider.CLOUDFLARE_CLEF,
            DecisionProvider.JEV_API,
            DecisionProvider.CALIBRATED_FALLBACK,
        ]
    )
    use_cache: bool = Field(default=True)
    client_ip: str | None = Field(default=None, max_length=64)
    rate_limit_per_min_override: int | None = Field(default=None, ge=1, le=600)


class DecisionOptionProbability(StrictBaseModel):
    """Calibrated probability associated with a candidate choice or rubric level."""

    option_id: str
    label: str | None = None
    probability: float = Field(..., ge=0.0, le=1.0)


class DecisionAnswerResult(StrictBaseModel):
    """Calibrated result for a single System 1 decision question."""

    question_id: str
    type: DecisionQuestionType
    winning_option: str
    noul_probability: float | None = Field(default=None, ge=0.0, le=1.0)
    expected_score: float | None = Field(default=None, ge=0.0)
    normalized_score: float = Field(..., ge=0.0, le=1.0)
    confidence: float = Field(..., ge=0.0, le=1.0)
    semaphore: SemaphoreLevel
    probabilities: list[DecisionOptionProbability] = Field(default_factory=list)


class DecisionEvaluationResponse(StrictBaseModel):
    """Unified output from Gemini Decisions API, Clef, Jev, or Calibrated Fallback."""

    request_id: str
    plane: InferencePlane
    provider_used: DecisionProvider
    model_used: str
    answers: dict[str, DecisionAnswerResult]
    global_score: GlobalDecisionScore | None = Field(default=None)
    input_tokens: int = Field(default=0, ge=0)
    output_tokens: int = Field(
        default=0,
        le=0,
        description="System 1 decision models never generate or bill output tokens.",
    )
    latency_ms: float = Field(..., ge=0.0)
    cached: bool = Field(default=False)
    cache_key_sha256: str
    fallback_triggered: bool = Field(default=False)


class GenerativeSynthesisRequest(StrictBaseModel):
    """Input payload for System 2 generative synthesis (Gemini / Vertex / Ollama / BYOK)."""

    site_id: str = Field(default="global", min_length=1, max_length=128)
    widget_id: str = Field(default="generative-widget", min_length=1, max_length=128)
    plane: InferencePlane = Field(default=InferencePlane.DATA_PLANE)
    connection_id: str | None = Field(default=None, max_length=128)
    connection_ids: list[str] = Field(default_factory=list, max_length=3)
    provider: GenerativeProvider | None = Field(default=None)
    model_name: str | None = Field(default=None, max_length=128)
    model_tier: ModelTier = Field(
        default=ModelTier.LOW,
        description="Model tier when model_name is omitted: low (hydrogen), mid (argon), high (carbon).",
    )
    reasoning_effort: ReasoningEffort | None = Field(
        default=None,
        description="Optional per-model ThinkingConfig effort applied only when supported.",
    )
    use_vertex_ai: bool | None = Field(
        default=None,
        description="Overrides global USE_VERTEX_AI switch for this request.",
    )
    system_instruction: str | None = Field(default=None, max_length=8000)
    prompt: str = Field(..., min_length=1, max_length=100000)
    multimodal_refs: list[MultimodalAttachment] = Field(default_factory=list)
    rag_context: list[str] = Field(default_factory=list)
    response_locale: LocaleCode = Field(default=LocaleCode.ES)
    temperature: float = Field(default=0.2, ge=0.0, le=2.0)
    max_output_tokens: int = Field(default=1024, ge=1, le=65536)
    response_mime_type: str | None = Field(default=None, max_length=64)
    byok_api_key: str | None = Field(
        default=None,
        repr=False,
        description="Internal Control Plane BYOK key override (never accepted from public visitors or persisted).",
    )
    fallback_providers: list[GenerativeProvider] = Field(
        default_factory=lambda: [
            GenerativeProvider.GEMINI_AI_STUDIO,
            GenerativeProvider.OLLAMA_LOCAL,
        ]
    )
    use_cache: bool = Field(default=True)
    client_ip: str | None = Field(default=None, max_length=64)
    rate_limit_per_min_override: int | None = Field(default=None, ge=1, le=600)

    @model_validator(mode="after")
    def validate_request_effort(self) -> "GenerativeSynthesisRequest":
        """Validate that reasoning_effort is supported by the selected model/endpoint."""
        if self.reasoning_effort is not None:
            validate_model_and_effort(
                self.model_name,
                self.model_tier,
                self.reasoning_effort,
                provider=self.provider.value if self.provider else None,
            )
        return self


class GenerativeSynthesisResponse(StrictBaseModel):
    """Output payload returned by System 2 generative providers."""

    request_id: str
    plane: InferencePlane
    provider_used: GenerativeProvider
    model_used: str
    output_text: str
    input_tokens: int = Field(default=0, ge=0)
    output_tokens: int = Field(default=0, ge=0)
    finish_reason: str | None = Field(default=None)
    latency_ms: float = Field(..., ge=0.0)
    cached: bool = Field(default=False)
    cache_key_sha256: str
    fallback_triggered: bool = Field(default=False)


class EmbeddingRequest(StrictBaseModel):
    """Input payload for generating vector embeddings."""

    site_id: str = Field(default="global", min_length=1, max_length=128)
    plane: InferencePlane = Field(default=InferencePlane.CONTROL_PLANE)
    connection_id: str | None = Field(default=None, max_length=128)
    connection_ids: list[str] = Field(default_factory=list, max_length=3)
    provider: GenerativeProvider | None = Field(default=None)
    model_name: str | None = Field(default=None, max_length=128)
    texts: list[str] = Field(..., min_length=1, max_length=100)
    use_vertex_ai: bool | None = Field(default=None)
    client_ip: str = Field(default="global", max_length=128)


class EmbeddingResponse(StrictBaseModel):
    """Vector embedding output payload."""

    provider_used: GenerativeProvider
    model_used: str
    dimensions: int = Field(..., ge=1)
    vectors: list[list[float]]
    latency_ms: float = Field(..., ge=0.0)
