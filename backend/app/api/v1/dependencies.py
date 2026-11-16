"""Shared FastAPI dependencies and in-memory Phase 1A site registry."""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Any

from fastapi import Request

from app.core.config import Settings, get_settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.blueprint import SiteBlueprint
from app.schemas.site_spec import SiteSpec


@dataclass
class InMemorySiteRegistry:
    """Lightweight in-memory store used before Phase 1B/2 Firestore persistence wiring."""

    blueprints: dict[str, SiteBlueprint] = field(default_factory=dict)
    specs: dict[str, SiteSpec] = field(default_factory=dict)
    collections: dict[str, dict[str, list[dict[str, Any]]]] = field(
        default_factory=dict
    )
    last_synced: dict[str, datetime] = field(default_factory=dict)

    def ensure_site_collections(self, site_id: str, collection_names: list[str]) -> None:
        site_cols = self.collections.setdefault(site_id, {})
        for name in collection_names:
            site_cols.setdefault(name, [])

    def record_sync(self, site_id: str) -> datetime:
        now = datetime.now(UTC)
        self.last_synced[site_id] = now
        return now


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
        gateway = DualInferenceGateway(get_app_settings(request))
        request.app.state.dual_gateway = gateway
    return gateway


def get_site_registry(request: Request) -> InMemorySiteRegistry:
    """Retrieve shared InMemorySiteRegistry singleton from app.state."""
    registry = getattr(request.app.state, "site_registry", None)
    if registry is None:
        registry = InMemorySiteRegistry()
        request.app.state.site_registry = registry
    return registry
