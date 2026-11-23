"""Application settings loaded from environment variables via pydantic-settings."""

import os
from functools import lru_cache

from pydantic import Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

from app.schemas.common import (
    DecisionProvider,
    GenerativeProvider,
    ModelTier,
    ReasoningEffort,
)

_FORBIDDEN_PROD_SECRETS: frozenset[str] = frozenset(
    {
        "dev-mcp-admin-token",  # nosec B105
        "dev-secret-vault-master-key",  # nosec B105
    }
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
    secret_vault_key: str = Field(default="dev-secret-vault-master-key", repr=False)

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
    gcp_use_metadata_auth: bool = Field(default=False)
    gcp_metadata_server_url: str = Field(default="http://metadata.google.internal")
    iam_credentials_base_url: str = Field(default="https://iamcredentials.googleapis.com")
    scheduler_service_account_email: str | None = Field(default=None)
    scheduler_oidc_audience: str | None = Field(default=None)
    google_oidc_certs_url: str = Field(
        default="https://www.googleapis.com/oauth2/v3/certs"
    )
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
    decision_default_model: str = Field(default="gemini-decision-1")
    cf_clef_model: str = Field(default="@cf/clef/clef-flash")
    jev_api_url: str = Field(default="https://api.jev.ai/v1/decide")
    jev_api_key: str | None = Field(default=None, repr=False)
    jev_default_model: str = Field(default="jev-decision-v1")

    # Creation & System 2 RAG Providers & Dual Gateway Isolation
    creation_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    creation_default_model: str = Field(default="gemini-4-hydrogen")
    creation_default_effort: ReasoningEffort = Field(default=ReasoningEffort.HIGH)
    rag_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    rag_default_model: str = Field(default="gemini-4-hydrogen")
    rag_default_effort: ReasoningEffort = Field(default=ReasoningEffort.MEDIUM)
    generative_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    data_plane_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    decision_circuit_breaker_threshold: int = Field(default=3, ge=1, le=20)
    circuit_breaker_cooldown_seconds: int = Field(default=60, ge=5, le=3600)

    # Public Domains (Cloudflare Wildcard & Cloud Run Web Engine)
    public_base_domain: str | None = Field(default=None)
    web_engine_public_url: str | None = Field(default=None)

    # Cloudflare
    cloudflare_account_id: str | None = Field(default=None)
    cloudflare_api_token: str | None = Field(default=None, repr=False)
    cloudflare_pages_project: str = Field(default="awb-portfolio-edge")
    cloudflare_api_base_url: str = Field(default="https://api.cloudflare.com/client/v4")

    # Local AI (Ollama via Cloudflare Tunnel)
    ollama_base_url: str = Field(default="http://localhost:11434")
    ollama_default_model: str = Field(default="gemma3:4b")
    ollama_decision_model: str | None = Field(default=None)

    # BYOK OpenAI-Compatible Defaults
    byok_openai_base_url: str = Field(
        default="https://api.openai.com/v1/chat/completions"
    )
    byok_openai_model: str = Field(default="gpt-6-luna")
    byok_api_key: str | None = Field(default=None, repr=False)

    # Telegram Notifications
    telegram_bot_token: str | None = Field(default=None, repr=False)
    telegram_chat_id: str | None = Field(default=None)

    # Ingestion Connectors (GitHub API + markdown.new)
    github_api_base_url: str = Field(default="https://api.github.com")
    github_token: str | None = Field(default=None, repr=False)
    markdown_new_base_url: str = Field(default="https://markdown.new")

    request_timeout_seconds: float = Field(default=20.0, ge=1.0, le=120.0)

    @model_validator(mode="after")
    def validate_production_secrets(self) -> "Settings":
        """Fail closed when running in production/Cloud Run with default or weak secrets."""
        is_prod = self.environment.strip().lower() in {
            "prod",
            "production",
            "staging",
        } or bool(os.environ.get("K_SERVICE"))
        if not is_prod:
            return self

        for field_name, value in (
            ("MCP_ADMIN_TOKEN", self.mcp_admin_token),
            ("SECRET_VAULT_KEY", self.secret_vault_key),
        ):
            cleaned = (value or "").strip()
            lowered = cleaned.lower()
            if (
                len(cleaned) < 16
                or lowered in _FORBIDDEN_PROD_SECRETS
                or lowered.startswith(("replace-with-", "changeme"))
            ):
                raise ValueError(
                    f"{field_name} must be configured with a non-default secret "
                    "(>=16 chars) when running in production or Cloud Run."
                )
        return self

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
    def allowed_efforts_for_model(
        model_name: str | None,
        *,
        model_tier: ModelTier = ModelTier.LOW,
        provider: str | None = None,
    ) -> tuple[ReasoningEffort, ...]:
        """Return supported ReasoningEffort levels for a given model and endpoint/provider."""
        lower = (model_name or "").strip().lower()
        provider_lower = (provider or "").strip().lower()

        if (
            "gemini-decision" in lower
            or "clef" in lower
            or "jev-decision" in lower
            or "calibrated-rubric" in lower
            or provider_lower in {"gemini_decisions", "cloudflare_clef", "jev_api", "calibrated_fallback"}
        ):
            return (ReasoningEffort.MINIMAL, ReasoningEffort.LOW)

        if "argon" in lower or "carbon" in lower or (
            not lower and model_tier in {ModelTier.MID, ModelTier.HIGH}
        ):
            return (
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            )

        if "o1" in lower:
            return (
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            )

        if any(
            kw in lower
            for kw in ("hydrogen", "flash", "lite", "gpt-5", "gpt-6", "o3", "o4", "deepseek-r1", "qwq", "thinking")
        ):
            return (
                ReasoningEffort.MINIMAL,
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
                ReasoningEffort.XHIGH,
            )

        if provider_lower == "ollama_local" or ":" in lower:
            if any(kw in lower for kw in ("qwen3", "deepseek", "qwq", "gpt-oss", "r1")):
                return (
                    ReasoningEffort.MINIMAL,
                    ReasoningEffort.LOW,
                    ReasoningEffort.MEDIUM,
                    ReasoningEffort.HIGH,
                )
            return (
                ReasoningEffort.MINIMAL,
                ReasoningEffort.LOW,
                ReasoningEffort.MEDIUM,
                ReasoningEffort.HIGH,
            )

        if lower.startswith(("gpt-4", "claude", "llama", "mistral", "mixtral")):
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
