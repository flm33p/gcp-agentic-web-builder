"""Application settings loaded from environment variables via pydantic-settings."""

from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

from app.schemas.common import (
    DecisionProvider,
    GenerativeProvider,
    ModelTier,
    ReasoningEffort,
)


class Settings(BaseSettings):
    """Runtime settings keeping the platform in the $0/month GCP & Cloudflare Free Tier."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    environment: str = Field(default="development")
    port: int = Field(default=8080, ge=1, le=65535)
    log_level: str = Field(default="INFO")
    mcp_admin_token: str = Field(default="dev-mcp-admin-token", repr=False)

    # Google Cloud Platform (Free Tier / Serverless)
    gcp_project_id: str = Field(default="local-dev-project")
    gcp_region: str = Field(default="us-central1")
    firestore_database: str = Field(default="(default)")
    firestore_emulator_host: str | None = Field(default=None)
    gcs_media_bucket: str = Field(default="local-media-bucket")
    gcs_emulator_host: str | None = Field(default=None)
    gcs_public_cdn_base_url: str | None = Field(default=None)
    gcs_signing_service_account_email: str = Field(
        default="media-signer@local-dev-project.iam.gserviceaccount.com"
    )
    gcs_signing_private_key: str | None = Field(default=None, repr=False)
    use_vertex_ai: bool = Field(default=False)

    # Google AI Studio / Gemini API (effort tiers: low, mid, high)
    gemini_api_key: str | None = Field(default=None, repr=False)
    gemini_model_low: str = Field(default="gemini-4-hydrogen")
    gemini_model_mid: str = Field(default="gemini-4-argon")
    gemini_model_high: str = Field(default="gemini-4-carbon")
    gemini_embedding_model: str = Field(default="gemini-embedding-001")
    gemini_decision_model: str = Field(default="gemini-decision-1")

    # System 1 Decision Providers
    decision_default_provider: DecisionProvider = Field(
        default=DecisionProvider.GEMINI_DECISIONS
    )
    cf_clef_model: str = Field(default="@cf/clef/clef-flash")
    jev_api_url: str = Field(default="https://api.jev.ai/v1/decide")
    jev_api_key: str | None = Field(default=None, repr=False)
    jev_default_model: str = Field(default="jev-decision-v1")

    # System 2 Generative Providers & Dual Gateway Isolation
    generative_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    data_plane_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    decision_circuit_breaker_threshold: int = Field(default=3, ge=1, le=20)
    circuit_breaker_cooldown_seconds: int = Field(default=60, ge=5, le=3600)

    # Cloudflare
    cloudflare_account_id: str | None = Field(default=None)
    cloudflare_api_token: str | None = Field(default=None, repr=False)

    # Local AI (Ollama via Cloudflare Tunnel)
    ollama_base_url: str = Field(default="http://localhost:11434")
    ollama_default_model: str = Field(default="gemma3:4b")

    # BYOK OpenAI-Compatible Defaults
    byok_openai_base_url: str = Field(
        default="https://api.openai.com/v1/chat/completions"
    )
    byok_openai_model: str = Field(default="gpt-6-luna")

    # Telegram Notifications
    telegram_bot_token: str | None = Field(default=None, repr=False)
    telegram_chat_id: str | None = Field(default=None)

    # Ingestion Connectors (GitHub API + markdown.new)
    github_api_base_url: str = Field(default="https://api.github.com")
    github_token: str | None = Field(default=None, repr=False)
    markdown_new_base_url: str = Field(default="https://markdown.new")

    request_timeout_seconds: float = Field(default=20.0, ge=1.0, le=120.0)

    def resolve_gemini_model(
        self, tier: ModelTier = ModelTier.LOW
    ) -> str:
        """Map generic ModelTier (low/mid/high) to configured Gemini model ID."""
        if tier == ModelTier.HIGH:
            return self.gemini_model_high
        if tier == ModelTier.MID:
            return self.gemini_model_mid
        return self.gemini_model_low

    @staticmethod
    def allowed_efforts_for_model(model_name: str) -> tuple[ReasoningEffort, ...]:
        """Return supported ReasoningEffort levels for a given model identifier."""
        lower = model_name.lower()
        if "argon" in lower or "carbon" in lower:
            return (
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            )
        return (
            ReasoningEffort.MINIMAL,
            ReasoningEffort.LOW,
            ReasoningEffort.MEDIUM,
            ReasoningEffort.HIGH,
            ReasoningEffort.XHIGH,
        )


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached singleton Settings instance."""
    return Settings()
