"""Control Plane Admin endpoints protected by Google OIDC / Cloud Run IAM authentication."""

from __future__ import annotations

import hmac
from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, Response
from fastapi.responses import StreamingResponse

from app.api.v1.dependencies import (
    get_app_settings,
    get_endpoint_catalog_service,
    get_harness_service,
    get_media_service,
    get_passkey_service,
    get_planner_service,
    get_secret_vault_service,
    get_site_service,
    get_style_service,
    get_sync_service,
    get_telegram_notifier,
    get_telemetry_service,
)
from app.core.config import Settings
from app.core.exceptions import UnauthorizedAdminError
from app.core.security import (
    verify_admin_oidc_token,
    verify_admin_or_pubsub_oidc_token,
    verify_admin_or_scheduler_oidc_token,
)
from app.schemas.api import (
    AdminSettingsPayload,
    AdminSettingsResponse,
    ApplyConfigNoAiRequest,
    ApplyConfigNoAiResponse,
    ApproveSiteEditProposalResponse,
    BuildSiteRequest,
    BuildSiteResponse,
    CancelRunResponse,
    CatalogBatchGenerateRequest,
    CatalogBatchGenerateResponse,
    CatalogItemsListResponse,
    ChaosTriggerRequest,
    ChaosTriggerResponse,
    CompileEvaluatorRubricRequest,
    CompileEvaluatorRubricResponse,
    CreateStyleRequest,
    DeleteResourceResponse,
    DispatchSyncResponse,
    DuplicatePlanRequest,
    EndpointProbeRequest,
    EndpointProbeResponse,
    GenerateStyleRequest,
    GenerateStyleResponse,
    HarnessExecuteRequest,
    HarnessSkillDescriptor,
    IterateSitePatchRequest,
    IterateSitePatchResponse,
    ListPasskeysResponse,
    ListPlansResponse,
    ListRunsResponse,
    ListSiteEditProposalsResponse,
    ListSitesResponse,
    ListSiteVersionsResponse,
    ListStylesResponse,
    MediaDeleteResponse,
    MediaReplaceSignedUrlRequest,
    MediaReplaceSignedUrlResponse,
    MonitoringAlertAckResponse,
    ParseDesignMdRequest,
    ParseDesignMdResponse,
    PasskeyItem,
    PasskeyLoginOptionsResponse,
    PasskeyLoginVerifyRequest,
    PasskeyLoginVerifyResponse,
    PasskeyRegisterOptionsRequest,
    PasskeyRegisterOptionsResponse,
    PasskeyRegisterVerifyRequest,
    PasskeyStatusResponse,
    PlanSiteRequest,
    PlanSiteResponse,
    PubSubPushEnvelope,
    RejectSiteEditProposalRequest,
    RejectSiteEditProposalResponse,
    RestoreVersionResponse,
    SaveDraftRequest,
    SignedUrlRequest,
    SignedUrlResponse,
    SiteSourcesResponse,
    SiteStateUpdateResponse,
    SyncSiteRequest,
    SyncSiteResponse,
    TelemetryEventsResponse,
    TelemetrySummaryResponse,
    UpdateSiteContentRequest,
    UpdateSiteContentResponse,
    UpdateSiteSourcesRequest,
    UpdateSiteStateRequest,
    UpsertCatalogItemRequest,
    UpsertConnectionRequest,
    UpsertSecretRequest,
    UpsertTelegramRequest,
    VisualEffectsCatalogResponse,
)
from app.schemas.blueprint import CatalogItem, HarnessRunRecord, SiteBlueprint
from app.schemas.common import EditProposalStatus, SecretProviderKey, TelemetryEventType
from app.schemas.site_spec import CustomStyleTheme
from app.services.design_tokens_service import parse_design_md_tokens
from app.services.endpoint_catalog_service import EndpointCatalogService
from app.services.harness_service import HarnessService
from app.services.harness_skills import SkillRegistry
from app.services.media_service import MediaService
from app.services.passkey_service import PasskeyService
from app.services.planner_service import PlannerService
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import SiteService, SyncService
from app.services.style_service import StyleService
from app.services.telegram_service import TelegramNotifier
from app.services.telemetry_service import TelemetryService
from app.services.visual_effects_catalog import list_visual_effects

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

ops_alerts_router = APIRouter(
    prefix="/admin",
    tags=["Control Plane (Admin)"],
    dependencies=[Depends(verify_admin_or_pubsub_oidc_token)],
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


@router.put(
    "/sites/{site_id}/content",
    response_model=UpdateSiteContentResponse,
    summary="Update Published Site Text & Code Content (0 Tokens)",
)
async def update_site_content(
    site_id: str,
    body: UpdateSiteContentRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> UpdateSiteContentResponse:
    """Manually update text, HTML5 blocks, and scoped CSS of a published site at 0 tokens."""
    await vault_service.purge_expired_secrets()
    return await site_service.update_site_content(site_id, body)


@router.get(
    "/visual-effects",
    response_model=VisualEffectsCatalogResponse,
    summary="List Curated React Bits Visual Effects & Preview Base URL",
)
async def get_visual_effects_catalog(
    settings: Annotated[Settings, Depends(get_app_settings)],
) -> VisualEffectsCatalogResponse:
    """Return curated declarative React Bits visual effects and web_engine preview origin."""
    preview_base = (settings.web_engine_public_url or "").strip().rstrip("/")
    if not preview_base and (settings.public_base_domain or "").strip():
        clean_domain = (
            settings.public_base_domain.strip()
            .removeprefix("https://")
            .removeprefix("http://")
            .rstrip("/")
        )
        preview_base = f"https://{clean_domain}"
    return VisualEffectsCatalogResponse(
        effects=list_visual_effects(),
        preview_base_url=preview_base,
    )


@router.post(
    "/sites/{site_id}/iterate",
    response_model=IterateSitePatchResponse,
    summary="Surgical AI Site Iteration (Patch Targeted Blocks Only)",
)
async def iterate_site_patch(
    site_id: str,
    body: IterateSitePatchRequest,
    harness_service: Annotated[HarnessService, Depends(get_harness_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> IterateSitePatchResponse:
    """Apply targeted AI edits to selected/relevant blocks while preserving intact sections."""
    await vault_service.purge_expired_secrets()
    return await harness_service.iterate_site_patch(site_id, body)


@router.post(
    "/sites/{site_id}/iterate/stream",
    summary="Surgical AI Site Iteration via SSE (Keepalive Heartbeats)",
)
async def iterate_site_patch_stream(
    site_id: str,
    body: IterateSitePatchRequest,
    request: Request,
    harness_service: Annotated[HarnessService, Depends(get_harness_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> StreamingResponse:
    """Stream real-time SSE status/heartbeat events during surgical AI iteration to prevent origin timeouts."""
    await vault_service.purge_expired_secrets()
    return StreamingResponse(
        harness_service.iterate_site_patch_stream(
            site_id,
            body,
            is_disconnected=request.is_disconnected,
        ),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache, no-transform",
            "X-Accel-Buffering": "no",
        },
    )


@router.get(
    "/proposals",
    response_model=ListSiteEditProposalsResponse,
    summary="List Staged MCP Edit Proposals",
)
async def list_edit_proposals(
    site_service: Annotated[SiteService, Depends(get_site_service)],
    site_id: Annotated[str | None, Query()] = None,
    status: Annotated[EditProposalStatus | None, Query()] = None,
) -> ListSiteEditProposalsResponse:
    """List external/MCP edit proposals staged for manual admin review."""
    return await site_service.list_edit_proposals(site_id=site_id, status=status)


@router.post(
    "/proposals/{proposal_id}/approve",
    response_model=ApproveSiteEditProposalResponse,
    summary="Approve & Publish Staged MCP Edit Proposal",
)
async def approve_edit_proposal(
    proposal_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    telegram_notifier: Annotated[TelegramNotifier, Depends(get_telegram_notifier)],
    x_admin_user_email: Annotated[str | None, Header(alias="X-Admin-User-Email")] = None,
) -> ApproveSiteEditProposalResponse:
    """Manually approve a pending edit proposal and publish its changes to the live site."""
    result = await site_service.approve_edit_proposal(
        proposal_id,
        reviewed_by=x_admin_user_email,
    )
    await telegram_notifier.send_alert(
        (
            f"*Edit Proposal Approved* `{proposal_id}`\n"
            f"- Site: `{result.site_spec.site_id}` → `v{result.site_spec.version}`\n"
            f"- Reviewed by: `{x_admin_user_email or 'admin'}`"
        ),
        event_type="proposal_approved",
        metadata={
            "proposal_id": proposal_id,
            "site_id": result.site_spec.site_id,
            "version": result.site_spec.version,
        },
    )
    return result


@router.post(
    "/proposals/{proposal_id}/reject",
    response_model=RejectSiteEditProposalResponse,
    summary="Reject Staged MCP Edit Proposal",
)
async def reject_edit_proposal(
    proposal_id: str,
    body: RejectSiteEditProposalRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    telegram_notifier: Annotated[TelegramNotifier, Depends(get_telegram_notifier)],
    x_admin_user_email: Annotated[str | None, Header(alias="X-Admin-User-Email")] = None,
) -> RejectSiteEditProposalResponse:
    """Reject a pending edit proposal without modifying the live website."""
    result = await site_service.reject_edit_proposal(
        proposal_id,
        reason=body.reason,
        reviewed_by=x_admin_user_email,
    )
    await telegram_notifier.send_alert(
        (
            f"*Edit Proposal Rejected* `{proposal_id}`\n"
            f"- Site: `{result.proposal.site_id}`\n"
            f"- Reason: `{result.proposal.rejection_reason or 'none'}`"
        ),
        event_type="proposal_rejected",
        metadata={
            "proposal_id": proposal_id,
            "site_id": result.proposal.site_id,
        },
    )
    return result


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
    """Package SiteSpec, dynamic collections, and design tokens assets into a portable .zip."""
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


@sync_router.post(
    "/sync/dispatch",
    response_model=DispatchSyncResponse,
    summary="Dispatch Due Sync Sources Across Sites",
)
async def dispatch_due_syncs(
    sync_service: Annotated[SyncService, Depends(get_sync_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
    force: Annotated[bool, Query()] = False,
) -> DispatchSyncResponse:
    """Poll due sync_sources sections across published sites and apply surgical LLM patches."""
    await vault_service.purge_expired_secrets()
    return await sync_service.dispatch_due_syncs(force=force)


@router.post(
    "/media/signed-url",
    response_model=SignedUrlResponse,
    summary="Generate GCS Signed URLs",
)
async def generate_signed_urls(
    body: SignedUrlRequest,
    media_service: Annotated[MediaService, Depends(get_media_service)],
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SignedUrlResponse:
    """Generate direct-to-GCS PUT Signed URLs avoiding Cloud Run 32 MB request limits."""
    response = await media_service.generate_signed_urls_async(body)
    await site_service.register_uploaded_media_targets(body, response)
    return response


@router.post(
    "/sites/{site_id}/media/{asset_id}/replace-signed-url",
    response_model=MediaReplaceSignedUrlResponse,
    summary="Replace Site Media Asset In Place",
)
async def replace_site_media_asset(
    site_id: str,
    asset_id: str,
    body: MediaReplaceSignedUrlRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> MediaReplaceSignedUrlResponse:
    """Generate a Signed URL overwriting the existing object (same asset_id/path)."""
    asset, upload_url, expires = await site_service.replace_media_asset(site_id, asset_id, body)
    return MediaReplaceSignedUrlResponse(
        site_id=site_id,
        asset=asset,
        upload_url=upload_url,
        expires_in_seconds=expires,
    )


@router.delete(
    "/sites/{site_id}/media/{asset_id}",
    response_model=MediaDeleteResponse,
    summary="Delete Site Media Asset",
)
async def delete_site_media_asset(
    site_id: str,
    asset_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> MediaDeleteResponse:
    """Remove an asset from the catalogue and delete its GCS object (409 if referenced)."""
    await site_service.delete_media_asset(site_id, asset_id)
    return MediaDeleteResponse(site_id=site_id, asset_id=asset_id, deleted=True)


@router.post(
    "/projects/draft",
    response_model=SiteBlueprint,
    summary="Save Project Draft Blueprint",
)
async def save_project_draft(
    body: SaveDraftRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteBlueprint:
    """Persist or update a SiteBlueprint draft in Firestore at 0 LLM tokens."""
    return await site_service.save_draft(body.blueprint)


@router.post(
    "/projects/apply-config",
    response_model=ApplyConfigNoAiResponse,
    summary="Apply Safe Configuration Changes Without AI",
)
async def apply_project_config_no_ai(
    body: ApplyConfigNoAiRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> ApplyConfigNoAiResponse:
    """Apply theme, connections, rate limit, guardrails, and manual catalog changes at 0 tokens."""
    return await site_service.apply_config_no_ai(body)


@router.post(
    "/projects/run",
    summary="Execute Unified Agentic Harness (SSE)",
)
async def run_project_harness(
    body: HarnessExecuteRequest,
    request: Request,
    harness_service: Annotated[HarnessService, Depends(get_harness_service)],
) -> StreamingResponse:
    """Save draft and stream real-time SSE trace events across the bounded 7-step harness."""
    return StreamingResponse(
        harness_service.execute_stream(
            body,
            is_disconnected=request.is_disconnected,
        ),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


@router.post(
    "/runs/{run_id}/cancel",
    response_model=CancelRunResponse,
    summary="Cancel Active Harness Run",
)
async def cancel_harness_run(
    run_id: str,
    harness_service: Annotated[HarnessService, Depends(get_harness_service)],
) -> CancelRunResponse:
    """Cancel a running agentic harness execution cleanly while preserving the saved draft."""
    return await harness_service.cancel_run(run_id)


@router.get(
    "/runs",
    response_model=ListRunsResponse,
    summary="List Harness Executions",
)
async def list_harness_runs(
    site_service: Annotated[SiteService, Depends(get_site_service)],
    site_id: Annotated[str | None, Query()] = None,
) -> ListRunsResponse:
    """Return recent HarnessRunRecord executions optionally filtered by site_id."""
    return await site_service.list_run_records(site_id=site_id)


@router.get(
    "/runs/{run_id}",
    response_model=HarnessRunRecord,
    summary="Get Harness Execution Trace",
)
async def get_harness_run(
    run_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> HarnessRunRecord:
    """Fetch full trace events and checkpoint state for a single harness run."""
    return await site_service.get_run_record(run_id)


@router.post(
    "/design-tokens/parse",
    response_model=ParseDesignMdResponse,
    summary="Parse DESIGN.md / CSS Variables into DesignTokens",
)
async def parse_design_md(body: ParseDesignMdRequest) -> ParseDesignMdResponse:
    """Extract hex colors, typography, radius, and custom CSS variables at 0 LLM tokens."""
    tokens, count, warnings = parse_design_md_tokens(
        body.raw_markdown,
        base_theme=body.base_theme,
    )
    return ParseDesignMdResponse(
        design_tokens=tokens,
        extracted_vars_count=count,
        warnings=warnings,
    )


@router.get(
    "/sites/{site_id}/versions",
    response_model=ListSiteVersionsResponse,
    summary="List Published SiteSpec Version History",
)
async def list_site_versions(
    site_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> ListSiteVersionsResponse:
    """Return the retained published SiteSpec versions (up to 10) for rollback."""
    return await site_service.list_site_versions(site_id)


@router.post(
    "/sites/{site_id}/versions/{version}/restore",
    response_model=RestoreVersionResponse,
    summary="Restore Historical SiteSpec Version",
)
async def restore_site_version(
    site_id: str,
    version: int,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> RestoreVersionResponse:
    """Rollback a published site to an earlier SiteSpec snapshot without invoking LLMs."""
    return await site_service.restore_site_version(site_id, version)


@router.get(
    "/sites/{site_id}/catalog",
    response_model=CatalogItemsListResponse,
    summary="List Site Catalog Items",
)
async def list_site_catalog_items(
    site_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    collection_name: Annotated[str | None, Query(max_length=64)] = None,
) -> CatalogItemsListResponse:
    """List individual catalog items for a planned or published site."""
    return await site_service.list_catalog_items(site_id, collection_name=collection_name)


@router.post(
    "/sites/{site_id}/catalog",
    response_model=CatalogItem,
    summary="Create Individual Catalog Item",
)
async def create_site_catalog_item(
    site_id: str,
    body: UpsertCatalogItemRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> CatalogItem:
    """Create a manually curated catalog item (requires >= 1 populated field)."""
    return await site_service.create_catalog_item(site_id, body)


@router.put(
    "/sites/{site_id}/catalog/{item_id}",
    response_model=CatalogItem,
    summary="Update Individual Catalog Item",
)
async def update_site_catalog_item(
    site_id: str,
    item_id: str,
    body: UpsertCatalogItemRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> CatalogItem:
    """Update an individual catalog item preserving manual curation protection during sync."""
    return await site_service.update_catalog_item(site_id, item_id, body)


@router.delete(
    "/sites/{site_id}/catalog/{item_id}",
    response_model=DeleteResourceResponse,
    summary="Delete Individual Catalog Item",
)
async def delete_site_catalog_item(
    site_id: str,
    item_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    collection_name: Annotated[str | None, Query(max_length=64)] = None,
) -> DeleteResourceResponse:
    """Remove an individual catalog item from Firestore and blueprint."""
    return await site_service.delete_catalog_item(
        site_id, item_id, collection_name=collection_name
    )


@router.post(
    "/sites/{site_id}/catalog/ai-generate",
    response_model=CatalogBatchGenerateResponse,
    summary="Batch AI Generate Empty Catalog Columns",
)
async def batch_generate_site_catalog(
    site_id: str,
    body: CatalogBatchGenerateRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> CatalogBatchGenerateResponse:
    """Enrich selected empty catalog columns using multimodal LLM and System 1 tag classifier."""
    await vault_service.purge_expired_secrets()
    return await site_service.batch_generate_catalog_items(site_id, body)


@router.post(
    "/plans/{blueprint_id}/catalog/ai-generate",
    response_model=CatalogBatchGenerateResponse,
    summary="Batch AI Generate Plan Catalog Columns",
)
async def batch_generate_plan_catalog(
    blueprint_id: str,
    body: CatalogBatchGenerateRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> CatalogBatchGenerateResponse:
    """Enrich selected empty catalog columns directly on a persisted SiteBlueprint."""
    await vault_service.purge_expired_secrets()
    return await site_service.batch_generate_plan_catalog_items(blueprint_id, body)


@router.get(
    "/sites/{site_id}/sources",
    response_model=SiteSourcesResponse,
    summary="Get Unified Global Context Sources",
)
async def get_site_sources(
    site_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteSourcesResponse:
    """Return unified global ContextSources for a planned or published site."""
    return await site_service.get_site_sources(site_id)


@router.put(
    "/sites/{site_id}/sources",
    response_model=SiteSourcesResponse,
    summary="Update Unified Global Context Sources",
)
async def update_site_sources(
    site_id: str,
    body: UpdateSiteSourcesRequest,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteSourcesResponse:
    """Replace unified global ContextSources across blueprint, published SiteSpec, and RAG index."""
    return await site_service.update_site_sources(site_id, body)


@router.get(
    "/styles",
    response_model=ListStylesResponse,
    summary="List Built-in & Custom WCAG AA Style Themes",
)
async def list_styles(
    style_service: Annotated[StyleService, Depends(get_style_service)],
) -> ListStylesResponse:
    """List built-in presets and custom WCAG-validated style themes."""
    return await style_service.list_styles()


@router.post(
    "/styles",
    response_model=CustomStyleTheme,
    summary="Create Custom Style Theme (WCAG AA Validated)",
)
async def create_style(
    body: CreateStyleRequest,
    style_service: Annotated[StyleService, Depends(get_style_service)],
) -> CustomStyleTheme:
    """Validate WCAG AA contrast ratios and persist a custom named style theme."""
    return await style_service.create_style(body)


@router.post(
    "/styles/generate",
    response_model=GenerateStyleResponse,
    summary="AI-Assisted Custom Style Generation (WCAG AA Guaranteed)",
)
async def generate_style_with_ai(
    body: GenerateStyleRequest,
    style_service: Annotated[StyleService, Depends(get_style_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> GenerateStyleResponse:
    """Generate a custom theme palette using Creation LLM with deterministic WCAG AA repair."""
    await vault_service.purge_expired_secrets()
    return await style_service.generate_style_with_ai(body)


@router.delete(
    "/styles/{style_id}",
    response_model=DeleteResourceResponse,
    summary="Delete Custom Style Theme",
)
async def delete_style(
    style_id: str,
    style_service: Annotated[StyleService, Depends(get_style_service)],
) -> DeleteResourceResponse:
    """Delete a custom style theme (built-in presets are protected)."""
    return await style_service.delete_style(style_id)


@router.get(
    "/harness/skills",
    response_model=list[HarnessSkillDescriptor],
    summary="List Modular Harness v3 Skills",
)
async def list_harness_skills() -> list[HarnessSkillDescriptor]:
    """List the 4 modular on-demand Harness v3 skills."""
    return SkillRegistry().list_skills()


@router.get(
    "/settings",
    response_model=AdminSettingsResponse,
    summary="Get Control Plane Configuration, Connections & Secret Vault",
)
async def get_admin_settings(
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
    style_service: Annotated[StyleService, Depends(get_style_service)],
) -> AdminSettingsResponse:
    """Return Control Plane settings, named connections, custom styles, and non-secret vault statuses."""
    resp = await vault_service.get_admin_settings()
    styles = await style_service.list_styles()
    return resp.model_copy(update={"custom_styles": styles.styles})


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
    "/evaluators/compile-rubric",
    response_model=CompileEvaluatorRubricResponse,
    summary="Compile Evaluator Rubric into Editable Weighted Criteria & Input Schema",
)
async def compile_evaluator_rubric(
    body: CompileEvaluatorRubricRequest,
    harness_service: Annotated[HarnessService, Depends(get_harness_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
) -> CompileEvaluatorRubricResponse:
    """Use Creation AI + SYSTEM1_RUBRIC skill to compile an evaluation rubric into editable cards."""
    await vault_service.purge_expired_secrets()
    await vault_service.ensure_hydrated()
    return await harness_service.compile_evaluator_rubric(body)


@router.get(
    "/telemetry/summary",
    response_model=TelemetrySummaryResponse,
    summary="Get Persistent Cookieless Telemetry KPIs Across Sites",
)
async def get_telemetry_summary(
    telemetry_service: Annotated[TelemetryService, Depends(get_telemetry_service)],
    site_id: Annotated[str | None, Query(max_length=128)] = None,
    days: Annotated[int, Query(ge=1, le=30)] = 7,
) -> TelemetrySummaryResponse:
    """Return persistent KPI counters (pageviews, downloads, AI usage, tokens, security)."""
    return await telemetry_service.get_summary(site_id=site_id, days=days)


@router.get(
    "/telemetry/events",
    response_model=TelemetryEventsResponse,
    summary="List Recent Anonymized Telemetry Events (Prompts, Responses, Downloads, Security)",
)
async def list_telemetry_events(
    telemetry_service: Annotated[TelemetryService, Depends(get_telemetry_service)],
    site_id: Annotated[str | None, Query(max_length=128)] = None,
    event_type: Annotated[TelemetryEventType | None, Query()] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
) -> TelemetryEventsResponse:
    """Return recent 30-day TTL telemetry events for Admin Monitor inspection."""
    return await telemetry_service.list_events(
        site_id=site_id,
        event_type=event_type,
        limit=limit,
    )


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


@ops_alerts_router.post(
    "/ops/monitoring-alert",
    response_model=MonitoringAlertAckResponse,
    summary="Translate Pub/Sub Monitoring or Billing Alert Push to Telegram",
)
async def receive_pubsub_monitoring_alert(
    body: PubSubPushEnvelope,
    telegram_notifier: Annotated[TelegramNotifier, Depends(get_telegram_notifier)],
) -> MonitoringAlertAckResponse:
    """Decode a Cloud Pub/Sub OIDC push notification and forward it to Telegram."""
    alert_kind, delivered, summary = await telegram_notifier.notify_pubsub_ops_alert(
        raw_data_b64=body.message.data,
        attributes=body.message.attributes,
        subscription=body.subscription,
    )
    return MonitoringAlertAckResponse(
        accepted=True,
        alert_kind=alert_kind,
        delivered_to_telegram=delivered,
        summary=summary,
    )


def _resolve_admin_actor_email(
    request: Request,
    principal: str,
    settings: Settings,
) -> str:
    """Resolve verified human admin email from OIDC principal or proxy-forwarded header."""
    if principal.startswith("oidc:"):
        token_email = principal.split(":", 1)[1].strip().lower()
        sa_email = (settings.admin_panel_service_account_email or "").strip().lower()
        if sa_email and hmac.compare_digest(token_email, sa_email):
            header_email = (request.headers.get("x-admin-user-email") or "").strip().lower()
            allowed = settings.allowed_admin_emails_set
            if not allowed or not any(
                hmac.compare_digest(header_email, candidate) for candidate in allowed
            ):
                raise UnauthorizedAdminError("Valid X-Admin-User-Email required.")
            return header_email
        return token_email

    header_email = (request.headers.get("x-admin-user-email") or "").strip().lower()
    if header_email:
        return header_email
    if settings.allowed_admin_emails_set:
        return sorted(settings.allowed_admin_emails_set)[0]
    return "dev@localhost"


@router.get(
    "/passkeys/status",
    response_model=PasskeyStatusResponse,
    summary="Get Passkey Readiness, Public Ed25519 JWKs & Active Credential Hashes",
)
async def get_passkey_status(
    request: Request,
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> PasskeyStatusResponse:
    """Return Ed25519 verification JWKs and active credential hashes for the admin proxy."""
    return await passkey_service.get_status(
        local_host=request.headers.get("x-forwarded-host") or request.headers.get("host"),
        local_proto=request.headers.get("x-forwarded-proto") or request.url.scheme,
    )


@router.post(
    "/passkeys/login/options",
    response_model=PasskeyLoginOptionsResponse,
    summary="Generate Discoverable WebAuthn Login Challenge",
)
async def passkey_login_options(
    request: Request,
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> PasskeyLoginOptionsResponse:
    """Issue a single-use WebAuthn login challenge with pinned RP ID."""
    return await passkey_service.login_options(
        local_host=request.headers.get("x-forwarded-host") or request.headers.get("host"),
        local_proto=request.headers.get("x-forwarded-proto") or request.url.scheme,
    )


@router.post(
    "/passkeys/login/verify",
    response_model=PasskeyLoginVerifyResponse,
    summary="Verify WebAuthn Assertion and Issue Ed25519 Studio Session",
)
async def passkey_login_verify(
    body: PasskeyLoginVerifyRequest,
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> PasskeyLoginVerifyResponse:
    """Cryptographically verify a passkey assertion and mint an Ed25519 session JWT."""
    return await passkey_service.login_verify(body)


@router.get(
    "/passkeys",
    response_model=ListPasskeysResponse,
    summary="List Registered Admin Passkeys",
)
async def list_passkeys(
    request: Request,
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> ListPasskeysResponse:
    """List registered WebAuthn passkeys stored in Firestore."""
    return await passkey_service.list_passkeys(
        local_host=request.headers.get("x-forwarded-host") or request.headers.get("host"),
        local_proto=request.headers.get("x-forwarded-proto") or request.url.scheme,
    )


@router.post(
    "/passkeys/register/options",
    response_model=PasskeyRegisterOptionsResponse,
    summary="Generate WebAuthn Registration Challenge for Authenticated Admin",
)
async def passkey_register_options(
    request: Request,
    body: PasskeyRegisterOptionsRequest,
    principal: Annotated[str, Depends(verify_admin_oidc_token)],
    settings: Annotated[Settings, Depends(get_app_settings)],
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> PasskeyRegisterOptionsResponse:
    """Issue WebAuthn registration parameters bound to the authenticated admin email."""
    actor_email = _resolve_admin_actor_email(request, principal, settings)
    return await passkey_service.register_options(
        email=actor_email,
        request=body,
        local_host=request.headers.get("x-forwarded-host") or request.headers.get("host"),
        local_proto=request.headers.get("x-forwarded-proto") or request.url.scheme,
    )


@router.post(
    "/passkeys/register/verify",
    response_model=PasskeyItem,
    summary="Verify WebAuthn Attestation and Persist Passkey in Firestore",
)
async def passkey_register_verify(
    request: Request,
    body: PasskeyRegisterVerifyRequest,
    principal: Annotated[str, Depends(verify_admin_oidc_token)],
    settings: Annotated[Settings, Depends(get_app_settings)],
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> PasskeyItem:
    """Verify CBOR attestationObject/authData and persist the public key in Firestore."""
    actor_email = _resolve_admin_actor_email(request, principal, settings)
    return await passkey_service.register_verify(email=actor_email, request=body)


@router.delete(
    "/passkeys/{passkey_id}",
    response_model=DeleteResourceResponse,
    summary="Revoke and Delete a Registered Admin Passkey",
)
async def delete_passkey(
    passkey_id: str,
    request: Request,
    principal: Annotated[str, Depends(verify_admin_oidc_token)],
    settings: Annotated[Settings, Depends(get_app_settings)],
    passkey_service: Annotated[PasskeyService, Depends(get_passkey_service)],
) -> DeleteResourceResponse:
    """Permanently delete a registered passkey from Firestore."""
    actor_email = _resolve_admin_actor_email(request, principal, settings)
    return await passkey_service.delete_passkey(
        passkey_id=passkey_id,
        caller_email=actor_email,
    )



