"""Shared FastAPI dependencies retrieving singleton services from app.state."""

from __future__ import annotations

from fastapi import Request

from app.core.config import Settings, get_settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.services.endpoint_catalog_service import EndpointCatalogService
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

__all__ = [
    "InMemorySiteRegistry",
    "get_app_settings",
    "get_dual_gateway",
    "get_endpoint_catalog_service",
    "get_firestore_repository",
    "get_ingestion_service",
    "get_media_service",
    "get_passkey_service",
    "get_harness_service",
    "get_planner_service",
    "get_rag_service",
    "get_secret_vault_service",
    "get_site_registry",
    "get_site_service",
    "get_style_service",
    "get_sync_service",
    "get_telegram_notifier",
    "get_telemetry_service",
    "get_translation_service",
    "get_web_context_service",
]


def get_app_settings(request: Request) -> Settings:
    """Retrieve Settings instance from app.state or cached defaults."""
    settings = getattr(request.app.state, "settings", None)
    if settings is None:
        settings = get_settings()
        request.app.state.settings = settings
    return settings


def get_dual_gateway(request: Request) -> DualInferenceGateway:
    """Retrieve shared DualInferenceGateway singleton from app.state."""
    gateway = getattr(request.app.state, "dual_gateway", None)
    if gateway is None:
        gateway = DualInferenceGateway(
            get_app_settings(request),
            vault_service=get_secret_vault_service(request),
        )
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            gateway.set_shared_http_client(shared_client)
        request.app.state.dual_gateway = gateway
    return gateway


def get_site_registry(request: Request) -> InMemorySiteRegistry:
    """Retrieve shared InMemorySiteRegistry singleton from app.state."""
    registry = getattr(request.app.state, "site_registry", None)
    if registry is None:
        registry = InMemorySiteRegistry()
        request.app.state.site_registry = registry
    return registry


def get_telegram_notifier(request: Request) -> TelegramNotifier:
    """Retrieve shared TelegramNotifier singleton from app.state."""
    notifier = getattr(request.app.state, "telegram_notifier", None)
    if notifier is None:
        notifier = TelegramNotifier(
            get_app_settings(request),
            vault_service=get_secret_vault_service(request),
        )
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            notifier.set_shared_http_client(shared_client)
        request.app.state.telegram_notifier = notifier
    return notifier


def get_firestore_repository(request: Request) -> FirestoreRepository:
    """Retrieve shared FirestoreRepository singleton from app.state."""
    repo = getattr(request.app.state, "firestore_repository", None)
    if repo is None:
        repo = FirestoreRepository(get_app_settings(request))
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            repo.set_shared_http_client(shared_client)
        request.app.state.firestore_repository = repo
    return repo


def get_secret_vault_service(request: Request) -> SecretVaultService:
    """Retrieve shared SecretVaultService singleton from app.state."""
    service = getattr(request.app.state, "secret_vault_service", None)
    if service is None:
        service = SecretVaultService(
            settings=get_app_settings(request),
            firestore=get_firestore_repository(request),
            style_service=getattr(request.app.state, "style_service", None),
        )
        request.app.state.secret_vault_service = service
    return service


def get_ingestion_service(request: Request) -> IngestionService:
    """Retrieve shared IngestionService singleton from app.state."""
    service = getattr(request.app.state, "ingestion_service", None)
    if service is None:
        service = IngestionService(
            get_app_settings(request),
            vault_service=get_secret_vault_service(request),
            media_service=get_media_service(request),
        )
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            service.set_shared_http_client(shared_client)
        request.app.state.ingestion_service = service
    return service


def get_style_service(request: Request) -> StyleService:
    """Retrieve shared StyleService singleton from app.state."""
    service = getattr(request.app.state, "style_service", None)
    if service is None:
        service = StyleService(
            settings=get_app_settings(request),
            gateway=get_dual_gateway(request),
            firestore=get_firestore_repository(request),
            vault_service=get_secret_vault_service(request),
        )
        request.app.state.style_service = service
    return service


def get_site_service(request: Request) -> SiteService:
    """Retrieve shared SiteService singleton from app.state."""
    service = getattr(request.app.state, "site_service", None)
    if service is None:
        service = SiteService(
            settings=get_app_settings(request),
            registry=get_site_registry(request),
            gateway=get_dual_gateway(request),
            telegram=get_telegram_notifier(request),
            firestore=get_firestore_repository(request),
            ingestion_service=get_ingestion_service(request),
            vault_service=get_secret_vault_service(request),
            style_service=get_style_service(request),
            media_service=get_media_service(request),
        )
        request.app.state.site_service = service
    return service


def get_rag_service(request: Request) -> RAGService:
    """Retrieve shared RAGService singleton from app.state."""
    service = getattr(request.app.state, "rag_service", None)
    if service is None:
        service = RAGService(get_site_service(request))
        request.app.state.rag_service = service
    return service


def get_sync_service(request: Request) -> SyncService:
    """Retrieve shared SyncService singleton from app.state."""
    service = getattr(request.app.state, "sync_service", None)
    if service is None:
        service = SyncService(get_site_service(request))
        request.app.state.sync_service = service
    return service


def get_planner_service(request: Request) -> PlannerService:
    """Retrieve shared PlannerService singleton from app.state."""
    service = getattr(request.app.state, "planner_service", None)
    if service is None:
        service = PlannerService(
            settings=get_app_settings(request),
            gateway=get_dual_gateway(request),
            site_service=get_site_service(request),
            vault_service=get_secret_vault_service(request),
        )
        request.app.state.planner_service = service
    return service


def get_translation_service(request: Request) -> TranslationService:
    """Retrieve shared TranslationService singleton from app.state."""
    service = getattr(request.app.state, "translation_service", None)
    if service is None:
        service = TranslationService(get_app_settings(request))
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            service.set_shared_http_client(shared_client)
        request.app.state.translation_service = service
    return service


def get_harness_service(request: Request) -> HarnessService:
    """Retrieve shared HarnessService singleton from app.state."""
    service = getattr(request.app.state, "harness_service", None)
    if service is None:
        service = HarnessService(
            settings=get_app_settings(request),
            gateway=get_dual_gateway(request),
            site_service=get_site_service(request),
            vault_service=get_secret_vault_service(request),
            telegram=get_telegram_notifier(request),
            translation_service=get_translation_service(request),
        )
        request.app.state.harness_service = service
    return service


def get_media_service(request: Request) -> MediaService:
    """Retrieve shared MediaService singleton from app.state."""
    service = getattr(request.app.state, "media_service", None)
    if service is None:
        service = MediaService(get_app_settings(request))
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            service.set_shared_http_client(shared_client)
        request.app.state.media_service = service
    return service


def get_endpoint_catalog_service(request: Request) -> EndpointCatalogService:
    """Retrieve shared EndpointCatalogService singleton from app.state."""
    service = getattr(request.app.state, "endpoint_catalog_service", None)
    if service is None:
        service = EndpointCatalogService(
            get_app_settings(request),
            vault_service=get_secret_vault_service(request),
        )
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            service.set_shared_http_client(shared_client)
        request.app.state.endpoint_catalog_service = service
    return service


def get_web_context_service(request: Request) -> SafeWebContextService:
    """Retrieve shared SafeWebContextService singleton from app.state."""
    service = getattr(request.app.state, "web_context_service", None)
    if service is None:
        service = SafeWebContextService(
            get_app_settings(request),
            gateway=get_dual_gateway(request),
            vault_service=get_secret_vault_service(request),
        )
        shared_client = getattr(request.app.state, "shared_http_client", None)
        if shared_client is not None:
            service.set_shared_http_client(shared_client)
        request.app.state.web_context_service = service
    return service


def get_passkey_service(request: Request) -> PasskeyService:
    """Retrieve shared PasskeyService singleton from app.state."""
    service = getattr(request.app.state, "passkey_service", None)
    if service is None:
        service = PasskeyService(
            settings=get_app_settings(request),
            firestore=get_firestore_repository(request),
        )
        request.app.state.passkey_service = service
    return service


def get_telemetry_service(request: Request) -> TelemetryService:
    """Retrieve shared TelemetryService singleton from app.state."""
    service = getattr(request.app.state, "telemetry_service", None)
    if service is None:
        service = TelemetryService(
            settings=get_app_settings(request),
            firestore=get_firestore_repository(request),
            vault_service=get_secret_vault_service(request),
            telegram=get_telegram_notifier(request),
        )
        request.app.state.telemetry_service = service
    return service

