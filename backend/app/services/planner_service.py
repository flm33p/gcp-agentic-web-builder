"""Agentic /plan harness proposing editable SiteBlueprints persisted to Firestore."""

from __future__ import annotations

import time
import uuid
from datetime import UTC, datetime

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import PlanSiteRequest, PlanSiteResponse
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
    PlannedSectionType,
    SourceType,
    StorageStrategy,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    InferenceBinding,
)
from app.services.site_service import SiteService


class PlannerService:
    """Control Plane /plan agent analyzing context sources into SiteBlueprints."""

    def __init__(
        self,
        settings: Settings,
        gateway: DualInferenceGateway,
        site_service: SiteService,
    ) -> None:
        self.settings = settings
        self.gateway = gateway
        self.site_service = site_service

    @staticmethod
    def _detect_recommended_sections(
        body: PlanSiteRequest,
    ) -> set[PlannedSectionType]:
        """Recommend required sections based on goal prompt, context sources, and uploaded media."""
        if body.requested_sections:
            return set(body.requested_sections)

        goal_lower = body.goal_prompt.lower()
        has_media = any(s.source_type == SourceType.MEDIA_ASSET for s in body.sources)
        has_docs_or_repos = any(
            s.source_type
            in {
                SourceType.GITHUB_REPO,
                SourceType.PDF_DOCUMENT,
                SourceType.MARKDOWN_URL,
                SourceType.RAW_TEXT,
            }
            for s in body.sources
        )
        wants_decision = any(
            kw in goal_lower
            for kw in (
                "system 1",
                "semaforo",
                "semáforo",
                "comparador",
                "comparator",
                "rubric",
                "rúbrica",
                "clef",
                "jev",
                "decision",
                "score",
                "evalua",
            )
        )
        wants_sandbox = any(
            kw in goal_lower for kw in ("sandbox", "iframe", "html libre", "custom html")
        )

        recommended: set[PlannedSectionType] = {
            PlannedSectionType.CATALOG_DB,
            PlannedSectionType.RAG_ASSISTANT,
        }
        if wants_decision or not has_docs_or_repos:
            recommended.add(PlannedSectionType.DECISION_EVALUATOR)
        if has_media or any(
            kw in goal_lower for kw in ("video", "vídeo", "imagen", "galería", "gallery", "media")
        ):
            recommended.add(PlannedSectionType.MEDIA_GALLERY)
        if wants_sandbox:
            recommended.add(PlannedSectionType.SANDBOX_HTML)

        return recommended

    async def plan_site(self, body: PlanSiteRequest) -> PlanSiteResponse:
        """Analyze heterogeneous sources on Control Plane and propose an editable SiteBlueprint."""
        started = time.perf_counter()
        now = datetime.now(UTC)

        decision_provider = body.preferred_decision_provider
        decision_model = self.gateway.decision_gateway.default_model_for(decision_provider)
        gen_provider = (
            body.planner_provider
            or self.gateway.generative_gateway.resolve_default_provider(
                plane=InferencePlane.CONTROL_PLANE
            )
        )
        gen_model = body.planner_model or self.gateway.generative_gateway.default_model_for(
            gen_provider, InferencePlane.CONTROL_PLANE, body.planner_model_tier
        )

        recommended_types = self._detect_recommended_sections(body)
        has_media_sources = any(s.source_type == SourceType.MEDIA_ASSET for s in body.sources)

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
                embedding_model=self.settings.gemini_embedding_model,
                dimensions=768,
                distance_measure="COSINE",
                top_k_default=4,
                source_ids=[s.source_id for s in body.sources],
            )
        ]

        db_binding_id = f"{body.site_id}-binding-db"
        dec_binding_id = f"{body.site_id}-binding-decision"
        rag_binding_id = f"{body.site_id}-binding-rag"
        media_binding_id = f"{body.site_id}-binding-media"
        sandbox_binding_id = f"{body.site_id}-binding-sandbox"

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
                    if self.settings.use_vertex_ai
                    else GenerativeProvider.GEMINI_AI_STUDIO
                ),
                model_name=self.settings.resolve_gemini_model(body.planner_model_tier),
                model_tier=body.planner_model_tier,
                reasoning_effort=body.planner_effort,
                use_vertex_ai=self.settings.use_vertex_ai,
                allow_visitor_byok=True,
                rag_collection="rag_chunks",
                top_k=4,
            ),
        ]

        sections: list[SectionBlueprint] = [
            SectionBlueprint(
                section_id="sec-catalog",
                section_type=PlannedSectionType.CATALOG_DB,
                order=0,
                title_es="Catálogo Estructurado",
                title_en="Structured Catalog",
                layout_variant="bento-grid",
                storage_strategy=StorageStrategy.FIRESTORE_COLLECTION,
                enabled=PlannedSectionType.CATALOG_DB in recommended_types,
                recommended_by_ai=PlannedSectionType.CATALOG_DB in recommended_types,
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
                section_type=PlannedSectionType.DECISION_EVALUATOR,
                order=1,
                title_es="Evaluador Instantáneo (System 1)",
                title_en="Instant Evaluator (System 1)",
                layout_variant="split-panel",
                storage_strategy=StorageStrategy.STATIC_CDN,
                enabled=PlannedSectionType.DECISION_EVALUATOR in recommended_types,
                recommended_by_ai=PlannedSectionType.DECISION_EVALUATOR in recommended_types,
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
                section_type=PlannedSectionType.RAG_ASSISTANT,
                order=2,
                title_es="Asistente Documental RAG (System 2)",
                title_en="Document RAG Assistant (System 2)",
                layout_variant="interactive-island",
                storage_strategy=StorageStrategy.FIRESTORE_VECTOR_RAG,
                enabled=PlannedSectionType.RAG_ASSISTANT in recommended_types,
                recommended_by_ai=PlannedSectionType.RAG_ASSISTANT in recommended_types,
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

        if has_media_sources or PlannedSectionType.MEDIA_GALLERY in recommended_types:
            inference_bindings.append(
                InferenceBinding(
                    binding_id=media_binding_id,
                    widget_id="media-showcase",
                    plane=InferencePlane.DATA_PLANE,
                    engine_type=InferenceEngineType.DATABASE_ONLY,
                    primary_provider="firestore_native",
                    model_name="firestore-query-v1",
                )
            )
            sections.append(
                SectionBlueprint(
                    section_id="sec-media",
                    section_type=PlannedSectionType.MEDIA_GALLERY,
                    order=len(sections),
                    title_es="Galería Multimedia & Demos CDN",
                    title_en="Multimedia Gallery & CDN Demos",
                    layout_variant="media-showcase",
                    storage_strategy=StorageStrategy.STATIC_CDN,
                    enabled=True,
                    recommended_by_ai=True,
                    widgets=[
                        WidgetBlueprint(
                            widget_id="media-showcase",
                            widget_type="MediaGalleryIsland",
                            title_es="Imágenes y Vídeos del Proyecto",
                            title_en="Project Images & Videos",
                            storage_strategy=StorageStrategy.STATIC_CDN,
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            binding_id=media_binding_id,
                            rationale=(
                                "Displays uploaded GCS Signed URL images and videos directly from CDN at 0 tokens."
                            ),
                        )
                    ],
                )
            )

        if PlannedSectionType.SANDBOX_HTML in recommended_types:
            inference_bindings.append(
                InferenceBinding(
                    binding_id=sandbox_binding_id,
                    widget_id="sandbox-block",
                    plane=InferencePlane.DATA_PLANE,
                    engine_type=InferenceEngineType.DATABASE_ONLY,
                    primary_provider="firestore_native",
                    model_name="firestore-query-v1",
                )
            )
            sections.append(
                SectionBlueprint(
                    section_id="sec-sandbox",
                    section_type=PlannedSectionType.SANDBOX_HTML,
                    order=len(sections),
                    title_es="Bloque Interactivo Sandbox HTML",
                    title_en="Interactive Sandbox HTML Block",
                    layout_variant="full-width",
                    storage_strategy=StorageStrategy.STATIC_CDN,
                    sandbox_html_allowed=True,
                    enabled=True,
                    recommended_by_ai=True,
                    widgets=[
                        WidgetBlueprint(
                            widget_id="sandbox-block",
                            widget_type="SandboxIframeBlock",
                            title_es="Widget HTML Aislado",
                            title_en="Isolated HTML Widget",
                            storage_strategy=StorageStrategy.STATIC_CDN,
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            binding_id=sandbox_binding_id,
                            rationale="Renders custom HTML inside a strict CSP sandboxed iframe.",
                        )
                    ],
                )
            )

        rationale = (
            f"Hybrid $0/month architecture for '{body.site_title}' "
            f"(target: {body.deployment_target.value}): "
            f"Firestore collection '{collection_name}' handles filtering at 0 tokens, "
            f"System 1 ({decision_provider.value}) handles closed-set scoring at 0 output tokens, "
            f"and System 2 ({gen_provider.value}) powers open-ended RAG synthesis."
        )
        used_provider = gen_provider

        if self.gateway.generative_gateway.is_configured(gen_provider) and (
            self.settings.gemini_api_key or self.settings.use_vertex_ai
        ):
            try:
                synth = await self.gateway.synthesize(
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
            deployment_target=body.deployment_target,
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
        await self.site_service.save_blueprint(blueprint)

        return PlanSiteResponse(
            blueprint=blueprint,
            planner_provider_used=used_provider,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
        )

