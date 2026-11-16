"""Application settings loaded from environment variables via pydantic-settings."""

from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

from app.schemas.common import DecisionProvider, GenerativeProvider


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
    gcs_media_bucket: str = Field(default="local-media-bucket")
    use_vertex_ai: bool = Field(default=False)

    # Google AI Studio / Gemini API
    gemini_api_key: str | None = Field(default=None, repr=False)
    gemini_flash_model: str = Field(default="gemini-2.5-flash")
    gemini_pro_model: str = Field(default="gemini-2.5-pro")
    gemini_embedding_model: str = Field(default="text-embedding-004")
    gemini_decision_model: str = Field(default="gemini-decision-1")

    # System 1 Decision Providers
    decision_default_provider: DecisionProvider = Field(
        default=DecisionProvider.GEMINI_DECISIONS
    )
    cf_clef_model: str = Field(default="@cf/clef/clef-flash")
    jev_api_url: str = Field(default="https://api.jev.ai/v1/decide")
    jev_api_key: str | None = Field(default=None, repr=False)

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
    ollama_default_model: str = Field(default="llama3.2")

    # BYOK OpenAI-Compatible Defaults
    byok_openai_base_url: str = Field(
        default="https://api.openai.com/v1/chat/completions"
    )
    byok_openai_model: str = Field(default="gpt-4o-mini")

    # Telegram Notifications
    telegram_bot_token: str | None = Field(default=None, repr=False)
    telegram_chat_id: str | None = Field(default=None)

    request_timeout_seconds: float = Field(default=20.0, ge=1.0, le=120.0)


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached singleton Settings instance."""
    return Settings()
