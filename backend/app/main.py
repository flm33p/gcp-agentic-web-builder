"""FastAPI application entrypoint with shared services and FastMCP SSE server."""

import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

import httpx
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1.health import router as health_router
from app.api.v1.router import api_v1_router
from app.core.config import Settings, get_settings
from app.core.exceptions import register_exception_handlers
from app.core.telemetry_logging import (
    configure_structured_logging,
    extract_trace_id,
    trace_context_var,
)
from app.gateways.dual_gateway import DualInferenceGateway
from app.mcp.server import create_mcp_asgi_app, create_mcp_server
from app.services.endpoint_catalog_service import EndpointCatalogService
from app.services.gcp_auth import GoogleOidcTokenVerifier
from app.services.harness_service import HarnessService
from app.services.ingestion_service import IngestionService
from app.services.media_service import MediaService
from app.services.passkey_service import PasskeyService
from app.services.planner_service import PlannerService
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import (
    FirestoreRepository,
    InMemorySiteRegistry,
    RAGService,
    SiteService,
    SyncService,
)
from app.services.style_service import StyleService
from app.services.telegram_service import TelegramNotifier
from app.services.telemetry_service import TelemetryService
from app.services.translation_service import TranslationService
from app.services.web_context_service import SafeWebContextService

_DEFAULT_HTTPX_ASYNC_CLIENT = httpx.AsyncClient


def create_app(settings: Settings | None = None) -> FastAPI:
    """Build and configure the FastAPI application with OpenAPI 3.1.0 and FastMCP SSE."""
    resolved_settings = settings or get_settings()
    configure_structured_logging(
        gcp_project_id=resolved_settings.gcp_project_id,
        log_level=resolved_settings.log_level,
        enabled=resolved_settings.is_production_runtime
        or resolved_settings.structured_json_logging,
    )

    @asynccontextmanager
    async def lifespan(application: FastAPI) -> AsyncIterator[None]:
        shared_client = _DEFAULT_HTTPX_ASYNC_CLIENT(
            limits=httpx.Limits(
                max_connections=100,
                max_keepalive_connections=20,
                keepalive_expiry=30.0,
            ),
            timeout=httpx.Timeout(
                resolved_settings.request_timeout_seconds,
                connect=15.0,
            ),
            trust_env=False,
        )
        application.state.shared_http_client = shared_client
        application.state.firestore_repository.set_shared_http_client(shared_client)
        application.state.media_service.set_shared_http_client(shared_client)
        application.state.telegram_notifier.set_shared_http_client(shared_client)
        application.state.dual_gateway.set_shared_http_client(shared_client)
        application.state.ingestion_service.set_shared_http_client(shared_client)
        application.state.endpoint_catalog_service.set_shared_http_client(shared_client)
        application.state.web_context_service.set_shared_http_client(shared_client)
        application.state.translation_service.set_shared_http_client(shared_client)
        if hasattr(application.state.oidc_verifier, "set_shared_http_client"):
            application.state.oidc_verifier.set_shared_http_client(shared_client)
        try:
            yield
        finally:
            application.state.firestore_repository.set_shared_http_client(None)
            application.state.media_service.set_shared_http_client(None)
            application.state.telegram_notifier.set_shared_http_client(None)
            application.state.dual_gateway.set_shared_http_client(None)
            application.state.ingestion_service.set_shared_http_client(None)
            application.state.endpoint_catalog_service.set_shared_http_client(None)
            application.state.web_context_service.set_shared_http_client(None)
            application.state.translation_service.set_shared_http_client(None)
            if hasattr(application.state.oidc_verifier, "set_shared_http_client"):
                application.state.oidc_verifier.set_shared_http_client(None)
            application.state.shared_http_client = None
            await shared_client.aclose()

    application = FastAPI(
        title="AI Web & Portfolio Engine API",
        version="0.1.0",
        description=(
            "Backend API and Dual Inference Gateway (System 1 Decision Models: "
            "Gemini Decisions API / Clef / Jev + System 2 Generative RAG: "
            "Gemini / Vertex AI / Ollama / BYOK) for AI Web & Portfolio Engine."
        ),
        license_info={"name": "MIT"},
        lifespan=lifespan,
    )
    application.openapi_version = "3.1.0"

    site_registry = InMemorySiteRegistry()
    firestore_repository = FirestoreRepository(resolved_settings)
    media_service = MediaService(resolved_settings)
    secret_vault_service = SecretVaultService(
        settings=resolved_settings,
        firestore=firestore_repository,
    )
    telegram_notifier = TelegramNotifier(
        resolved_settings,
        vault_service=secret_vault_service,
    )
    dual_gateway = DualInferenceGateway(
        resolved_settings,
        vault_service=secret_vault_service,
    )
    style_service = StyleService(
        settings=resolved_settings,
        gateway=dual_gateway,
        firestore=firestore_repository,
        vault_service=secret_vault_service,
    )
    secret_vault_service.style_service = style_service
    ingestion_service = IngestionService(
        resolved_settings,
        vault_service=secret_vault_service,
    )
    endpoint_catalog_service = EndpointCatalogService(
        resolved_settings,
        vault_service=secret_vault_service,
    )
    web_context_service = SafeWebContextService(
        resolved_settings,
        gateway=dual_gateway,
        vault_service=secret_vault_service,
    )
    site_service = SiteService(
        settings=resolved_settings,
        registry=site_registry,
        gateway=dual_gateway,
        telegram=telegram_notifier,
        firestore=firestore_repository,
        ingestion_service=ingestion_service,
        vault_service=secret_vault_service,
        style_service=style_service,
        media_service=media_service,
    )
    rag_service = RAGService(site_service)
    sync_service = SyncService(site_service)
    planner_service = PlannerService(
        settings=resolved_settings,
        gateway=dual_gateway,
        site_service=site_service,
        vault_service=secret_vault_service,
    )
    translation_service = TranslationService(resolved_settings)
    harness_service = HarnessService(
        settings=resolved_settings,
        gateway=dual_gateway,
        site_service=site_service,
        vault_service=secret_vault_service,
        telegram=telegram_notifier,
        translation_service=translation_service,
    )
    oidc_verifier = GoogleOidcTokenVerifier(resolved_settings)
    passkey_service = PasskeyService(
        settings=resolved_settings,
        firestore=firestore_repository,
    )
    telemetry_service = TelemetryService(
        settings=resolved_settings,
        firestore=firestore_repository,
        vault_service=secret_vault_service,
        telegram=telegram_notifier,
    )
    mcp_server = create_mcp_server(
        site_service=site_service,
        telegram_notifier=telegram_notifier,
        rag_service=rag_service,
        sync_service=sync_service,
        planner_service=planner_service,
        vault_service=secret_vault_service,
    )

    application.state.settings = resolved_settings
    application.state.shared_http_client = None
    application.state.dual_gateway = dual_gateway
    application.state.site_registry = site_registry
    application.state.telegram_notifier = telegram_notifier
    application.state.firestore_repository = firestore_repository
    application.state.secret_vault_service = secret_vault_service
    application.state.ingestion_service = ingestion_service
    application.state.endpoint_catalog_service = endpoint_catalog_service
    application.state.web_context_service = web_context_service
    application.state.style_service = style_service
    application.state.site_service = site_service
    application.state.rag_service = rag_service
    application.state.sync_service = sync_service
    application.state.planner_service = planner_service
    application.state.translation_service = translation_service
    application.state.harness_service = harness_service
    application.state.media_service = media_service
    application.state.oidc_verifier = oidc_verifier
    application.state.passkey_service = passkey_service
    application.state.telemetry_service = telemetry_service
    application.state.mcp_server = mcp_server

    @application.middleware("http")
    async def attach_cloud_trace_context(request: Request, call_next):
        trace_id = (
            extract_trace_id(request.headers.get("x-cloud-trace-context"))
            or uuid.uuid4().hex
        )
        token = trace_context_var.set(trace_id)
        try:
            response = await call_next(request)
            response.headers.setdefault("X-AWB-Trace-Id", trace_id[:16])
            return response
        finally:
            trace_context_var.reset(token)

    application.add_middleware(
        CORSMiddleware,
        allow_origins=resolved_settings.allowed_cors_origins_list,
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_exception_handlers(application)
    application.include_router(health_router)
    application.include_router(api_v1_router)
    application.mount(
        "/mcp",
        create_mcp_asgi_app(
            mcp_server,
            resolved_settings,
            oidc_verifier=oidc_verifier,
        ),
    )

    return application


app = create_app()
