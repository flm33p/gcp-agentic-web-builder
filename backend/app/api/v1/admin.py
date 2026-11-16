"""Control Plane Admin endpoints protected by Bearer authentication."""

from __future__ import annotations

from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException

from app.api.v1.dependencies import (
    get_media_service,
    get_planner_service,
    get_site_service,
    get_sync_service,
    get_telegram_notifier,
)
from app.core.security import verify_admin_bearer_token
from app.schemas.api import (
    BuildSiteRequest,
    BuildSiteResponse,
    ChaosTriggerRequest,
    ChaosTriggerResponse,
    ListSitesResponse,
    PlanSiteRequest,
    PlanSiteResponse,
    SignedUrlRequest,
    SignedUrlResponse,
    SyncSiteRequest,
    SyncSiteResponse,
)
from app.services.media_service import MediaService
from app.services.planner_service import PlannerService
from app.services.site_service import SiteService, SyncService
from app.services.telegram_service import TelegramNotifier

router = APIRouter(
    prefix="/admin",
    tags=["Control Plane (Admin)"],
    dependencies=[Depends(verify_admin_bearer_token)],
)


@router.get("/sites", response_model=ListSitesResponse, summary="List Managed Websites")
async def list_sites(
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> ListSitesResponse:
    """List planned and published sites with status and last synchronization timestamp."""
    return await site_service.list_sites()


@router.post(
    "/sites/plan",
    response_model=PlanSiteResponse,
    summary="Generate /plan SiteBlueprint",
)
async def plan_site(
    body: PlanSiteRequest,
    planner_service: Annotated[PlannerService, Depends(get_planner_service)],
) -> PlanSiteResponse:
    """Analyze heterogeneous sources on Control Plane and propose an editable SiteBlueprint."""
    return await planner_service.plan_site(body)


@router.post(
    "/sites/build",
    response_model=BuildSiteResponse,
    summary="Build SiteSpec from Approved Blueprint",
)
async def build_site(
    body: BuildSiteRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> BuildSiteResponse:
    """Validate an approved SiteBlueprint, initialize collections, index RAG, and publish SiteSpec."""
    return await site_service.build_site(body)


@router.post(
    "/sites/{site_id}/sync",
    response_model=SyncSiteResponse,
    summary="Trigger ETag/SHA-256 Sync",
)
async def sync_site(
    site_id: str,
    body: SyncSiteRequest,
    sync_service: Annotated[SyncService, Depends(get_sync_service)],
) -> SyncSiteResponse:
    """Check source headers/hashes for updates without recomputing unchanged embeddings."""
    return await sync_service.sync_site(site_id, body, notify_telegram=True)


@router.post(
    "/media/signed-url",
    response_model=SignedUrlResponse,
    summary="Generate GCS Signed URLs",
)
async def generate_signed_urls(
    body: SignedUrlRequest,
    media_service: Annotated[MediaService, Depends(get_media_service)],
) -> SignedUrlResponse:
    """Generate direct-to-GCS PUT Signed URLs avoiding Cloud Run 32 MB request limits."""
    return media_service.generate_signed_urls(body)


@router.post(
    "/chaos/trigger-500",
    response_model=ChaosTriggerResponse,
    summary="Inject Controlled 500 Fault for Chaos Engineering",
)
async def trigger_chaos_500(
    body: ChaosTriggerRequest,
    telegram_notifier: Annotated[TelegramNotifier, Depends(get_telegram_notifier)],
) -> ChaosTriggerResponse:
    """Deliberately emit HTTP 500 and trigger real-time Telegram alerting."""
    if body.notify_telegram:
        await telegram_notifier.notify_chaos_fault(body.reason)
    raise HTTPException(
        status_code=500,
        detail={
            "error": "chaos_fault_injected",
            "reason": body.reason,
            "notify_telegram": body.notify_telegram,
            "timestamp": datetime.now(UTC).isoformat(),
        },
    )
