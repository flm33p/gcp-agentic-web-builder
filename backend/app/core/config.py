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
        "dev-secret-vault-master-key",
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
    structured_json_logging: bool = Field(default=False)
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
    pubsub_push_service_account_email: str | None = Field(default=None)
    admin_panel_service_account_email: str | None = Field(default=None)
    mcp_client_service_account_email: str | None = Field(default=None)
    web_engine_service_account_email: str | None = Field(default=None)
    admin_allowed_emails: str = Field(default="")
    google_oauth_client_id: str | None = Field(default=None)
    backend_oidc_audience: str | None = Field(default=None)
    require_oidc_auth: bool = Field(default=False)
    allowed_cors_origins: str = Field(default="")
    origin_verify_secret: str | None = Field(default=None, repr=False)
    google_oidc_certs_url: str = Field(
        default="https://www.googleapis.com/oauth2/v3/certs"
    )
    use_vertex_ai: bool = Field(default=False)
    enable_gcp_translation: bool = Field(default=True)
    gcp_translation_location: str = Field(default="global")

    # Google AI Studio / Gemini API (effort tiers: low, mid, high — explicit model required)
    gemini_api_key: str | None = Field(default=None, repr=False)
    gemini_model_low: str = Field(default="")
    gemini_model_mid: str = Field(default="")
    gemini_model_high: str = Field(default="")
    gemini_embedding_model: str = Field(default="gemini-embedding-001")
    gemini_decision_model: str = Field(default="gemini-decision-1")

    # System 1 Decision Providers
    decision_default_provider: DecisionProvider = Field(
        default=DecisionProvider.GEMINI_DECISIONS
    )
    decision_default_model: str = Field(default="gemini-decision-1")
    cf_clef_model: str = Field(default="@cf/cloudflare/clef-flash")
    jev_api_url: str = Field(default="https://api.jev.ai/v1/decide")
    jev_api_key: str | None = Field(default=None, repr=False)
    jev_default_model: str = Field(default="jev-decision-v1")

    # Creation & System 2 RAG Providers & Dual Gateway Isolation
    creation_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    creation_default_model: str = Field(default="")
    creation_default_effort: ReasoningEffort | None = Field(default=None)
    rag_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    rag_default_model: str = Field(default="")
    rag_default_effort: ReasoningEffort | None = Field(default=None)
    generative_default_provider: GenerativeProvider = Field(
        default=GenerativeProvider.GEMINI_AI_STUDIO
    )
    data_plane_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    data_plane_global_rate_limit_per_min: int = Field(default=120, ge=10, le=10000)
    gateway_cache_max_entries: int = Field(default=512, ge=32, le=10000)
    gateway_cache_ttl_seconds: int = Field(default=600, ge=10, le=86400)
    gateway_rate_window_max_keys: int = Field(default=2048, ge=64, le=50000)
    decision_circuit_breaker_threshold: int = Field(default=3, ge=1, le=20)
    circuit_breaker_cooldown_seconds: int = Field(default=60, ge=5, le=3600)

    # Public Domains (Cloudflare Wildcard & Cloud Run Web Engine)
    public_base_domain: str | None = Field(default=None)
    web_engine_public_url: str | None = Field(default=None)
    passkey_rp_id: str | None = Field(default=None)
    passkey_origin: str | None = Field(default=None)

    # Cloudflare
    cloudflare_account_id: str | None = Field(default=None)
    cloudflare_api_token: str | None = Field(default=None, repr=False)
    cloudflare_pages_project: str = Field(default="awb-portfolio-edge")
    cloudflare_api_base_url: str = Field(default="https://api.cloudflare.com/client/v4")

    # Local AI (Ollama via Cloudflare Tunnel)
    ollama_base_url: str = Field(default="http://localhost:11434")
    ollama_default_model: str = Field(default="")
    ollama_decision_model: str | None = Field(default=None)

    # BYOK OpenAI-Compatible Defaults
    byok_openai_base_url: str = Field(
        default="https://api.openai.com/v1/chat/completions"
    )
    byok_openai_model: str = Field(default="")
    byok_api_key: str | None = Field(default=None, repr=False)

    # Telegram Notifications
    telegram_bot_token: str | None = Field(default=None, repr=False)
    telegram_chat_id: str | None = Field(default=None)

    # Ingestion Connectors (GitHub API + markdown.new)
    github_api_base_url: str = Field(default="https://api.github.com")
    github_token: str | None = Field(default=None, repr=False)
    markdown_new_base_url: str = Field(default="https://markdown.new")

    request_timeout_seconds: float = Field(default=85.0, ge=5.0, le=600.0)
    control_plane_stream_inactivity_timeout_seconds: float = Field(
        default=120.0, ge=15.0, le=900.0
    )
    harness_default_max_total_tokens: int = Field(
        default=120000, ge=4000, le=2000000
    )
    harness_default_max_duration_seconds: int = Field(
        default=600, ge=30, le=3600
    )
    harness_stream_slice_max_seconds: int = Field(
        default=480, ge=60, le=1500
    )
    harness_default_max_repair_attempts: int = Field(
        default=2, ge=0, le=5
    )
    harness_max_output_tokens: int | None = Field(
        default=None, ge=1024, le=65536
    )

    @property
    def is_production_runtime(self) -> bool:
        """Return True when running in production/staging or inside Cloud Run."""
        return self.environment.strip().lower() in {
            "prod",
            "production",
            "staging",
        } or bool(os.environ.get("K_SERVICE"))

    @property
    def allowed_admin_emails_set(self) -> frozenset[str]:
        """Parse comma/whitespace-separated ADMIN_ALLOWED_EMAILS into normalized set."""
        raw = self.admin_allowed_emails.replace(";", ",").replace(" ", ",")
        return frozenset(
            item.strip().lower() for item in raw.split(",") if item.strip()
        )

    @property
    def backend_oidc_audiences_set(self) -> frozenset[str]:
        """Parse comma/whitespace-separated BACKEND_OIDC_AUDIENCE into normalized set."""
        raw = (self.backend_oidc_audience or "").replace(";", ",").replace(" ", ",")
        return frozenset(
            item.strip().rstrip("/") for item in raw.split(",") if item.strip()
        )

    @property
    def allowed_cors_origins_list(self) -> list[str]:
        """Return explicit CORS origins; localhost defaults apply only outside production."""
        raw = (self.allowed_cors_origins or "").replace(";", ",").replace(" ", ",")
        configured = [item.strip().rstrip("/") for item in raw.split(",") if item.strip()]
        if configured:
            return configured
        if self.is_production_runtime:
            return []
        return [
            "http://localhost:8080",
            "http://127.0.0.1:8080",
            "http://localhost:4321",
            "http://127.0.0.1:4321",
            "http://localhost:3000",
        ]

    @property
    def oidc_enforcement_enabled(self) -> bool:
        """Return True when Control Plane endpoints must enforce Google OIDC ID tokens."""
        return bool(
            self.is_production_runtime
            or self.require_oidc_auth
            or (self.admin_panel_service_account_email or "").strip()
            or (self.mcp_client_service_account_email or "").strip()
            or self.allowed_admin_emails_set
            or (self.scheduler_service_account_email or "").strip()
            or (self.pubsub_push_service_account_email or "").strip()
        )

    @model_validator(mode="after")
    def validate_production_secrets(self) -> "Settings":
        """Fail closed when running in production/Cloud Run with default or weak secrets."""
        if not self.is_production_runtime:
            return self

        cleaned = (self.secret_vault_key or "").strip()
        lowered = cleaned.lower()
        if (
            len(cleaned) < 16
            or lowered in _FORBIDDEN_PROD_SECRETS
            or lowered.startswith(("replace-with-", "changeme"))
        ):
            raise ValueError(
                "SECRET_VAULT_KEY must be configured with a non-default secret "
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
        from app.schemas.inference import supported_efforts_for_model

        return tuple(
            supported_efforts_for_model(
                model_name,
                model_tier=model_tier,
                provider=provider,
            )
        )


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached singleton Settings instance."""
    return Settings()
