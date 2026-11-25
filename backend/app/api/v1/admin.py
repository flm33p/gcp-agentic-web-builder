"""Control Plane Admin endpoints protected by Google OIDC / Cloud Run IAM authentication."""

from __future__ import annotations

from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, Response

from app.api.v1.dependencies import (
    get_endpoint_catalog_service,
    get_media_service,
    get_planner_service,
    get_secret_vault_service,
    get_site_service,
    get_sync_service,
    get_telegram_notifier,
)
from app.core.security import verify_admin_oidc_token, verify_admin_or_scheduler_oidc_token
from app.schemas.api import (
    AdminSettingsPayload,
    AdminSettingsResponse,
    BuildSiteRequest,
    BuildSiteResponse,
    ChaosTriggerRequest,
    ChaosTriggerResponse,
    DeleteResourceResponse,
    DuplicatePlanRequest,
    EndpointProbeRequest,
    EndpointProbeResponse,
    ListPlansResponse,
    ListSitesResponse,
    PlanSiteRequest,
    PlanSiteResponse,
    SignedUrlRequest,
    SignedUrlResponse,
    SiteStateUpdateResponse,
    SyncSiteRequest,
    SyncSiteResponse,
    UpdateSiteStateRequest,
    UpsertConnectionRequest,
    UpsertSecretRequest,
    UpsertTelegramRequest,
)
from app.schemas.blueprint import SiteBlueprint
from app.schemas.common import SecretProviderKey
from app.services.endpoint_catalog_service import EndpointCatalogService
from app.services.media_service import MediaService
from app.services.planner_service import PlannerService
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import SiteService, SyncService
from app.services.telegram_service import TelegramNotifier

router = APIRouter(
    prefix="/admin",
    tags=["Control Plane (Admin)"],
    dependencies=[Depends(verify_admin_oidc_token)],
)

sync_router = APIRouter(
    prefix="/admin",
    tags=["Control Plane (Admin)"],
    dependencies=[Depends(verify_admin_or_scheduler_oidc_token)],
)


@router.get("/sites", response_model=ListSitesResponse, summary="List Managed Websites")
async def list_sites(
    site_service: Annotated[SiteService, Depends(get_site_service)],
    published_only: Annotated[bool, Query()] = False,
) -> ListSitesResponse:
    """List planned and published sites with status, URLs, and last synchronization timestamp."""
    return await site_service.list_sites(published_only=published_only)


@router.get("/plans", response_model=ListPlansResponse, summary="List Persisted SiteBlueprints")
async def list_plans(
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> ListPlansResponse:
    """List all persisted SiteBlueprints available in Revisar Planes."""
    return await site_service.list_plans()


@router.get(
    "/plans/{blueprint_id}",
    response_model=SiteBlueprint,
    summary="Get Persisted SiteBlueprint",
)
async def get_plan(
    blueprint_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteBlueprint:
    """Return a persisted SiteBlueprint by blueprint_id."""
    return await site_service.get_plan(blueprint_id)


@router.put(
    "/plans/{blueprint_id}",
    response_model=SiteBlueprint,
    summary="Update Persisted SiteBlueprint",
)
async def update_plan(
    blueprint_id: str,
    body: SiteBlueprint,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteBlueprint:
    """Update and persist an existing SiteBlueprint."""
    return await site_service.update_plan(blueprint_id, body)


@router.delete(
    "/plans/{blueprint_id}",
    response_model=DeleteResourceResponse,
    summary="Delete Persisted SiteBlueprint",
)
async def delete_plan(
    blueprint_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> DeleteResourceResponse:
    """Delete a persisted SiteBlueprint from Firestore."""
    return await site_service.delete_plan(blueprint_id)


@router.post(
    "/plans/{blueprint_id}/duplicate",
    response_model=SiteBlueprint,
    summary="Duplicate Persisted SiteBlueprint",
)
async def duplicate_plan(
    blueprint_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    body: DuplicatePlanRequest | None = None,
) -> SiteBlueprint:
    """Clone an existing persisted SiteBlueprint with fresh identifiers."""
    return await site_service.duplicate_plan(blueprint_id, body)


@router.post(
    "/sites/plan",
    response_model=PlanSiteResponse,
    summary="Generate /plan SiteBlueprint",
)
async def plan_site(
    body: PlanSiteRequest,
    planner_service: Annotated[PlannerService, Depends(get_planner_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> PlanSiteResponse:
    """Analyze heterogeneous sources on Control Plane and propose an editable SiteBlueprint."""
    await vault_service.purge_expired_secrets()
    return await planner_service.plan_site(body)


@router.post(
    "/sites/build",
    response_model=BuildSiteResponse,
    summary="Build SiteSpec from Approved Blueprint",
)
async def build_site(
    body: BuildSiteRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> BuildSiteResponse:
    """Validate an approved SiteBlueprint, initialize collections, index RAG, and publish SiteSpec."""
    await vault_service.purge_expired_secrets()
    return await site_service.build_site(body)


@router.patch(
    "/sites/{site_id}/state",
    response_model=SiteStateUpdateResponse,
    summary="Update Site Maintenance Mode or Root Portfolio",
)
async def update_site_state(
    site_id: str,
    body: UpdateSiteStateRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> SiteStateUpdateResponse:
    """Toggle maintenance mode or atomically assign the single root portfolio tick."""
    await vault_service.purge_expired_secrets()
    return await site_service.update_site_state(site_id, body)


@router.delete(
    "/sites/{site_id}",
    response_model=DeleteResourceResponse,
    summary="Delete Published Website",
)
async def delete_site(
    site_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> DeleteResourceResponse:
    """Delete a managed website from runtime and Firestore."""
    return await site_service.delete_site(site_id)


@router.get(
    "/sites/{site_id}/export.zip",
    summary="Export Published Site as Portable ZIP (Admin Only)",
    responses={200: {"content": {"application/zip": {}}}},
    response_class=Response,
)
async def export_site_zip_admin(
    site_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> Response:
    """Package SiteSpec, dynamic collections, and Styles Refero assets into a portable .zip."""
    zip_bytes = await site_service.export_site_zip(site_id)
    safe_name = "".join(ch for ch in site_id if ch.isalnum() or ch in {"-", "_"}) or "site"
    return Response(
        content=zip_bytes,
        media_type="application/zip",
        headers={"Content-Disposition": f'attachment; filename="{safe_name}-site.zip"'},
    )


@sync_router.post(
    "/sites/{site_id}/sync",
    response_model=SyncSiteResponse,
    summary="Trigger ETag/SHA-256 Sync",
)
async def sync_site(
    site_id: str,
    body: SyncSiteRequest,
    sync_service: Annotated[SyncService, Depends(get_sync_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> SyncSiteResponse:
    """Check source headers/hashes for updates without recomputing unchanged embeddings."""
    await vault_service.purge_expired_secrets()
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
    return await media_service.generate_signed_urls_async(body)


@router.get(
    "/settings",
    response_model=AdminSettingsResponse,
    summary="Get Control Plane Configuration, Connections & Secret Vault",
)
async def get_admin_settings(
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Return Control Plane settings, named connections, and non-secret vault statuses (never plaintext or masked)."""
    return await vault_service.get_admin_settings()


@router.put(
    "/settings",
    response_model=AdminSettingsResponse,
    summary="Update Control Plane Technical Configuration",
)
async def update_admin_settings(
    body: AdminSettingsPayload,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Update pre-configured technical options, enabled providers, and quota limits."""
    return await vault_service.update_admin_settings(body)


@router.post(
    "/settings/secrets",
    response_model=AdminSettingsResponse,
    summary="Encrypt and Store API Key with Target & Expiration",
)
async def upsert_secret(
    body: UpsertSecretRequest,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Encrypt an API key with AES-256-GCM into the chosen storage backend with optional expiration."""
    return await vault_service.upsert_secret(body)


@router.delete(
    "/settings/secrets/{secret_key}",
    response_model=AdminSettingsResponse,
    summary="Delete Stored API Key from Vault",
)
async def delete_secret(
    secret_key: SecretProviderKey,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Remove an API key immediately from runtime and persistent vault storage."""
    return await vault_service.delete_secret(secret_key)


@router.post(
    "/settings/connections",
    response_model=AdminSettingsResponse,
    summary="Create Independent Named Inference Connection",
)
async def create_connection(
    body: UpsertConnectionRequest,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Encrypt and store a new independent named connection for Creation, Webs, or Decisions."""
    return await vault_service.upsert_connection(body)


@router.put(
    "/settings/connections/{connection_id}",
    response_model=AdminSettingsResponse,
    summary="Update Independent Named Inference Connection",
)
async def update_connection(
    connection_id: str,
    body: UpsertConnectionRequest,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Update a saved named connection while preserving existing encrypted secrets if omitted."""
    return await vault_service.upsert_connection(body, connection_id=connection_id)


@router.delete(
    "/settings/connections/{connection_id}",
    response_model=AdminSettingsResponse,
    summary="Delete Independent Named Inference Connection",
)
async def delete_connection(
    connection_id: str,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Permanently delete a named inference connection and its encrypted credentials."""
    return await vault_service.delete_connection(connection_id)


@router.post(
    "/settings/integrations/telegram",
    response_model=AdminSettingsResponse,
    summary="Save Unified Telegram Bot Token and Chat ID",
)
async def upsert_telegram(
    body: UpsertTelegramRequest,
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Encrypt and save Telegram Bot Token and Chat ID together in one card action."""
    return await vault_service.upsert_telegram(body)


@router.delete(
    "/settings/integrations/telegram",
    response_model=AdminSettingsResponse,
    summary="Delete Telegram Bot Token and Chat ID",
)
async def delete_telegram(
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> AdminSettingsResponse:
    """Permanently remove Telegram credentials from the encrypted vault."""
    return await vault_service.delete_telegram()


@router.post(
    "/endpoints/probe",
    response_model=EndpointProbeResponse,
    summary="Probe AI Endpoint, Discover Models & Supported Efforts",
)
async def probe_endpoint(
    body: EndpointProbeRequest,
    catalog_service: Annotated[
        EndpointCatalogService, Depends(get_endpoint_catalog_service)
    ],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> EndpointProbeResponse:
    """Test endpoint reachability, fetch available models, and optionally smoke-test inference."""
    await vault_service.purge_expired_secrets()
    return await catalog_service.probe_endpoint(body)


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

