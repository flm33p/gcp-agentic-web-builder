"""REST API request and response contracts frozen in OpenAPI 3.1."""

from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.schemas.blueprint import (
    CatalogItem,
    ContextSource,
    EvaluatorCriterionSpec,
    HarnessRunRecord,
    SiteBlueprint,
)
from app.schemas.common import (
    BlockPatchOp,
    CatalogGeneratableField,
    ComparisonWinner,
    ConnectionRole,
    DecisionProvider,
    DeploymentTarget,
    DesignTokens,
    DesktopLayoutMode,
    EditProposalStatus,
    GenerativeProvider,
    HarnessRunMode,
    HarnessRunStatus,
    HarnessSkillId,
    InferenceEngineType,
    InferencePlane,
    LayoutDensityMode,
    LayoutWidthMode,
    LocaleCode,
    ModelTier,
    PageBlockKind,
    PlannedSectionType,
    RagMode,
    ReasoningEffort,
    SecretProviderKey,
    SecretStorageTarget,
    SiteStatus,
    StrictBaseModel,
    StyleTheme,
    TelemetryEventType,
    VisitorEventType,
    VisualEffectsMode,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    EvaluatorInputSchema,
    GlobalDecisionScore,
    MultimodalAttachment,
    RetrievedWebSource,
    validate_model_and_effort,
)
from app.schemas.site_spec import (
    CustomStyleTheme,
    FooterConfig,
    MediaAssetRef,
    PageBlockSpec,
    SiteSpec,
    SiteVersionSummary,
)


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
    status: SiteStatus = Field(default=SiteStatus.DRAFT)
    site_id_locked: bool = Field(default=False)
    recommended_theme: StyleTheme
    deployment_target: DeploymentTarget = Field(default=DeploymentTarget.GCP_PRIMARY)
    sections_count: int = Field(default=0, ge=0)
    special_sections_count: int = Field(default=0, ge=0)
    sources_count: int = Field(default=0, ge=0)
    has_published_site: bool = Field(default=False)
    last_run_id: str | None = Field(default=None, max_length=128)
    last_run_status: HarnessRunStatus | None = Field(default=None)
    last_run_error: str | None = Field(default=None, max_length=2000)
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
    """Toggle maintenance mode, root portfolio flag, system theme pairing, or layout preferences."""

    maintenance_mode: bool | None = None
    is_root_portfolio: bool | None = None
    show_theme_selector: bool | None = None
    selectable_style_ids: list[str] | None = None
    style_id: str | None = Field(default=None, max_length=128)
    auto_system_theme: bool | None = None
    light_style_id: str | None = Field(default=None, max_length=128)
    dark_style_id: str | None = Field(default=None, max_length=128)
    layout_width: LayoutWidthMode | None = None
    layout_density: LayoutDensityMode | None = None
    desktop_layout: DesktopLayoutMode | None = None
    visual_effects_speed: Literal["slow", "normal", "fast"] | None = None
    disabled_visual_effects: list[str] | None = None


class UpdateSiteContentRequest(StrictBaseModel):
    """Direct 0-token edit payload for a published site's text, HTML, scoped CSS, footer, and blocks."""

    title_i18n: dict[str, str] | None = None
    meta_description_i18n: dict[str, str] | None = None
    footer_config: FooterConfig | None = None
    blocks: list[PageBlockSpec]
    change_summary: str = Field(
        default="Edición manual de contenido y código",
        max_length=500,
    )


class UpdateSiteContentResponse(StrictBaseModel):
    """Result after manually updating a published site's content and code at 0 tokens."""

    site_spec: SiteSpec
    version: int = Field(..., ge=1)
    warnings: list[str] = Field(default_factory=list)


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


class PublicLegalConfig(StrictBaseModel):
    """Global legal owner & privacy transparency metadata served to public websites."""

    owner_name: str = Field(default="", max_length=160)
    contact_email: str = Field(default="", max_length=254)
    retention_days: int = Field(default=30, ge=1, le=365)
    ai_logging_enabled: bool = Field(default=True)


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
    legal: PublicLegalConfig = Field(default_factory=PublicLegalConfig)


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
    style_id: str | None = Field(default=None, max_length=128)
    show_theme_selector: bool = Field(default=True)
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
    planner_effort: ReasoningEffort | None = Field(
        default=None,
        description="Optional per-model thinking effort when the selected model supports it.",
    )
    planner_model: str | None = Field(
        default=None,
        max_length=128,
        description="Optional explicit Creation model override from Admin panel.",
    )
    creation_connection_id: str | None = Field(default=None, max_length=128)
    rag_provider: GenerativeProvider | None = Field(default=None)
    rag_model: str | None = Field(default=None, max_length=128)
    rag_effort: ReasoningEffort | None = Field(default=None)
    web_connection_id: str | None = Field(default=None, max_length=128)
    web_connection_ids: list[str] = Field(default_factory=list, max_length=3)
    preferred_decision_provider: DecisionProvider | None = Field(default=None)
    decision_model: str | None = Field(default=None, max_length=128)
    decision_connection_id: str | None = Field(default=None, max_length=128)
    guardrail_connection_id: str | None = Field(default=None, max_length=128)
    visitor_rate_limit_per_min: int | None = Field(default=None, ge=1, le=600)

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
        if self.planner_effort is not None:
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


class SourceSyncDetail(StrictBaseModel):
    """Per-source synchronization outcome for diagnostics and UI/Telegram feedback."""

    source_id: str
    url: str = Field(default="")
    status: str = Field(
        ...,
        description="Outcome: 'updated', 'unchanged_304', 'unchanged_sha', or 'failed'.",
    )
    extractor: str = Field(default="")
    http_status: int | None = Field(default=None)
    items_extracted: int = Field(default=0, ge=0)
    error: str | None = Field(default=None)


class SyncSiteResponse(StrictBaseModel):
    """Result of conditional ETag / SHA-256 synchronization."""

    site_id: str
    checked_sources: int = Field(..., ge=0)
    updated_sources: int = Field(..., ge=0)
    skipped_unchanged: int = Field(..., ge=0)
    failed_sources: int = Field(default=0, ge=0)
    patched_blocks: int = Field(default=0, ge=0)
    embeddings_recomputed: int = Field(..., ge=0)
    synced_at: datetime
    failed_sections: list[dict[str, Any]] = Field(default_factory=list)
    source_results: list[SourceSyncDetail] = Field(default_factory=list)
    warnings: list[str] = Field(default_factory=list)


class SignedUrlFileItem(StrictBaseModel):
    """Metadata of a single image, video, or PDF awaiting direct GCS upload."""

    filename: str = Field(..., min_length=1, max_length=255)
    content_type: str = Field(..., min_length=3, max_length=128)
    size_bytes: int = Field(..., ge=1, le=524288000)


class SignedUrlRequest(StrictBaseModel):
    """Batch request for temporary GCS PUT Signed URLs."""

    site_id: str = Field(..., min_length=1, max_length=128)
    files: list[SignedUrlFileItem] = Field(..., min_length=1, max_length=20)
    is_draft: bool = Field(default=False)
    blueprint_id: str | None = Field(default=None, max_length=128)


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


class MediaReplaceSignedUrlRequest(StrictBaseModel):
    """Metadata of a replacement file overwriting an existing media asset in place."""

    filename: str = Field(..., min_length=1, max_length=255)
    content_type: str = Field(..., min_length=3, max_length=128)
    size_bytes: int = Field(..., ge=1, le=524288000)


class MediaReplaceSignedUrlResponse(StrictBaseModel):
    """Signed PUT URL that overwrites the existing GCS object behind a media asset."""

    site_id: str
    asset: MediaAssetRef
    upload_url: str
    expires_in_seconds: int = Field(default=900, ge=60, le=3600)


class MediaDeleteResponse(StrictBaseModel):
    """Result of removing a media asset from a site catalogue."""

    site_id: str
    asset_id: str
    deleted: bool = True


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
    """Metadata of an encrypted credential stored in the Control Plane vault (never plaintext/masked)."""

    secret_key: SecretProviderKey
    label: str = Field(..., min_length=1, max_length=128)
    configured: bool = Field(default=False)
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


class InferenceConnectionItem(StrictBaseModel):
    """Named independent connection encrypted at rest inside Firestore AES-256-GCM."""

    connection_id: str = Field(..., min_length=1, max_length=128)
    name: str = Field(..., min_length=1, max_length=80)
    role: ConnectionRole
    provider: str = Field(..., min_length=1, max_length=64)
    endpoint_url: str | None = Field(default=None, max_length=512)
    model_name: str = Field(..., min_length=1, max_length=256)
    reasoning_effort: ReasoningEffort | None = Field(default=None)
    supported_efforts: list[ReasoningEffort] = Field(default_factory=list)
    has_api_key: bool = Field(default=False)
    has_cloudflare_account_id: bool = Field(default=False)
    gcp_project_id: str | None = Field(default=None, max_length=128)
    gcp_region: str | None = Field(default=None, max_length=64)
    configured: bool = Field(default=False)
    missing_requirements: list[str] = Field(default_factory=list)
    updated_at: datetime
    expires_at: datetime | None = None


class UpsertConnectionRequest(StrictBaseModel):
    """Create or update an independent named connection for Creation, Webs, or Decisions."""

    name: str = Field(..., min_length=1, max_length=80)
    role: ConnectionRole
    provider: str = Field(..., min_length=1, max_length=64)
    endpoint_url: str | None = Field(default=None, max_length=512)
    model_name: str = Field(default="", max_length=256)
    reasoning_effort: ReasoningEffort | None = Field(default=None)
    api_key: str | None = Field(default=None, max_length=4096, repr=False)
    cloudflare_account_id: str | None = Field(default=None, max_length=256, repr=False)
    gcp_project_id: str | None = Field(default=None, max_length=128)
    gcp_region: str | None = Field(default=None, max_length=64)
    expires_at: datetime | None = None

    @model_validator(mode="after")
    def validate_role_provider_and_effort(self) -> "UpsertConnectionRequest":
        """Ensure provider belongs to the chosen section role and effort is valid for the model."""
        if self.role in {ConnectionRole.CREATION, ConnectionRole.WEB}:
            valid_gen = {p.value for p in GenerativeProvider}
            if self.provider not in valid_gen:
                raise ValueError(
                    f"Provider '{self.provider}' is not valid for role '{self.role.value}'."
                )
        elif self.role == ConnectionRole.DECISION:
            valid_dec = {p.value for p in DecisionProvider}
            if self.provider not in valid_dec:
                raise ValueError(
                    f"Provider '{self.provider}' is not valid for role '{self.role.value}'."
                )
        if not self.model_name.strip():
            if self.provider == DecisionProvider.GEMINI_DECISIONS.value:
                self.model_name = "gemini-decision-1"
            elif self.provider == DecisionProvider.CALIBRATED_FALLBACK.value:
                self.model_name = "calibrated-rubric-heuristic-v1"
            else:
                raise ValueError(
                    f"model_name is required for provider '{self.provider}'."
                )
        if self.reasoning_effort is not None:
            validate_model_and_effort(
                self.model_name,
                ModelTier.LOW,
                self.reasoning_effort,
                provider=self.provider,
            )
        return self


class UpsertTelegramRequest(StrictBaseModel):
    """Unified write-only payload for Telegram Bot Token and Chat ID."""

    bot_token: str | None = Field(default=None, max_length=4096, repr=False)
    chat_id: str | None = Field(default=None, max_length=256)
    expires_at: datetime | None = None


class CapabilityReadiness(StrictBaseModel):
    """Real-time readiness summary for Creation, Webs, Decision, GitHub, and Telegram."""

    creation_ready: bool = Field(default=False)
    creation_connections_count: int = Field(default=0, ge=0)
    creation_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    creation_model: str = Field(default="")
    creation_missing: list[str] = Field(default_factory=list)
    web_ready: bool = Field(default=False)
    web_connections_count: int = Field(default=0, ge=0)
    rag_ready: bool = Field(default=False)
    rag_provider: GenerativeProvider = Field(default=GenerativeProvider.GEMINI_AI_STUDIO)
    rag_model: str = Field(default="")
    rag_missing: list[str] = Field(default_factory=list)
    decision_ready: bool = Field(default=False)
    decision_connections_count: int = Field(default=0, ge=0)
    decision_provider: DecisionProvider = Field(default=DecisionProvider.GEMINI_DECISIONS)
    decision_model: str = Field(default="")
    decision_missing: list[str] = Field(default_factory=list)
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
    supported_efforts: list[ReasoningEffort] = Field(default_factory=list)
    default_effort: ReasoningEffort | None = Field(default=None)
    context_window: int | None = Field(default=None, ge=1)
    parameter_size: str | None = Field(default=None, max_length=64)


class EndpointProbeRequest(StrictBaseModel):
    """Request to test an AI provider endpoint and discover available models + efforts."""

    provider: str = Field(..., min_length=1, max_length=64)
    connection_id: str | None = Field(default=None, max_length=128)
    endpoint_url: str | None = Field(default=None, max_length=512)
    api_key_override: str | None = Field(default=None, max_length=4096, repr=False)
    cloudflare_account_id: str | None = Field(default=None, max_length=256, repr=False)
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
    default_creation_model: str = Field(default="", max_length=128)
    default_creation_effort: ReasoningEffort | None = Field(default=None)
    default_rag_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    default_rag_model: str = Field(default="", max_length=128)
    default_rag_effort: ReasoningEffort | None = Field(default=None)
    default_decision_provider: DecisionProvider = Field(
        default=DecisionProvider.GEMINI_DECISIONS
    )
    default_decision_model: str = Field(default="", max_length=128)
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
            StyleTheme.OBSIDIAN,
            StyleTheme.EDITORIAL,
            StyleTheme.SWISS,
            StyleTheme.NORDIC,
            StyleTheme.SHOWCASE,
        ]
    )
    data_plane_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    harness_max_total_tokens: int = Field(default=180000, ge=4000, le=2000000)
    harness_max_output_tokens: int | None = Field(default=16384, ge=1024, le=65536)
    harness_max_duration_seconds: int = Field(default=1200, ge=30, le=3600)
    harness_stream_slice_max_seconds: int = Field(default=480, ge=60, le=1500)
    harness_max_repair_attempts: int = Field(default=2, ge=0, le=5)
    request_timeout_seconds: float = Field(default=50.0, ge=5.0, le=600.0)
    control_plane_stream_inactivity_timeout_seconds: float = Field(
        default=180.0, ge=15.0, le=900.0
    )
    ollama_base_url: str = Field(default="", max_length=512)
    ollama_default_model: str = Field(default="", max_length=128)
    byok_openai_base_url: str = Field(default="", max_length=512)
    byok_default_model: str = Field(default="", max_length=128)
    jev_api_url: str = Field(default="", max_length=512)
    legal_owner_name: str = Field(default="", max_length=160)
    legal_contact_email: str = Field(default="", max_length=254)
    grafana_dashboard_url: str = Field(default="", max_length=512)
    gcp_logs_explorer_url: str = Field(default="", max_length=512)
    notify_telegram_on_download: bool = Field(default=True)
    notify_telegram_on_guardrail: bool = Field(default=True)
    notify_telegram_on_ai_action: bool = Field(default=False)
    telegram_alert_cooldown_seconds: int = Field(default=120, ge=10, le=3600)

    @field_validator("demo_panel_isolated_network", mode="before")
    @classmethod
    def _enforce_always_isolated_demo_network(cls, _value: Any) -> bool:
        """Demo Control Plane isolation is mandatory (2 separate Phase 4 deployment URLs)."""
        return True

    @model_validator(mode="after")
    def validate_default_engine_efforts(self) -> "AdminSettingsPayload":
        """Validate default reasoning efforts for Creation and RAG engines when specified."""
        if self.default_creation_effort is not None:
            validate_model_and_effort(
                self.default_creation_model,
                ModelTier.LOW,
                self.default_creation_effort,
                provider=self.default_creation_provider.value,
            )
        if self.default_rag_effort is not None:
            validate_model_and_effort(
                self.default_rag_model,
                ModelTier.LOW,
                self.default_rag_effort,
                provider=self.default_rag_provider.value,
            )
        return self


class AdminSettingsResponse(StrictBaseModel):
    """Complete Control Plane configuration, named connections, secret statuses, and readiness."""

    settings: AdminSettingsPayload
    connections: list[InferenceConnectionItem] = Field(default_factory=list)
    secrets: list[SecretStatusItem]
    custom_styles: list[CustomStyleTheme] = Field(default_factory=list)
    readiness: CapabilityReadiness = Field(default_factory=CapabilityReadiness)
    purged_expired_keys: list[SecretProviderKey] = Field(default_factory=list)
    updated_at: datetime


class CollectionQueryResponse(StrictBaseModel):
    """Zero-token Firestore collection query payload served to Astro + React."""

    site_id: str
    collection_name: str
    items: list[dict[str, Any]]
    catalog_items: list[CatalogItem] = Field(default_factory=list)
    total: int = Field(..., ge=0)
    tokens_consumed: int = Field(default=0, le=0)


class VisitorAIActionRequest(StrictBaseModel):
    """Unified runtime request from Astro React islands routed via Data Plane."""

    widget_id: str = Field(..., min_length=1, max_length=128)
    locale: LocaleCode = Field(default=LocaleCode.ES)
    input_text: str = Field(..., min_length=1, max_length=100000)
    comparison_input_text: str | None = Field(default=None, max_length=100000)
    structured_inputs: dict[str, Any] = Field(default_factory=dict)
    comparison_structured_inputs: dict[str, Any] = Field(default_factory=dict)
    filters: dict[str, str] = Field(default_factory=dict)
    requested_rag_mode: RagMode | None = Field(
        default=None,
        description="Optional mode override allowing a LaTeX-capable RAG widget to answer in Markdown Q&A mode.",
    )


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
    global_score: GlobalDecisionScore | None = None
    comparison_decision_answers: dict[str, DecisionAnswerResult] | None = None
    comparison_global_score: GlobalDecisionScore | None = None
    comparison_winner: ComparisonWinner | None = None
    rag_mode: RagMode | None = None
    latex_source: str | None = None
    generated_text: str | None = None
    records: list[dict[str, Any]] | None = None
    retrieved_sources: list[RetrievedWebSource] = Field(default_factory=list)
    extracted_summary: str | None = Field(default=None, max_length=4000)
    comparison_retrieved_sources: list[RetrievedWebSource] = Field(default_factory=list)
    comparison_extracted_summary: str | None = Field(default=None, max_length=4000)
    web_enrichment_used: bool = Field(default=False)


class CompileEvaluatorRubricRequest(StrictBaseModel):
    """Request to compile an Evaluator rubric into editable criteria and input schema."""

    section_title: str = Field(default="", max_length=200)
    instructions: str = Field(default="", max_length=4000)
    rubric_markdown: str = Field(default="", max_length=16000)
    decisions_prompt: str = Field(default="", max_length=4000)
    supports_comparison: bool = Field(default=False)
    enable_url_fetch: bool = Field(default=False)
    enable_web_search: bool = Field(default=False)
    reference_sources: list[ContextSource] = Field(default_factory=list)
    creation_connection_id: str | None = Field(default=None, max_length=128)


class CompileEvaluatorRubricResponse(StrictBaseModel):
    """Compiled weighted criteria and adaptive input schema for Admin preview/editing."""

    criteria: list[EvaluatorCriterionSpec] = Field(default_factory=list)
    evaluator_input_schema: EvaluatorInputSchema
    summary_es: str = Field(default="", max_length=600)
    summary_en: str = Field(default="", max_length=600)


class SaveDraftRequest(StrictBaseModel):
    """Persist an editable v3 project blueprint draft without invoking any LLM."""

    blueprint: SiteBlueprint


class ApplyConfigNoAiRequest(StrictBaseModel):
    """Apply non-generative updates directly to a published site at 0 tokens."""

    blueprint: SiteBlueprint
    custom_domain: str | None = Field(default=None, max_length=255)


class ApplyConfigNoAiResponse(StrictBaseModel):
    """Result after updating a published SiteSpec at 0 tokens without AI regeneration."""

    blueprint: SiteBlueprint
    site_spec: SiteSpec
    collections_updated: list[str] = Field(default_factory=list)
    version: int = Field(..., ge=1)


class HarnessExecuteRequest(StrictBaseModel):
    """Launch or resume a multi-step SSE agentic harness execution for a SiteBlueprint."""

    blueprint: SiteBlueprint
    resume_from_run_id: str | None = Field(default=None, max_length=128)
    resume_from_step: int | None = Field(default=None, ge=0, le=30)
    custom_domain: str | None = Field(default=None, max_length=255)
    iteration_mode: HarnessRunMode = Field(default=HarnessRunMode.AUTO)
    iteration_instructions: str = Field(default="", max_length=8000)
    ephemeral_reference_images: list[MultimodalAttachment] = Field(default_factory=list)


class ListRunsResponse(StrictBaseModel):
    """Persisted agentic harness run history."""

    runs: list[HarnessRunRecord] = Field(default_factory=list)
    total: int = Field(..., ge=0)


class CancelRunResponse(StrictBaseModel):
    """Confirmation payload after requesting cancellation of an active harness run."""

    run_id: str
    status: HarnessRunStatus
    message: str = Field(default="Cancellation requested.")


class ListSiteVersionsResponse(StrictBaseModel):
    """Version snapshot catalog for a published website."""

    site_id: str
    active_version: int | None = Field(default=None)
    versions: list[SiteVersionSummary] = Field(default_factory=list)


class RestoreVersionResponse(StrictBaseModel):
    """Confirmation payload after restoring a historical SiteSpec snapshot."""

    site_id: str
    restored_from_version: int = Field(..., ge=1)
    site_spec: SiteSpec


class DispatchSyncResponse(StrictBaseModel):
    """Summary returned by the single Cloud Scheduler periodic sync dispatcher."""

    checked_sites: int = Field(default=0, ge=0)
    due_sections: int = Field(default=0, ge=0)
    patched_sections: int = Field(default=0, ge=0)
    skipped_unchanged: int = Field(default=0, ge=0)
    skipped_rate_limited: int = Field(default=0, ge=0)
    failed_sections: int = Field(default=0, ge=0)
    details: list[dict[str, Any]] = Field(default_factory=list)
    dispatched_at: datetime


class ParseDesignMdRequest(StrictBaseModel):
    """Input payload to parse a DESIGN.md or CSS tokens snippet into DesignTokens."""

    raw_markdown: str = Field(..., min_length=1, max_length=32000)
    base_theme: StyleTheme = Field(default=StyleTheme.BENTO)


class ParseDesignMdResponse(StrictBaseModel):
    """Extracted preview tokens and CSS custom properties from DESIGN.md."""

    design_tokens: DesignTokens
    extracted_vars_count: int = Field(default=0, ge=0)
    warnings: list[str] = Field(default_factory=list)


class UpsertCatalogItemRequest(StrictBaseModel):
    """Create or update an individual catalog item (requires >= 1 populated field)."""

    collection_name: str = Field(
        default="catalog",
        min_length=1,
        max_length=64,
        pattern=r"^[a-z][a-z0-9_]*$",
    )
    title: str | None = Field(default=None, max_length=256)
    category: str | None = Field(default=None, max_length=120)
    summary: str | None = Field(default=None, max_length=4000)
    description: str | None = Field(default=None, max_length=10000)
    url: str | None = Field(default=None, max_length=2048)
    tags: list[str] = Field(default_factory=list)
    media_asset_ids: list[str] = Field(default_factory=list)
    attributes: dict[str, Any] = Field(default_factory=dict)
    translations: dict[str, dict[str, Any]] = Field(default_factory=dict)
    manually_edited: bool = Field(default=True)

    @model_validator(mode="after")
    def validate_at_least_one_field(self) -> "UpsertCatalogItemRequest":
        """Ensure at least one descriptive, category, tag, media, URL, or attribute field is populated."""
        has_scalar = any(
            isinstance(val, str) and bool(val.strip())
            for val in (self.title, self.category, self.summary, self.description, self.url)
        )
        has_tags = any(isinstance(tag, str) and bool(tag.strip()) for tag in self.tags)
        has_media = any(
            isinstance(asset_id, str) and bool(asset_id.strip())
            for asset_id in self.media_asset_ids
        )
        has_attrs = bool(self.attributes)
        if not (has_scalar or has_tags or has_media or has_attrs):
            raise ValueError("Catalog item request must have at least one populated field.")
        return self


class CatalogItemsListResponse(StrictBaseModel):
    """Control Plane listing of individual catalog items for a site or plan."""

    site_id: str
    collection_name: str
    items: list[CatalogItem] = Field(default_factory=list)
    total: int = Field(..., ge=0)


class CatalogBatchFieldDiff(StrictBaseModel):
    """Single before/after column diff proposed by batch AI catalog enrichment."""

    item_id: str
    item_label: str
    field: CatalogGeneratableField
    before_value: str = Field(default="")
    after_value: str = Field(default="")
    is_new_item: bool = Field(default=False)


class CatalogBatchGenerateRequest(StrictBaseModel):
    """Batch AI enrichment request targeting selected columns of catalog items."""

    collection_name: str | None = Field(default=None, max_length=64)
    item_ids: list[str] = Field(default_factory=list)
    target_columns: list[CatalogGeneratableField] = Field(..., min_length=1)
    only_empty_fields: bool = Field(default=True)
    allow_new_items: bool = Field(default=False)
    new_items_count: int = Field(default=3, ge=1, le=20)
    allowed_categories: list[str] = Field(default_factory=list)
    allowed_tags: list[str] = Field(default_factory=list)
    instructions: str = Field(default="", max_length=6000)
    locale: LocaleCode = Field(default=LocaleCode.ES)
    dry_run: bool = Field(default=False)


class CatalogBatchGenerateResponse(StrictBaseModel):
    """Result of multimodal + System 1 batch catalog column enrichment."""

    site_id: str
    collection_name: str
    dry_run: bool = Field(default=False)
    updated_items: list[CatalogItem] = Field(default_factory=list)
    created_items: list[CatalogItem] = Field(default_factory=list)
    changes: list[CatalogBatchFieldDiff] = Field(default_factory=list)
    items_processed: int = Field(..., ge=0)
    items_created: int = Field(default=0, ge=0)
    fields_filled: int = Field(..., ge=0)
    used_decision_model_for_tags: bool = Field(default=False)
    used_decision_model_for_category: bool = Field(default=False)
    provider_used: str
    model_used: str


class ListStylesResponse(StrictBaseModel):
    """Global catalog of built-in and custom WCAG-validated styles."""

    styles: list[CustomStyleTheme] = Field(default_factory=list)
    total: int = Field(..., ge=0)


class CreateStyleRequest(StrictBaseModel):
    """Manual creation payload for a named custom style theme validated for WCAG AA."""

    style_id: str | None = Field(
        default=None,
        min_length=1,
        max_length=128,
        pattern=r"^[a-z0-9][a-z0-9_-]*$",
    )
    name: str = Field(..., min_length=1, max_length=120)
    description: str = Field(default="", max_length=500)
    base_preset: StyleTheme = Field(default=StyleTheme.BENTO)
    primary_color: str = Field(default="#2563EB", pattern=r"^#[0-9A-Fa-f]{6}$")
    accent_color: str = Field(default="#10B981", pattern=r"^#[0-9A-Fa-f]{6}$")
    background_color: str = Field(default="#0B0F19", pattern=r"^#[0-9A-Fa-f]{6}$")
    surface_color: str = Field(default="#111827", pattern=r"^#[0-9A-Fa-f]{6}$")
    text_color: str = Field(default="#F8FAFC", pattern=r"^#[0-9A-Fa-f]{6}$")
    muted_text_color: str = Field(default="#94A3B8", pattern=r"^#[0-9A-Fa-f]{6}$")
    active_bg_color: str = Field(default="#2563EB", pattern=r"^#[0-9A-Fa-f]{6}$")
    active_text_color: str = Field(default="#FFFFFF", pattern=r"^#[0-9A-Fa-f]{6}$")
    font_heading: str = Field(default="Inter", max_length=128)
    font_body: str = Field(default="Inter", max_length=128)
    border_radius_px: int = Field(default=12, ge=0, le=32)
    custom_design_md: str | None = Field(default=None, max_length=32000)
    custom_css_vars: dict[str, str] = Field(default_factory=dict)


class GenerateStyleRequest(StrictBaseModel):
    """AI-assisted custom style theme generation request with WCAG AA guarantee."""

    name: str = Field(..., min_length=1, max_length=120)
    prompt: str = Field(..., min_length=1, max_length=2000)
    base_preset: StyleTheme = Field(default=StyleTheme.BENTO)
    connection_id: str | None = Field(default=None, max_length=128)
    save_immediately: bool = Field(default=False)


class GenerateStyleResponse(StrictBaseModel):
    """AI-generated custom style theme with computed WCAG AA contrast ratios."""

    style: CustomStyleTheme
    contrast_ratios: dict[str, float] = Field(default_factory=dict)
    wcag_aa_passed: bool = Field(default=True)
    repair_attempted: bool = Field(default=False)
    saved: bool = Field(default=False)


class SiteSourcesResponse(StrictBaseModel):
    """Unified global context sources for a planned or published site."""

    site_id: str
    sources: list[ContextSource] = Field(default_factory=list)
    total: int = Field(..., ge=0)


class UpdateSiteSourcesRequest(StrictBaseModel):
    """Replace or reorder the unified global context sources of a site."""

    sources: list[ContextSource] = Field(default_factory=list)


class HarnessSkillDescriptor(StrictBaseModel):
    """Metadata descriptor for a modular Harness v3 skill."""

    skill_id: HarnessSkillId
    title: str
    version: str
    description: str


class PubSubPushMessage(BaseModel):
    """Cloud Pub/Sub push message payload."""

    model_config = ConfigDict(extra="ignore")

    data: str = ""
    messageId: str | None = None
    publishTime: str | None = None
    attributes: dict[str, str] = Field(default_factory=dict)


class PubSubPushEnvelope(BaseModel):
    """Cloud Pub/Sub push HTTP request envelope."""

    model_config = ConfigDict(extra="ignore")

    message: PubSubPushMessage
    subscription: str | None = None


class MonitoringAlertAckResponse(StrictBaseModel):
    """Acknowledgement payload returned after translating a Pub/Sub ops/budget alert."""

    accepted: bool = True
    alert_kind: str
    delivered_to_telegram: bool
    summary: str


class PasskeyJwk(StrictBaseModel):
    """Public Ed25519 JWK used by the admin proxy to verify Passkey session JWTs."""

    kty: str
    crv: str
    alg: str
    use: str
    kid: str
    x: str


class PasskeyStatusResponse(StrictBaseModel):
    """Public-key and readiness status for zero-config WebAuthn Passkey authentication."""

    enabled: bool
    has_credentials: bool
    rp_id: str = ""
    jwks: list[PasskeyJwk] = Field(default_factory=list)
    active_credential_hashes: list[str] = Field(default_factory=list)


class PasskeyItem(StrictBaseModel):
    """Registered WebAuthn passkey metadata stored in Firestore."""

    passkey_id: str
    email: str
    label: str
    alg: int
    created_at: datetime
    last_used_at: datetime | None = None


class ListPasskeysResponse(StrictBaseModel):
    """List of registered passkeys for the Control Plane."""

    passkeys: list[PasskeyItem] = Field(default_factory=list)
    rp_id: str = ""


class PasskeyRegisterOptionsRequest(StrictBaseModel):
    """Request options to register a new discoverable WebAuthn passkey."""

    label: str = Field(default="", max_length=80)


class PasskeyRegisterOptionsResponse(StrictBaseModel):
    """WebAuthn navigator.credentials.create parameters."""

    challenge_id: str
    challenge: str
    rp_id: str
    rp_name: str
    user_id: str
    user_name: str
    exclude_credentials: list[str] = Field(default_factory=list)
    timeout_ms: int = 60000


class PasskeyRegisterVerifyRequest(StrictBaseModel):
    """Client attestation response submitted to finalize passkey registration."""

    challenge_id: str = Field(min_length=16, max_length=128)
    label: str = Field(default="", max_length=80)
    id: str = Field(default="", max_length=1024)
    client_data_json: str = Field(min_length=8, max_length=16384)
    attestation_object: str = Field(min_length=8, max_length=32768)
    transports: list[str] = Field(default_factory=list)


class PasskeyLoginOptionsResponse(StrictBaseModel):
    """Discoverable WebAuthn navigator.credentials.get parameters."""

    challenge_id: str
    challenge: str
    rp_id: str
    timeout_ms: int = 60000


class PasskeyLoginVerifyRequest(StrictBaseModel):
    """Client WebAuthn assertion payload submitted for verification."""

    challenge_id: str = Field(min_length=16, max_length=128)
    id: str = Field(min_length=8, max_length=1024)
    client_data_json: str = Field(min_length=8, max_length=16384)
    authenticator_data: str = Field(min_length=32, max_length=16384)
    signature: str = Field(min_length=16, max_length=4096)


class PasskeyLoginVerifyResponse(StrictBaseModel):
    """Signed Ed25519 session token issued after a valid WebAuthn assertion."""

    session_token: str
    email: str
    expires_in: int
    passkey_id: str


class VisitorEventRequest(StrictBaseModel):
    """Lightweight cookieless beacon event sent by public websites (pageview or download)."""

    event_type: VisitorEventType
    path: str = Field(default="/", max_length=300)
    asset_id: str | None = Field(default=None, max_length=200)
    asset_kind: str | None = Field(default=None, max_length=64)
    widget_id: str | None = Field(default=None, max_length=128)
    locale: str | None = Field(default=None, max_length=8)


class VisitorEventResponse(StrictBaseModel):
    """Confirmation payload after accepting a cookieless visitor event."""

    accepted: bool = Field(default=True)
    event_id: str


class TelemetryEventItem(StrictBaseModel):
    """Structured telemetry event stored with 30-day TTL and anonymized visitor hash."""

    event_id: str
    event_type: TelemetryEventType
    site_id: str
    timestamp: datetime
    visitor_hash: str
    country: str = Field(default="")
    device_type: str = Field(default="unknown")
    path: str = Field(default="")
    widget_id: str | None = None
    asset_id: str | None = None
    asset_kind: str | None = None
    engine_used: str | None = None
    provider_used: str | None = None
    model_used: str | None = None
    cached: bool = Field(default=False)
    latency_ms: float | None = None
    input_tokens: int = Field(default=0, ge=0)
    output_tokens: int = Field(default=0, ge=0)
    prompt_text: str | None = None
    response_text: str | None = None
    status_code: int | None = None
    detail: str | None = None


class TelemetrySiteCounters(StrictBaseModel):
    """Aggregated telemetry counters per site."""

    site_id: str
    pageviews: int = Field(default=0, ge=0)
    downloads: int = Field(default=0, ge=0)
    ai_actions: int = Field(default=0, ge=0)
    guardrail_blocks: int = Field(default=0, ge=0)
    rate_limited: int = Field(default=0, ge=0)
    provider_errors: int = Field(default=0, ge=0)
    input_tokens: int = Field(default=0, ge=0)
    output_tokens: int = Field(default=0, ge=0)
    cache_hits: int = Field(default=0, ge=0)


class TelemetrySummaryResponse(StrictBaseModel):
    """Persistent operational KPIs across sites for the Admin Monitor tab."""

    window_days: int = Field(default=7, ge=1, le=30)
    total_pageviews: int = Field(default=0, ge=0)
    total_downloads: int = Field(default=0, ge=0)
    total_ai_actions: int = Field(default=0, ge=0)
    total_guardrail_blocks: int = Field(default=0, ge=0)
    total_rate_limited: int = Field(default=0, ge=0)
    total_provider_errors: int = Field(default=0, ge=0)
    total_input_tokens: int = Field(default=0, ge=0)
    total_output_tokens: int = Field(default=0, ge=0)
    cache_hit_ratio: float = Field(default=0.0, ge=0.0, le=1.0)
    unique_visitors_estimate: int = Field(default=0, ge=0)
    by_site: list[TelemetrySiteCounters] = Field(default_factory=list)
    grafana_dashboard_url: str = Field(default="")
    gcp_logs_explorer_url: str = Field(default="")


class TelemetryEventsResponse(StrictBaseModel):
    """Filtered list of recent telemetry events (AI prompts/responses, downloads, security)."""

    events: list[TelemetryEventItem] = Field(default_factory=list)
    total: int = Field(default=0, ge=0)


class VisualEffectDescriptor(StrictBaseModel):
    """Metadata descriptor for a curated React Bits declarative visual effect."""

    effect_id: str = Field(..., min_length=1, max_length=64)
    name: str = Field(..., min_length=1, max_length=120)
    category: str = Field(..., pattern=r"^(text|card|background)$")
    attr_name: str = Field(..., pattern=r"^(data-awb-fx|data-awb-bg)$")
    description_es: str = Field(..., min_length=1, max_length=400)
    description_en: str = Field(..., min_length=1, max_length=400)
    usage_hint: str = Field(..., min_length=1, max_length=400)
    default_enabled: bool = Field(default=True)


class VisualEffectsCatalogResponse(StrictBaseModel):
    """Catalog of curated React Bits visual effects and live preview base URL."""

    effects: list[VisualEffectDescriptor] = Field(default_factory=list)
    preview_base_url: str = Field(default="")


class IterateSitePatchRequest(StrictBaseModel):
    """Surgical AI iteration request patching only targeted or relevant page blocks."""

    instructions: str = Field(..., min_length=1, max_length=8000)
    target_block_ids: list[str] = Field(default_factory=list)
    visual_effects_mode: VisualEffectsMode | None = Field(default=None)
    enabled_visual_effects: list[str] | None = Field(default=None)
    reference_images: list[MultimodalAttachment] = Field(default_factory=list)
    creation_connection_id: str | None = Field(default=None, max_length=128)
    change_summary: str | None = Field(default=None, max_length=240)


class IterateSitePatchResponse(StrictBaseModel):
    """Result of surgical AI iteration preserving untouched blocks and special slots."""

    site_spec: SiteSpec
    previous_version: int = Field(..., ge=1)
    modified_block_ids: list[str] = Field(default_factory=list)
    inserted_block_ids: list[str] = Field(default_factory=list)
    deleted_block_ids: list[str] = Field(default_factory=list)
    reordered: bool = Field(default=False)
    translated_via: str = Field(default="none", pattern=r"^(gcp_translation|llm|none)$")
    input_tokens: int = Field(default=0, ge=0)
    output_tokens: int = Field(default=0, ge=0)
    warnings: list[str] = Field(default_factory=list)


class ProposedBlockPatch(StrictBaseModel):
    """Surgical block-level patch proposed via MCP before manual admin approval."""

    op: BlockPatchOp
    block_id: str = Field(..., min_length=1, max_length=128)
    html_i18n: dict[str, str] = Field(default_factory=dict)
    scoped_css: str | None = Field(default=None, max_length=32000)
    slot_titles: dict[str, str] | None = Field(default=None)
    kind: PageBlockKind = Field(default=PageBlockKind.FREE_HTML)
    after_block_id: str | None = Field(default=None, max_length=128)
    source_section_id: str | None = Field(default=None, max_length=128)


class ProposedCatalogUpsert(StrictBaseModel):
    """Catalog item creation or update proposed via MCP (optional item_id updates existing)."""

    item_id: str | None = Field(default=None, max_length=128)
    collection_name: str = Field(
        default="catalog",
        min_length=1,
        max_length=64,
        pattern=r"^[a-z][a-z0-9_]*$",
    )
    title: str | None = Field(default=None, max_length=256)
    category: str | None = Field(default=None, max_length=120)
    summary: str | None = Field(default=None, max_length=4000)
    description: str | None = Field(default=None, max_length=10000)
    url: str | None = Field(default=None, max_length=2048)
    tags: list[str] = Field(default_factory=list)
    media_asset_ids: list[str] = Field(default_factory=list)
    attributes: dict[str, Any] = Field(default_factory=dict)
    translations: dict[str, dict[str, Any]] = Field(default_factory=dict)
    manually_edited: bool = Field(default=True)

    @model_validator(mode="after")
    def validate_at_least_one_field(self) -> "ProposedCatalogUpsert":
        """Ensure at least one descriptive, category, tag, media, URL, or attribute field is set."""
        has_scalar = any(
            isinstance(val, str) and bool(val.strip())
            for val in (self.title, self.category, self.summary, self.description, self.url)
        )
        has_tags = any(isinstance(tag, str) and bool(tag.strip()) for tag in self.tags)
        has_media = any(
            isinstance(asset_id, str) and bool(asset_id.strip())
            for asset_id in self.media_asset_ids
        )
        has_attrs = bool(self.attributes)
        if not (has_scalar or has_tags or has_media or has_attrs):
            raise ValueError("Catalog proposal item must have at least one populated field.")
        return self

    def to_upsert_request(self) -> UpsertCatalogItemRequest:
        """Convert to UpsertCatalogItemRequest for execution upon manual approval."""
        return UpsertCatalogItemRequest(
            collection_name=self.collection_name,
            title=self.title,
            category=self.category,
            summary=self.summary,
            description=self.description,
            url=self.url,
            tags=list(self.tags),
            media_asset_ids=list(self.media_asset_ids),
            attributes=dict(self.attributes),
            translations=dict(self.translations),
            manually_edited=self.manually_edited,
        )


class CatalogDeleteRef(StrictBaseModel):
    """Reference to a catalog item queued for deletion upon manual approval."""

    collection_name: str = Field(
        default="catalog",
        min_length=1,
        max_length=64,
        pattern=r"^[a-z][a-z0-9_]*$",
    )
    item_id: str = Field(..., min_length=1, max_length=128)


class SiteEditProposalBlockDiff(StrictBaseModel):
    """Human-readable before/after summary of a single block modified in a proposal."""

    block_id: str
    action: str = Field(..., pattern=r"^(updated|added|removed)$")
    kind: PageBlockKind
    before_excerpt: str = Field(default="")
    after_excerpt: str = Field(default="")
    locales_changed: list[str] = Field(default_factory=list)


class CreateSiteEditProposalRequest(StrictBaseModel):
    """Payload to stage an external MCP edit proposal awaiting manual approval in studio."""

    summary: str = Field(..., min_length=3, max_length=500)
    source: str = Field(default="mcp", min_length=1, max_length=64)
    block_patches: list[ProposedBlockPatch] = Field(default_factory=list)
    blocks: list[PageBlockSpec] | None = None
    title_i18n: dict[str, str] | None = None
    meta_description_i18n: dict[str, str] | None = None
    catalog_upserts: list[ProposedCatalogUpsert] = Field(default_factory=list)
    catalog_deletes: list[CatalogDeleteRef] = Field(default_factory=list)

    @model_validator(mode="after")
    def validate_has_changes(self) -> "CreateSiteEditProposalRequest":
        """Ensure the proposal includes at least one content, metadata, or catalog change."""
        if not (
            self.block_patches
            or self.blocks is not None
            or self.title_i18n is not None
            or self.meta_description_i18n is not None
            or self.catalog_upserts
            or self.catalog_deletes
        ):
            raise ValueError(
                "Edit proposal must include at least one block, metadata, or catalog change."
            )
        return self


class SiteEditProposal(StrictBaseModel):
    """Persisted edit proposal awaiting explicit human approval in the Admin Panel."""

    proposal_id: str
    site_id: str
    site_title: str
    status: EditProposalStatus = Field(default=EditProposalStatus.PENDING)
    source: str = Field(default="mcp")
    summary: str
    base_version: int = Field(..., ge=1)
    proposed_blocks: list[PageBlockSpec] | None = None
    proposed_title_i18n: dict[str, str] | None = None
    proposed_meta_description_i18n: dict[str, str] | None = None
    proposed_catalog_upserts: list[ProposedCatalogUpsert] = Field(default_factory=list)
    proposed_catalog_deletes: list[CatalogDeleteRef] = Field(default_factory=list)
    block_diffs: list[SiteEditProposalBlockDiff] = Field(default_factory=list)
    warnings: list[str] = Field(default_factory=list)
    created_at: datetime
    reviewed_at: datetime | None = None
    reviewed_by: str | None = None
    rejection_reason: str | None = None
    applied_version: int | None = None


class ListSiteEditProposalsResponse(StrictBaseModel):
    """Listing of MCP / agentic site edit proposals."""

    proposals: list[SiteEditProposal] = Field(default_factory=list)
    total: int = Field(..., ge=0)
    pending_count: int = Field(..., ge=0)


class ApproveSiteEditProposalResponse(StrictBaseModel):
    """Result after manually approving and publishing a staged edit proposal."""

    proposal: SiteEditProposal
    site_spec: SiteSpec
    catalog_upserts_applied: int = Field(default=0, ge=0)
    catalog_deletes_applied: int = Field(default=0, ge=0)
    warnings: list[str] = Field(default_factory=list)


class RejectSiteEditProposalRequest(StrictBaseModel):
    """Optional rejection reason supplied by the administrator."""

    reason: str | None = Field(default=None, max_length=500)


class RejectSiteEditProposalResponse(StrictBaseModel):
    """Result after rejecting an edit proposal without modifying the live site."""

    proposal: SiteEditProposal





