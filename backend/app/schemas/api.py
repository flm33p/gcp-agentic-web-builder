"""REST API request and response contracts frozen in OpenAPI 3.1."""

from datetime import datetime
from typing import Any

from pydantic import Field, field_validator, model_validator

from app.schemas.blueprint import ContextSource, SiteBlueprint
from app.schemas.common import (
    DecisionProvider,
    DeploymentTarget,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    ModelTier,
    PlannedSectionType,
    ReasoningEffort,
    SecretProviderKey,
    SecretStorageTarget,
    SiteStatus,
    StrictBaseModel,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    DecisionQuestionSpec,
    validate_model_and_effort,
)
from app.schemas.site_spec import SiteSpec


class ProviderHealthStatus(StrictBaseModel):
    """Health and circuit-breaker telemetry for an AI provider."""

    provider_id: str
    system_tier: str
    configured: bool
    circuit_open: bool
    consecutive_failures: int = Field(default=0, ge=0)


class QuotaPlaneSnapshot(StrictBaseModel):
    """Isolated usage counters per execution plane."""

    plane: InferencePlane
    total_requests: int = Field(default=0, ge=0)
    cache_hits: int = Field(default=0, ge=0)
    rate_limited_requests: int = Field(default=0, ge=0)
    total_input_tokens: int = Field(default=0, ge=0)
    total_output_tokens: int = Field(default=0, ge=0)


class HealthResponse(StrictBaseModel):
    """Service healthcheck payload for Cloud Run and Admin dashboard."""

    status: str = Field(default="ok")
    service: str = Field(default="gcp-agentic-web-builder-backend")
    version: str = Field(default="0.1.0")
    environment: str
    use_vertex_ai: bool
    providers: list[ProviderHealthStatus]
    control_plane_quota: QuotaPlaneSnapshot
    data_plane_quota: QuotaPlaneSnapshot
    timestamp: datetime


class SiteSummary(StrictBaseModel):
    """Compact site descriptor for Admin listings and MCP status queries."""

    site_id: str
    blueprint_id: str | None = None
    subdomain: str
    site_title: str
    status: SiteStatus
    theme: StyleTheme
    deployment_target: DeploymentTarget = Field(default=DeploymentTarget.GCP_PRIMARY)
    is_root_portfolio: bool = Field(default=False)
    maintenance_mode: bool = Field(default=False)
    live_urls: list[str] = Field(default_factory=list)
    last_synced_at: datetime | None = None
    published_version: int | None = None
    estimated_monthly_cost_usd: float = Field(default=0.0, ge=0.0)


class ListSitesResponse(StrictBaseModel):
    """Paginated list of managed websites."""

    sites: list[SiteSummary]
    total: int = Field(..., ge=0)


class PlanSummary(StrictBaseModel):
    """Compact persisted SiteBlueprint descriptor for Revisar Planes listing."""

    blueprint_id: str
    site_id: str
    subdomain: str
    site_title: str
    recommended_theme: StyleTheme
    deployment_target: DeploymentTarget = Field(default=DeploymentTarget.GCP_PRIMARY)
    sections_count: int = Field(default=0, ge=0)
    sources_count: int = Field(default=0, ge=0)
    has_published_site: bool = Field(default=False)
    created_at: datetime
    updated_at: datetime


class ListPlansResponse(StrictBaseModel):
    """Persisted SiteBlueprint catalog stored in Firestore."""

    plans: list[PlanSummary]
    total: int = Field(..., ge=0)


class DuplicatePlanRequest(StrictBaseModel):
    """Optional overrides when duplicating a persisted SiteBlueprint."""

    new_site_id: str | None = Field(default=None, min_length=1, max_length=128)
    new_subdomain: str | None = Field(
        default=None,
        min_length=1,
        max_length=63,
        pattern=r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$",
    )
    new_site_title: str | None = Field(default=None, min_length=1, max_length=200)


class UpdateSiteStateRequest(StrictBaseModel):
    """Toggle maintenance mode or assign the single root portfolio flag."""

    maintenance_mode: bool | None = None
    is_root_portfolio: bool | None = None


class SiteStateUpdateResponse(StrictBaseModel):
    """Result after updating site maintenance or root portfolio assignment."""

    site_spec: SiteSpec
    summary: SiteSummary
    previous_root_site_id: str | None = None
    cloudflare_republished: bool = Field(default=False)


class DeleteResourceResponse(StrictBaseModel):
    """Confirmation payload after deleting a persisted plan or published site."""

    deleted: bool = Field(default=True)
    resource_id: str
    resource_type: str
    message: str = Field(default="Resource deleted successfully.")


class ResolveSiteResponse(StrictBaseModel):
    """Public tenant resolution payload for Astro web_engine (root or subdomain)."""

    found: bool = Field(default=False)
    maintenance_mode: bool = Field(default=False)
    is_root_portfolio: bool = Field(default=False)
    reason: str = Field(default="ok")
    site_id: str | None = None
    subdomain: str | None = None
    site_title: str | None = None
    site_spec: SiteSpec | None = None


class PlanSiteRequest(StrictBaseModel):
    """Input sent by Admin Flutter Web to generate a SiteBlueprint via /plan."""

    site_id: str = Field(..., min_length=1, max_length=128)
    subdomain: str | None = Field(
        default=None,
        max_length=63,
        pattern=r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$",
    )
    site_title: str = Field(..., min_length=1, max_length=200)
    goal_prompt: str = Field(..., min_length=1, max_length=8000)
    preferred_theme: StyleTheme = Field(default=StyleTheme.BENTO)
    deployment_target: DeploymentTarget = Field(default=DeploymentTarget.GCP_PRIMARY)
    supported_locales: list[LocaleCode] = Field(
        default_factory=lambda: [LocaleCode.ES, LocaleCode.EN],
        min_length=1,
    )
    sources: list[ContextSource] = Field(default_factory=list)
    requested_sections: list[PlannedSectionType] = Field(
        default_factory=list,
        description="Optional pre-selected sections. Empty means AI auto-detects recommended sections.",
    )
    planner_provider: GenerativeProvider | None = Field(default=None)
    planner_model_tier: ModelTier = Field(
        default=ModelTier.LOW,
        description="Model tier for /plan: low (hydrogen default), mid (argon), high (carbon).",
    )
    planner_effort: ReasoningEffort = Field(
        default=ReasoningEffort.HIGH,
        description="Per-model thinking effort (low, medium, high; xhigh and minimal supported on hydrogen).",
    )
    planner_model: str | None = Field(
        default=None,
        max_length=128,
        description="Optional explicit Creation model override from Admin panel.",
    )
    rag_provider: GenerativeProvider | None = Field(default=None)
    rag_model: str | None = Field(default=None, max_length=128)
    rag_effort: ReasoningEffort | None = Field(default=None)
    preferred_decision_provider: DecisionProvider = Field(
        default=DecisionProvider.GEMINI_DECISIONS
    )
    decision_model: str | None = Field(default=None, max_length=128)

    @field_validator("subdomain", mode="before")
    @classmethod
    def _normalize_optional_subdomain(cls, value: Any) -> str | None:
        if value is None:
            return None
        cleaned = str(value).strip().lower()
        return cleaned or None

    @model_validator(mode="after")
    def validate_planner_model_and_effort(self) -> "PlanSiteRequest":
        """Ensure planner_effort and optional rag_effort are valid for the chosen models/tiers."""
        validate_model_and_effort(
            self.planner_model,
            self.planner_model_tier,
            self.planner_effort,
            provider=self.planner_provider.value if self.planner_provider else None,
        )
        if self.rag_effort is not None:
            validate_model_and_effort(
                self.rag_model,
                self.planner_model_tier,
                self.rag_effort,
                provider=self.rag_provider.value if self.rag_provider else None,
            )
        return self


class PlanSiteResponse(StrictBaseModel):
    """Generated architectural blueprint awaiting Admin approval."""

    blueprint: SiteBlueprint
    planner_provider_used: GenerativeProvider
    latency_ms: float = Field(..., ge=0.0)


class BuildSiteRequest(StrictBaseModel):
    """Approved (possibly user-modified) SiteBlueprint submitted to build a SiteSpec."""

    blueprint: SiteBlueprint
    custom_domain: str | None = Field(default=None, max_length=255)
    publish_immediately: bool = Field(default=True)


class BuildSiteResponse(StrictBaseModel):
    """Published SiteSpec and summary of provisioned collections/indexes."""

    site_spec: SiteSpec
    collections_provisioned: list[str]
    rag_indexes_configured: list[str]
    telegram_notified: bool = Field(default=False)


class SyncSiteRequest(StrictBaseModel):
    """Request to run ETag + SHA-256 delta detection on site sources."""

    force: bool = Field(default=False)
    source_ids: list[str] = Field(default_factory=list)


class SyncSiteResponse(StrictBaseModel):
    """Result of conditional ETag / SHA-256 synchronization."""

    site_id: str
    checked_sources: int = Field(..., ge=0)
    updated_sources: int = Field(..., ge=0)
    skipped_unchanged: int = Field(..., ge=0)
    embeddings_recomputed: int = Field(..., ge=0)
    synced_at: datetime


class SignedUrlFileItem(StrictBaseModel):
    """Metadata of a single image, video, or PDF awaiting direct GCS upload."""

    filename: str = Field(..., min_length=1, max_length=255)
    content_type: str = Field(..., min_length=3, max_length=128)
    size_bytes: int = Field(..., ge=1, le=524288000)


class SignedUrlRequest(StrictBaseModel):
    """Batch request for temporary GCS PUT Signed URLs."""

    site_id: str = Field(..., min_length=1, max_length=128)
    files: list[SignedUrlFileItem] = Field(..., min_length=1, max_length=20)


class SignedUrlUploadTarget(StrictBaseModel):
    """Generated Signed URL target returned to Flutter Web."""

    asset_id: str
    filename: str
    gcs_object_path: str
    upload_url: str
    public_cdn_url: str
    expires_in_seconds: int = Field(default=900, ge=60, le=3600)


class SignedUrlResponse(StrictBaseModel):
    """Batch of direct-upload Signed URL targets."""

    site_id: str
    targets: list[SignedUrlUploadTarget]


class ChaosTriggerRequest(StrictBaseModel):
    """Controlled fault-injection payload for Chaos Engineering tests."""

    reason: str = Field(default="chaos-test-500", max_length=256)
    notify_telegram: bool = Field(default=True)


class ChaosTriggerResponse(StrictBaseModel):
    """Diagnostic payload when chaos fault simulation completes or is suppressed."""

    triggered: bool
    reason: str
    timestamp: datetime


class SecretStatusItem(StrictBaseModel):
    """Masked metadata of an encrypted API key stored in the Control Plane vault."""

    secret_key: SecretProviderKey
    label: str = Field(..., min_length=1, max_length=128)
    configured: bool = Field(default=False)
    masked_value: str = Field(default="")
    fingerprint_sha256: str = Field(default="")
    storage_target: SecretStorageTarget = Field(
        default=SecretStorageTarget.FIRESTORE_AES256_GCM
    )
    updated_at: datetime | None = None
    expires_at: datetime | None = None
    expired: bool = Field(default=False)


class UpsertSecretRequest(StrictBaseModel):
    """Write-only payload to encrypt and persist an API key with optional auto-expiration."""

    secret_key: SecretProviderKey
    secret_value: str = Field(..., min_length=1, max_length=4096, repr=False)
    storage_target: SecretStorageTarget = Field(
        default=SecretStorageTarget.FIRESTORE_AES256_GCM
    )
    expires_at: datetime | None = None


class CapabilityReadiness(StrictBaseModel):
    """Real-time readiness summary for Creation, RAG, Decision, Cloudflare, GitHub, and Telegram."""

    creation_ready: bool = Field(default=False)
    creation_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    creation_model: str = Field(default="gemini-4-hydrogen")
    creation_missing: list[str] = Field(default_factory=list)
    rag_ready: bool = Field(default=False)
    rag_provider: GenerativeProvider = Field(default=GenerativeProvider.GEMINI_AI_STUDIO)
    rag_model: str = Field(default="gemini-4-hydrogen")
    rag_missing: list[str] = Field(default_factory=list)
    decision_ready: bool = Field(default=False)
    decision_provider: DecisionProvider = Field(default=DecisionProvider.GEMINI_DECISIONS)
    decision_model: str = Field(default="gemini-decision-1")
    decision_missing: list[str] = Field(default_factory=list)
    cloudflare_ready: bool = Field(default=False)
    cloudflare_missing: list[str] = Field(default_factory=list)
    github_ready: bool = Field(default=False)
    telegram_ready: bool = Field(default=False)
    public_base_domain: str | None = Field(default=None)
    web_engine_public_url: str | None = Field(default=None)


class DiscoveredModelInfo(StrictBaseModel):
    """Model metadata and supported ReasoningEffort levels discovered from an endpoint."""

    model_id: str = Field(..., min_length=1, max_length=256)
    display_name: str = Field(..., min_length=1, max_length=256)
    supports_generative: bool = Field(default=True)
    supports_decision: bool = Field(default=False)
    supported_efforts: list[ReasoningEffort] = Field(
        default_factory=lambda: [
            ReasoningEffort.LOW,
            ReasoningEffort.MEDIUM,
            ReasoningEffort.HIGH,
        ]
    )
    default_effort: ReasoningEffort = Field(default=ReasoningEffort.MEDIUM)
    context_window: int | None = Field(default=None, ge=1)
    parameter_size: str | None = Field(default=None, max_length=64)


class EndpointProbeRequest(StrictBaseModel):
    """Request to test an AI provider endpoint and discover available models + efforts."""

    provider: str = Field(..., min_length=1, max_length=64)
    endpoint_url: str | None = Field(default=None, max_length=512)
    api_key_override: str | None = Field(default=None, max_length=4096, repr=False)
    model_name: str | None = Field(default=None, max_length=256)
    reasoning_effort: ReasoningEffort | None = Field(default=None)
    test_prompt: str | None = Field(default=None, max_length=500)


class EndpointProbeResponse(StrictBaseModel):
    """Live connectivity result, smoke-test output, and discovered models from an endpoint."""

    provider: str
    endpoint_url: str
    reachable: bool
    configured: bool
    status_code: int | None = None
    latency_ms: float = Field(..., ge=0.0)
    message: str
    smoke_test_output: str | None = None
    models: list[DiscoveredModelInfo] = Field(default_factory=list)


class AdminSettingsPayload(StrictBaseModel):
    """Pre-configured technical decisions and active 3-engine defaults managed in Configuration."""

    default_secret_storage: SecretStorageTarget = Field(
        default=SecretStorageTarget.FIRESTORE_AES256_GCM
    )
    demo_panel_isolated_network: bool = Field(default=True)
    use_vertex_ai: bool = Field(default=False)
    default_creation_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    default_creation_model: str = Field(
        default="gemini-4-hydrogen", min_length=1, max_length=128
    )
    default_creation_effort: ReasoningEffort = Field(default=ReasoningEffort.HIGH)
    default_rag_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    default_rag_model: str = Field(
        default="gemini-4-hydrogen", min_length=1, max_length=128
    )
    default_rag_effort: ReasoningEffort = Field(default=ReasoningEffort.MEDIUM)
    default_decision_provider: DecisionProvider = Field(
        default=DecisionProvider.GEMINI_DECISIONS
    )
    default_decision_model: str = Field(
        default="gemini-decision-1", min_length=1, max_length=128
    )
    enabled_generative_providers: list[GenerativeProvider] = Field(
        default_factory=lambda: [
            GenerativeProvider.GEMINI_AI_STUDIO,
            GenerativeProvider.VERTEX_AI,
            GenerativeProvider.OLLAMA_LOCAL,
            GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        ]
    )
    enabled_decision_providers: list[DecisionProvider] = Field(
        default_factory=lambda: [
            DecisionProvider.GEMINI_DECISIONS,
            DecisionProvider.CLOUDFLARE_CLEF,
            DecisionProvider.JEV_API,
            DecisionProvider.OLLAMA_LOCAL,
            DecisionProvider.CALIBRATED_FALLBACK,
        ]
    )
    enabled_themes: list[StyleTheme] = Field(
        default_factory=lambda: [
            StyleTheme.MINIMAL,
            StyleTheme.TERMINAL,
            StyleTheme.BENTO,
            StyleTheme.BRUTALIST,
        ]
    )
    data_plane_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    ollama_base_url: str = Field(default="http://localhost:11434", max_length=512)
    ollama_default_model: str = Field(default="gemma3:4b", max_length=128)
    byok_openai_base_url: str = Field(
        default="https://api.openai.com/v1/chat/completions",
        max_length=512,
    )
    byok_default_model: str = Field(default="gpt-6-luna", max_length=128)
    jev_api_url: str = Field(
        default="https://api.jev.ai/v1/decide",
        max_length=512,
    )

    @field_validator("demo_panel_isolated_network", mode="before")
    @classmethod
    def _enforce_always_isolated_demo_network(cls, _value: Any) -> bool:
        """Demo Control Plane isolation is mandatory (2 separate Phase 4 deployment URLs)."""
        return True

    @model_validator(mode="after")
    def validate_default_engine_efforts(self) -> "AdminSettingsPayload":
        """Validate default reasoning efforts for Creation and RAG engines."""
        validate_model_and_effort(
            self.default_creation_model,
            ModelTier.LOW,
            self.default_creation_effort,
            provider=self.default_creation_provider.value,
        )
        validate_model_and_effort(
            self.default_rag_model,
            ModelTier.LOW,
            self.default_rag_effort,
            provider=self.default_rag_provider.value,
        )
        return self


class AdminSettingsResponse(StrictBaseModel):
    """Complete Control Plane configuration, masked secret vault state, and capability readiness."""

    settings: AdminSettingsPayload
    secrets: list[SecretStatusItem]
    readiness: CapabilityReadiness = Field(default_factory=CapabilityReadiness)
    purged_expired_keys: list[SecretProviderKey] = Field(default_factory=list)
    updated_at: datetime


class CollectionQueryResponse(StrictBaseModel):
    """Zero-token Firestore collection query payload served to Astro + React."""

    site_id: str
    collection_name: str
    items: list[dict[str, Any]]
    total: int = Field(..., ge=0)
    tokens_consumed: int = Field(default=0, le=0)


class VisitorAIActionRequest(StrictBaseModel):
    """Unified runtime request from Astro React islands routed via Data Plane."""

    widget_id: str = Field(..., min_length=1, max_length=128)
    locale: LocaleCode = Field(default=LocaleCode.ES)
    input_text: str = Field(..., min_length=1, max_length=100000)
    decision_questions: list[DecisionQuestionSpec] | None = Field(default=None)
    filters: dict[str, str] = Field(default_factory=dict)


class VisitorAIActionResponse(StrictBaseModel):
    """Unified runtime response returned to Astro React islands."""

    site_id: str
    widget_id: str
    engine_used: InferenceEngineType
    provider_used: str
    model_used: str
    cached: bool = Field(default=False)
    latency_ms: float = Field(..., ge=0.0)
    input_tokens: int = Field(default=0, ge=0)
    output_tokens: int = Field(default=0, ge=0)
    decision_answers: dict[str, DecisionAnswerResult] | None = None
    generated_text: str | None = None
    records: list[dict[str, Any]] | None = None

