"""Agentic /plan harness proposing real LLM-generated SiteBlueprints persisted to Firestore."""

from __future__ import annotations

import json
import re
import time
import uuid
from datetime import UTC, datetime
from typing import TYPE_CHECKING, Any

from pydantic import ValidationError

from app.core.config import Settings
from app.core.exceptions import DomainError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import PlanSiteRequest, PlanSiteResponse
from app.schemas.blueprint import (
    CatalogSectionConfig,
    CollectionFieldSpec,
    EvaluatorCriterionSpec,
    EvaluatorSectionConfig,
    FirestoreCollectionSchema,
    RagIndexConfig,
    RagSectionConfig,
    SectionBlueprint,
    SiteBlueprint,
    SpecialSectionSpec,
    WidgetBlueprint,
)
from app.schemas.common import (
    CatalogMode,
    ConnectionRole,
    DecisionProvider,
    DecisionQuestionType,
    DeploymentTarget,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    ModelTier,
    PlannedSectionType,
    ReasoningEffort,
    SourceType,
    SpecialSectionKind,
    StorageStrategy,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    GenerativeSynthesisRequest,
    InferenceBinding,
    clamp_reasoning_effort,
)
from app.services.design_tokens_service import THEME_PRESETS
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.readiness import (
    check_connection_ready,
    check_decision_provider_ready,
    check_generative_provider_ready,
)
from app.services.site_service import SiteService, firestore_collection_items_path

if TYPE_CHECKING:
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )

_VALID_IDENT_RE = re.compile(r"^[a-z][a-z0-9_]{0,63}$")
_VALID_FIELD_TYPES = frozenset(
    {"string", "number", "boolean", "string_array", "datetime", "url"}
)

_SECTION_DEFAULTS: dict[PlannedSectionType, dict[str, Any]] = {
    PlannedSectionType.CATALOG_DB: {
        "section_id": "sec-catalog",
        "widget_id": "catalog-grid",
        "widget_type": "FilterableCardGrid",
        "storage_strategy": StorageStrategy.FIRESTORE_COLLECTION,
        "engine_type": InferenceEngineType.DATABASE_ONLY,
        "layout_variant": "bento-grid",
        "title_es": "Catálogo Estructurado",
        "title_en": "Structured Catalog",
        "widget_title_es": "Tarjetas Filtrables",
        "widget_title_en": "Filterable Cards",
        "purpose_instructions": (
            "Mostrar fichas estructuradas y filtrables por etiquetas directamente desde Firestore a 0 tokens."
        ),
        "rationale": "Structured items filtered at 0 AI tokens directly via Firestore.",
    },
    PlannedSectionType.DECISION_EVALUATOR: {
        "section_id": "sec-decision",
        "widget_id": "system1-evaluator",
        "widget_type": "SemaphoreEvaluator",
        "storage_strategy": StorageStrategy.STATIC_CDN,
        "engine_type": InferenceEngineType.DECISION_MODEL,
        "layout_variant": "split-panel",
        "title_es": "Evaluador Instantáneo",
        "title_en": "Instant Evaluator",
        "widget_title_es": "Semáforo Calibrado",
        "widget_title_en": "Calibrated Semaphore",
        "purpose_instructions": (
            "Evaluar entradas del visitante frente a criterios calibrados con semáforo y probabilidades."
        ),
        "rationale": "Uses single-pass Decision Model with 0 output tokens and calibrated probabilities.",
    },
    PlannedSectionType.RAG_ASSISTANT: {
        "section_id": "sec-rag",
        "widget_id": "rag-assistant",
        "widget_type": "RagSynthesisBox",
        "storage_strategy": StorageStrategy.FIRESTORE_VECTOR_RAG,
        "engine_type": InferenceEngineType.GENERATIVE_RAG,
        "layout_variant": "interactive-island",
        "title_es": "Asistente Documental RAG",
        "title_en": "Document RAG Assistant",
        "widget_title_es": "Síntesis Adaptada",
        "widget_title_en": "Tailored Synthesis",
        "purpose_instructions": (
            "Responder y sintetizar propuestas personalizadas ancladas exclusivamente en los documentos indexados."
        ),
        "rationale": "Synthesizes personalized output grounded in Firestore Vector Search.",
    },
    PlannedSectionType.MEDIA_GALLERY: {
        "section_id": "sec-media",
        "widget_id": "media-showcase",
        "widget_type": "MediaGalleryIsland",
        "storage_strategy": StorageStrategy.STATIC_CDN,
        "engine_type": InferenceEngineType.DATABASE_ONLY,
        "layout_variant": "media-showcase",
        "title_es": "Galería Multimedia & Demos CDN",
        "title_en": "Multimedia Gallery & CDN Demos",
        "widget_title_es": "Imágenes y Vídeos del Proyecto",
        "widget_title_en": "Project Images & Videos",
        "purpose_instructions": (
            "Presentar los vídeos e imágenes subidos a Cloud Storage CDN con previsualización optimizada."
        ),
        "rationale": "Displays uploaded GCS Signed URL images and videos directly from CDN at 0 tokens.",
    },
    PlannedSectionType.SANDBOX_HTML: {
        "section_id": "sec-sandbox",
        "widget_id": "sandbox-block",
        "widget_type": "SandboxIframeBlock",
        "storage_strategy": StorageStrategy.STATIC_CDN,
        "engine_type": InferenceEngineType.DATABASE_ONLY,
        "layout_variant": "full-width",
        "title_es": "Bloque Interactivo Sandbox HTML",
        "title_en": "Interactive Sandbox HTML Block",
        "widget_title_es": "Widget HTML Aislado",
        "widget_title_en": "Isolated HTML Widget",
        "purpose_instructions": (
            "Renderizar un widget HTML interactivo autocontenido dentro de un iframe con CSP estricta."
        ),
        "rationale": "Renders custom generated HTML inside a strict CSP sandboxed iframe.",
    },
}


def _sanitize_identifier(raw: str, fallback: str) -> str:
    cleaned = re.sub(r"[^a-z0-9_]+", "_", (raw or "").strip().lower()).strip("_")
    if not cleaned or not cleaned[0].isalpha():
        cleaned = f"{fallback}_{cleaned}".strip("_") if cleaned else fallback
    cleaned = cleaned[:64]
    return cleaned if _VALID_IDENT_RE.match(cleaned) else fallback


def _derive_subdomain(site_id: str) -> str:
    slug = re.sub(r"[^a-z0-9-]+", "-", site_id.lower()).strip("-")
    slug = re.sub(r"-{2,}", "-", slug)[:63].strip("-")
    return slug or "site"


class PlannerService:
    """Control Plane /plan agent calling the Creation LLM to build SiteBlueprints."""

    def __init__(
        self,
        settings: Settings,
        gateway: DualInferenceGateway,
        site_service: SiteService,
        vault_service: SecretVaultService | None = None,
    ) -> None:
        self.settings = settings
        self.gateway = gateway
        self.site_service = site_service
        self.vault_service = vault_service

    def _resolve_role_connection(
        self,
        connection_id: str | None,
        role: ConnectionRole,
        *,
        explicit_override: bool = False,
    ) -> ResolvedConnectionCredentials | None:
        if self.vault_service is None:
            if connection_id:
                raise DomainError(
                    f"Conexión '{connection_id}' no encontrada en la bóveda.",
                    status_code=422,
                    error_code="missing_prerequisites",
                    details={"missing": [f"CONNECTION_{role.value.upper()}"]},
                )
            return None
        if connection_id:
            conn = self.vault_service.resolve_connection(connection_id)
            if conn is None:
                raise DomainError(
                    f"Conexión '{connection_id}' no encontrada o expirada.",
                    status_code=422,
                    error_code="missing_prerequisites",
                    details={"missing": [f"CONNECTION_{role.value.upper()}"]},
                )
            if conn.role != role:
                raise DomainError(
                    f"La conexión '{conn.name}' pertenece al rol '{conn.role.value}' "
                    f"y no puede usarse para '{role.value}'.",
                    status_code=422,
                    error_code="invalid_connection_role",
                    details={
                        "connection_id": connection_id,
                        "expected_role": role.value,
                        "actual_role": conn.role.value,
                    },
                )
            return conn
        if explicit_override:
            return None
        for item in self.vault_service.list_connections(role=role):
            if item.configured:
                return self.vault_service.resolve_connection(item.connection_id)
        return None

    def _resolve_creation_engine(
        self, body: PlanSiteRequest
    ) -> tuple[
        GenerativeProvider,
        str,
        ReasoningEffort | None,
        ResolvedConnectionCredentials | None,
    ]:
        explicit_override = (
            body.creation_connection_id is None
            and (body.planner_provider is not None or bool(body.planner_model))
        )
        conn = self._resolve_role_connection(
            body.creation_connection_id,
            ConnectionRole.CREATION,
            explicit_override=explicit_override,
        )
        if conn is not None:
            provider = GenerativeProvider(conn.provider)
            model = (body.planner_model or "").strip() or conn.model_name
            effort: ReasoningEffort | None = (
                body.planner_effort
                if "planner_effort" in body.model_fields_set
                else conn.reasoning_effort
            )
            effort = clamp_reasoning_effort(
                model,
                effort,
                model_tier=body.planner_model_tier,
                provider=provider.value,
            )
            return provider, model, effort, conn

        provider = body.planner_provider or self.settings.creation_default_provider
        if body.planner_model:
            model = body.planner_model
        elif (
            body.planner_provider is None
            and "planner_model_tier" not in body.model_fields_set
            and self.settings.creation_default_model.strip()
        ) or (
            body.planner_provider is None
            and provider == self.settings.creation_default_provider
            and provider not in {GenerativeProvider.GEMINI_AI_STUDIO, GenerativeProvider.VERTEX_AI}
            and self.settings.creation_default_model.strip()
        ):
            model = self.settings.creation_default_model
        else:
            model = self.gateway.generative_gateway.default_model_for(
                provider, InferencePlane.CONTROL_PLANE, body.planner_model_tier
            )

        effort = (
            body.planner_effort
            if "planner_effort" in body.model_fields_set
            else self.settings.creation_default_effort
        )
        effort = clamp_reasoning_effort(
            model,
            effort,
            model_tier=body.planner_model_tier,
            provider=provider.value,
            preferred_fallback=(ReasoningEffort.HIGH, ReasoningEffort.MEDIUM),
        )
        return provider, model, effort, None

    def _resolve_rag_engine(
        self, body: PlanSiteRequest
    ) -> tuple[
        GenerativeProvider,
        str,
        ReasoningEffort | None,
        ResolvedConnectionCredentials | None,
    ]:
        primary_web_id = body.web_connection_id or (
            body.web_connection_ids[0] if body.web_connection_ids else None
        )
        explicit_override = (
            primary_web_id is None
            and (body.rag_provider is not None or bool(body.rag_model))
        )
        conn = self._resolve_role_connection(
            primary_web_id,
            ConnectionRole.WEB,
            explicit_override=explicit_override,
        )
        if conn is not None:
            provider = GenerativeProvider(conn.provider)
            model = (body.rag_model or "").strip() or conn.model_name
            effort: ReasoningEffort | None = (
                body.rag_effort
                if "rag_effort" in body.model_fields_set
                else conn.reasoning_effort
            )
            effort = clamp_reasoning_effort(
                model,
                effort,
                model_tier=ModelTier.LOW,
                provider=provider.value,
            )
            return provider, model, effort, conn

        provider = body.rag_provider or self.settings.rag_default_provider
        if body.rag_model:
            model = body.rag_model
        elif body.rag_provider is None and self.settings.rag_default_model.strip():
            model = self.settings.rag_default_model
        else:
            model = self.gateway.generative_gateway.default_model_for(
                provider, InferencePlane.DATA_PLANE, body.planner_model_tier
            )
        effort = (
            body.rag_effort
            if "rag_effort" in body.model_fields_set
            else self.settings.rag_default_effort
        )
        effort = clamp_reasoning_effort(
            model,
            effort,
            model_tier=ModelTier.LOW,
            provider=provider.value,
            preferred_fallback=(ReasoningEffort.MEDIUM,),
        )
        return provider, model, effort, None

    def _resolve_decision_engine(
        self, body: PlanSiteRequest
    ) -> tuple[
        DecisionProvider,
        str,
        ResolvedConnectionCredentials | None,
    ]:
        explicit_override = (
            body.decision_connection_id is None
            and (
                "preferred_decision_provider" in body.model_fields_set
                and body.preferred_decision_provider is not None
                or bool(body.decision_model)
            )
        )
        conn = self._resolve_role_connection(
            body.decision_connection_id,
            ConnectionRole.DECISION,
            explicit_override=explicit_override,
        )
        if conn is not None:
            provider = DecisionProvider(conn.provider)
            model = (body.decision_model or "").strip() or conn.model_name
            return provider, model, conn

        provider = (
            body.preferred_decision_provider
            if "preferred_decision_provider" in body.model_fields_set
            and body.preferred_decision_provider is not None
            else self.settings.decision_default_provider
        )
        model = body.decision_model or (
            self.settings.decision_default_model
            if provider == self.settings.decision_default_provider
            and self.settings.decision_default_model.strip()
            else self.gateway.decision_gateway.default_model_for(provider)
        )
        return provider, model, None

    def _validate_prerequisites(
        self,
        body: PlanSiteRequest,
        *,
        creation_provider: GenerativeProvider,
        creation_model: str,
        creation_conn: ResolvedConnectionCredentials | None,
        rag_provider: GenerativeProvider,
        rag_model: str,
        web_conn: ResolvedConnectionCredentials | None,
        decision_provider: DecisionProvider,
        decision_model: str,
        decision_conn: ResolvedConnectionCredentials | None,
        guardrail_conn: ResolvedConnectionCredentials | None,
        check_rag: bool,
        check_decision: bool,
    ) -> None:
        errors: list[str] = []
        missing: list[str] = []

        if creation_conn is not None:
            creation_ok, creation_missing = check_connection_ready(
                creation_conn.provider,
                endpoint_url=creation_conn.endpoint_url,
                model_name=creation_model,
                api_key=creation_conn.api_key,
                cloudflare_account_id=creation_conn.cloudflare_account_id,
                gcp_project_id=creation_conn.gcp_project_id,
                settings=self.settings,
            )
        else:
            creation_ok, creation_missing = check_generative_provider_ready(
                self.settings, creation_provider, vault_service=self.vault_service
            )
            if not creation_model.strip():
                creation_ok = False
                creation_missing.append("MODEL_NAME")
        if not creation_ok:
            missing.extend(creation_missing)
            errors.append(
                f"Motor de Creación ({creation_provider.value}) no configurado: "
                f"faltan {', '.join(creation_missing)}."
            )

        if (
            body.deployment_target == DeploymentTarget.HYBRID_LOAD_BALANCED
            and not body.subdomain
        ):
            missing.append("SUBDOMAIN")
            errors.append(
                "Se requiere un subdominio válido para la topología "
                f"{body.deployment_target.value}."
            )

        if check_rag:
            if web_conn is not None:
                rag_ok, rag_missing = check_connection_ready(
                    web_conn.provider,
                    endpoint_url=web_conn.endpoint_url,
                    model_name=rag_model,
                    api_key=web_conn.api_key,
                    cloudflare_account_id=web_conn.cloudflare_account_id,
                    gcp_project_id=web_conn.gcp_project_id,
                    settings=self.settings,
                )
            else:
                rag_ok, rag_missing = check_generative_provider_ready(
                    self.settings, rag_provider, vault_service=self.vault_service
                )
                if not rag_model.strip():
                    rag_ok = False
                    rag_missing.append("MODEL_NAME")
            if not rag_ok:
                missing.extend(rag_missing)
                errors.append(
                    f"Motor de Webs / RAG ({rag_provider.value}) no configurado: "
                    f"faltan {', '.join(rag_missing)}."
                )

        if check_decision:
            if decision_conn is not None:
                dec_ok, dec_missing = check_connection_ready(
                    decision_conn.provider,
                    endpoint_url=decision_conn.endpoint_url,
                    model_name=decision_model,
                    api_key=decision_conn.api_key,
                    cloudflare_account_id=decision_conn.cloudflare_account_id,
                    gcp_project_id=decision_conn.gcp_project_id,
                    settings=self.settings,
                )
            else:
                dec_ok, dec_missing = check_decision_provider_ready(
                    self.settings, decision_provider, vault_service=self.vault_service
                )
                if not decision_model.strip():
                    dec_ok = False
                    dec_missing.append("MODEL_NAME")
            if not dec_ok:
                missing.extend(dec_missing)
                errors.append(
                    f"Motor de Decisión ({decision_provider.value}) no configurado: "
                    f"faltan {', '.join(dec_missing)}."
                )

        if guardrail_conn is not None:
            guard_ok, guard_missing = check_connection_ready(
                guardrail_conn.provider,
                endpoint_url=guardrail_conn.endpoint_url,
                model_name=guardrail_conn.model_name,
                api_key=guardrail_conn.api_key,
                cloudflare_account_id=guardrail_conn.cloudflare_account_id,
                gcp_project_id=guardrail_conn.gcp_project_id,
                settings=self.settings,
            )
            if not guard_ok:
                missing.extend(guard_missing)
                errors.append(
                    f"Guardrail System 1 ({guardrail_conn.name}) incompleto: "
                    f"faltan {', '.join(guard_missing)}."
                )

        if errors:
            raise DomainError(
                " ".join(errors),
                status_code=422,
                error_code="missing_prerequisites",
                details={
                    "missing": list(dict.fromkeys(missing)),
                    "errors": errors,
                },
            )

    @staticmethod
    def _build_planner_prompt(body: PlanSiteRequest, effective_subdomain: str) -> str:
        sources_summary = [
            {
                "source_id": s.source_id,
                "source_type": s.source_type.value,
                "title": s.title or s.source_id,
                "uri_or_ref": s.uri_or_ref[:240],
            }
            for s in body.sources[:15]
        ]
        requested = [s.value for s in body.requested_sections]
        return (
            "Design a complete JSON SiteBlueprint architecture for an Astro + React + Firestore "
            "website. Return ONLY a single valid JSON object (no markdown prose outside JSON) with keys:\n"
            "{\n"
            '  "site_description": "concise description <= 400 chars",\n'
            '  "planner_rationale": "architectural summary <= 800 chars",\n'
            '  "collections": [\n'
            "    {\n"
            '      "collection_name": "snake_case_name",\n'
            '      "purpose": "purpose description",\n'
            '      "fields": [{"name": "title", "field_type": "string", "filterable": true, "sortable": true, "required": true, "description": "..."}]\n'
            "    }\n"
            "  ],\n"
            '  "sections": [\n'
            "    {\n"
            '      "section_type": "catalog_db|decision_evaluator|rag_assistant|media_gallery|sandbox_html",\n'
            '      "enabled": true,\n'
            '      "title_es": "...",\n'
            '      "title_en": "...",\n'
            '      "layout_variant": "bento-grid|split-panel|interactive-island|media-showcase|full-width",\n'
            '      "purpose_instructions": "editable functional prompt/instructions for this block",\n'
            '      "widget_title_es": "...",\n'
            '      "widget_title_en": "...",\n'
            '      "rationale": "..."\n'
            "    }\n"
            "  ],\n"
            '  "evaluator_criteria": [\n'
            "    {\n"
            '      "question_id": "snake_id",\n'
            '      "type": "noul|choice|score",\n'
            '      "instructions": "...",\n'
            '      "noul_true_description": null,\n'
            '      "noul_false_description": null,\n'
            '      "choice_criteria": null,\n'
            '      "score_criteria": ["Weak", "Medium", "Strong"]\n'
            "    }\n"
            "  ]\n"
            "}\n\n"
            "Keep all strings concise (<= 120 chars), define 1 collection with up to 3 fields, "
            "and 1-2 evaluator_criteria items so JSON generation is fast.\n\n"
            f"Input specification:\n"
            f"- site_id: {body.site_id}\n"
            f"- subdomain: {effective_subdomain}\n"
            f"- site_title: {body.site_title}\n"
            f"- goal_prompt: {body.goal_prompt}\n"
            f"- theme: {body.preferred_theme.value}\n"
            f"- deployment_target: {body.deployment_target.value}\n"
            f"- locales: {[loc.value for loc in body.supported_locales]}\n"
            f"- requested_sections (empty means choose best sections): {requested}\n"
            f"- sources:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('external_sources', json.dumps(sources_summary, ensure_ascii=False))}\n"
        )

    @staticmethod
    def _parse_collections(
        body: PlanSiteRequest, raw_collections: Any
    ) -> list[FirestoreCollectionSchema]:
        parsed: list[FirestoreCollectionSchema] = []
        seen_names: set[str] = set()
        if isinstance(raw_collections, list):
            for idx, item in enumerate(raw_collections[:5]):
                if not isinstance(item, dict):
                    continue
                col_name = _sanitize_identifier(
                    str(item.get("collection_name") or ""), f"items_{idx + 1}"
                )
                if col_name in seen_names:
                    continue
                seen_names.add(col_name)

                raw_fields = item.get("fields")
                fields: list[CollectionFieldSpec] = []
                seen_fields: set[str] = set()
                if isinstance(raw_fields, list):
                    for f_idx, rf in enumerate(raw_fields[:12]):
                        if not isinstance(rf, dict):
                            continue
                        f_name = _sanitize_identifier(
                            str(rf.get("name") or ""), f"field_{f_idx + 1}"
                        )
                        if f_name in seen_fields:
                            continue
                        seen_fields.add(f_name)
                        raw_type = str(rf.get("field_type") or "string").strip()
                        f_type = raw_type if raw_type in _VALID_FIELD_TYPES else "string"
                        fields.append(
                            CollectionFieldSpec(
                                name=f_name,
                                field_type=f_type,  # type: ignore[arg-type]
                                filterable=bool(rf.get("filterable", False)),
                                sortable=bool(rf.get("sortable", False)),
                                required=bool(rf.get("required", True)),
                                description=str(rf.get("description") or "")[:512],
                            )
                        )
                if not fields:
                    fields = [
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
                            description="Filterable tags",
                        ),
                        CollectionFieldSpec(
                            name="summary",
                            field_type="string",
                            description="Concise summary",
                        ),
                    ]
                purpose = str(
                    item.get("purpose")
                    or "Zero-token filterable catalog served directly from Firestore."
                ).strip()[:512]
                parsed.append(
                    FirestoreCollectionSchema(
                        collection_name=col_name,
                        firestore_path_template=firestore_collection_items_path(
                            body.site_id, col_name
                        ),
                        purpose=purpose or "Firestore collection",
                        fields=fields,
                        zero_token_runtime=True,
                    )
                )

        if not parsed:
            default_col = (
                "news"
                if any(s.source_type == SourceType.MARKDOWN_URL for s in body.sources)
                and "news" in body.goal_prompt.lower()
                else "projects"
            )
            parsed.append(
                FirestoreCollectionSchema(
                    collection_name=default_col,
                    firestore_path_template=firestore_collection_items_path(
                        body.site_id, default_col
                    ),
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
            )
        return parsed

    @staticmethod
    def _parse_evaluator_criteria(
        raw_criteria: Any, goal_prompt: str
    ) -> list[DecisionQuestionSpec]:
        questions: list[DecisionQuestionSpec] = []
        seen_ids: set[str] = set()
        if isinstance(raw_criteria, list):
            for idx, item in enumerate(raw_criteria[:10]):
                if not isinstance(item, dict):
                    continue
                raw_qid = str(item.get("question_id") or f"criterion_{idx + 1}")
                qid = re.sub(r"[^a-zA-Z0-9_-]+", "_", raw_qid).strip("_-")[:64]
                if not qid or qid in seen_ids:
                    qid = f"criterion_{idx + 1}"
                seen_ids.add(qid)
                candidate = {
                    "question_id": qid,
                    "type": str(item.get("type") or "score").strip().lower(),
                    "instructions": str(
                        item.get("instructions") or f"Evaluate against goal: {goal_prompt}"
                    ).strip()[:4000],
                    "noul_true_description": item.get("noul_true_description"),
                    "noul_false_description": item.get("noul_false_description"),
                    "choice_criteria": item.get("choice_criteria"),
                    "score_criteria": item.get("score_criteria"),
                }
                try:
                    questions.append(DecisionQuestionSpec.model_validate(candidate))
                except ValidationError:
                    continue

        if not questions:
            questions.append(
                DecisionQuestionSpec(
                    question_id="overall_fit",
                    type=DecisionQuestionType.SCORE,
                    instructions=(
                        f"Rate the evaluated item quality/fit for: {goal_prompt[:300]}"
                    ),
                    score_criteria=[
                        "Weak / below baseline criteria",
                        "Medium / balanced trade-offs",
                        "Strong / exceeds baseline criteria",
                    ],
                )
            )
        return questions

    async def plan_site(self, body: PlanSiteRequest) -> PlanSiteResponse:
        """Analyze sources with the real Creation LLM and persist an editable SiteBlueprint."""
        started = time.perf_counter()
        now = datetime.now(UTC)

        creation_provider, creation_model, creation_effort, creation_conn = (
            self._resolve_creation_engine(body)
        )
        rag_provider, rag_model, rag_effort, web_conn = self._resolve_rag_engine(body)
        decision_provider, decision_model, decision_conn = self._resolve_decision_engine(body)
        guardrail_conn = (
            self._resolve_role_connection(body.guardrail_connection_id, ConnectionRole.DECISION)
            if body.guardrail_connection_id
            else None
        )

        # Pre-flight validation before invoking Creation LLM
        self._validate_prerequisites(
            body,
            creation_provider=creation_provider,
            creation_model=creation_model,
            creation_conn=creation_conn,
            rag_provider=rag_provider,
            rag_model=rag_model,
            web_conn=web_conn,
            decision_provider=decision_provider,
            decision_model=decision_model,
            decision_conn=decision_conn,
            guardrail_conn=guardrail_conn,
            check_rag=PlannedSectionType.RAG_ASSISTANT in body.requested_sections,
            check_decision=PlannedSectionType.DECISION_EVALUATOR in body.requested_sections,
        )

        effective_subdomain = body.subdomain or _derive_subdomain(body.site_id)
        planner_prompt = self._build_planner_prompt(body, effective_subdomain)

        # Real Creation LLM invocation: explicit failure if LLM fails or returns invalid JSON
        plan_max_tokens = (
            1024 if creation_provider == GenerativeProvider.OLLAMA_LOCAL else 2048
        )
        synth_req = GenerativeSynthesisRequest(
            site_id=body.site_id,
            widget_id="planner-harness",
            plane=InferencePlane.CONTROL_PLANE,
            provider=creation_provider,
            connection_id=creation_conn.connection_id if creation_conn else None,
            model_name=creation_model,
            model_tier=body.planner_model_tier,
            reasoning_effort=creation_effort,
            system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                "You are a senior GCP & Astro web architect. "
                "Respond strictly with valid JSON matching the requested schema."
            ),
            prompt=planner_prompt,
            temperature=0.2,
            max_output_tokens=plan_max_tokens,
            fallback_providers=[],
            use_cache=False,
        )
        plan_json, synth = await ControlPlaneStructuredHarness.invoke_json_with_repair(
            self.gateway, synth_req
        )

        collections = self._parse_collections(body, plan_json.get("collections"))
        primary_collection = collections[0].collection_name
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

        has_media_sources = any(s.source_type == SourceType.MEDIA_ASSET for s in body.sources)
        raw_sections = plan_json.get("sections")
        llm_sections_by_type: dict[PlannedSectionType, list[dict[str, Any]]] = {}
        llm_ordered_slots: list[tuple[PlannedSectionType, int]] = []
        if isinstance(raw_sections, list):
            for entry in raw_sections:
                if not isinstance(entry, dict):
                    continue
                raw_type = str(entry.get("section_type") or "").strip().lower()
                try:
                    sec_type = PlannedSectionType(raw_type)
                except ValueError:
                    continue
                bucket = llm_sections_by_type.setdefault(sec_type, [])
                bucket.append(entry)
                llm_ordered_slots.append((sec_type, len(bucket)))

        ordered_slots: list[tuple[PlannedSectionType, int]] = []
        req_counts: dict[PlannedSectionType, int] = {}
        if body.requested_sections:
            for req_type in body.requested_sections:
                next_idx = req_counts.get(req_type, 0) + 1
                req_counts[req_type] = next_idx
                ordered_slots.append((req_type, next_idx))
            for slot in llm_ordered_slots:
                if slot[0] not in req_counts and slot not in ordered_slots:
                    ordered_slots.append(slot)
        elif llm_ordered_slots:
            ordered_slots = list(llm_ordered_slots)
        else:
            ordered_slots = [
                (PlannedSectionType.CATALOG_DB, 1),
                (PlannedSectionType.RAG_ASSISTANT, 1),
                (PlannedSectionType.DECISION_EVALUATOR, 1),
            ]

        if has_media_sources and not any(
            sec_t == PlannedSectionType.MEDIA_GALLERY for sec_t, _ in ordered_slots
        ):
            ordered_slots.append((PlannedSectionType.MEDIA_GALLERY, 1))

        # Compute enabled flags honoring explicit requested_sections and media_asset rule
        enabled_by_slot: dict[tuple[PlannedSectionType, int], bool] = {}
        for sec_type, instance_idx in ordered_slots:
            if body.requested_sections:
                enabled_by_slot[(sec_type, instance_idx)] = (
                    sec_type in req_counts and instance_idx <= req_counts[sec_type]
                ) or (
                    has_media_sources
                    and sec_type == PlannedSectionType.MEDIA_GALLERY
                    and instance_idx == 1
                )
            else:
                llm_list = llm_sections_by_type.get(sec_type, [])
                llm_entry = llm_list[instance_idx - 1] if instance_idx <= len(llm_list) else {}
                enabled_by_slot[(sec_type, instance_idx)] = bool(
                    llm_entry.get("enabled", True)
                ) or (
                    has_media_sources
                    and sec_type == PlannedSectionType.MEDIA_GALLERY
                    and instance_idx == 1
                )

        # If AI auto-detected RAG or Evaluator, validate their prerequisites now
        if not body.requested_sections:
            self._validate_prerequisites(
                body,
                creation_provider=creation_provider,
                creation_model=creation_model,
                creation_conn=creation_conn,
                rag_provider=rag_provider,
                rag_model=rag_model,
                web_conn=web_conn,
                decision_provider=decision_provider,
                decision_model=decision_model,
                decision_conn=decision_conn,
                guardrail_conn=guardrail_conn,
                check_rag=any(
                    enabled and sec_t == PlannedSectionType.RAG_ASSISTANT
                    for (sec_t, _), enabled in enabled_by_slot.items()
                ),
                check_decision=any(
                    enabled and sec_t == PlannedSectionType.DECISION_EVALUATOR
                    for (sec_t, _), enabled in enabled_by_slot.items()
                ),
            )

        evaluator_questions = self._parse_evaluator_criteria(
            plan_json.get("evaluator_criteria"), body.goal_prompt
        )

        db_binding_id = f"{body.site_id}-binding-db"
        dec_binding_id = f"{body.site_id}-binding-decision"
        rag_binding_id = f"{body.site_id}-binding-rag"
        media_binding_id = f"{body.site_id}-binding-media"
        sandbox_binding_id = f"{body.site_id}-binding-sandbox"

        sections: list[SectionBlueprint] = []
        special_sections: list[SpecialSectionSpec] = []
        inference_bindings: list[InferenceBinding] = []
        seen_binding_ids: set[str] = set()
        known_collection_names: set[str] = {c.collection_name for c in collections}

        resolved_web_ids: list[str] = []
        resolved_web_names: list[str] = []
        raw_web_pool = list(
            dict.fromkeys(
                c
                for c in (
                    *(body.web_connection_ids or ()),
                    body.web_connection_id,
                    web_conn.connection_id if web_conn else None,
                )
                if c
            )
        )[:3]
        for wid in raw_web_pool:
            w_resolved = self._resolve_role_connection(wid, ConnectionRole.WEB)
            if w_resolved is not None:
                resolved_web_ids.append(w_resolved.connection_id)
                resolved_web_names.append(w_resolved.name)

        for sec_type, instance_idx in ordered_slots:
            defaults = _SECTION_DEFAULTS[sec_type]
            llm_list = llm_sections_by_type.get(sec_type, [])
            llm_entry = llm_list[instance_idx - 1] if instance_idx <= len(llm_list) else {}
            is_enabled = enabled_by_slot[(sec_type, instance_idx)]
            if not is_enabled and sec_type in {
                PlannedSectionType.MEDIA_GALLERY,
                PlannedSectionType.SANDBOX_HTML,
            } and sec_type not in llm_sections_by_type:
                continue

            suffix = "" if instance_idx == 1 else f"-{instance_idx}"
            section_id = f"{defaults['section_id']}{suffix}"
            widget_id = f"{defaults['widget_id']}{suffix}"

            title_es = str(llm_entry.get("title_es") or defaults["title_es"]).strip()[:256]
            title_en = str(llm_entry.get("title_en") or defaults["title_en"]).strip()[:256]
            widget_title_es = str(
                llm_entry.get("widget_title_es") or defaults["widget_title_es"]
            ).strip()[:256]
            widget_title_en = str(
                llm_entry.get("widget_title_en") or defaults["widget_title_en"]
            ).strip()[:256]
            layout_variant = str(
                llm_entry.get("layout_variant") or defaults["layout_variant"]
            ).strip()[:64]
            purpose_instructions = str(
                llm_entry.get("purpose_instructions") or defaults["purpose_instructions"]
            ).strip()[:4000]
            rationale = str(
                llm_entry.get("rationale") or defaults["rationale"]
            ).strip()[:1000]

            if sec_type == PlannedSectionType.CATALOG_DB:
                binding_id = f"{db_binding_id}{suffix}"
                if instance_idx <= len(collections):
                    col_name = collections[instance_idx - 1].collection_name
                else:
                    col_name = _sanitize_identifier(
                        f"{primary_collection}_{instance_idx}",
                        f"catalog_{instance_idx}",
                    )
                    while col_name in known_collection_names:
                        col_name = _sanitize_identifier(
                            f"{col_name}_extra", f"catalog_{len(known_collection_names) + 1}"
                        )
                    known_collection_names.add(col_name)
                    collections.append(
                        FirestoreCollectionSchema(
                            collection_name=col_name,
                            firestore_path_template=firestore_collection_items_path(
                                body.site_id, col_name
                            ),
                            purpose="Zero-token filterable item catalog served directly from Firestore.",
                            fields=list(collections[0].fields),
                            zero_token_runtime=True,
                        )
                    )
                col_ref: str | None = col_name
                rag_idx_ref: str | None = None
                if binding_id not in seen_binding_ids:
                    seen_binding_ids.add(binding_id)
                    inference_bindings.append(
                        InferenceBinding(
                            binding_id=binding_id,
                            widget_id=widget_id,
                            plane=InferencePlane.DATA_PLANE,
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            primary_provider="firestore_native",
                            model_name="firestore-query-v1",
                            rag_collection=col_name,
                        )
                    )
            elif sec_type == PlannedSectionType.DECISION_EVALUATOR:
                binding_id = f"{dec_binding_id}{suffix}"
                col_ref = None
                rag_idx_ref = None
                if binding_id not in seen_binding_ids:
                    seen_binding_ids.add(binding_id)
                    inference_bindings.append(
                        InferenceBinding(
                            binding_id=binding_id,
                            widget_id=widget_id,
                            plane=InferencePlane.DATA_PLANE,
                            engine_type=InferenceEngineType.DECISION_MODEL,
                            primary_provider=decision_provider,
                            connection_id=decision_conn.connection_id if decision_conn else None,
                            connection_name=decision_conn.name if decision_conn else None,
                            model_name=decision_model,
                            system_instructions=purpose_instructions,
                            decision_questions=evaluator_questions,
                        )
                    )
            elif sec_type == PlannedSectionType.RAG_ASSISTANT:
                binding_id = f"{rag_binding_id}{suffix}"
                col_ref = None
                rag_idx_ref = f"{rag_index_id}{suffix}"
                if instance_idx > 1:
                    rag_indexes.append(
                        RagIndexConfig(
                            index_id=rag_idx_ref,
                            collection_name="rag_chunks",
                            section_id=section_id,
                            embedding_model=self.settings.gemini_embedding_model,
                            dimensions=768,
                            distance_measure="COSINE",
                            top_k_default=4,
                            source_ids=[s.source_id for s in body.sources],
                        )
                    )
                rag_lower = rag_model.lower()
                rag_tier = (
                    ModelTier.HIGH
                    if "carbon" in rag_lower
                    else (ModelTier.MID if "argon" in rag_lower else ModelTier.LOW)
                )
                if binding_id not in seen_binding_ids:
                    seen_binding_ids.add(binding_id)
                    inference_bindings.append(
                        InferenceBinding(
                            binding_id=binding_id,
                            widget_id=widget_id,
                            plane=InferencePlane.DATA_PLANE,
                            engine_type=InferenceEngineType.GENERATIVE_RAG,
                            primary_provider=rag_provider,
                            connection_id=web_conn.connection_id if web_conn else None,
                            connection_name=web_conn.name if web_conn else None,
                            connection_ids=resolved_web_ids,
                            connection_names=resolved_web_names,
                            model_name=rag_model,
                            model_tier=rag_tier,
                            reasoning_effort=rag_effort,
                            use_vertex_ai=(rag_provider == GenerativeProvider.VERTEX_AI),
                            system_instructions=purpose_instructions,
                            rag_collection="rag_chunks",
                            top_k=4,
                        )
                    )
            elif sec_type == PlannedSectionType.MEDIA_GALLERY:
                binding_id = f"{media_binding_id}{suffix}"
                col_ref = None
                rag_idx_ref = None
                if binding_id not in seen_binding_ids:
                    seen_binding_ids.add(binding_id)
                    inference_bindings.append(
                        InferenceBinding(
                            binding_id=binding_id,
                            widget_id=widget_id,
                            plane=InferencePlane.DATA_PLANE,
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            primary_provider="firestore_native",
                            model_name="firestore-query-v1",
                        )
                    )
            else:
                binding_id = f"{sandbox_binding_id}{suffix}"
                col_ref = None
                rag_idx_ref = None
                if binding_id not in seen_binding_ids:
                    seen_binding_ids.add(binding_id)
                    inference_bindings.append(
                        InferenceBinding(
                            binding_id=binding_id,
                            widget_id=widget_id,
                            plane=InferencePlane.DATA_PLANE,
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            primary_provider="firestore_native",
                            model_name="firestore-query-v1",
                            system_instructions=purpose_instructions,
                        )
                    )

            resolved_title_es = title_es or defaults["title_es"]
            resolved_title_en = title_en or defaults["title_en"]
            sections.append(
                SectionBlueprint(
                    section_id=section_id,
                    section_type=sec_type,
                    order=len(sections),
                    title_es=resolved_title_es,
                    title_en=resolved_title_en,
                    layout_variant=layout_variant or defaults["layout_variant"],
                    storage_strategy=defaults["storage_strategy"],
                    purpose_instructions=purpose_instructions,
                    enabled=is_enabled,
                    recommended_by_ai=(sec_type in llm_sections_by_type) or is_enabled,
                    widgets=[
                        WidgetBlueprint(
                            widget_id=widget_id,
                            widget_type=defaults["widget_type"],
                            title_es=widget_title_es or defaults["widget_title_es"],
                            title_en=widget_title_en or defaults["widget_title_en"],
                            storage_strategy=defaults["storage_strategy"],
                            engine_type=defaults["engine_type"],
                            binding_id=binding_id,
                            collection_name=col_ref,
                            rag_index_id=rag_idx_ref,
                            purpose_instructions=purpose_instructions,
                            rationale=rationale or defaults["rationale"],
                        )
                    ],
                )
            )
            if is_enabled:
                spec_title = (resolved_title_es or resolved_title_en)[:200]
                if sec_type in {
                    PlannedSectionType.CATALOG_DB,
                    PlannedSectionType.MEDIA_GALLERY,
                }:
                    special_sections.append(
                        SpecialSectionSpec(
                            section_id=section_id,
                            kind=SpecialSectionKind.CATALOG,
                            title=spec_title,
                            instructions=purpose_instructions,
                            catalog_config=CatalogSectionConfig(
                                mode=CatalogMode.AI_AUTO,
                                collection_name=col_ref or primary_collection,
                            ),
                        )
                    )
                elif sec_type == PlannedSectionType.DECISION_EVALUATOR:
                    special_sections.append(
                        SpecialSectionSpec(
                            section_id=section_id,
                            kind=SpecialSectionKind.EVALUATOR,
                            title=spec_title,
                            instructions=purpose_instructions,
                            evaluator_config=EvaluatorSectionConfig(
                                decisions_prompt=purpose_instructions,
                                criteria=[
                                    EvaluatorCriterionSpec(
                                        question=q,
                                        weight=min(max(float(q.weight), 0.0), 100.0),
                                    )
                                    for q in evaluator_questions
                                ],
                            ),
                        )
                    )
                elif sec_type == PlannedSectionType.RAG_ASSISTANT:
                    special_sections.append(
                        SpecialSectionSpec(
                            section_id=section_id,
                            kind=SpecialSectionKind.RAG,
                            title=spec_title,
                            instructions=purpose_instructions,
                            rag_config=RagSectionConfig(
                                rag_index_id=rag_idx_ref or rag_index_id,
                            ),
                        )
                    )

        resolved_design_tokens = THEME_PRESETS.get(
            body.preferred_theme, THEME_PRESETS[StyleTheme.BENTO]
        ).model_copy(deep=True)
        if body.style_id:
            resolved_design_tokens.style_id = body.style_id

        site_description = str(
            plan_json.get("site_description") or body.goal_prompt
        ).strip()[:1000]
        planner_rationale = str(
            plan_json.get("planner_rationale")
            or (
                f"Arquitectura $0/mes generada con {creation_provider.value} ({synth.model_used}) "
                f"para '{body.site_title}'."
            )
        ).strip()[:4000]

        blueprint = SiteBlueprint(
            blueprint_id=f"bp-{uuid.uuid4().hex[:12]}",
            site_id=body.site_id,
            subdomain=effective_subdomain,
            site_title=body.site_title,
            site_description=site_description or body.goal_prompt[:1000],
            general_instructions=body.goal_prompt,
            general_reference_sources=list(body.sources),
            recommended_theme=body.preferred_theme,
            style_id=body.style_id,
            show_theme_selector=body.show_theme_selector,
            design_tokens=resolved_design_tokens,
            deployment_target=body.deployment_target,
            supported_locales=body.supported_locales,
            default_locale=body.supported_locales[0],
            sources=body.sources,
            collections=collections,
            rag_indexes=rag_indexes,
            sections=sections,
            special_sections=special_sections,
            inference_bindings=inference_bindings,
            creation_connection_id=creation_conn.connection_id if creation_conn else None,
            creation_connection_name=creation_conn.name if creation_conn else None,
            web_connection_id=web_conn.connection_id if web_conn else None,
            web_connection_name=web_conn.name if web_conn else None,
            web_connection_ids=resolved_web_ids,
            web_connection_names=resolved_web_names,
            decision_connection_id=decision_conn.connection_id if decision_conn else None,
            decision_connection_name=decision_conn.name if decision_conn else None,
            guardrail_connection_id=guardrail_conn.connection_id if guardrail_conn else None,
            guardrail_connection_name=guardrail_conn.name if guardrail_conn else None,
            visitor_rate_limit_per_min=(
                body.visitor_rate_limit_per_min
                if body.visitor_rate_limit_per_min is not None
                else self.settings.data_plane_rate_limit_per_min
            ),
            planner_rationale=planner_rationale,
            estimated_monthly_cost_usd=0.0,
            created_at=now,
            updated_at=now,
        )
        await self.site_service.save_blueprint(blueprint)

        return PlanSiteResponse(
            blueprint=blueprint,
            planner_provider_used=synth.provider_used,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
        )
