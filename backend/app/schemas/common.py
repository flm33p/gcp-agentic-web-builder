"""Common strict Pydantic v2 base models and domain enumerations."""

from enum import StrEnum

from pydantic import BaseModel, ConfigDict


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
    """Styles Refero design token presets for Astro + React output."""

    MINIMAL = "minimal"
    TERMINAL = "terminal"
    BENTO = "bento"
    BRUTALIST = "brutalist"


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


class PlannedSectionType(StrEnum):
    """Architectural section kinds selectable before /plan or recommended by AI."""

    CATALOG_DB = "catalog_db"
    DECISION_EVALUATOR = "decision_evaluator"
    RAG_ASSISTANT = "rag_assistant"
    MEDIA_GALLERY = "media_gallery"
    SANDBOX_HTML = "sandbox_html"


class EvaluatorInputFieldType(StrEnum):
    """Adaptive domain input field types rendered by the System 1 Evaluator."""

    TEXT = "text"
    TEXTAREA = "textarea"
    NUMBER = "number"
    SELECT = "select"
    BOOLEAN = "boolean"


class RagMode(StrEnum):
    """Presentation and output modes for System 2 RAG Assistant widgets."""

    MARKDOWN_ASSISTANT = "markdown_assistant"
    LATEX_DOCUMENT = "latex_document"


class ComparisonWinner(StrEnum):
    """Outcome of an A/B System 1 comparison evaluation."""

    A = "a"
    B = "b"
    TIE = "tie"


class HarnessSkillId(StrEnum):
    """Modular on-demand Harness v3 skills injected per specialized Worker."""

    MODERN_UI_WEB = "modern-ui-web"
    SYSTEM1_RUBRIC = "system1-rubric"
    LATEX_CV = "latex-cv"
    CATALOG_MULTIMODAL = "catalog-multimodal"


class CatalogGeneratableField(StrEnum):
    """Catalog item columns eligible for AI batch generation."""

    TITLE = "title"
    SUMMARY = "summary"
    DESCRIPTION = "description"
    TAGS = "tags"
    URL = "url"
    ATTRIBUTES = "attributes"

