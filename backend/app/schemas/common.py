"""Common strict Pydantic v2 base models and domain enumerations."""

from datetime import UTC, datetime
from enum import StrEnum
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


def parse_utc_iso(raw_val: Any) -> datetime | None:
    """Parse a datetime or ISO-8601 string (including 'Z' suffix) into a UTC-aware datetime."""
    if isinstance(raw_val, datetime):
        return raw_val.astimezone(UTC) if raw_val.tzinfo else raw_val.replace(tzinfo=UTC)
    if isinstance(raw_val, str) and raw_val.strip():
        try:
            parsed = datetime.fromisoformat(raw_val.strip().replace("Z", "+00:00"))
            return parsed.astimezone(UTC) if parsed.tzinfo else parsed.replace(tzinfo=UTC)
        except ValueError:
            return None
    return None


def sync_rag_mode_fields(obj: Any) -> Any:
    """Keep `rag_mode` and `latex_pdf_mode` synchronized across models."""
    if obj.latex_pdf_mode and obj.rag_mode != RagMode.LATEX_DOCUMENT:
        object.__setattr__(obj, "rag_mode", RagMode.LATEX_DOCUMENT)
    elif obj.rag_mode == RagMode.LATEX_DOCUMENT and not obj.latex_pdf_mode:
        object.__setattr__(obj, "latex_pdf_mode", True)
    return obj


class StrictBaseModel(BaseModel):
    """Base model enforcing strict validation for OpenAPI 3.1 contract fidelity."""

    model_config = ConfigDict(
        extra="forbid",
        populate_by_name=True,
        validate_assignment=True,
        str_strip_whitespace=True,
    )


class LocaleCode(StrEnum):
    """Supported presentation and generation locales."""

    ES = "es"
    EN = "en"


class StyleTheme(StrEnum):
    """Curated visual design token presets for Astro + React output."""

    MINIMAL = "minimal"
    TERMINAL = "terminal"
    BENTO = "bento"
    BRUTALIST = "brutalist"
    OBSIDIAN = "obsidian"
    EDITORIAL = "editorial"
    SWISS = "swiss"
    NORDIC = "nordic"
    SHOWCASE = "showcase"


class ColorSchemeMode(StrEnum):
    """Color scheme polarity for generated theme tokens."""

    LIGHT = "light"
    DARK = "dark"


class LayoutWidthMode(StrEnum):
    """Maximum desktop container width preset for public websites."""

    STANDARD = "standard"
    WIDE = "wide"
    ULTRAWIDE = "ultrawide"


class LayoutDensityMode(StrEnum):
    """Vertical spacing and section density preset for public websites."""

    COMPACT = "compact"
    BALANCED = "balanced"
    EDITORIAL = "editorial"


class DesktopLayoutMode(StrEnum):
    """Desktop multi-section arrangement mode for public websites."""

    VERTICAL_GRIDS = "vertical_grids"
    HORIZONTAL_SPLIT = "horizontal_split"
    HORIZONTAL_TABS = "horizontal_tabs"


class DesignTokens(StrictBaseModel):
    """Visual design token configuration shared across Control Plane, Astro, and ZIP exports."""

    theme: StyleTheme = Field(default=StyleTheme.BENTO)
    style_id: str | None = Field(default=None, max_length=128)
    style_name: str | None = Field(default=None, max_length=128)
    auto_system_theme: bool = Field(
        default=True,
        description="When true, automatically applies light_style_id or dark_style_id based on visitor prefers-color-scheme.",
    )
    light_style_id: str | None = Field(
        default=None,
        max_length=128,
        description="Optional default light theme style_id when visitor OS prefers light mode.",
    )
    dark_style_id: str | None = Field(
        default=None,
        max_length=128,
        description="Optional default dark theme style_id when visitor OS prefers dark mode.",
    )
    layout_width: LayoutWidthMode = Field(
        default=LayoutWidthMode.WIDE,
        description="Desktop container max-width preset (standard 1152px, wide 1360px, ultrawide 1536px).",
    )
    layout_density: LayoutDensityMode = Field(
        default=LayoutDensityMode.BALANCED,
        description="Vertical spacing density (compact, balanced, editorial).",
    )
    desktop_layout: DesktopLayoutMode = Field(
        default=DesktopLayoutMode.VERTICAL_GRIDS,
        description="Desktop composition mode (vertical_grids, horizontal_split, horizontal_tabs).",
    )
    primary_color: str = Field(default="#2563EB", pattern=r"^#[0-9A-Fa-f]{6}$")
    accent_color: str = Field(default="#10B981", pattern=r"^#[0-9A-Fa-f]{6}$")
    background_color: str = Field(default="#0B0F19", pattern=r"^#[0-9A-Fa-f]{6}$")
    surface_color: str = Field(default="#111827", pattern=r"^#[0-9A-Fa-f]{6}$")
    text_color: str = Field(default="#F8FAFC", pattern=r"^#[0-9A-Fa-f]{6}$")
    muted_color: str = Field(default="#94A3B8", pattern=r"^#[0-9A-Fa-f]{6}$")
    active_bg_color: str = Field(default="#2563EB", pattern=r"^#[0-9A-Fa-f]{6}$")
    active_text_color: str = Field(default="#FFFFFF", pattern=r"^#[0-9A-Fa-f]{6}$")
    border_color: str = Field(default="rgba(148, 163, 184, 0.22)", max_length=64)
    font_heading: str = Field(default="Inter", max_length=128)
    font_body: str = Field(default="Inter", max_length=128)
    border_radius_px: int = Field(default=12, ge=0, le=32)
    color_scheme: ColorSchemeMode = Field(default=ColorSchemeMode.DARK)
    custom_design_md: str | None = Field(default=None, max_length=32000)
    custom_css_vars: dict[str, str] = Field(default_factory=dict)


class StorageStrategy(StrEnum):
    """Data persistence strategy chosen during /plan."""

    FIRESTORE_COLLECTION = "firestore_collection"
    FIRESTORE_VECTOR_RAG = "firestore_vector_rag"
    STATIC_CDN = "static_cdn"


class InferenceEngineType(StrEnum):
    """Execution engine assigned to a site widget."""

    DATABASE_ONLY = "DATABASE_ONLY"
    DECISION_MODEL = "DECISION_MODEL"
    GENERATIVE_RAG = "GENERATIVE_RAG"
    SCHEDULED_EXTRACTOR = "SCHEDULED_EXTRACTOR"


class InferencePlane(StrEnum):
    """Strict isolation planes separating admin quota from public visitor traffic."""

    CONTROL_PLANE = "control_plane"
    DATA_PLANE = "data_plane"


class ConnectionRole(StrEnum):
    """Logical inference section owning an independent named connection."""

    CREATION = "creation"
    WEB = "web"
    DECISION = "decision"


class DecisionProvider(StrEnum):
    """Supported System 1 decision model providers (0 output tokens)."""

    GEMINI_DECISIONS = "gemini_decisions"
    CLOUDFLARE_CLEF = "cloudflare_clef"
    JEV_API = "jev_api"
    OLLAMA_LOCAL = "ollama_local"
    CALIBRATED_FALLBACK = "calibrated_fallback"


class GenerativeProvider(StrEnum):
    """Supported System 2 generative and embedding providers."""

    GEMINI_AI_STUDIO = "gemini_ai_studio"
    VERTEX_AI = "vertex_ai"
    OLLAMA_LOCAL = "ollama_local"
    BYOK_OPENAI_COMPATIBLE = "byok_openai_compatible"


class ModelTier(StrEnum):
    """Generic model capacity tier (low=hydrogen default, mid=argon, high=carbon)."""

    LOW = "low"
    MID = "mid"
    HIGH = "high"


class ReasoningEffort(StrEnum):
    """Per-model thinking/reasoning effort mapped to google.genai.types.ThinkingLevel."""

    MINIMAL = "minimal"
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    XHIGH = "xhigh"


class DecisionQuestionType(StrEnum):
    """Typed question modes supported by Gemini Decisions API, Clef, and Jev."""

    NOUL = "noul"
    CHOICE = "choice"
    SCORE = "score"


class DecisionCriterionRole(StrEnum):
    """Semantic presentation role for each System 1 decision criterion."""

    COMPONENT = "component"
    ALERT = "alert"
    VERDICT = "verdict"


class WebSourceMode(StrEnum):
    """Retrieval mode for shared live web context submodules."""

    URL_FETCH = "url_fetch"
    WEB_SEARCH = "web_search"


class SemaphoreLevel(StrEnum):
    """Calibrated visual indicator levels for System 1 evaluations."""

    STRONG = "strong"
    MEDIUM = "medium"
    WEAK = "weak"


class SiteStatus(StrEnum):
    """Lifecycle states of a managed website."""

    DRAFT = "draft"
    PLANNED = "planned"
    BUILDING = "building"
    PUBLISHED = "published"
    ARCHIVED = "archived"
    ERROR = "error"


class SourceType(StrEnum):
    """Supported heterogeneous context source types ingested from Flutter Admin."""

    GITHUB_REPO = "github_repo"
    PDF_DOCUMENT = "pdf_document"
    MARKDOWN_URL = "markdown_url"
    RAW_TEXT = "raw_text"
    MEDIA_ASSET = "media_asset"


class SecretStorageTarget(StrEnum):
    """Single encrypted storage backend: Firestore AES-256-GCM with GCP Secret Manager master key."""

    FIRESTORE_AES256_GCM = "firestore_aes256_gcm"


class SecretProviderKey(StrEnum):
    """Supported runtime API keys managed from the Control Plane Configuration tab."""

    GEMINI_API_KEY = "gemini_api_key"
    CLOUDFLARE_ACCOUNT_ID = "cloudflare_account_id"
    CLOUDFLARE_API_TOKEN = "cloudflare_api_token"  # nosec B105
    JEV_API_KEY = "jev_api_key"
    BYOK_API_KEY = "byok_api_key"
    GITHUB_TOKEN = "github_token"  # nosec B105
    TELEGRAM_BOT_TOKEN = "telegram_bot_token"  # nosec B105
    TELEGRAM_CHAT_ID = "telegram_chat_id"


class DeploymentTarget(StrEnum):
    """Target hosting & edge routing strategy per site or platform."""

    GCP_PRIMARY = "gcp_primary"
    HYBRID_LOAD_BALANCED = "hybrid_load_balanced"


class EvaluatorInputFieldType(StrEnum):
    """Adaptive domain input field types rendered by the System 1 Evaluator."""

    TEXT = "text"
    TEXTAREA = "textarea"
    NUMBER = "number"
    SELECT = "select"
    BOOLEAN = "boolean"


class RagMode(StrEnum):
    """Presentation mode for RAG widgets (rich Markdown assistant vs LaTeX WASM PDF)."""

    MARKDOWN_ASSISTANT = "markdown_assistant"
    LATEX_DOCUMENT = "latex_document"


class ComparisonWinner(StrEnum):
    """Outcome of a parallel Option A vs Option B System 1 comparison."""

    A = "A"
    B = "B"
    TIE = "tie"


class HarnessSkillId(StrEnum):
    """Modular on-demand Harness v3 skills injected into specialized Workers."""

    MODERN_UI_WEB = "modern-ui-web"
    SYSTEM1_RUBRIC = "system1-rubric"
    LATEX_CV = "latex-cv"
    CATALOG_MULTIMODAL = "catalog-multimodal"


class CatalogGeneratableField(StrEnum):
    """Catalog item columns eligible for column-selective batch AI generation."""

    TITLE = "title"
    CATEGORY = "category"
    SUMMARY = "summary"
    DESCRIPTION = "description"
    TAGS = "tags"
    URL = "url"
    ATTRIBUTES = "attributes"


class HarnessRunMode(StrEnum):
    """Execution mode for the unified agentic harness when a site already exists."""

    AUTO = "auto"
    ITERATE = "iterate"
    REGENERATE = "regenerate"


class PlannedSectionType(StrEnum):
    """Architectural section kinds selectable before /plan or recommended by AI."""

    CATALOG_DB = "catalog_db"
    DECISION_EVALUATOR = "decision_evaluator"
    RAG_ASSISTANT = "rag_assistant"
    MEDIA_GALLERY = "media_gallery"
    SANDBOX_HTML = "sandbox_html"


class SpecialSectionKind(StrEnum):
    """Repeatable special section types in the unified v3 studio editor."""

    CATALOG = "catalog"
    EVALUATOR = "evaluator"
    RAG = "rag"
    SYNC_SOURCES = "sync_sources"


class CatalogMode(StrEnum):
    """Item authoring mode inside a unified Catalog section."""

    MANUAL = "manual"
    AI_AUTO = "ai_auto"


class SyncInterval(StrEnum):
    """Automatic surgical patch schedule for Sync Sources sections."""

    MANUAL = "manual"
    EVERY_6H = "6h"
    EVERY_12H = "12h"
    EVERY_24H = "24h"
    EVERY_7D = "7d"


class GuardrailFailurePolicy(StrEnum):
    """Behavior when the optional System 1 task-scope classifier fails or errors."""

    FAIL_OPEN = "fail_open"
    FAIL_CLOSED = "fail_closed"


class HarnessRunStatus(StrEnum):
    """Execution lifecycle state for an agentic generation run."""

    RUNNING = "running"
    COMPLETED = "completed"
    FAILED = "failed"
    CANCELLED = "cancelled"
    INTERRUPTED = "interrupted"


class HarnessEventKind(StrEnum):
    """Typed SSE trace events emitted during multi-step LLM harness execution."""

    RUN_STARTED = "run_started"
    STEP_STARTED = "step_started"
    THINKING = "thinking"
    TOOL_CALL = "tool_call"
    TOOL_RESULT = "tool_result"
    CHECKPOINT_SAVED = "checkpoint_saved"
    REPAIR_ATTEMPT = "repair_attempt"
    HEARTBEAT = "heartbeat"
    HANDOFF = "handoff"
    WARNING = "warning"
    ERROR = "error"
    RUN_COMPLETED = "run_completed"


class PageBlockKind(StrEnum):
    """Rendered page block kinds for hybrid free-form HTML + special React slots."""

    FREE_HTML = "free_html"
    SPECIAL_SLOT = "special_slot"
    SANDBOX_IFRAME = "sandbox_iframe"


class TelemetryEventType(StrEnum):
    """Unified event types tracked across Cloud Logging and Monitor."""

    PAGEVIEW = "pageview"
    DOWNLOAD = "download"
    AI_ACTION = "ai_action"
    GUARDRAIL_BLOCKED = "guardrail_blocked"
    RATE_LIMITED = "rate_limited"
    PROVIDER_ERROR = "provider_error"


class VisitorEventType(StrEnum):
    """Client-side visitor beacon event types accepted by /sites/{id}/events."""

    PAGEVIEW = "pageview"
    DOWNLOAD = "download"


class VisualEffectsMode(StrEnum):
    """How curated React Bits visual effects are applied during site generation."""

    OFF = "off"
    AUTO = "auto"
    CUSTOM = "custom"


class EditProposalStatus(StrEnum):
    """Review lifecycle status for MCP / agentic site edit proposals."""

    PENDING = "pending"
    APPROVED = "approved"
    REJECTED = "rejected"


class BlockPatchOp(StrEnum):
    """Surgical page block operation inside a proposed site edit."""

    UPDATE = "update"
    INSERT = "insert"
    DELETE = "delete"


def sync_connection_pool(
    primary_id: str | None,
    primary_name: str | None,
    pool_ids: list[str],
    pool_names: list[str],
    *,
    max_size: int = 3,
) -> tuple[str | None, str | None, list[str], list[str]]:
    """Normalize and synchronize a primary connection ID/name with its ordered pool."""
    clean_primary_id = (primary_id or "").strip() or None
    clean_primary_name = (primary_name or "").strip() or None
    dedup_ids: list[str] = []
    dedup_names: list[str] = []
    seen: set[str] = set()
    for idx, raw_id in enumerate(pool_ids):
        cid = (raw_id or "").strip()
        if not cid or cid in seen:
            continue
        seen.add(cid)
        dedup_ids.append(cid)
        raw_name = (pool_names[idx] if idx < len(pool_names) else "") or ""
        clean_name = raw_name.strip()
        if clean_name:
            dedup_names.append(clean_name)
        elif cid == clean_primary_id and clean_primary_name:
            dedup_names.append(clean_primary_name)
        if len(dedup_ids) >= max_size:
            break
    if dedup_ids:
        resolved_id = dedup_ids[0]
        resolved_name = dedup_names[0] if dedup_names else clean_primary_name
        return resolved_id, resolved_name, dedup_ids, dedup_names[: len(dedup_ids)]
    if clean_primary_id:
        ids = [clean_primary_id]
        names = [clean_primary_name] if clean_primary_name else []
        return clean_primary_id, clean_primary_name, ids, names
    return None, None, [], []


