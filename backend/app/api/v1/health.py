"""Healthcheck endpoint reporting Dual Gateway & AI provider status."""

from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends

from app.api.v1.dependencies import get_app_settings, get_dual_gateway
from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import HealthResponse

router = APIRouter(tags=["Infra & Health"])


@router.get("/health", response_model=HealthResponse, summary="Service & AI Gateway Health")
async def healthcheck(
    settings: Annotated[Settings, Depends(get_app_settings)],
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
) -> HealthResponse:
    """Return Cloud Run health status, provider circuits, and separated plane quotas."""
    control_quota, data_quota = gateway.get_quota_snapshots()
    return HealthResponse(
        status="ok",
        environment=settings.environment,
        use_vertex_ai=settings.use_vertex_ai,
        providers=gateway.get_provider_health(),
        control_plane_quota=control_quota,
        data_plane_quota=data_quota,
        timestamp=datetime.now(UTC),
    )
