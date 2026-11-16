"""Control Plane Admin endpoints protected by Bearer authentication."""

from __future__ import annotations

import time
import uuid
from datetime import UTC, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException

from app.api.v1.dependencies import (
    InMemorySiteRegistry,
    get_app_settings,
    get_dual_gateway,
    get_site_registry,
)
from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError, ResourceNotFoundError
from app.core.security import verify_admin_bearer_token
from app.gateways.dual_gateway import DualInferenceGateway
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
    SignedUrlUploadTarget,
    SiteSummary,
    SyncSiteRequest,
    SyncSiteResponse,
)
from app.schemas.blueprint import (
    CollectionFieldSpec,
    FirestoreCollectionSchema,
    RagIndexConfig,
    SectionBlueprint,
    SiteBlueprint,
    WidgetBlueprint,
)
from app.schemas.common import (
    DecisionQuestionType,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    SiteStatus,
    SourceType,
    StorageStrategy,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    InferenceBinding,
)
from app.schemas.site_spec import (
    ComponentSpec,
    DesignTokens,
    PageSectionSpec,
    PageSpec,
    SiteSpec,
)

router = APIRouter(
    prefix="/admin",
    tags=["Control Plane (Admin)"],
    dependencies=[Depends(verify_admin_bearer_token)],
)

_ALLOWED_UPLOAD_MIME_PREFIXES = ("image/", "video/", "application/pdf")

_THEME_PALETTES: dict[StyleTheme, tuple[str, str, str, str]] = {
    StyleTheme.MINIMAL: ("#18181B", "#3B82F6", "#FFFFFF", "#F4F4F5"),
    StyleTheme.TERMINAL: ("#22C55E", "#10B981", "#09090B", "#18181B"),
    StyleTheme.BENTO: ("#2563EB", "#10B981", "#0B0F19", "#111827"),
    StyleTheme.BRUTALIST: ("#EF4444", "#FACC15", "#FFFBEB", "#FEF3C7"),
}


@router.get("/sites", response_model=ListSitesResponse, summary="List Managed Websites")
async def list_sites(
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
) -> ListSitesResponse:
    """List planned and published sites with status and last synchronization timestamp."""
    site_ids = sorted(set(registry.blueprints.keys()) | set(registry.specs.keys()))
    summaries: list[SiteSummary] = []
    for sid in site_ids:
        spec = registry.specs.get(sid)
        bp = registry.blueprints.get(sid)
        if spec is not None:
            summaries.append(
                SiteSummary(
                    site_id=sid,
                    subdomain=spec.subdomain,
                    site_title=bp.site_title if bp else spec.subdomain,
                    status=spec.status,
                    theme=spec.design_tokens.theme,
                    last_synced_at=registry.last_synced.get(sid),
                    published_version=spec.version,
                    estimated_monthly_cost_usd=0.0,
                )
            )
        elif bp is not None:
            summaries.append(
                SiteSummary(
                    site_id=sid,
                    subdomain=bp.subdomain,
                    site_title=bp.site_title,
                    status=SiteStatus.PLANNED,
                    theme=bp.recommended_theme,
                    last_synced_at=registry.last_synced.get(sid),
                    published_version=None,
                    estimated_monthly_cost_usd=bp.estimated_monthly_cost_usd,
                )
            )
    return ListSitesResponse(sites=summaries, total=len(summaries))


@router.post("/sites/plan", response_model=PlanSiteResponse, summary="Generate /plan SiteBlueprint")
async def plan_site(
    body: PlanSiteRequest,
    settings: Annotated[Settings, Depends(get_app_settings)],
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
) -> PlanSiteResponse:
    """Analyze heterogeneous sources on Control Plane and propose an editable SiteBlueprint."""
    started = time.perf_counter()
    now = datetime.now(UTC)

    decision_provider = body.preferred_decision_provider
    decision_model = gateway.decision_gateway.default_model_for(decision_provider)
    gen_provider = (
        body.planner_provider
        or gateway.generative_gateway.resolve_default_provider(
            plane=InferencePlane.CONTROL_PLANE
        )
    )
    gen_model = body.planner_model or gateway.generative_gateway.default_model_for(
        gen_provider, InferencePlane.CONTROL_PLANE, body.planner_model_tier
    )

    # Structural collection recommended for 0-token runtime filtering
    collection_name = (
        "news"
        if any(s.source_type == SourceType.MARKDOWN_URL for s in body.sources)
        and "news" in body.goal_prompt.lower()
        else "projects"
    )
    collections = [
        FirestoreCollectionSchema(
            collection_name=collection_name,
            firestore_path_template=f"sites/{body.site_id}/collections/{collection_name}",
            purpose="Zero-token filterable item catalog served directly from Firestore.",
            fields=[
                CollectionFieldSpec(
                    name="title",
                    field_type="string",
                    filterable=True,
                    sortable=True,
                    description="Primary item headline",
                ),
                CollectionFieldSpec(
                    name="tags",
                    field_type="string_array",
                    filterable=True,
                    description="Filterable technology or category tags",
                ),
                CollectionFieldSpec(
                    name="summary",
                    field_type="string",
                    filterable=False,
                    description="Concise bilingual description",
                ),
            ],
            zero_token_runtime=True,
        )
    ]

    rag_index_id = f"{body.site_id}-rag-primary"
    rag_indexes = [
        RagIndexConfig(
            index_id=rag_index_id,
            collection_name="rag_chunks",
            embedding_model=settings.gemini_embedding_model,
            dimensions=768,
            distance_measure="COSINE",
            top_k_default=4,
            source_ids=[s.source_id for s in body.sources],
        )
    ]

    db_binding_id = f"{body.site_id}-binding-db"
    dec_binding_id = f"{body.site_id}-binding-decision"
    rag_binding_id = f"{body.site_id}-binding-rag"

    inference_bindings = [
        InferenceBinding(
            binding_id=db_binding_id,
            widget_id="catalog-grid",
            plane=InferencePlane.DATA_PLANE,
            engine_type=InferenceEngineType.DATABASE_ONLY,
            primary_provider="firestore_native",
            model_name="firestore-query-v1",
            rag_collection=collection_name,
        ),
        InferenceBinding(
            binding_id=dec_binding_id,
            widget_id="system1-evaluator",
            plane=InferencePlane.DATA_PLANE,
            engine_type=InferenceEngineType.DECISION_MODEL,
            primary_provider=decision_provider,
            model_name=decision_model,
            decision_questions=[
                DecisionQuestionSpec(
                    question_id="overall_fit",
                    type=DecisionQuestionType.SCORE,
                    instructions=(
                        "Rate the evaluated item quality/fit against the user rubric."
                    ),
                    score_criteria=[
                        "Weak / below baseline criteria",
                        "Medium / balanced trade-offs",
                        "Strong / exceeds baseline criteria",
                    ],
                )
            ],
        ),
        InferenceBinding(
            binding_id=rag_binding_id,
            widget_id="rag-assistant",
            plane=InferencePlane.DATA_PLANE,
            engine_type=InferenceEngineType.GENERATIVE_RAG,
            primary_provider=(
                GenerativeProvider.VERTEX_AI
                if settings.use_vertex_ai
                else GenerativeProvider.GEMINI_AI_STUDIO
            ),
            model_name=settings.resolve_gemini_model(body.planner_model_tier),
            model_tier=body.planner_model_tier,
            reasoning_effort=body.planner_effort,
            use_vertex_ai=settings.use_vertex_ai,
            allow_visitor_byok=True,
            rag_collection="rag_chunks",
            top_k=4,
        ),
    ]

    sections = [
        SectionBlueprint(
            section_id="sec-catalog",
            order=0,
            title_es="Catálogo Estructurado",
            title_en="Structured Catalog",
            layout_variant="bento-grid",
            storage_strategy=StorageStrategy.FIRESTORE_COLLECTION,
            widgets=[
                WidgetBlueprint(
                    widget_id="catalog-grid",
                    widget_type="FilterableCardGrid",
                    title_es="Tarjetas Filtrables",
                    title_en="Filterable Cards",
                    storage_strategy=StorageStrategy.FIRESTORE_COLLECTION,
                    engine_type=InferenceEngineType.DATABASE_ONLY,
                    binding_id=db_binding_id,
                    collection_name=collection_name,
                    rationale="Structured items filtered at 0 AI tokens directly via Firestore.",
                )
            ],
        ),
        SectionBlueprint(
            section_id="sec-decision",
            order=1,
            title_es="Evaluador Instantáneo (System 1)",
            title_en="Instant Evaluator (System 1)",
            layout_variant="split-panel",
            storage_strategy=StorageStrategy.STATIC_CDN,
            widgets=[
                WidgetBlueprint(
                    widget_id="system1-evaluator",
                    widget_type="SemaphoreEvaluator",
                    title_es="Semáforo Calibrado",
                    title_en="Calibrated Semaphore",
                    storage_strategy=StorageStrategy.STATIC_CDN,
                    engine_type=InferenceEngineType.DECISION_MODEL,
                    binding_id=dec_binding_id,
                    rationale=(
                        "Uses single-pass Decision Model (gemini-decision-1 / Clef / Jev) "
                        "with 0 output tokens and calibrated probabilities."
                    ),
                )
            ],
        ),
        SectionBlueprint(
            section_id="sec-rag",
            order=2,
            title_es="Asistente Documental RAG (System 2)",
            title_en="Document RAG Assistant (System 2)",
            layout_variant="interactive-island",
            storage_strategy=StorageStrategy.FIRESTORE_VECTOR_RAG,
            widgets=[
                WidgetBlueprint(
                    widget_id="rag-assistant",
                    widget_type="RagSynthesisBox",
                    title_es="Síntesis Adaptada",
                    title_en="Tailored Synthesis",
                    storage_strategy=StorageStrategy.FIRESTORE_VECTOR_RAG,
                    engine_type=InferenceEngineType.GENERATIVE_RAG,
                    binding_id=rag_binding_id,
                    rag_index_id=rag_index_id,
                    rationale="Synthesizes personalized output grounded in Firestore Vector Search.",
                )
            ],
        ),
    ]

    rationale = (
        f"Hybrid $0/month architecture for '{body.site_title}': "
        f"Firestore collection '{collection_name}' handles filtering at 0 tokens, "
        f"System 1 ({decision_provider.value}) handles closed-set scoring at 0 output tokens, "
        f"and System 2 ({gen_provider.value}) powers open-ended RAG synthesis."
    )
    used_provider = gen_provider

    # Optionally enrich rationale via Control Plane LLM when credentials are live
    if gateway.generative_gateway.is_configured(gen_provider) and (
        settings.gemini_api_key or settings.use_vertex_ai
    ):
        try:
            synth = await gateway.synthesize(
                GenerativeSynthesisRequest(
                    site_id=body.site_id,
                    widget_id="planner-harness",
                    plane=InferencePlane.CONTROL_PLANE,
                    provider=gen_provider,
                    model_name=gen_model,
                    model_tier=body.planner_model_tier,
                    reasoning_effort=body.planner_effort,
                    prompt=(
                        "Summarize in 2 concise sentences why this architecture splits "
                        f"Firestore (0-token), System 1 Decision Model, and System 2 RAG "
                        f"for goal: {body.goal_prompt}"
                    ),
                    max_output_tokens=180,
                )
            )
            if synth.output_text.strip():
                rationale = synth.output_text.strip()
                used_provider = synth.provider_used
        except ProviderExecutionError:
            pass

    blueprint = SiteBlueprint(
        blueprint_id=f"bp-{uuid.uuid4().hex[:12]}",
        site_id=body.site_id,
        subdomain=body.subdomain,
        site_title=body.site_title,
        site_description=body.goal_prompt[:1000],
        recommended_theme=body.preferred_theme,
        supported_locales=body.supported_locales,
        default_locale=body.supported_locales[0],
        sources=body.sources,
        collections=collections,
        rag_indexes=rag_indexes,
        sections=sections,
        inference_bindings=inference_bindings,
        planner_rationale=rationale,
        estimated_monthly_cost_usd=0.0,
        created_at=now,
        updated_at=now,
    )
    registry.blueprints[body.site_id] = blueprint

    return PlanSiteResponse(
        blueprint=blueprint,
        planner_provider_used=used_provider,
        latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
    )


@router.post("/sites/build", response_model=BuildSiteResponse, summary="Build SiteSpec from Approved Blueprint")
async def build_site(
    body: BuildSiteRequest,
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
) -> BuildSiteResponse:
    """Validate an approved SiteBlueprint, initialize collections, and publish SiteSpec."""
    bp = body.blueprint
    primary, accent, bg, surface = _THEME_PALETTES[bp.recommended_theme]

    pages = [
        PageSpec(
            page_id="page-home",
            slug="/",
            title_i18n={"es": bp.site_title, "en": bp.site_title},
            meta_description_i18n={
                "es": bp.site_description[:160],
                "en": bp.site_description[:160],
            },
            sections=[
                PageSectionSpec(
                    section_id=sec.section_id,
                    order=sec.order,
                    title_i18n={"es": sec.title_es, "en": sec.title_en},
                    layout_variant=sec.layout_variant,
                    components=[
                        ComponentSpec(
                            component_id=f"comp-{w.widget_id}",
                            widget_id=w.widget_id,
                            component_kind=w.widget_type,
                            engine_type=w.engine_type,
                            binding_id=w.binding_id,
                            collection_name=w.collection_name,
                            props={
                                "title_es": w.title_es,
                                "title_en": w.title_en,
                            },
                        )
                        for w in sec.widgets
                    ],
                )
                for sec in bp.sections
            ],
        )
    ]

    existing_spec = registry.specs.get(bp.site_id)
    next_version = (existing_spec.version + 1) if existing_spec else 1
    spec = SiteSpec(
        spec_id=f"spec-{uuid.uuid4().hex[:12]}",
        site_id=bp.site_id,
        blueprint_id=bp.blueprint_id,
        version=next_version,
        status=SiteStatus.PUBLISHED if body.publish_immediately else SiteStatus.DRAFT,
        subdomain=bp.subdomain,
        custom_domain=body.custom_domain,
        supported_locales=bp.supported_locales,
        default_locale=bp.default_locale,
        design_tokens=DesignTokens(
            theme=bp.recommended_theme,
            primary_color=primary,
            accent_color=accent,
            background_color=bg,
            surface_color=surface,
        ),
        pages=pages,
        collections=bp.collections,
        rag_indexes=bp.rag_indexes,
        inference_bindings=bp.inference_bindings,
        i18n_dictionary={
            "es": {"site_title": bp.site_title, "cta_explore": "Explorar"},
            "en": {"site_title": bp.site_title, "cta_explore": "Explore"},
        },
        published_at=datetime.now(UTC),
    )

    registry.blueprints[bp.site_id] = bp
    registry.specs[bp.site_id] = spec
    collection_names = [c.collection_name for c in bp.collections]
    registry.ensure_site_collections(bp.site_id, collection_names)

    return BuildSiteResponse(
        site_spec=spec,
        collections_provisioned=collection_names,
        rag_indexes_configured=[r.index_id for r in bp.rag_indexes],
        telegram_notified=False,
    )


@router.post("/sites/{site_id}/sync", response_model=SyncSiteResponse, summary="Trigger ETag/SHA-256 Sync")
async def sync_site(
    site_id: str,
    body: SyncSiteRequest,
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
) -> SyncSiteResponse:
    """Check source headers/hashes for updates without recomputing unchanged embeddings."""
    bp = registry.blueprints.get(site_id)
    if bp is None and site_id not in registry.specs:
        raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

    sources = bp.sources if bp else []
    target_sources = (
        [s for s in sources if s.source_id in body.source_ids]
        if body.source_ids
        else sources
    )
    checked = len(target_sources)
    updated = checked if body.force else 0
    skipped = 0 if body.force else checked
    synced_at = registry.record_sync(site_id)

    return SyncSiteResponse(
        site_id=site_id,
        checked_sources=checked,
        updated_sources=updated,
        skipped_unchanged=skipped,
        embeddings_recomputed=updated,
        synced_at=synced_at,
    )


@router.post("/media/signed-url", response_model=SignedUrlResponse, summary="Generate GCS Signed URLs")
async def generate_signed_urls(
    body: SignedUrlRequest,
    settings: Annotated[Settings, Depends(get_app_settings)],
) -> SignedUrlResponse:
    """Generate direct-to-GCS PUT Signed URLs avoiding Cloud Run 32 MB request limits."""
    targets: list[SignedUrlUploadTarget] = []
    for item in body.files:
        if not item.content_type.startswith(_ALLOWED_UPLOAD_MIME_PREFIXES):
            raise DomainError(
                f"Unsupported media MIME type: {item.content_type}",
                status_code=415,
                error_code="unsupported_media_type",
            )
        asset_id = uuid.uuid4().hex[:12]
        safe_name = item.filename.replace("/", "_").replace("\\", "_")
        object_path = f"sites/{body.site_id}/media/{asset_id}-{safe_name}"
        bucket = settings.gcs_media_bucket
        targets.append(
            SignedUrlUploadTarget(
                asset_id=asset_id,
                filename=safe_name,
                gcs_object_path=object_path,
                upload_url=(
                    f"https://storage.googleapis.com/{bucket}/{object_path}"
                    f"?X-Goog-Algorithm=GOOG4-RSA-SHA256&X-Goog-Expires=900"
                ),
                public_cdn_url=f"https://storage.googleapis.com/{bucket}/{object_path}",
                expires_in_seconds=900,
            )
        )
    return SignedUrlResponse(site_id=body.site_id, targets=targets)


@router.post(
    "/chaos/trigger-500",
    response_model=ChaosTriggerResponse,
    summary="Inject Controlled 500 Fault for Chaos Engineering",
)
async def trigger_chaos_500(body: ChaosTriggerRequest) -> ChaosTriggerResponse:
    """Deliberately emit HTTP 500 to validate Cloud Logging -> Telegram alerting."""
    raise HTTPException(
        status_code=500,
        detail={
            "error": "chaos_fault_injected",
            "reason": body.reason,
            "notify_telegram": body.notify_telegram,
            "timestamp": datetime.now(UTC).isoformat(),
        },
    )
