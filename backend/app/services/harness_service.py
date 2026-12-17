"""Checkpointed SSE agentic harness service for unified 1-step site creation & publishing."""

from __future__ import annotations

import asyncio
import contextlib
import copy
import hashlib
import html
import inspect
import json
import logging
import re
import time
import uuid
from collections.abc import AsyncGenerator, AsyncIterator, Awaitable, Callable
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from typing import Any

from pydantic import ValidationError

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import StreamProgressUpdate
from app.schemas.api import (
    CancelRunResponse,
    CompileEvaluatorRubricRequest,
    CompileEvaluatorRubricResponse,
    HarnessExecuteRequest,
    IterateSitePatchRequest,
    IterateSitePatchResponse,
)
from app.schemas.blueprint import (
    CatalogSectionConfig,
    CollectionFieldSpec,
    ContextSource,
    EvaluatorCriterionSpec,
    EvaluatorSectionConfig,
    HarnessRunRecord,
    HarnessTraceEvent,
    RagIndexConfig,
    RagSectionConfig,
    SiteBlueprint,
    SpecialSectionSpec,
)
from app.schemas.common import (
    CatalogGeneratableField,
    CatalogMode,
    ConnectionRole,
    DecisionCriterionRole,
    DecisionProvider,
    DecisionQuestionType,
    DeploymentTarget,
    GenerativeProvider,
    HarnessEventKind,
    HarnessRunMode,
    HarnessRunStatus,
    HarnessSkillId,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    ModelTier,
    PageBlockKind,
    PlannedSectionType,
    RagMode,
    ReasoningEffort,
    SiteStatus,
    SourceType,
    SpecialSectionKind,
    SyncInterval,
    VisualEffectsMode,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    EvaluatorInputSchema,
    GenerativeSynthesisRequest,
    InferenceBinding,
    MultimodalAttachment,
    RateLimitPolicy,
    clamp_reasoning_effort,
    supported_efforts_for_model,
)
from app.schemas.site_spec import (
    ComponentSpec,
    CustomStyleTheme,
    ExportConfig,
    FirestoreCollectionSchema,
    MediaAssetRef,
    PageBlockSpec,
    PageSectionSpec,
    PageSpec,
    SandboxIframeConfig,
    SiteSpec,
)
from app.services.block_markup_parser import (
    PatchOperation,
    format_blocks_as_delimited,
    parse_delimited_layout_response,
    parse_delimited_patch_response,
)
from app.services.design_tokens_service import (
    THEME_PRESETS,
    design_tokens_for_theme,
)
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.harness_skills import SkillRegistry
from app.services.harness_validator import (
    sanitize_public_copy,
    validate_free_blocks_deterministic,
    validate_site_spec_deterministic,
)
from app.services.html_sanitizer import sanitize_free_html, sanitize_scoped_css
from app.services.ingestion_service import ExtractedSourceResult, chunk_markdown_by_sections
from app.services.readiness import (
    check_connection_ready,
    check_decision_provider_ready,
    check_generative_provider_ready,
)
from app.services.secret_vault_service import (
    ResolvedConnectionCredentials,
    SecretVaultService,
)
from app.services.site_service import (
    SiteService,
    firestore_collection_item_doc_path,
    firestore_collection_items_path,
)
from app.services.telegram_service import TelegramNotifier
from app.services.translation_service import TranslationService
from app.services.visual_effects_catalog import build_visual_effects_prompt_section

logger = logging.getLogger(__name__)

_TOTAL_STEPS = 7
_STEP_NAMES: dict[int, str] = {
    1: "validate_and_save_draft",
    2: "ingest_and_analyze_sources",
    3: "design_layout_and_free_blocks",
    4: "populate_catalogs",
    5: "compile_evaluators",
    6: "index_rag_sections",
    7: "validate_publish_and_version",
}

_IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp")
_VIDEO_EXTENSIONS = (".mp4", ".webm", ".mov", ".m4v")


class _HarnessBudgetExceeded(RuntimeError):
    """Raised when token, step, or wall-clock budget limits are reached."""


class _HarnessCancelled(RuntimeError):
    """Raised when user cancels an active harness run."""


class _HarnessInterrupted(RuntimeError):
    """Raised when client SSE stream disconnects mid-execution."""


@dataclass
class _HarnessRunContext:
    """Mutable execution state carried across the 7 bounded harness steps."""

    run: HarnessRunRecord
    blueprint: SiteBlueprint
    request: HarnessExecuteRequest
    started_mono: float
    queue: asyncio.Queue[HarnessTraceEvent | None]
    prior_elapsed_seconds: float = 0.0
    emit_lock: asyncio.Lock = field(default_factory=asyncio.Lock)
    seq_counter: int = 0
    is_disconnected: Callable[[], Awaitable[bool]] | None = None

    # Resolved connections & providers
    creation_provider: GenerativeProvider = GenerativeProvider.GEMINI_AI_STUDIO
    creation_model: str = ""
    creation_effort: ReasoningEffort | None = ReasoningEffort.HIGH
    creation_conn: ResolvedConnectionCredentials | None = None

    web_provider: GenerativeProvider = GenerativeProvider.GEMINI_AI_STUDIO
    web_model: str = ""
    web_effort: ReasoningEffort | None = ReasoningEffort.MEDIUM
    web_conn: ResolvedConnectionCredentials | None = None

    decision_provider: DecisionProvider = DecisionProvider.GEMINI_DECISIONS
    decision_model: str = "gemini-decision-1"
    decision_conn: ResolvedConnectionCredentials | None = None

    # Iteration & ephemeral reference context
    is_iteration: bool = False
    existing_spec: SiteSpec | None = None
    prior_blueprint: SiteBlueprint | None = None
    iteration_instructions: str = ""
    ephemeral_reference_images: list[MultimodalAttachment] = field(default_factory=list)
    web_media_manifest: list[dict[str, str]] = field(default_factory=list)

    # Step 2 artifacts
    special_sections: list[SpecialSectionSpec] = field(default_factory=list)
    extracted_sources: dict[str, dict[str, Any]] = field(default_factory=dict)
    general_context_text: str = ""
    general_multimodal: list[MultimodalAttachment] = field(default_factory=list)
    analysis_summary: dict[str, Any] = field(default_factory=dict)

    # Step 3 artifacts
    planned_blocks: list[dict[str, Any]] = field(default_factory=list)
    i18n_copy: dict[str, dict[str, str]] = field(default_factory=dict)
    site_description: str = ""
    section_titles_i18n: dict[str, dict[str, str]] = field(default_factory=dict)

    # Step 4 artifacts
    collections: list[FirestoreCollectionSchema] = field(default_factory=list)
    catalog_docs_by_collection: dict[str, list[dict[str, Any]]] = field(default_factory=dict)
    media_catalogue: list[MediaAssetRef] = field(default_factory=list)

    # Step 5 artifacts
    evaluator_questions_by_section: dict[str, list[DecisionQuestionSpec]] = field(
        default_factory=dict
    )
    evaluator_schemas_by_section: dict[str, EvaluatorInputSchema] = field(
        default_factory=dict
    )
    evaluator_summary_by_section: dict[str, str] = field(default_factory=dict)
    evaluator_images_by_section: dict[str, list[MultimodalAttachment]] = field(
        default_factory=dict
    )

    # Step 6 artifacts
    rag_indexes: list[RagIndexConfig] = field(default_factory=list)
    rag_chunks: list[dict[str, Any]] = field(default_factory=list)
    rag_chunks_persisted_remotely: bool = False
    rag_images_by_section: dict[str, list[MultimodalAttachment]] = field(
        default_factory=dict
    )


def _slugify_id(raw: str, fallback: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_-]+", "-", (raw or "").strip().lower()).strip("-")
    return cleaned[:48] or fallback


def _snake_id(raw: str, fallback: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_]+", "_", (raw or "").strip().lower()).strip("_")
    if not cleaned or not cleaned[0].isalpha():
        return fallback
    return cleaned[:48]


def _guess_media_mime(uri_or_ref: str, explicit_mime: Any = None) -> str:
    if isinstance(explicit_mime, str) and explicit_mime.strip():
        return explicit_mime.strip()
    lower = uri_or_ref.lower()
    if lower.startswith("data:"):
        header = lower[5:].split(";", 1)[0].split(",", 1)[0].strip()
        if header:
            return header
    for ext, mime in (
        (".png", "image/png"),
        (".jpg", "image/jpeg"),
        (".jpeg", "image/jpeg"),
        (".webp", "image/webp"),
        (".gif", "image/gif"),
        (".mp4", "video/mp4"),
        (".webm", "video/webm"),
        (".mov", "video/quicktime"),
        (".pdf", "application/pdf"),
    ):
        if ext in lower:
            return mime
    return "application/octet-stream"


def _is_image_source(src: ContextSource) -> bool:
    mime = _guess_media_mime(src.uri_or_ref, src.metadata.get("mime_type"))
    return mime.startswith("image/") or any(
        ext in src.uri_or_ref.lower() for ext in _IMAGE_EXTENSIONS
    )


def _is_video_source(src: ContextSource) -> bool:
    mime = _guess_media_mime(src.uri_or_ref, src.metadata.get("mime_type"))
    return mime.startswith("video/") or any(
        ext in src.uri_or_ref.lower() for ext in _VIDEO_EXTENSIONS
    )


def _source_to_attachment(src: ContextSource) -> MultimodalAttachment | None:
    uri = src.uri_or_ref.strip()
    if not uri:
        return None
    mime = _guess_media_mime(uri, src.metadata.get("mime_type"))
    if not mime.startswith("image/"):
        return None
    cdn_url = str(src.metadata.get("cdn_url") or (uri if uri.startswith(("http://", "https://")) else "")).strip() or None
    gcs_path = str(src.metadata.get("gcs_object_path") or "").strip() or None
    inline_b64 = None
    if uri.startswith("data:") and ";base64," in uri:
        inline_b64 = uri.split(";base64,", 1)[1].strip()
    return MultimodalAttachment(
        source_id=src.source_id,
        mime_type=mime,
        gcs_object_path=gcs_path,
        cdn_url=cdn_url,
        inline_base64=inline_b64,
        alt_text=(src.title or src.source_id)[:240],
    )


def _source_to_media_ref(src: ContextSource, *, site_id: str | None = None) -> MediaAssetRef:
    mime = _guess_media_mime(src.uri_or_ref, src.metadata.get("mime_type"))
    if site_id:
        cdn_url = f"/api/sites/{site_id}/media/{src.source_id}"
    else:
        cdn_url = str(src.metadata.get("cdn_url") or src.uri_or_ref).strip()
    gcs_path = str(src.metadata.get("gcs_object_path") or f"media/{src.source_id}").strip()
    raw_size = src.metadata.get("size_bytes")
    try:
        size_bytes = max(0, int(raw_size)) if raw_size is not None else 0
    except (TypeError, ValueError):
        size_bytes = 0
    return MediaAssetRef(
        asset_id=src.source_id,
        gcs_object_path=gcs_path,
        cdn_url=cdn_url,
        mime_type=mime,
        size_bytes=size_bytes,
        alt_text_es=(src.title or src.source_id)[:240],
        alt_text_en=(src.title or src.source_id)[:240],
    )


def _is_uploaded_web_asset(src: ContextSource) -> bool:
    """Return true for images, videos, or GCS-backed web documents (e.g. downloadable CV PDF)."""
    if src.source_type == SourceType.MEDIA_ASSET or _is_image_source(src) or _is_video_source(src):
        return True
    return bool(
        src.source_type == SourceType.PDF_DOCUMENT
        and str(src.metadata.get("gcs_object_path") or "").strip()
    )


def _interval_delta(interval: SyncInterval) -> timedelta | None:
    if interval == SyncInterval.EVERY_6H:
        return timedelta(hours=6)
    if interval == SyncInterval.EVERY_12H:
        return timedelta(hours=12)
    if interval == SyncInterval.EVERY_24H:
        return timedelta(hours=24)
    if interval == SyncInterval.EVERY_7D:
        return timedelta(days=7)
    return None


def _convert_legacy_sections(bp: SiteBlueprint) -> list[SpecialSectionSpec]:
    """Build v3 SpecialSectionSpec entries when a legacy blueprint omits special_sections."""
    converted: list[SpecialSectionSpec] = []
    for sec in sorted(bp.sections, key=lambda s: s.order):
        if not sec.enabled:
            continue
        title = sec.title_es or sec.title_en or sec.section_id
        if sec.section_type == PlannedSectionType.CATALOG_DB:
            mode = CatalogMode.AI_AUTO
            media_srcs = [s for s in sec.reference_sources if s.source_type == SourceType.MEDIA_ASSET]
            col_name = next(
                (w.collection_name for w in sec.widgets if w.collection_name),
                _snake_id(sec.section_id, "catalog_items"),
            )
            converted.append(
                SpecialSectionSpec(
                    section_id=sec.section_id,
                    kind=SpecialSectionKind.CATALOG,
                    title=title,
                    instructions=sec.purpose_instructions,
                    reference_sources=[s for s in sec.reference_sources if s.source_type != SourceType.MEDIA_ASSET],
                    catalog_config=CatalogSectionConfig(
                        mode=mode,
                        collection_name=col_name,
                        media_sources=media_srcs,
                    ),
                )
            )
        elif sec.section_type == PlannedSectionType.DECISION_EVALUATOR:
            converted.append(
                SpecialSectionSpec(
                    section_id=sec.section_id,
                    kind=SpecialSectionKind.EVALUATOR,
                    title=title,
                    instructions=sec.purpose_instructions,
                    reference_sources=list(sec.reference_sources),
                    evaluator_config=EvaluatorSectionConfig(
                        decisions_prompt=sec.purpose_instructions or title,
                    ),
                )
            )
        elif sec.section_type == PlannedSectionType.RAG_ASSISTANT:
            rag_id = next(
                (w.rag_index_id for w in sec.widgets if w.rag_index_id),
                f"rag_{_snake_id(sec.section_id, 'assistant')}",
            )
            converted.append(
                SpecialSectionSpec(
                    section_id=sec.section_id,
                    kind=SpecialSectionKind.RAG,
                    title=title,
                    instructions=sec.purpose_instructions,
                    reference_sources=list(sec.reference_sources),
                    rag_config=RagSectionConfig(
                        rag_index_id=rag_id,
                        task_guardrail_instructions=sec.purpose_instructions,
                        guardrail_connection_id=bp.guardrail_connection_id,
                        guardrail_connection_name=bp.guardrail_connection_name,
                    ),
                )
            )
    return converted


class HarnessService:
    """Executes the unified 1-step multi-call agentic harness with SSE streaming & checkpoints."""

    def __init__(
        self,
        *,
        settings: Settings,
        gateway: DualInferenceGateway,
        site_service: SiteService,
        vault_service: SecretVaultService | None = None,
        telegram: TelegramNotifier | None = None,
        translation_service: TranslationService | None = None,
        heartbeat_interval_seconds: float = 15.0,
    ) -> None:
        self.settings = settings
        self.gateway = gateway
        self.site_service = site_service
        self.vault_service = vault_service
        self.telegram = telegram
        self.translation_service = translation_service
        self.heartbeat_interval_seconds = max(0.05, float(heartbeat_interval_seconds))
        self.skills = SkillRegistry()
        self._cancelled_runs: set[str] = set()

    async def cancel_run(self, run_id: str) -> CancelRunResponse:
        """Mark an active harness run as cancelled so it halts cleanly on next checkpoint/poll."""
        record = await self.site_service.get_run_record(run_id)
        self._cancelled_runs.add(run_id)
        if record.status == HarnessRunStatus.RUNNING:
            updated = record.model_copy(
                update={
                    "status": HarnessRunStatus.CANCELLED,
                    "error_message": "Ejecución cancelada por el usuario.",
                    "updated_at": datetime.now(UTC),
                    "finished_at": datetime.now(UTC),
                }
            )
            await self.site_service.save_run_record(
                updated,
                update_mask=["status", "error_message", "updated_at", "finished_at", "expire_at"],
            )
            bp = self.site_service.registry.plans.get(record.blueprint_id)
            if bp is not None:
                await self.site_service.save_draft(
                    bp.model_copy(
                        update={
                            "last_run_id": run_id,
                            "last_run_status": HarnessRunStatus.CANCELLED,
                            "last_run_error": updated.error_message,
                        }
                    )
                )
            return CancelRunResponse(
                run_id=run_id,
                status=HarnessRunStatus.CANCELLED,
                message="Cancelación solicitada; el borrador previo permanece guardado.",
            )
        return CancelRunResponse(
            run_id=run_id,
            status=record.status,
            message=f"La ejecución ya estaba en estado '{record.status.value}'.",
        )

    @staticmethod
    def _format_sse(event: HarnessTraceEvent) -> str:
        return (
            f"id: {event.seq}\n"
            f"event: {event.kind.value}\n"
            f"data: {event.model_dump_json()}\n\n"
        )

    async def _emit(
        self,
        ctx: _HarnessRunContext,
        *,
        kind: HarnessEventKind,
        step_index: int,
        message: str,
        provider: str | None = None,
        model_name: str | None = None,
        input_tokens: int = 0,
        output_tokens: int = 0,
        latency_ms: float | None = None,
        details: dict[str, Any] | None = None,
        persist_event: bool = True,
    ) -> HarnessTraceEvent:
        async with ctx.emit_lock:
            ctx.seq_counter += 1
            event = HarnessTraceEvent(
                event_id=f"evt-{ctx.run.run_id}-{ctx.seq_counter}",
                run_id=ctx.run.run_id,
                seq=ctx.seq_counter,
                kind=kind,
                step_index=step_index,
                step_name=_STEP_NAMES.get(step_index, "harness"),
                message=message,
                provider=provider,
                model_name=model_name,
                input_tokens=input_tokens,
                output_tokens=output_tokens,
                latency_ms=0.0 if latency_ms is None else float(latency_ms),
                details=details or {},
                timestamp=datetime.now(UTC),
            )
            if persist_event and kind != HarnessEventKind.HEARTBEAT:
                events = [*ctx.run.events[-199:], event]
                ctx.run = ctx.run.model_copy(
                    update={"events": events, "updated_at": datetime.now(UTC)}
                )
            await ctx.queue.put(event)
            return event

    async def _is_remotely_cancelled(self, run_id: str) -> bool:
        if not self.site_service.firestore.is_remote_enabled():
            return False
        try:
            doc = await self.site_service.firestore.get_document(f"_admin_runs/{run_id}")
        except DomainError:
            return False
        return isinstance(doc, dict) and doc.get("status") == HarnessRunStatus.CANCELLED.value

    async def _check_control_signals(self, ctx: _HarnessRunContext) -> None:
        if ctx.run.run_id in self._cancelled_runs:
            raise _HarnessCancelled("Ejecución cancelada por el usuario.")
        stored = self.site_service.registry.runs.get(ctx.run.run_id)
        if stored is not None and stored.status == HarnessRunStatus.CANCELLED:
            self._cancelled_runs.add(ctx.run.run_id)
            raise _HarnessCancelled("Ejecución cancelada por el usuario.")
        if await self._is_remotely_cancelled(ctx.run.run_id):
            self._cancelled_runs.add(ctx.run.run_id)
            raise _HarnessCancelled("Ejecución cancelada por el usuario.")
        if ctx.is_disconnected is not None and await ctx.is_disconnected():
            raise _HarnessInterrupted("Cliente SSE desconectado durante la ejecución.")

    @staticmethod
    def _slice_elapsed_seconds(ctx: _HarnessRunContext) -> float:
        return max(0.0, time.monotonic() - ctx.started_mono)

    @staticmethod
    def _total_elapsed_seconds(ctx: _HarnessRunContext) -> float:
        return max(0.0, ctx.prior_elapsed_seconds + (time.monotonic() - ctx.started_mono))

    def _check_budget(self, ctx: _HarnessRunContext, step_index: int) -> None:
        limits = ctx.blueprint.harness_limits
        if step_index > limits.max_steps:
            raise _HarnessBudgetExceeded(
                f"Presupuesto de pasos superado ({step_index} > {limits.max_steps})."
            )
        used_tokens = ctx.run.total_input_tokens + ctx.run.total_output_tokens
        if used_tokens > limits.max_total_tokens:
            raise _HarnessBudgetExceeded(
                f"Presupuesto de tokens superado ({used_tokens} > {limits.max_total_tokens})."
            )
        elapsed = self._total_elapsed_seconds(ctx)
        if elapsed > limits.max_duration_seconds:
            raise _HarnessBudgetExceeded(
                f"Tiempo máximo de ejecución superado ({int(elapsed)}s > {limits.max_duration_seconds}s)."
            )

    def _resolve_optional_connection(
        self,
        connection_id: str | None,
        role: ConnectionRole,
    ) -> ResolvedConnectionCredentials | None:
        if self.vault_service is None:
            return None
        if connection_id:
            try:
                return self.vault_service.resolve_connection(connection_id)
            except DomainError:
                return None
        for item in self.vault_service.list_connections(role=role):
            if item.configured:
                try:
                    return self.vault_service.resolve_connection(item.connection_id)
                except DomainError:
                    continue
        return None

    @staticmethod
    def _is_truncated_response(
        finish_reason: str | None,
        output_tokens: int,
        max_output_tokens: int,
    ) -> bool:
        reason = (finish_reason or "").strip().lower()
        if reason in {"length", "max_tokens"}:
            return True
        return max_output_tokens >= 1024 and output_tokens >= max_output_tokens

    @staticmethod
    def _resolve_mechanical_effort(ctx: _HarnessRunContext) -> ReasoningEffort | None:
        efforts = supported_efforts_for_model(
            ctx.creation_model,
            provider=ctx.creation_provider.value,
        )
        if not efforts:
            return None
        if ReasoningEffort.MINIMAL in efforts:
            return ReasoningEffort.MINIMAL
        if ReasoningEffort.LOW in efforts:
            return ReasoningEffort.LOW
        return None

    async def _invoke_creation_json(
        self,
        ctx: _HarnessRunContext,
        *,
        step_index: int,
        widget_id: str,
        system_instruction: str,
        prompt: str,
        multimodal_refs: list[MultimodalAttachment] | None = None,
        max_output_tokens: int = 4096,
        temperature: float = 0.25,
        mechanical: bool = False,
    ) -> dict[str, Any]:
        await self._check_control_signals(ctx)
        self._check_budget(ctx, step_index)

        effective_effort = (
            self._resolve_mechanical_effort(ctx) if mechanical else ctx.creation_effort
        )
        configured_override = (
            ctx.blueprint.harness_limits.max_output_tokens_per_call
            or self.settings.harness_max_output_tokens
        )
        effective_max_output_tokens = (
            configured_override if configured_override is not None else max_output_tokens
        )

        await self._emit(
            ctx,
            kind=HarnessEventKind.TOOL_CALL,
            step_index=step_index,
            message=f"Invocando LLM de Creación ({widget_id})...",
            provider=ctx.creation_provider.value,
            model_name=ctx.creation_model,
            details={"widget_id": widget_id, "images": len(multimodal_refs or [])},
        )
        req = GenerativeSynthesisRequest(
            site_id=ctx.blueprint.site_id,
            widget_id=widget_id,
            plane=InferencePlane.CONTROL_PLANE,
            connection_id=ctx.creation_conn.connection_id if ctx.creation_conn else ctx.blueprint.creation_connection_id,
            provider=ctx.creation_provider,
            model_name=ctx.creation_model,
            model_tier=ModelTier.HIGH,
            reasoning_effort=effective_effort,
            use_vertex_ai=(ctx.creation_provider == GenerativeProvider.VERTEX_AI),
            system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                system_instruction
            ),
            prompt=prompt,
            multimodal_refs=list(multimodal_refs or []),
            temperature=temperature,
            max_output_tokens=effective_max_output_tokens,
            fallback_providers=[],
            use_cache=False,
        )
        remaining_budget = max(
            0.0,
            ctx.blueprint.harness_limits.max_duration_seconds
            - self._total_elapsed_seconds(ctx),
        )

        async def _on_stream_progress(update: StreamProgressUpdate) -> None:
            await self._check_control_signals(ctx)
            self._check_budget(ctx, step_index)
            phase_label = {
                "waiting": "Esperando primer token del modelo...",
                "thinking": "Razonando...",
                "generating": "Generando respuesta estructurada...",
                "retrying": "Reintentando conexión...",
            }.get(update.phase, "Generando...")
            await self._emit(
                ctx,
                kind=HarnessEventKind.HEARTBEAT,
                step_index=step_index,
                message=update.message or phase_label,
                provider=ctx.creation_provider.value,
                model_name=ctx.creation_model,
                details={
                    "live_stream": True,
                    "widget_id": widget_id,
                    "phase": update.phase,
                    "stream_output_tokens": update.output_tokens_estimate,
                    "stream_thinking_tokens": update.thinking_tokens_estimate,
                    "tokens_per_sec": round(update.tokens_per_second, 1),
                    "elapsed_s": round(update.elapsed_seconds, 1),
                },
                persist_event=False,
            )

        async def _on_repair_attempt(attempt: int, err_text: str) -> None:
            await self._emit(
                ctx,
                kind=HarnessEventKind.REPAIR_ATTEMPT,
                step_index=step_index,
                message=f"Reparando formato JSON devuelto por {widget_id} (intento {attempt}): {err_text[:180]}",
                provider=ctx.creation_provider.value,
                model_name=ctx.creation_model,
                details={"widget_id": widget_id, "attempt": attempt},
            )

        parsed, resp = await ControlPlaneStructuredHarness.invoke_json_with_repair(
            self.gateway,
            req,
            max_repair_attempts=ctx.blueprint.harness_limits.max_repair_attempts,
            on_stream_progress=_on_stream_progress,
            on_repair_attempt=_on_repair_attempt,
            remaining_budget_seconds=remaining_budget,
        )
        ctx.run = ctx.run.model_copy(
            update={
                "total_input_tokens": ctx.run.total_input_tokens + resp.input_tokens,
                "total_output_tokens": ctx.run.total_output_tokens + resp.output_tokens,
                "updated_at": datetime.now(UTC),
            }
        )
        is_truncated = self._is_truncated_response(
            resp.finish_reason, resp.output_tokens, effective_max_output_tokens
        )
        await self._emit(
            ctx,
            kind=HarnessEventKind.TOOL_RESULT,
            step_index=step_index,
            message=f"Respuesta estructurada recibida de {widget_id}.",
            provider=resp.provider_used.value,
            model_name=resp.model_used,
            input_tokens=resp.input_tokens,
            output_tokens=resp.output_tokens,
            latency_ms=resp.latency_ms,
            details={
                "widget_id": widget_id,
                "finish_reason": resp.finish_reason,
                "truncated": is_truncated,
            },
        )
        if is_truncated:
            await self._emit(
                ctx,
                kind=HarnessEventKind.WARNING,
                step_index=step_index,
                message=(
                    f"Salida de {widget_id} truncada por límite de tokens "
                    f"(finish_reason={resp.finish_reason or 'length'}, "
                    f"{resp.output_tokens}/{effective_max_output_tokens} tok)."
                ),
                provider=resp.provider_used.value,
                model_name=resp.model_used,
                details={
                    "widget_id": widget_id,
                    "finish_reason": resp.finish_reason,
                    "output_tokens": resp.output_tokens,
                    "max_output_tokens": effective_max_output_tokens,
                },
            )
        self._check_budget(ctx, step_index)
        return parsed

    async def _invoke_creation_text(
        self,
        ctx: _HarnessRunContext,
        *,
        step_index: int,
        widget_id: str,
        system_instruction: str,
        prompt: str,
        multimodal_refs: list[MultimodalAttachment] | None = None,
        max_output_tokens: int = 16384,
        temperature: float = 0.25,
        mechanical: bool = False,
    ) -> str:
        await self._check_control_signals(ctx)
        self._check_budget(ctx, step_index)

        effective_effort = (
            self._resolve_mechanical_effort(ctx) if mechanical else ctx.creation_effort
        )
        configured_override = (
            ctx.blueprint.harness_limits.max_output_tokens_per_call
            or self.settings.harness_max_output_tokens
        )
        effective_max_output_tokens = (
            configured_override if configured_override is not None else max_output_tokens
        )

        await self._emit(
            ctx,
            kind=HarnessEventKind.TOOL_CALL,
            step_index=step_index,
            message=f"Invocando LLM de Creación ({widget_id})...",
            provider=ctx.creation_provider.value,
            model_name=ctx.creation_model,
            details={"widget_id": widget_id, "images": len(multimodal_refs or [])},
        )
        req = GenerativeSynthesisRequest(
            site_id=ctx.blueprint.site_id,
            widget_id=widget_id,
            plane=InferencePlane.CONTROL_PLANE,
            connection_id=(
                ctx.creation_conn.connection_id
                if ctx.creation_conn
                else ctx.blueprint.creation_connection_id
            ),
            provider=ctx.creation_provider,
            model_name=ctx.creation_model,
            model_tier=ModelTier.HIGH,
            reasoning_effort=effective_effort,
            use_vertex_ai=(ctx.creation_provider == GenerativeProvider.VERTEX_AI),
            system_instruction=system_instruction,
            prompt=prompt,
            multimodal_refs=list(multimodal_refs or []),
            temperature=temperature,
            max_output_tokens=effective_max_output_tokens,
            fallback_providers=[],
            use_cache=False,
        )

        async def _on_stream_progress(update: StreamProgressUpdate) -> None:
            await self._check_control_signals(ctx)
            self._check_budget(ctx, step_index)
            phase_label = {
                "waiting": "Esperando primer token del modelo...",
                "thinking": "Razonando...",
                "generating": "Generando HTML/CSS delimitado...",
                "retrying": "Reintentando conexión...",
            }.get(update.phase, "Generando...")
            await self._emit(
                ctx,
                kind=HarnessEventKind.HEARTBEAT,
                step_index=step_index,
                message=update.message or phase_label,
                provider=ctx.creation_provider.value,
                model_name=ctx.creation_model,
                details={
                    "live_stream": True,
                    "widget_id": widget_id,
                    "phase": update.phase,
                    "stream_output_tokens": update.output_tokens_estimate,
                    "stream_thinking_tokens": update.thinking_tokens_estimate,
                    "tokens_per_sec": round(update.tokens_per_second, 1),
                    "elapsed_s": round(update.elapsed_seconds, 1),
                },
                persist_event=False,
            )

        resp = await ControlPlaneStructuredHarness._synthesize_compat(
            self.gateway, req, _on_stream_progress
        )
        ctx.run = ctx.run.model_copy(
            update={
                "total_input_tokens": ctx.run.total_input_tokens + resp.input_tokens,
                "total_output_tokens": ctx.run.total_output_tokens + resp.output_tokens,
                "updated_at": datetime.now(UTC),
            }
        )
        is_truncated = self._is_truncated_response(
            resp.finish_reason, resp.output_tokens, effective_max_output_tokens
        )
        await self._emit(
            ctx,
            kind=HarnessEventKind.TOOL_RESULT,
            step_index=step_index,
            message=f"Layout recibido de {widget_id}.",
            provider=resp.provider_used.value,
            model_name=resp.model_used,
            input_tokens=resp.input_tokens,
            output_tokens=resp.output_tokens,
            latency_ms=resp.latency_ms,
            details={
                "widget_id": widget_id,
                "finish_reason": resp.finish_reason,
                "truncated": is_truncated,
            },
        )
        if is_truncated:
            await self._emit(
                ctx,
                kind=HarnessEventKind.WARNING,
                step_index=step_index,
                message=(
                    f"Salida de {widget_id} truncada por límite de tokens "
                    f"(finish_reason={resp.finish_reason or 'length'}, "
                    f"{resp.output_tokens}/{effective_max_output_tokens} tok)."
                ),
                provider=resp.provider_used.value,
                model_name=resp.model_used,
                details={
                    "widget_id": widget_id,
                    "finish_reason": resp.finish_reason,
                    "output_tokens": resp.output_tokens,
                    "max_output_tokens": effective_max_output_tokens,
                },
            )
        self._check_budget(ctx, step_index)
        return resp.output_text

    async def execute_stream(
        self,
        body: HarnessExecuteRequest,
        *,
        is_disconnected: Callable[[], Awaitable[bool]] | None = None,
    ) -> AsyncGenerator[str, None]:
        """Execute (or resume) the bounded 7-step harness and yield real-time SSE frames."""
        start_step = 1
        checkpoint: dict[str, Any] = {}
        prior_input_tokens = 0
        prior_output_tokens = 0
        prior_elapsed_seconds = 0.0
        run_id = f"run-{uuid.uuid4().hex[:12]}"

        try:
            if body.resume_from_run_id:
                prior = await self.site_service.get_run_record(body.resume_from_run_id)
                checkpoint = copy.deepcopy(prior.checkpoint_state)
                start_step = (
                    body.resume_from_step
                    if body.resume_from_step is not None
                    else (prior.resumable_from_step or (prior.last_completed_step + 1))
                )
                start_step = max(1, min(_TOTAL_STEPS, start_step))
                prior_input_tokens = prior.total_input_tokens
                prior_output_tokens = prior.total_output_tokens
                try:
                    prior_elapsed_seconds = max(
                        0.0, float(checkpoint.get("_meta_elapsed_seconds", 0.0) or 0.0)
                    )
                except (TypeError, ValueError):
                    prior_elapsed_seconds = 0.0

            prior_bp = self.site_service.registry.blueprints.get(body.blueprint.site_id) or (
                self.site_service.registry.plans.get(body.blueprint.blueprint_id)
            )
            bp = await self.site_service.save_draft(
                body.blueprint.model_copy(
                    update={
                        "last_run_id": run_id,
                        "last_run_status": HarnessRunStatus.RUNNING,
                        "last_run_error": None,
                    }
                )
            )
            effective_total = min(_TOTAL_STEPS, bp.harness_limits.max_steps)
            run_record = HarnessRunRecord(
                run_id=run_id,
                blueprint_id=bp.blueprint_id,
                site_id=bp.site_id,
                status=HarnessRunStatus.RUNNING,
                current_step=start_step,
                total_steps_estimate=effective_total,
                last_completed_step=max(0, start_step - 1),
                resumable_from_step=start_step,
                total_input_tokens=prior_input_tokens,
                total_output_tokens=prior_output_tokens,
                checkpoint_state=checkpoint,
                started_at=datetime.now(UTC),
                updated_at=datetime.now(UTC),
            )
            await self.site_service.save_run_record(run_record)

            if (
                bp.site_id not in self.site_service.registry.specs
                and self.site_service.firestore.is_remote_enabled()
            ):
                await self.site_service._hydrate_site_from_firestore(bp.site_id)

            existing_spec = self.site_service.registry.specs.get(bp.site_id)
            if body.iteration_mode == HarnessRunMode.REGENERATE:
                is_iteration = False
            elif body.iteration_mode == HarnessRunMode.ITERATE:
                is_iteration = existing_spec is not None and bool(existing_spec.pages)
            else:
                is_iteration = existing_spec is not None and bool(existing_spec.pages)

            ctx = _HarnessRunContext(
                run=run_record,
                blueprint=bp,
                request=body,
                started_mono=time.monotonic(),
                queue=asyncio.Queue(),
                prior_elapsed_seconds=prior_elapsed_seconds,
                is_disconnected=is_disconnected,
                is_iteration=is_iteration,
                existing_spec=existing_spec,
                prior_blueprint=prior_bp,
                iteration_instructions=(body.iteration_instructions or bp.iteration_instructions or "").strip(),
                ephemeral_reference_images=list(body.ephemeral_reference_images[:4]),
            )
            ctx.special_sections = (
                list(bp.special_sections)
                if bp.special_sections
                else _convert_legacy_sections(bp)
            )
            if checkpoint:
                self._hydrate_context_from_checkpoint(ctx, checkpoint)
        except Exception as exc:
            logger.exception(
                "Harness execute_stream failed before pipeline start for site '%s': %s",
                body.blueprint.site_id,
                exc,
            )
            err_msg = str(exc) or type(exc).__name__
            err_event = HarnessTraceEvent(
                event_id=f"evt-{run_id}-1",
                run_id=run_id,
                seq=1,
                kind=HarnessEventKind.ERROR,
                step_index=start_step,
                step_name=_STEP_NAMES.get(start_step, "validate_and_save_draft"),
                message=err_msg,
                details={
                    "run_id": run_id,
                    "blueprint_id": body.blueprint.blueprint_id,
                    "site_id": body.blueprint.site_id,
                    "resumable_from_step": start_step,
                    "error_code": (
                        exc.error_code
                        if isinstance(exc, DomainError)
                        else "harness_init_failed"
                    ),
                },
                timestamp=datetime.now(UTC),
            )
            yield self._format_sse(err_event)
            return

        worker_task = asyncio.create_task(self._execute_pipeline(ctx, start_step))
        try:
            while True:
                if worker_task.done() and ctx.queue.empty():
                    break
                try:
                    item = await asyncio.wait_for(
                        ctx.queue.get(),
                        timeout=self.heartbeat_interval_seconds,
                    )
                except TimeoutError:
                    if is_disconnected is not None and await is_disconnected():
                        worker_task.cancel()
                        break
                    if (
                        run_id in self._cancelled_runs
                        or await self._is_remotely_cancelled(run_id)
                    ):
                        self._cancelled_runs.add(run_id)
                        worker_task.cancel()
                        break
                    async with ctx.emit_lock:
                        ctx.seq_counter += 1
                        item = HarnessTraceEvent(
                            event_id=f"evt-{ctx.run.run_id}-{ctx.seq_counter}",
                            run_id=ctx.run.run_id,
                            seq=ctx.seq_counter,
                            kind=HarnessEventKind.HEARTBEAT,
                            step_index=ctx.run.current_step,
                            step_name=_STEP_NAMES.get(ctx.run.current_step, "harness"),
                            message="Conexión SSE activa esperando respuesta del modelo...",
                            details={
                                "keepalive": True,
                                "elapsed_s": round(time.monotonic() - ctx.started_mono, 1),
                            },
                            timestamp=datetime.now(UTC),
                        )
                if item is None:
                    break
                yield self._format_sse(item)
        finally:
            if not worker_task.done():
                worker_task.cancel()
            with contextlib.suppress(asyncio.CancelledError, Exception):
                await worker_task
            self._cancelled_runs.discard(run_id)

    async def _mark_interrupted(self, ctx: _HarnessRunContext) -> None:
        resume_step = max(1, min(_TOTAL_STEPS, ctx.run.last_completed_step + 1))
        ctx.run = ctx.run.model_copy(
            update={
                "status": HarnessRunStatus.INTERRUPTED,
                "resumable_from_step": resume_step,
                "error_message": f"Conexión SSE interrumpida; reanudable desde el paso {resume_step}.",
                "updated_at": datetime.now(UTC),
                "finished_at": datetime.now(UTC),
            }
        )
        await self.site_service.save_run_record(ctx.run)
        await self.site_service.save_draft(
            ctx.blueprint.model_copy(
                update={
                    "last_run_id": ctx.run.run_id,
                    "last_run_status": HarnessRunStatus.INTERRUPTED,
                    "last_run_error": ctx.run.error_message,
                }
            )
        )

    async def _execute_pipeline(self, ctx: _HarnessRunContext, start_step: int) -> None:
        try:
            await self._emit(
                ctx,
                kind=HarnessEventKind.RUN_STARTED,
                step_index=start_step,
                message=(
                    f"Reanudando harness desde paso {start_step}/{_TOTAL_STEPS}."
                    if ctx.request.resume_from_run_id
                    else f"Iniciando harness agéntico para '{ctx.blueprint.site_id}' ({ctx.blueprint.site_title})."
                ),
                details={
                    "run_id": ctx.run.run_id,
                    "blueprint_id": ctx.blueprint.blueprint_id,
                    "site_id": ctx.blueprint.site_id,
                    "start_step": start_step,
                },
            )

            if self.vault_service is not None:
                await self.vault_service.ensure_hydrated()

            if ctx.blueprint.site_id not in self.site_service.registry.specs and self.site_service.firestore.is_remote_enabled():
                await self.site_service._hydrate_site_from_firestore(ctx.blueprint.site_id)

            if start_step > 1:
                self._resolve_connections(ctx)

            step_handlers: list[tuple[int, str, Callable[[_HarnessRunContext], Awaitable[None]]]] = [
                (1, "Validando prerrequisitos y asegurando borrador...", self._step_1_validate_and_save_draft),
                (2, "Ingiriendo fuentes de referencia y analizando contexto...", self._step_2_ingest_and_analyze),
                (3, "Diseñando estructura híbrida HTML/CSS + slots especiales...", self._step_3_design_layout_and_blocks),
                (4, "Poblando catálogos multimedia y manuales...", self._step_4_populate_catalogs),
                (5, "Compilando evaluadores System 1 y pesos de score global...", self._step_5_compile_evaluators),
                (6, "Indexando secciones RAG aisladas y fuentes sincronizables...", self._step_6_index_rag_sections),
                (7, "Validando, publicando SiteSpec y guardando versión...", self._step_7_publish_and_version),
            ]

            for step_idx, label, handler in step_handlers:
                await self._check_control_signals(ctx)
                if step_idx < start_step:
                    continue
                self._check_budget(ctx, step_idx)
                ctx.run = ctx.run.model_copy(
                    update={"current_step": step_idx, "updated_at": datetime.now(UTC)}
                )
                await self._emit(
                    ctx,
                    kind=HarnessEventKind.STEP_STARTED,
                    step_index=step_idx,
                    message=label,
                )
                await handler(ctx)
                await self._save_step_checkpoint(ctx, step_idx)

                effective_total = min(_TOTAL_STEPS, ctx.blueprint.harness_limits.max_steps)
                if step_idx < effective_total:
                    slice_elapsed = self._slice_elapsed_seconds(ctx)
                    slice_limit = ctx.blueprint.harness_limits.stream_slice_max_seconds
                    remaining_total = (
                        ctx.blueprint.harness_limits.max_duration_seconds
                        - self._total_elapsed_seconds(ctx)
                    )
                    if slice_elapsed >= slice_limit and remaining_total > 15.0:
                        next_step = min(_TOTAL_STEPS, step_idx + 1)
                        now = datetime.now(UTC)
                        ctx.run = ctx.run.model_copy(
                            update={
                                "status": HarnessRunStatus.INTERRUPTED,
                                "resumable_from_step": next_step,
                                "error_message": None,
                                "updated_at": now,
                                "finished_at": now,
                            }
                        )
                        await self.site_service.save_run_record(ctx.run)
                        await self.site_service.save_draft(
                            ctx.blueprint.model_copy(
                                update={
                                    "last_run_id": ctx.run.run_id,
                                    "last_run_status": HarnessRunStatus.INTERRUPTED,
                                    "last_run_error": None,
                                }
                            )
                        )
                        await self._emit(
                            ctx,
                            kind=HarnessEventKind.HANDOFF,
                            step_index=step_idx,
                            message=(
                                f"Tramo SSE completado ({int(slice_elapsed)}s / {slice_limit}s); "
                                f"reanudando automáticamente desde paso {next_step}/{effective_total}."
                            ),
                            details={
                                "resume_from_run_id": ctx.run.run_id,
                                "resume_from_step": next_step,
                                "slice_elapsed_seconds": round(slice_elapsed, 1),
                                "total_elapsed_seconds": round(
                                    self._total_elapsed_seconds(ctx), 1
                                ),
                                "auto_resume": True,
                            },
                        )
                        return

        except _HarnessCancelled as exc:
            ctx.run = ctx.run.model_copy(
                update={
                    "status": HarnessRunStatus.CANCELLED,
                    "error_message": str(exc),
                    "resumable_from_step": max(1, ctx.run.last_completed_step + 1),
                    "updated_at": datetime.now(UTC),
                    "finished_at": datetime.now(UTC),
                }
            )
            await self.site_service.save_run_record(ctx.run)
            await self.site_service.save_draft(
                ctx.blueprint.model_copy(
                    update={
                        "last_run_id": ctx.run.run_id,
                        "last_run_status": HarnessRunStatus.CANCELLED,
                        "last_run_error": ctx.run.error_message,
                    }
                )
            )
            await self._emit(
                ctx,
                kind=HarnessEventKind.WARNING,
                step_index=ctx.run.current_step,
                message=str(exc),
                details={"status": HarnessRunStatus.CANCELLED.value},
            )
        except _HarnessInterrupted:
            await self._mark_interrupted(ctx)
        except asyncio.CancelledError:
            if (
                ctx.run.run_id in self._cancelled_runs
                or await self._is_remotely_cancelled(ctx.run.run_id)
            ):
                ctx.run = ctx.run.model_copy(
                    update={
                        "status": HarnessRunStatus.CANCELLED,
                        "error_message": "Ejecución cancelada por el usuario.",
                        "resumable_from_step": max(1, ctx.run.last_completed_step + 1),
                        "updated_at": datetime.now(UTC),
                        "finished_at": datetime.now(UTC),
                    }
                )
                await self.site_service.save_run_record(
                    ctx.run,
                    update_mask=[
                        "status",
                        "error_message",
                        "resumable_from_step",
                        "updated_at",
                        "finished_at",
                        "expire_at",
                    ],
                )
            else:
                await self._mark_interrupted(ctx)
        except Exception as exc:
            logger.exception(
                "Harness run %s failed at step %s: %s",
                ctx.run.run_id,
                ctx.run.current_step,
                exc,
            )
            err_msg = str(exc) or type(exc).__name__
            resume_step = max(1, ctx.run.last_completed_step + 1)
            ctx.run = ctx.run.model_copy(
                update={
                    "status": HarnessRunStatus.FAILED,
                    "error_message": err_msg,
                    "resumable_from_step": resume_step,
                    "updated_at": datetime.now(UTC),
                    "finished_at": datetime.now(UTC),
                }
            )
            await self._emit(
                ctx,
                kind=HarnessEventKind.ERROR,
                step_index=ctx.run.current_step,
                message=err_msg,
                details={
                    "run_id": ctx.run.run_id,
                    "blueprint_id": ctx.blueprint.blueprint_id,
                    "resumable_from_step": resume_step,
                    "error_code": exc.error_code if isinstance(exc, DomainError) else "harness_failed",
                },
            )
            await self.site_service.save_run_record(ctx.run)
            await self.site_service.save_draft(
                ctx.blueprint.model_copy(
                    update={
                        "last_run_id": ctx.run.run_id,
                        "last_run_status": HarnessRunStatus.FAILED,
                        "last_run_error": err_msg,
                    }
                )
            )
            if self.telegram is not None:
                await self.telegram.notify_harness_failed(
                    site_id=ctx.blueprint.site_id,
                    run_id=ctx.run.run_id,
                    step_name=_STEP_NAMES.get(ctx.run.current_step, "unknown"),
                    error_message=err_msg,
                )
        finally:
            await ctx.queue.put(None)

    async def _save_step_checkpoint(self, ctx: _HarnessRunContext, step_idx: int) -> None:
        cp = dict(ctx.run.checkpoint_state)
        cp["_meta_elapsed_seconds"] = round(self._total_elapsed_seconds(ctx), 2)
        if step_idx == 1:
            cp["step_1"] = {"validated": True}
        elif step_idx == 2:
            if self.site_service.firestore.is_remote_enabled():
                # Keep _admin_runs/{run_id} well under Firestore's 1 MiB limit:
                # full extracted_sources stay in RAM for the active run, while
                # remote checkpoints retain lightweight fingerprint metadata only.
                checkpoint_sources: dict[str, dict[str, Any]] = {
                    sid: {
                        "source_id": str(res_dict.get("source_id") or sid),
                        "content_sha256": str(res_dict.get("content_sha256") or ""),
                        "etag": res_dict.get("etag"),
                        "last_modified": res_dict.get("last_modified"),
                    }
                    for sid, res_dict in ctx.extracted_sources.items()
                    if isinstance(res_dict, dict)
                }
            else:
                checkpoint_sources = ctx.extracted_sources
            cp["step_2"] = {
                "extracted_sources": checkpoint_sources,
                "general_context_text": ctx.general_context_text[:10000],
                "general_multimodal": [m.model_dump(mode="json") for m in ctx.general_multimodal],
                "web_media_manifest": ctx.web_media_manifest,
                "analysis_summary": ctx.analysis_summary,
            }
        elif step_idx == 3:
            cp["step_3"] = {
                "planned_blocks": ctx.planned_blocks,
                "i18n_copy": ctx.i18n_copy,
                "site_description": ctx.site_description,
                "section_titles_i18n": ctx.section_titles_i18n,
            }
        elif step_idx == 4:
            cp["step_4"] = {
                "collections": [c.model_dump(mode="json") for c in ctx.collections],
                "catalog_docs_by_collection": ctx.catalog_docs_by_collection,
                "media_catalogue": [m.model_dump(mode="json") for m in ctx.media_catalogue],
                "section_titles_i18n": ctx.section_titles_i18n,
            }
        elif step_idx == 5:
            cp["step_5"] = {
                "evaluator_questions_by_section": {
                    k: [q.model_dump(mode="json") for q in v]
                    for k, v in ctx.evaluator_questions_by_section.items()
                },
                "evaluator_summary_by_section": ctx.evaluator_summary_by_section,
                "evaluator_images_by_section": {
                    k: [m.model_dump(mode="json") for m in v]
                    for k, v in ctx.evaluator_images_by_section.items()
                },
            }
        elif step_idx == 6:
            remote_persisted = self.site_service.firestore.is_remote_enabled() and bool(
                ctx.rag_chunks
            )
            ctx.rag_chunks_persisted_remotely = remote_persisted
            cp["step_6"] = {
                "rag_indexes": [r.model_dump(mode="json") for r in ctx.rag_indexes],
                "rag_chunks": [] if remote_persisted else ctx.rag_chunks,
                "rag_chunks_persisted": remote_persisted,
                "rag_chunk_count": len(ctx.rag_chunks),
                "rag_images_by_section": {
                    k: [m.model_dump(mode="json") for m in v]
                    for k, v in ctx.rag_images_by_section.items()
                },
            }

        ctx.run = ctx.run.model_copy(
            update={
                "last_completed_step": step_idx,
                "resumable_from_step": min(_TOTAL_STEPS, step_idx + 1),
                "checkpoint_state": cp,
                "updated_at": datetime.now(UTC),
            }
        )
        await self.site_service.save_run_record(ctx.run)
        if step_idx < _TOTAL_STEPS:
            await self._emit(
                ctx,
                kind=HarnessEventKind.CHECKPOINT_SAVED,
                step_index=step_idx,
                message=f"Checkpoint paso {step_idx} guardado ({_STEP_NAMES[step_idx]}).",
                details={"last_completed_step": step_idx},
            )

    def _hydrate_context_from_checkpoint(
        self, ctx: _HarnessRunContext, cp: dict[str, Any]
    ) -> None:
        s2 = cp.get("step_2")
        if isinstance(s2, dict):
            ctx.extracted_sources = dict(s2.get("extracted_sources") or {})
            ctx.general_context_text = str(s2.get("general_context_text") or "")
            ctx.general_multimodal = [
                MultimodalAttachment.model_validate(m)
                for m in (s2.get("general_multimodal") or [])
            ]
            ctx.web_media_manifest = list(s2.get("web_media_manifest") or [])
            ctx.analysis_summary = dict(s2.get("analysis_summary") or {})

        s3 = cp.get("step_3")
        if isinstance(s3, dict):
            ctx.planned_blocks = list(s3.get("planned_blocks") or [])
            ctx.i18n_copy = dict(s3.get("i18n_copy") or {})
            ctx.site_description = str(s3.get("site_description") or "")
            raw_sec_titles = s3.get("section_titles_i18n")
            if isinstance(raw_sec_titles, dict):
                ctx.section_titles_i18n = {
                    str(k): {str(lk): str(lv) for lk, lv in v.items()}
                    for k, v in raw_sec_titles.items()
                    if isinstance(v, dict)
                }

        s4 = cp.get("step_4")
        if isinstance(s4, dict):
            ctx.collections = [
                FirestoreCollectionSchema.model_validate(c)
                for c in (s4.get("collections") or [])
            ]
            ctx.catalog_docs_by_collection = {
                str(k): list(v)
                for k, v in (s4.get("catalog_docs_by_collection") or {}).items()
            }
            ctx.media_catalogue = [
                MediaAssetRef.model_validate(m)
                for m in (s4.get("media_catalogue") or [])
            ]
            raw_s4_titles = s4.get("section_titles_i18n")
            if isinstance(raw_s4_titles, dict):
                for k, v in raw_s4_titles.items():
                    if isinstance(v, dict):
                        ctx.section_titles_i18n.setdefault(str(k), {}).update(
                            {str(lk): str(lv) for lk, lv in v.items()}
                        )

        s5 = cp.get("step_5")
        if isinstance(s5, dict):
            ctx.evaluator_questions_by_section = {
                str(k): [DecisionQuestionSpec.model_validate(q) for q in v]
                for k, v in (s5.get("evaluator_questions_by_section") or {}).items()
            }
            ctx.evaluator_summary_by_section = {
                str(k): str(v)
                for k, v in (s5.get("evaluator_summary_by_section") or {}).items()
            }
            ctx.evaluator_images_by_section = {
                str(k): [MultimodalAttachment.model_validate(m) for m in v]
                for k, v in (s5.get("evaluator_images_by_section") or {}).items()
            }

        s6 = cp.get("step_6")
        if isinstance(s6, dict):
            ctx.rag_indexes = [
                RagIndexConfig.model_validate(r) for r in (s6.get("rag_indexes") or [])
            ]
            ctx.rag_chunks = list(s6.get("rag_chunks") or [])
            ctx.rag_chunks_persisted_remotely = bool(s6.get("rag_chunks_persisted", False))
            ctx.rag_images_by_section = {
                str(k): [MultimodalAttachment.model_validate(m) for m in v]
                for k, v in (s6.get("rag_images_by_section") or {}).items()
            }

    def _resolve_connections(
        self, ctx: _HarnessRunContext
    ) -> tuple[bool, list[str], bool, list[str], bool, list[str]]:
        bp = ctx.blueprint
        creation_conn = self._resolve_optional_connection(
            bp.creation_connection_id, ConnectionRole.CREATION
        )
        if creation_conn is not None:
            ctx.creation_conn = creation_conn
            ctx.creation_provider = GenerativeProvider(creation_conn.provider)
            ctx.creation_model = creation_conn.model_name
            ctx.creation_effort = creation_conn.reasoning_effort
            creation_ok, creation_miss = check_connection_ready(
                creation_conn.provider,
                endpoint_url=creation_conn.endpoint_url,
                model_name=ctx.creation_model,
                api_key=creation_conn.api_key,
                cloudflare_account_id=creation_conn.cloudflare_account_id,
                gcp_project_id=creation_conn.gcp_project_id,
                settings=self.settings,
            )
        else:
            ctx.creation_provider = self.settings.creation_default_provider
            ctx.creation_model = (
                self.settings.creation_default_model.strip()
                or self.gateway.generative_gateway.default_model_for(
                    ctx.creation_provider, InferencePlane.CONTROL_PLANE, ModelTier.HIGH
                )
            )
            ctx.creation_effort = self.settings.creation_default_effort
            creation_ok, creation_miss = check_generative_provider_ready(
                self.settings, ctx.creation_provider, vault_service=self.vault_service
            )
            if not ctx.creation_model.strip():
                creation_ok = False
                if "MODEL_NAME" not in creation_miss:
                    creation_miss.append("MODEL_NAME")
        ctx.creation_effort = clamp_reasoning_effort(
            ctx.creation_model,
            ctx.creation_effort,
            model_tier=ModelTier.HIGH,
            provider=ctx.creation_provider.value,
        )

        web_conn = self._resolve_optional_connection(bp.web_connection_id, ConnectionRole.WEB)
        if web_conn is not None:
            ctx.web_conn = web_conn
            ctx.web_provider = GenerativeProvider(web_conn.provider)
            ctx.web_model = web_conn.model_name
            ctx.web_effort = web_conn.reasoning_effort
            web_ok, web_miss = check_connection_ready(
                web_conn.provider,
                endpoint_url=web_conn.endpoint_url,
                model_name=ctx.web_model,
                api_key=web_conn.api_key,
                cloudflare_account_id=web_conn.cloudflare_account_id,
                gcp_project_id=web_conn.gcp_project_id,
                settings=self.settings,
            )
        else:
            ctx.web_provider = self.settings.rag_default_provider
            ctx.web_model = (
                self.settings.rag_default_model.strip()
                or self.gateway.generative_gateway.default_model_for(
                    ctx.web_provider, InferencePlane.DATA_PLANE, ModelTier.LOW
                )
            )
            ctx.web_effort = self.settings.rag_default_effort
            web_ok, web_miss = check_generative_provider_ready(
                self.settings, ctx.web_provider, vault_service=self.vault_service
            )
            if not ctx.web_model.strip():
                web_ok = False
                if "MODEL_NAME" not in web_miss:
                    web_miss.append("MODEL_NAME")

        dec_conn = self._resolve_optional_connection(
            bp.decision_connection_id, ConnectionRole.DECISION
        )
        if dec_conn is not None:
            ctx.decision_conn = dec_conn
            ctx.decision_provider = DecisionProvider(dec_conn.provider)
            ctx.decision_model = dec_conn.model_name
            dec_ok, dec_miss = check_connection_ready(
                dec_conn.provider,
                endpoint_url=dec_conn.endpoint_url,
                model_name=ctx.decision_model,
                api_key=dec_conn.api_key,
                cloudflare_account_id=dec_conn.cloudflare_account_id,
                gcp_project_id=dec_conn.gcp_project_id,
                settings=self.settings,
            )
        else:
            ctx.decision_provider = self.settings.decision_default_provider
            ctx.decision_model = (
                self.settings.decision_default_model.strip()
                or self.gateway.decision_gateway.default_model_for(ctx.decision_provider)
            )
            dec_ok, dec_miss = check_decision_provider_ready(
                self.settings, ctx.decision_provider, vault_service=self.vault_service
            )

        return creation_ok, creation_miss, web_ok, web_miss, dec_ok, dec_miss

    async def _step_1_validate_and_save_draft(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        errors: list[str] = []
        missing: list[str] = []

        creation_ok, creation_miss, web_ok, web_miss, dec_ok, dec_miss = (
            self._resolve_connections(ctx)
        )
        if not creation_ok:
            missing.extend(creation_miss)
            errors.append(
                f"Motor de Creación ({ctx.creation_provider.value}) no configurado: faltan {', '.join(creation_miss)}."
            )

        if (
            bp.deployment_target == DeploymentTarget.HYBRID_LOAD_BALANCED
            and not bp.subdomain
        ):
            missing.append("SUBDOMAIN")
            errors.append(
                f"Se requiere un subdominio válido para la topología {bp.deployment_target.value}."
            )

        needs_rag = any(s.kind == SpecialSectionKind.RAG for s in ctx.special_sections)
        needs_decision = any(
            s.kind == SpecialSectionKind.EVALUATOR
            or (
                s.kind == SpecialSectionKind.RAG
                and s.rag_config is not None
                and s.rag_config.guardrail_system1_enabled
            )
            for s in ctx.special_sections
        )

        if needs_rag and not web_ok:
            missing.extend(web_miss)
            errors.append(
                f"Motor de Webs ({ctx.web_provider.value}) no configurado: faltan {', '.join(web_miss)}."
            )

        if needs_decision and not dec_ok:
            missing.extend(dec_miss)
            errors.append(
                f"Motor de Decisiones ({ctx.decision_provider.value}) no configurado: faltan {', '.join(dec_miss)}."
            )

        if errors:
            raise DomainError(
                " ".join(errors),
                status_code=422,
                error_code="missing_prerequisites",
                details={"missing": list(dict.fromkeys(missing)), "errors": errors},
            )

        mode_label = (
            f"Iteración sobre v{ctx.existing_spec.version}"
            if ctx.is_iteration and ctx.existing_spec is not None
            else (
                "Regeneración desde cero"
                if ctx.request.iteration_mode == HarnessRunMode.REGENERATE
                else "Nueva web"
            )
        )
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=1,
            message=(
                f"Motores listos ({mode_label}) — Creación: {ctx.creation_provider.value}/{ctx.creation_model}; "
                f"Secciones especiales: {len(ctx.special_sections)}."
            ),
        )

    async def _extract_sources_list(
        self,
        ctx: _HarnessRunContext,
        sources: list[ContextSource],
        *,
        step_index: int,
    ) -> tuple[list[tuple[ContextSource, ExtractedSourceResult]], list[MultimodalAttachment]]:
        extracted: list[tuple[ContextSource, ExtractedSourceResult]] = []
        images: list[MultimodalAttachment] = []
        for src in sources:
            await self._check_control_signals(ctx)
            if _is_image_source(src):
                att = _source_to_attachment(src)
                if att is not None:
                    images.append(att)
                continue
            if _is_video_source(src):
                continue
            if src.source_type == SourceType.MEDIA_ASSET:
                continue
            cached = ctx.extracted_sources.get(src.source_id)
            if isinstance(cached, dict) and cached.get("cleaned_markdown"):
                extracted.append((src, ExtractedSourceResult.model_validate(cached)))
                continue
            try:
                res = await self.site_service.ingestion_service.extract_source(src)
                ctx.extracted_sources[src.source_id] = res.model_dump(mode="json")
                extracted.append((src, res))
            except (DomainError, ProviderExecutionError, ValueError, OSError) as exc:
                await self._emit(
                    ctx,
                    kind=HarnessEventKind.WARNING,
                    step_index=step_index,
                    message=f"Fuente '{src.title or src.source_id}' omitida tras error de ingesta: {exc}",
                )
        return extracted, images

    async def _step_2_ingest_and_analyze(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        general_sources = [*bp.general_reference_sources, *bp.sources]
        extracted_general, gen_images = await self._extract_sources_list(
            ctx, general_sources, step_index=2
        )

        # Build deduplicated manifest of web media & downloadable documents (images, videos, PDFs)
        manifest_by_id: dict[str, dict[str, str]] = {}
        for src in general_sources:
            if not _is_uploaded_web_asset(src) or src.source_id in manifest_by_id:
                continue
            mime = _guess_media_mime(src.uri_or_ref, src.metadata.get("mime_type"))
            kind = "video" if mime.startswith("video/") else ("document" if mime == "application/pdf" else "image")
            manifest_by_id[src.source_id] = {
                "asset_id": src.source_id,
                "title": (src.title or src.source_id)[:140],
                "mime_type": mime,
                "kind": kind,
                "proxy_url": f"/api/sites/{bp.site_id}/media/{src.source_id}",
            }
        ctx.web_media_manifest = list(manifest_by_id.values())

        # Also pre-ingest SyncSources URLs so Creation AI inspects real external content!
        sync_snippets: list[str] = []
        for sec in ctx.special_sections:
            if sec.kind != SpecialSectionKind.SYNC_SOURCES or sec.sync_config is None:
                continue
            sync_extracted, _ = await self._extract_sources_list(
                ctx, sec.sync_config.source_urls, step_index=2
            )
            for src, res in sync_extracted:
                sync_snippets.append(
                    f"[SyncSource:{sec.section_id}/{src.title or src.source_id}]\n{res.cleaned_markdown[:2000]}"
                )

        text_parts = [
            f"[{src.title or src.source_id}]\n{res.cleaned_markdown[:2500]}"
            for src, res in extracted_general
            if res.cleaned_markdown.strip()
        ] + sync_snippets
        ctx.general_context_text = "\n\n".join(text_parts)[:10000]
        ctx.general_multimodal = gen_images[:4]

        special_desc = [
            {
                "section_id": s.section_id,
                "kind": s.kind.value,
                "title": s.title,
                "instructions": s.instructions[:300],
            }
            for s in ctx.special_sections
        ]
        iteration_block = ""
        if ctx.is_iteration and ctx.existing_spec is not None:
            iteration_block = (
                "\nITERATION MODE ACTIVE (existing published website):\n"
                f"Current version: v{ctx.existing_spec.version}\n"
                f"Requested changes (iteration_instructions): {ctx.iteration_instructions or 'Refine and update based on current configuration/sources.'}\n"
            )
        ephemeral_note = (
            f"\nEphemeral visual inspiration images attached: {len(ctx.ephemeral_reference_images)} "
            "(USE ONLY as aesthetic/layout inspiration; NEVER reference them as <img> URLs)."
            if ctx.ephemeral_reference_images
            else ""
        )
        prompt = (
            "Analyze the website brief, ingested reference documents, synced external URLs, "
            "web media/documents manifest, and attached images (if any). Return ONLY valid JSON with:\n"
            "{\n"
            '  "site_description": "concise summary <= 240 chars",\n'
            '  "hero_headline_es": "impactful headline ES",\n'
            '  "hero_headline_en": "impactful headline EN",\n'
            '  "hero_subtitle_es": "clear subtitle ES",\n'
            '  "hero_subtitle_en": "clear subtitle EN",\n'
            '  "design_direction": "concrete visual layout notes (bento, split hero, SVG accents, color rhythm)",\n'
            '  "key_facts": ["fact 1", "fact 2"]\n'
            "}\n\n"
            f"site_id={bp.site_id} | site_title={bp.site_title}\n"
            f"locales={[loc.value for loc in bp.supported_locales]} (default={bp.default_locale.value})\n"
            f"general_instructions={bp.general_instructions or bp.site_description}\n"
            f"{iteration_block}"
            f"web_media_and_docs={json.dumps(ctx.web_media_manifest, ensure_ascii=False)}\n"
            f"special_sections={json.dumps(special_desc, ensure_ascii=False)}"
            f"{ephemeral_note}\n"
            "Reference material:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('general_references', ctx.general_context_text[:5000])}"
        )
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=2,
            message=(
                "Analizando cambios para iterar sobre la web actual..."
                if ctx.is_iteration
                else "Sintetizando arquitectura y hechos clave con LLM de Creación..."
            ),
        )
        combined_refs = [*ctx.ephemeral_reference_images, *ctx.general_multimodal][:5]
        parsed = await self._invoke_creation_json(
            ctx,
            step_index=2,
            widget_id="harness-analyze",
            system_instruction=(
                "You are a web architect analyzing project instructions and ingested references. "
                "Output strict JSON only."
            ),
            prompt=prompt,
            multimodal_refs=combined_refs,
            max_output_tokens=4096,
        )
        ctx.analysis_summary = parsed
        ctx.site_description = (
            str(parsed.get("site_description") or bp.site_description or bp.general_instructions or bp.site_title)
            .strip()[:300]
        )
        key_facts_count = len(parsed.get("key_facts")) if isinstance(parsed.get("key_facts"), list) else 0
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=2,
            message=(
                f"Contexto analizado: {len(extracted_general)} fuente(s), {len(ctx.web_media_manifest)} medio(s) web, "
                f"{len(combined_refs)} imagen(es) de referencia y {key_facts_count} hechos clave."
            ),
        )

    def _build_default_free_blocks(self, ctx: _HarnessRunContext) -> tuple[list[dict[str, Any]], dict[str, dict[str, str]]]:
        bp = ctx.blueprint
        analysis = ctx.analysis_summary
        hero_h_es = html.escape(str(analysis.get("hero_headline_es") or bp.site_title))
        hero_h_en = html.escape(str(analysis.get("hero_headline_en") or bp.site_title))
        hero_s_es = html.escape(
            str(analysis.get("hero_subtitle_es") or ctx.site_description or bp.general_instructions or bp.site_title)
        )
        hero_s_en = html.escape(
            str(analysis.get("hero_subtitle_en") or ctx.site_description or bp.general_instructions or bp.site_title)
        )
        hero_block: dict[str, Any] = {
            "block_id": "hero",
            "kind": PageBlockKind.FREE_HTML.value,
            "source_section_id": None,
            "html_i18n": {
                "es": (
                    "<header class=\"awb-hero\">"
                    f"<span class=\"awb-eyebrow\">{html.escape(bp.site_title)}</span>"
                    f"<h1 class=\"awb-title\">{hero_h_es}</h1>"
                    f"<p class=\"awb-subtitle\">{hero_s_es}</p>"
                    "</header>"
                ),
                "en": (
                    "<header class=\"awb-hero\">"
                    f"<span class=\"awb-eyebrow\">{html.escape(bp.site_title)}</span>"
                    f"<h1 class=\"awb-title\">{hero_h_en}</h1>"
                    f"<p class=\"awb-subtitle\">{hero_s_en}</p>"
                    "</header>"
                ),
            },
            "scoped_css": ".awb-hero { padding: 2.5rem 1.75rem; border-radius: var(--awb-radius); }",
        }
        blocks: list[dict[str, Any]] = [hero_block]
        for sec in ctx.special_sections:
            if sec.kind == SpecialSectionKind.SYNC_SOURCES:
                urls = [s.title or s.uri_or_ref for s in (sec.sync_config.source_urls if sec.sync_config else [])]
                joined = html.escape(", ".join(urls) or sec.instructions or sec.title)
                blocks.append(
                    {
                        "block_id": f"sync-{sec.section_id}",
                        "kind": PageBlockKind.FREE_HTML.value,
                        "source_section_id": sec.section_id,
                        "html_i18n": {
                            "es": f"<section class=\"awb-card\"><h2>{html.escape(sec.title)}</h2><p>{joined}</p></section>",
                            "en": f"<section class=\"awb-card\"><h2>{html.escape(sec.title)}</h2><p>{joined}</p></section>",
                        },
                        "scoped_css": "",
                    }
                )
            else:
                blocks.append(
                    {
                        "block_id": f"slot-{sec.section_id}",
                        "kind": PageBlockKind.SPECIAL_SLOT.value,
                        "slot_section_id": sec.section_id,
                    }
                )
        i18n_copy = {
            "es": {
                "site_title": bp.site_title,
                "hero_headline": str(analysis.get("hero_headline_es") or bp.site_title),
                "hero_subtitle": str(analysis.get("hero_subtitle_es") or ctx.site_description),
                "meta_description": str(ctx.site_description or bp.site_title),
            },
            "en": {
                "site_title": bp.site_title,
                "hero_headline": str(analysis.get("hero_headline_en") or bp.site_title),
                "hero_subtitle": str(analysis.get("hero_subtitle_en") or ctx.site_description),
                "meta_description": str(ctx.site_description or bp.site_title),
            },
        }
        return blocks, i18n_copy

    def _normalize_and_sanitize_blocks(
        self,
        ctx: _HarnessRunContext,
        raw_blocks: Any,
        *,
        fallback_blocks: list[dict[str, Any]],
    ) -> tuple[list[dict[str, Any]], list[str]]:
        locales = [loc.value for loc in ctx.blueprint.supported_locales]
        default_loc = ctx.blueprint.default_locale.value
        slot_targets = {
            s.section_id
            for s in ctx.special_sections
            if s.kind != SpecialSectionKind.SYNC_SOURCES
        }
        sync_targets = {
            s.section_id
            for s in ctx.special_sections
            if s.kind == SpecialSectionKind.SYNC_SOURCES
        }

        normalized: list[dict[str, Any]] = []
        seen_ids: set[str] = set()
        seen_slots: set[str] = set()
        seen_sync_blocks: set[str] = set()

        items = raw_blocks if isinstance(raw_blocks, list) else []
        for idx, entry in enumerate(items[:24]):
            if not isinstance(entry, dict):
                continue
            kind_raw = str(entry.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
            block_id = _slugify_id(str(entry.get("block_id") or f"blk-{idx + 1}"), f"blk-{idx + 1}")
            if block_id in seen_ids:
                block_id = f"{block_id}-{idx + 1}"

            if kind_raw == PageBlockKind.SPECIAL_SLOT.value:
                slot_id = str(entry.get("slot_section_id") or "").strip()
                if slot_id not in slot_targets or slot_id in seen_slots:
                    continue
                seen_ids.add(block_id)
                seen_slots.add(slot_id)
                normalized.append(
                    {
                        "block_id": block_id,
                        "kind": PageBlockKind.SPECIAL_SLOT.value,
                        "slot_section_id": slot_id,
                    }
                )
            elif kind_raw == PageBlockKind.SANDBOX_IFRAME.value:
                raw_html = str(entry.get("html_content") or "")
                safe_html = self.site_service._sanitize_sandbox_html(raw_html)
                if not safe_html.strip():
                    continue
                try:
                    height_px = int(entry.get("height_px") or 340)
                except (TypeError, ValueError):
                    height_px = 340
                height_px = max(160, min(900, height_px))
                seen_ids.add(block_id)
                normalized.append(
                    {
                        "block_id": block_id,
                        "kind": PageBlockKind.SANDBOX_IFRAME.value,
                        "html_content": safe_html,
                        "title_es": str(entry.get("title_es") or "").strip()[:200] or None,
                        "title_en": str(entry.get("title_en") or "").strip()[:200] or None,
                        "frameless": bool(entry.get("frameless", True)),
                        "height_px": height_px,
                    }
                )
            else:
                raw_i18n = entry.get("html_i18n") if isinstance(entry.get("html_i18n"), dict) else {}
                raw_fallback = str(entry.get("html") or raw_i18n.get(default_loc) or "")
                clean_i18n: dict[str, str] = {}
                first_clean = ""
                for loc in locales:
                    cand = sanitize_free_html(str(raw_i18n.get(loc) or raw_fallback))
                    if cand.strip():
                        clean_i18n[loc] = cand
                        if not first_clean:
                            first_clean = cand
                if not first_clean:
                    continue
                for loc in locales:
                    clean_i18n.setdefault(loc, first_clean)
                safe_css = sanitize_scoped_css(str(entry.get("scoped_css") or ""), block_id)
                src_sec = entry.get("source_section_id")
                src_sec_clean = str(src_sec).strip() if src_sec else None
                if src_sec_clean in sync_targets:
                    seen_sync_blocks.add(src_sec_clean)
                else:
                    src_sec_clean = None
                seen_ids.add(block_id)
                normalized.append(
                    {
                        "block_id": block_id,
                        "kind": PageBlockKind.FREE_HTML.value,
                        "source_section_id": src_sec_clean,
                        "html_i18n": clean_i18n,
                        "scoped_css": safe_css,
                    }
                )

        if not any(b["kind"] == PageBlockKind.FREE_HTML.value for b in normalized):
            normalized.insert(0, fallback_blocks[0])

        # Ensure every SyncSources section has at least one tagged free_html block for surgical patching
        for sync_id in sync_targets - seen_sync_blocks:
            for blk in fallback_blocks:
                if blk.get("source_section_id") == sync_id:
                    candidate_blk = (
                        {**blk, "block_id": f"{blk['block_id']}-sync"}
                        if blk["block_id"] in seen_ids
                        else blk
                    )
                    normalized.append(candidate_blk)
                    break

        # Canonical Hero-first ordering: promote hero free_html block to index 0 if LLM placed it lower
        hero_idx = next(
            (
                i
                for i, b in enumerate(normalized)
                if b.get("kind") == PageBlockKind.FREE_HTML.value
                and (
                    "hero" in str(b.get("block_id") or "").lower()
                    or any(
                        "awb-hero" in str(h) or "<h1" in str(h).lower()
                        for h in (b.get("html_i18n") or {}).values()
                    )
                )
            ),
            None,
        )
        if hero_idx is not None and hero_idx > 0:
            hero_blk = normalized.pop(hero_idx)
            normalized.insert(0, hero_blk)

        # Deterministic broken-anchor auto-fix for common invented aliases (#catalogo, #evaluador, #asistente)
        valid_anchor_ids: set[str] = {f"slot-{sid}" for sid in slot_targets}
        for b in normalized:
            bid = str(b.get("block_id") or "")
            if bid:
                valid_anchor_ids.add(f"blk-{bid}")
            if b.get("kind") == PageBlockKind.FREE_HTML.value:
                for html_body in (b.get("html_i18n") or {}).values():
                    for id_match in re.finditer(r"""\bid\s*=\s*["']([^"']+)["']""", str(html_body), re.IGNORECASE):
                        valid_anchor_ids.add(id_match.group(1).strip())

        kind_first_slot: dict[str, str] = {}
        for sec in ctx.special_sections:
            if sec.kind == SpecialSectionKind.CATALOG and "catalog" not in kind_first_slot:
                kind_first_slot["catalog"] = f"slot-{sec.section_id}"
            elif sec.kind == SpecialSectionKind.EVALUATOR and "evaluator" not in kind_first_slot:
                kind_first_slot["evaluator"] = f"slot-{sec.section_id}"
            elif sec.kind == SpecialSectionKind.RAG and "rag" not in kind_first_slot:
                kind_first_slot["rag"] = f"slot-{sec.section_id}"

        alias_to_kind = {
            "catalogo": "catalog",
            "catalog": "catalog",
            "productos": "catalog",
            "products": "catalog",
            "items": "catalog",
            "coleccion": "catalog",
            "collection": "catalog",
            "galeria": "catalog",
            "gallery": "catalog",
            "evaluador": "evaluator",
            "evaluator": "evaluator",
            "comparador": "evaluator",
            "comparator": "evaluator",
            "semaforo": "evaluator",
            "asistente": "rag",
            "assistant": "rag",
            "rag": "rag",
            "chat": "rag",
            "preguntas": "rag",
        }

        def _rewrite_broken_href(match: re.Match[str]) -> str:
            prefix, quote, anchor_raw = match.group(1), match.group(2), match.group(3).strip()
            if anchor_raw in valid_anchor_ids:
                return match.group(0)
            mapped_kind = alias_to_kind.get(anchor_raw.lower())
            replacement_id = kind_first_slot.get(mapped_kind) if mapped_kind else None
            if replacement_id:
                return f"{prefix}{quote}#{replacement_id}{quote}"
            return match.group(0)

        href_pattern = re.compile(r"""(\bhref\s*=\s*)(["'])#([a-zA-Z0-9_-]+)\2""", re.IGNORECASE)
        for b in normalized:
            if b.get("kind") == PageBlockKind.FREE_HTML.value and isinstance(b.get("html_i18n"), dict):
                for loc_key, html_body in list(b["html_i18n"].items()):
                    if isinstance(html_body, str) and "#" in html_body:
                        b["html_i18n"][loc_key] = href_pattern.sub(_rewrite_broken_href, html_body)

        missing_slots = [sid for sid in slot_targets if sid not in seen_slots]
        return normalized, missing_slots

    async def _translate_layout_secondary_locales(
        self,
        ctx: _HarnessRunContext,
        *,
        raw_blocks: list[dict[str, Any]],
        raw_i18n: dict[str, Any],
        raw_section_titles: dict[str, Any],
        fallback_i18n: dict[str, dict[str, str]],
    ) -> None:
        """Translate base-locale layout copy, section titles, and block HTML into secondary locales."""
        bp = ctx.blueprint
        default_loc = bp.default_locale.value
        secondary_locales = [
            loc.value for loc in bp.supported_locales if loc != bp.default_locale
        ]
        if not secondary_locales:
            return

        base_i18n_src = raw_i18n.get(default_loc) if isinstance(raw_i18n.get(default_loc), dict) else {}
        fb_default = fallback_i18n.get(default_loc, {})
        base_i18n_clean = {
            key: str(base_i18n_src.get(key) or fb_default.get(key) or "").strip()
            for key in ("site_title", "hero_headline", "hero_subtitle", "meta_description")
        }
        missing_i18n_locs = [
            loc
            for loc in secondary_locales
            if not isinstance(raw_i18n.get(loc), dict)
            or any(
                not str(raw_i18n[loc].get(k) or "").strip()
                for k in ("hero_headline", "hero_subtitle", "meta_description")
            )
        ]

        base_sec_src = (
            raw_section_titles.get(default_loc)
            if isinstance(raw_section_titles.get(default_loc), dict)
            else {}
        )
        sec_titles_to_translate: dict[str, str] = {}
        for sec in ctx.special_sections:
            if sec.kind == SpecialSectionKind.SYNC_SOURCES:
                continue
            base_t = str(base_sec_src.get(sec.section_id) or sec.title or "").strip()
            if not base_t:
                continue
            needs_tr = any(
                not isinstance(raw_section_titles.get(loc), dict)
                or not str(raw_section_titles[loc].get(sec.section_id) or "").strip()
                for loc in secondary_locales
            )
            if needs_tr:
                sec_titles_to_translate[sec.section_id] = base_t[:200]

        blocks_to_translate: list[tuple[int, dict[str, Any]]] = []
        for idx, entry in enumerate(raw_blocks):
            if not isinstance(entry, dict):
                continue
            kind_raw = str(entry.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
            bid = str(entry.get("block_id") or f"blk-{idx + 1}").strip()
            if kind_raw == PageBlockKind.SANDBOX_IFRAME.value:
                base_title = str(
                    entry.get(f"title_{default_loc}")
                    or entry.get("title_es")
                    or entry.get("title_en")
                    or ""
                ).strip()
                if not base_title:
                    continue
                if any(not str(entry.get(f"title_{loc}") or "").strip() for loc in secondary_locales):
                    blocks_to_translate.append(
                        (idx, {"block_id": bid, "kind": "sandbox_iframe", "title": base_title})
                    )
            elif kind_raw != PageBlockKind.SPECIAL_SLOT.value:
                hi18n = entry.get("html_i18n") if isinstance(entry.get("html_i18n"), dict) else {}
                base_html = str(hi18n.get(default_loc) or entry.get("html") or "").strip()
                if not base_html:
                    continue
                if any(not str(hi18n.get(loc) or "").strip() for loc in secondary_locales):
                    blocks_to_translate.append(
                        (idx, {"block_id": bid, "kind": "free_html", "html": base_html})
                    )

        if not missing_i18n_locs and not sec_titles_to_translate and not blocks_to_translate:
            return

        # Prefer Google Cloud Translation API v3 (fast, 500k chars/mo free, 0 LLM tokens)
        if self.translation_service is not None and self.translation_service.is_available():
            try:
                for target_loc in secondary_locales:
                    plain_keys: list[tuple[str, str]] = []
                    plain_texts: list[str] = []
                    if target_loc in missing_i18n_locs:
                        for k, v in base_i18n_clean.items():
                            if v:
                                plain_keys.append(("i18n", k))
                                plain_texts.append(v)
                    for sid, stitle in sec_titles_to_translate.items():
                        plain_keys.append(("sec", sid))
                        plain_texts.append(stitle)
                    sandbox_items: list[tuple[int, str]] = []
                    html_items: list[tuple[int, str]] = []
                    for orig_idx, item in blocks_to_translate:
                        if item["kind"] == "sandbox_iframe":
                            sandbox_items.append((orig_idx, item["title"]))
                            plain_keys.append(("sandbox", str(orig_idx)))
                            plain_texts.append(item["title"])
                        else:
                            html_items.append((orig_idx, item["html"]))

                    if plain_texts:
                        tr_plain = await self.translation_service.translate_texts(
                            plain_texts,
                            source_locale=default_loc,
                            target_locale=target_loc,
                            mime_type="text/plain",
                        )
                        for (kind_tag, key_tag), tr_val in zip(plain_keys, tr_plain, strict=True):
                            clean_val = tr_val.strip()
                            if not clean_val:
                                continue
                            if kind_tag == "i18n":
                                target_i18n = raw_i18n.setdefault(target_loc, {})
                                if isinstance(target_i18n, dict) and not str(target_i18n.get(key_tag) or "").strip():
                                    target_i18n[key_tag] = clean_val
                            elif kind_tag == "sec":
                                target_sec = raw_section_titles.setdefault(target_loc, {})
                                if isinstance(target_sec, dict) and not str(target_sec.get(key_tag) or "").strip():
                                    target_sec[key_tag] = clean_val[:200]
                            elif kind_tag == "sandbox":
                                orig_blk = raw_blocks[int(key_tag)]
                                if not str(orig_blk.get(f"title_{target_loc}") or "").strip():
                                    orig_blk[f"title_{target_loc}"] = clean_val[:200]

                    if html_items:
                        tr_htmls = await self.translation_service.translate_html_blocks(
                            [h for _, h in html_items],
                            source_locale=default_loc,
                            target_locale=target_loc,
                        )
                        for (orig_idx, _), tr_html in zip(html_items, tr_htmls, strict=True):
                            orig_blk = raw_blocks[orig_idx]
                            orig_hi18n = orig_blk.get("html_i18n")
                            if not isinstance(orig_hi18n, dict):
                                orig_hi18n = {}
                                if str(orig_blk.get("html") or "").strip():
                                    orig_hi18n[default_loc] = str(orig_blk["html"])
                                orig_blk["html_i18n"] = orig_hi18n
                            if tr_html.strip() and not str(orig_hi18n.get(target_loc) or "").strip():
                                orig_hi18n[target_loc] = tr_html.strip()

                await self._emit(
                    ctx,
                    kind=HarnessEventKind.THINKING,
                    step_index=3,
                    message=(
                        f"Traducción de layout ({len(blocks_to_translate)} bloque(s)) completada vía "
                        "Google Cloud Translation API (0 tokens LLM)."
                    ),
                )
                return
            except ProviderExecutionError as exc:
                await self._emit(
                    ctx,
                    kind=HarnessEventKind.WARNING,
                    step_index=3,
                    message=f"Cloud Translation API no disponible ({exc}); usando fallback LLM.",
                )

        sys_inst = ControlPlaneStructuredHarness.hardened_json_system_instruction(
            "You are a precise multilingual HTML/copy translator. Output strict JSON only."
        )
        block_idx_by_id: dict[str, int] = {
            str(entry.get("block_id") or f"blk-{i + 1}").strip(): i
            for i, entry in enumerate(raw_blocks)
            if isinstance(entry, dict)
        }
        payload_obj: dict[str, Any] = {
            "source_locale": default_loc,
            "target_locales": secondary_locales,
            "blocks": [item for _, item in blocks_to_translate],
        }
        if missing_i18n_locs:
            payload_obj["i18n"] = base_i18n_clean
        if sec_titles_to_translate:
            payload_obj["section_titles"] = sec_titles_to_translate

        prompt = (
            f"Translate ONLY the visible text from '{default_loc}' into {secondary_locales}.\n"
            "For HTML blocks, preserve ALL HTML tags, `.awb-*` classes, `id`/`href`/`src` attributes, "
            "and inline `<svg>` structure identically — translate ONLY human-readable text.\n"
            "Return ONLY valid JSON:\n"
            "{\n"
            '  "i18n": {"<loc>": {"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "..."}},\n'
            '  "section_titles": {"<loc>": {"<section_id>": "..."}},\n'
            '  "blocks": [{"block_id": "<exact block_id>", "html_i18n": {"<loc>": "..."}, "title_i18n": {"<loc>": "..."}}]\n'
            "}\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('design_i18n', json.dumps(payload_obj, ensure_ascii=False))}"
        )
        try:
            tr_resp = await self._invoke_creation_json(
                ctx,
                step_index=3,
                widget_id="harness-design-i18n",
                system_instruction=sys_inst,
                prompt=prompt,
                max_output_tokens=16384,
                temperature=0.1,
                mechanical=True,
            )
        except (ProviderExecutionError, ValueError) as exc:
            await self._emit(
                ctx,
                kind=HarnessEventKind.WARNING,
                step_index=3,
                message=f"Traducción de layout omitida ({exc}); usando idioma base como respaldo.",
            )
            return

        tr_i18n = tr_resp.get("i18n") if isinstance(tr_resp.get("i18n"), dict) else {}
        for loc in secondary_locales:
            src_loc_i18n = tr_i18n.get(loc)
            if isinstance(src_loc_i18n, dict):
                target_i18n = raw_i18n.setdefault(loc, {})
                if isinstance(target_i18n, dict):
                    for k, v in src_loc_i18n.items():
                        clean_v = str(v or "").strip()
                        if clean_v and not str(target_i18n.get(k) or "").strip():
                            target_i18n[k] = clean_v

        tr_sec = (
            tr_resp.get("section_titles")
            if isinstance(tr_resp.get("section_titles"), dict)
            else {}
        )
        for loc in secondary_locales:
            src_sec = tr_sec.get(loc)
            if isinstance(src_sec, dict):
                target_sec = raw_section_titles.setdefault(loc, {})
                if isinstance(target_sec, dict):
                    for sid, sv in src_sec.items():
                        clean_sv = str(sv or "").strip()
                        if clean_sv and not str(target_sec.get(sid) or "").strip():
                            target_sec[sid] = clean_sv

        tr_blocks = tr_resp.get("blocks") if isinstance(tr_resp.get("blocks"), list) else []
        for tr_entry in tr_blocks:
            if not isinstance(tr_entry, dict):
                continue
            bid = str(tr_entry.get("block_id") or "").strip()
            orig_idx = block_idx_by_id.get(bid)
            if orig_idx is None:
                continue
            orig_blk = raw_blocks[orig_idx]
            orig_kind = str(orig_blk.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
            if orig_kind == PageBlockKind.SANDBOX_IFRAME.value:
                t_map = tr_entry.get("title_i18n") if isinstance(tr_entry.get("title_i18n"), dict) else {}
                for loc in secondary_locales:
                    tr_title = str(t_map.get(loc) or tr_entry.get(f"title_{loc}") or "").strip()
                    if tr_title and not str(orig_blk.get(f"title_{loc}") or "").strip():
                        orig_blk[f"title_{loc}"] = tr_title[:200]
            elif orig_kind != PageBlockKind.SPECIAL_SLOT.value:
                h_map = tr_entry.get("html_i18n") if isinstance(tr_entry.get("html_i18n"), dict) else {}
                orig_hi18n = orig_blk.get("html_i18n")
                if not isinstance(orig_hi18n, dict):
                    orig_hi18n = {}
                    if str(orig_blk.get("html") or "").strip():
                        orig_hi18n[default_loc] = str(orig_blk["html"])
                    orig_blk["html_i18n"] = orig_hi18n
                for loc in secondary_locales:
                    tr_html = str(h_map.get(loc) or "").strip()
                    if tr_html and not str(orig_hi18n.get(loc) or "").strip():
                        orig_hi18n[loc] = tr_html

    async def _step_3_design_layout_and_blocks(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        default_loc = bp.default_locale.value
        secondary_locales = [
            loc.value for loc in bp.supported_locales if loc != bp.default_locale
        ]
        fallback_blocks, fallback_i18n = self._build_default_free_blocks(ctx)
        slot_specs = [
            {
                "section_id": s.section_id,
                "anchor_href": f"#slot-{s.section_id}",
                "kind": s.kind.value,
                "title": s.title,
                "instructions": s.instructions[:240],
            }
            for s in ctx.special_sections
        ]

        is_iterate = bool(
            ctx.is_iteration
            and ctx.existing_spec is not None
            and ctx.existing_spec.pages
        )
        iteration_context = ""
        if is_iterate and ctx.existing_spec is not None:
            existing_page = ctx.existing_spec.pages[0]
            sorted_existing = sorted(existing_page.blocks, key=lambda b: b.order)
            existing_delimited = format_blocks_as_delimited(
                sorted_existing, default_locale=default_loc
            )
            base_existing_i18n = {
                default_loc: ctx.existing_spec.i18n_dictionary.get(default_loc, {})
            }
            iteration_context = (
                "\nMODE: ITERATE ON EXISTING WEBSITE (preserve intact blocks bit-for-bit unless requested).\n"
                f"Iteration instructions: {ctx.iteration_instructions or 'Apply subtle polish and reflect updated sources/config.'}\n"
                "Existing blocks (delimited markup):\n"
                f"{existing_delimited[:60000]}\n"
                f"Existing i18n copy: {json.dumps(base_existing_i18n, ensure_ascii=False)[:1500]}\n"
            )

        ephemeral_guidance = (
            f"Attached ephemeral visual reference images ({len(ctx.ephemeral_reference_images)}) are ONLY for aesthetic/composition inspiration — NEVER emit <img> tags pointing to them.\n"
            if ctx.ephemeral_reference_images
            else ""
        )
        media_guidance = (
            "Web media & downloadable documents manifest (embed images with <img src=\"proxy_url\">, videos with <video controls><source src=\"proxy_url\" type=\"...\"></video>, and PDFs/CVs with <a class=\"awb-cta\" href=\"proxy_url\" download>...</a>):\n"
            f"{json.dumps(ctx.web_media_manifest, ensure_ascii=False)}\n"
            if ctx.web_media_manifest
            else "web_media_and_docs=[]\n"
        )
        fx_guidance = build_visual_effects_prompt_section(
            bp.visual_effects_mode, bp.enabled_visual_effects
        )

        design_prompt = (
            (
                f"Evolve this cohesive modern editorial website strictly in `{default_loc}` ONLY "
                "(secondary locales will be translated separately).\n"
                if is_iterate
                else f"Design and write the complete modern editorial website in a SINGLE pass strictly in `{default_loc}` ONLY "
                "(secondary locales will be translated separately).\n"
            )
            + "Generate 5-7 narrative `free_html` blocks PLUS `AWB_SLOT` entries for EVERY catalog/evaluator/rag section_id below "
            "(and optional `AWB_SANDBOX` blocks only when interactive JS/Canvas genuinely helps).\n"
            "CRITICAL OUTPUT FORMAT — DO NOT wrap the HTML in JSON! Output clean delimited HTML/CSS markers directly:\n"
            "1. Start with ONE metadata comment:\n"
            "<!-- AWB_META\n"
            "{\n"
            f'  "i18n": {{"{default_loc}": {{"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "..."}}}},\n'
            f'  "section_titles": {{"{default_loc}": {{"<section_id>": "..."}}}}\n'
            "}\n"
            "-->\n"
            "2. Then emit ordered blocks (Hero MUST be FIRST):\n"
            '<!-- AWB_BLOCK id="hero" kind="free_html" -->\n'
            "<style>\n/* optional block-scoped CSS using --awb-* variables */\n</style>\n"
            '<section class="awb-hero">...</section>\n'
            "<!-- /AWB_BLOCK -->\n"
            '<!-- AWB_SLOT section_id="<exact section_id>" -->\n'
            '<!-- AWB_SANDBOX id="demo-viz" title="Interactive demo" frameless="true" -->\n'
            "<!doctype html>...\n"
            "<!-- /AWB_SANDBOX -->\n\n"
            "Design & Safety Rules:\n"
            "- Use sanitized HTML5 `.awb-*` classes (`.awb-hero`, `.awb-hero-split`, `.awb-eyebrow`, `.awb-title`, "
            "`.awb-subtitle`, `.awb-actions`, `.awb-showcase-stage`, `.awb-window`, `.awb-window-bar`, `.awb-window-dots`, "
            "`.awb-bento`, `.awb-bento-1-2`, `.awb-bento-wide`, `.awb-bento-tall`, `.awb-grid`, `.awb-grid-2`, `.awb-grid-3`, `.awb-grid-4`, "
            "`.awb-card`, `.awb-glass`, `.awb-kpi-strip`, `.awb-kpi-card`, `.awb-kpi`, `.awb-kpi-label`, `.awb-timeline`, "
            "`.awb-timeline-item`, `.awb-prompt-grid`, `.awb-prompt-card`, `.awb-copy-btn`, `.awb-faq`, `.awb-quote`, "
            "`.awb-logo-grid`, `.awb-badge`, `.awb-cta`, `.awb-cta-secondary`, `.awb-media-frame`, `.awb-doc-card`, `.awb-fade-up`), "
            "crisp inline `<svg>` accents, and CSS custom properties `--awb-*`.\n"
            f"- Desktop Layout Preferences: width=`{bp.design_tokens.layout_width.value}`, density=`{bp.design_tokens.layout_density.value}`, desktop_layout=`{bp.design_tokens.desktop_layout.value}`. "
            "Prefer horizontal desktop scannability (`.awb-hero-split`, multi-column `.awb-grid-3`/`.awb-grid-4`/`.awb-bento`, compact cards) over long vertical stacks; when density=`compact` keep to 3-5 crisp blocks.\n"
            "- Keep non-special `<section>` blocks frameless on `var(--awb-bg)` without outer section boxes or duplicate `id=\"blk-...\"`.\n"
            "- Do NOT use `<script>` inside `AWB_BLOCK` (`free_html`). Never output raw theme names (BRUTALIST, BENTO, MINIMAL, SHOWCASE, etc.) as badges.\n"
            "- Always use `var(--awb-active-text)` on `var(--awb-active-bg)`. Every CTA linking to a special section MUST use `#slot-<section_id>`.\n"
            f"- For `section_titles`, preserve the exact user-provided `title` from `special_sections` for `{default_loc}` without renaming or inventing a different title.\n"
            "- Tag any `AWB_BLOCK` summarizing an entry of kind='sync_sources' with `source_section_id=\"<section_id>\"`.\n"
            f"{fx_guidance}"
            f"{ephemeral_guidance}"
            f"{media_guidance}"
            f"{iteration_context}"
            f"site_id={bp.site_id} | title={bp.site_title} | theme={bp.recommended_theme.value} | default_locale={default_loc}\n"
            f"general_instructions={bp.general_instructions or ctx.site_description}\n"
            f"analysis={json.dumps(ctx.analysis_summary, ensure_ascii=False)[:1800]}\n"
            f"special_sections={json.dumps(slot_specs, ensure_ascii=False)}\n"
            f"design_md={ControlPlaneStructuredHarness.wrap_untrusted_source('design_md', (bp.custom_design_md or bp.design_tokens.custom_design_md or '')[:1500])}"
        )

        system_instruction = self.skills.build_system_instruction(
            HarnessSkillId.MODERN_UI_WEB,
            base_instruction=(
                "You are an award-winning web UI/UX architect crafting expressive HTML5, SVG accents, "
                "scoped CSS variables (--awb-*), and slot placements. "
                "Output clean delimited <!-- AWB_META --> / <!-- AWB_BLOCK --> / <!-- AWB_SLOT --> markup directly."
            ),
            include_output_contract=False,
        )
        combined_refs = [*ctx.ephemeral_reference_images, *ctx.general_multimodal][:5]
        raw_output = await self._invoke_creation_text(
            ctx,
            step_index=3,
            widget_id="harness-design",
            system_instruction=system_instruction,
            prompt=design_prompt,
            multimodal_refs=combined_refs,
            max_output_tokens=16384,
        )
        parsed = parse_delimited_layout_response(raw_output, default_locale=default_loc)

        raw_i18n = dict(parsed.get("i18n")) if isinstance(parsed.get("i18n"), dict) else {}
        raw_section_titles = (
            dict(parsed.get("section_titles"))
            if isinstance(parsed.get("section_titles"), dict)
            else {}
        )
        default_sec_titles = (
            dict(raw_section_titles.get(default_loc))
            if isinstance(raw_section_titles.get(default_loc), dict)
            else {}
        )
        for sec in ctx.special_sections:
            if sec.kind == SpecialSectionKind.SYNC_SOURCES:
                continue
            user_sec_title = sec.title.strip()[:200]
            if user_sec_title:
                default_sec_titles[sec.section_id] = user_sec_title
        if default_sec_titles:
            raw_section_titles[default_loc] = default_sec_titles

        if isinstance(parsed.get("blocks"), list) and parsed.get("blocks"):
            raw_blocks = list(parsed["blocks"])
        else:
            raw_blocks = list(fallback_blocks)

        if secondary_locales:
            await self._translate_layout_secondary_locales(
                ctx,
                raw_blocks=raw_blocks,
                raw_i18n=raw_i18n,
                raw_section_titles=raw_section_titles,
                fallback_i18n=fallback_i18n,
            )

        blocks, missing_slots = self._normalize_and_sanitize_blocks(
            ctx, raw_blocks, fallback_blocks=fallback_blocks
        )
        # Inject missing special_slots deterministically before validation so valid
        # `#slot-<section_id>` links are not flagged as broken_internal_anchor.
        for miss_id in missing_slots:
            blocks.append(
                {
                    "block_id": f"slot-{miss_id}",
                    "kind": PageBlockKind.SPECIAL_SLOT.value,
                    "slot_section_id": miss_id,
                }
            )
        missing_slots = []
        all_sources = [*bp.general_reference_sources, *bp.sources]
        valid_asset_ids = {
            s.source_id
            for s in all_sources
            if _is_uploaded_web_asset(s)
        }
        verified_ext_urls = {
            s.uri_or_ref.strip()
            for s in all_sources
            if s.uri_or_ref.strip().startswith("https://")
        }
        val_report = validate_free_blocks_deterministic(
            site_id=bp.site_id,
            blocks=blocks,
            valid_asset_ids=valid_asset_ids,
            verified_external_urls=verified_ext_urls,
        )

        if not val_report.passed and ctx.blueprint.harness_limits.max_repair_attempts > 0:
            await self._emit(
                ctx,
                kind=HarnessEventKind.REPAIR_ATTEMPT,
                step_index=3,
                message=(
                    f"Validación determinista detectó incidencias "
                    f"(slots={missing_slots}, reglas={[v.rule for v in val_report.violations]}); "
                    "solicitando reparación acotada al LLM."
                ),
                details={
                    "missing_slots": missing_slots,
                    "violations": [v.rule for v in val_report.violations],
                },
            )
            block_ids_in_order = [
                str(b.get("block_id") or "").strip()
                for b in blocks
                if str(b.get("block_id") or "").strip()
            ]
            offending_ids: set[str] = set()
            for v in val_report.violations:
                matched_bid = next(
                    (
                        bid
                        for bid in block_ids_in_order
                        if v.target == bid or v.target.startswith(f"{bid}.")
                    ),
                    None,
                )
                if matched_bid:
                    offending_ids.add(matched_bid)
            target_blocks = [
                b for b in blocks if str(b.get("block_id") or "").strip() in offending_ids
            ]
            if not target_blocks:
                target_blocks = [
                    b for b in blocks if b.get("kind") == PageBlockKind.FREE_HTML.value
                ] or list(blocks)

            repair_prompt = (
                "DETERMINISTIC VALIDATION FAILED on the following target blocks.\n"
                f"Validator errors:\n{val_report.error_summary() or 'None'}\n"
                "Return ONLY the repaired versions of those blocks using delimited `<!-- AWB_BLOCK id=\"<exact block_id>\" kind=\"free_html\" -->...<!-- /AWB_BLOCK -->` markers "
                "(keep each block's exact `block_id`), fixing ALL errors above, "
                "using /api/sites/{site_id}/media/{asset_id} for private media, "
                "var(--awb-active-text) on var(--awb-active-bg), and zero technical noise.\n"
                f"Target blocks:\n{format_blocks_as_delimited(target_blocks, default_locale=default_loc)[:36000]}"
            )
            try:
                repaired_text = await self._invoke_creation_text(
                    ctx,
                    step_index=3,
                    widget_id="harness-repair-layout",
                    system_instruction=system_instruction,
                    prompt=repair_prompt,
                    max_output_tokens=16384,
                    temperature=0.1,
                    mechanical=True,
                )
                repaired = parse_delimited_layout_response(
                    repaired_text, default_locale=default_loc
                )
                repaired_raw = repaired.get("blocks")
                if isinstance(repaired_raw, list) and repaired_raw:
                    if secondary_locales and self.translation_service is not None and self.translation_service.is_available():
                        try:
                            for entry in repaired_raw:
                                if not isinstance(entry, dict):
                                    continue
                                hi18n = entry.get("html_i18n")
                                if isinstance(hi18n, dict) and str(hi18n.get(default_loc) or "").strip():
                                    base_h = str(hi18n[default_loc])
                                    for loc in secondary_locales:
                                        if not str(hi18n.get(loc) or "").strip():
                                            tr_list = await self.translation_service.translate_html_blocks(
                                                [base_h],
                                                source_locale=default_loc,
                                                target_locale=loc,
                                            )
                                            if tr_list and tr_list[0].strip():
                                                hi18n[loc] = tr_list[0].strip()
                        except ProviderExecutionError:
                            pass

                    def _has_repair_payload(item: dict[str, Any]) -> bool:
                        kind_val = str(item.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
                        if kind_val == PageBlockKind.SPECIAL_SLOT.value:
                            return bool(str(item.get("slot_section_id") or "").strip())
                        if kind_val == PageBlockKind.SANDBOX_IFRAME.value:
                            return bool(str(item.get("html_content") or "").strip())
                        hi18n = item.get("html_i18n")
                        if isinstance(hi18n, dict) and any(str(v or "").strip() for v in hi18n.values()):
                            return True
                        return bool(str(item.get("html") or "").strip())

                    repaired_by_id: dict[str, dict[str, Any]] = {}
                    extra_repaired: list[dict[str, Any]] = []
                    target_id_set = {
                        str(b.get("block_id") or "").strip() for b in target_blocks
                    }
                    for entry in repaired_raw:
                        if not isinstance(entry, dict) or not _has_repair_payload(entry):
                            continue
                        eid = _slugify_id(str(entry.get("block_id") or ""), "")
                        if eid and eid in block_ids_in_order:
                            repaired_by_id[eid] = {**entry, "block_id": eid}
                        elif str(entry.get("kind") or "").strip().lower() == PageBlockKind.SPECIAL_SLOT.value:
                            extra_repaired.append(entry)

                    if (
                        not repaired_by_id
                        and len(target_blocks) == 1
                        and len(repaired_raw) == 1
                        and isinstance(repaired_raw[0], dict)
                        and _has_repair_payload(repaired_raw[0])
                    ):
                        only_target_id = next(iter(target_id_set), "")
                        if only_target_id and str(
                            repaired_raw[0].get("kind") or PageBlockKind.FREE_HTML.value
                        ).strip().lower() == PageBlockKind.FREE_HTML.value:
                            repaired_by_id[only_target_id] = {
                                **repaired_raw[0],
                                "block_id": only_target_id,
                            }

                    if repaired_by_id or extra_repaired:
                        merged_raw = [
                            repaired_by_id.get(str(orig.get("block_id") or "").strip(), orig)
                            for orig in blocks
                        ]
                        merged_raw.extend(extra_repaired)
                        blocks, missing_slots = self._normalize_and_sanitize_blocks(
                            ctx, merged_raw, fallback_blocks=fallback_blocks
                        )
            except (ProviderExecutionError, ValueError, _HarnessBudgetExceeded) as exc:
                if isinstance(exc, _HarnessBudgetExceeded):
                    raise
                await self._emit(
                    ctx,
                    kind=HarnessEventKind.WARNING,
                    step_index=3,
                    message=f"Reparación LLM omitida ({exc}); conservando bloques originales e inyectando slots faltantes.",
                )

        # Deterministic guarantee: append any remaining required slots
        for miss_id in missing_slots:
            blocks.append(
                {
                    "block_id": f"slot-{miss_id}",
                    "kind": PageBlockKind.SPECIAL_SLOT.value,
                    "slot_section_id": miss_id,
                }
            )

        ctx.planned_blocks = blocks

        for loc_key in ("es", "en"):
            loc_titles = raw_section_titles.get(loc_key)
            if isinstance(loc_titles, dict):
                for sec_id, sec_title_val in loc_titles.items():
                    clean_title = str(sec_title_val or "").strip()
                    if str(sec_id).strip() and clean_title:
                        ctx.section_titles_i18n.setdefault(str(sec_id).strip(), {})[loc_key] = clean_title[:200]

        merged_i18n: dict[str, dict[str, str]] = {}
        for loc in ("es", "en"):
            src_dict = raw_i18n.get(loc) if isinstance(raw_i18n.get(loc), dict) else {}
            fb_dict = fallback_i18n[loc]
            merged_i18n[loc] = {
                key: str(src_dict.get(key) or fb_dict.get(key) or "")[:500]
                for key in fb_dict
            }
        ctx.i18n_copy = merged_i18n
        free_count = sum(1 for b in blocks if b.get("kind") == PageBlockKind.FREE_HTML.value)
        slot_count = sum(1 for b in blocks if b.get("kind") == PageBlockKind.SPECIAL_SLOT.value)
        sandbox_count = sum(1 for b in blocks if b.get("kind") == PageBlockKind.SANDBOX_IFRAME.value)
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=3,
            message=(
                f"Diseño completado: {free_count} bloque(s) HTML/CSS, {slot_count} slot(s) especiales "
                f"y {sandbox_count} sandbox(es) interactivos validados."
            ),
        )

    async def _step_4_populate_catalogs(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        media_seen: dict[str, MediaAssetRef] = {}
        for src in [*bp.general_reference_sources, *bp.sources]:
            if _is_uploaded_web_asset(src):
                ref = _source_to_media_ref(src, site_id=bp.site_id)
                media_seen[ref.asset_id] = ref

        collections: list[FirestoreCollectionSchema] = []
        docs_by_col: dict[str, list[dict[str, Any]]] = {}
        catalog_sections = [s for s in ctx.special_sections if s.kind == SpecialSectionKind.CATALOG]

        for sec in catalog_sections:
            cfg = sec.catalog_config or CatalogSectionConfig(mode=CatalogMode.AI_AUTO)
            col_name = _snake_id(cfg.collection_name or sec.section_id, f"catalog_{sec.section_id}")
            for msrc in cfg.media_sources:
                ref = _source_to_media_ref(msrc, site_id=bp.site_id)
                media_seen[ref.asset_id] = ref

            fields = [
                {
                    "name": "title",
                    "field_type": "string",
                    "filterable": True,
                    "sortable": True,
                    "required": True,
                    "description": "Item title",
                },
                {
                    "name": "category",
                    "field_type": "string",
                    "filterable": True,
                    "sortable": True,
                    "required": False,
                    "description": "Primary category",
                },
                {
                    "name": "summary",
                    "field_type": "string",
                    "filterable": False,
                    "sortable": False,
                    "required": True,
                    "description": "Concise description",
                },
                {
                    "name": "tags",
                    "field_type": "string_array",
                    "filterable": True,
                    "sortable": False,
                    "required": True,
                    "description": "Filter tags",
                },
            ]
            col_schema = FirestoreCollectionSchema(
                collection_name=col_name,
                firestore_path_template=f"{firestore_collection_items_path(bp.site_id, col_name)}/{{doc_id}}",
                purpose=sec.instructions or sec.title,
                fields=[
                    CollectionFieldSpec(
                        name=str(f["name"]),
                        field_type=f["field_type"],
                        filterable=bool(f["filterable"]),
                        sortable=bool(f["sortable"]),
                        required=bool(f["required"]),
                        description=str(f["description"]),
                    )
                    for f in fields
                ],
                zero_token_runtime=True,
            )
            collections.append(col_schema)

            matching_bp_items = [
                it
                for it in bp.catalog_items
                if it.collection_name == col_name
                or (
                    len(catalog_sections) == 1
                    and it.collection_name in {"catalog", "projects"}
                )
            ]

            items: list[dict[str, Any]] = []
            if matching_bp_items:
                for cat_item in matching_bp_items:
                    normalized_item = cat_item.model_copy(update={"collection_name": col_name})
                    for aid in normalized_item.media_asset_ids:
                        if aid not in media_seen:
                            resolved_ref = await self.site_service._resolve_media_asset_ref(
                                bp.site_id, aid, spec=ctx.existing_spec
                            )
                            if resolved_ref is not None:
                                media_seen[aid] = resolved_ref
                    items.append(self.site_service._catalog_item_to_record(normalized_item))
            elif cfg.mode == CatalogMode.MANUAL:
                for idx, man in enumerate(cfg.manual_items):
                    media_url = ""
                    media_type = ""
                    media_asset_ids: list[str] = []
                    if man.media_ref is not None:
                        ref = _source_to_media_ref(man.media_ref, site_id=bp.site_id)
                        media_seen[ref.asset_id] = ref
                        media_url = ref.cdn_url
                        media_type = ref.mime_type
                        media_asset_ids = [ref.asset_id]
                    items.append(
                        {
                            "id": _slugify_id(man.item_id, f"manual-{idx + 1}"),
                            "section_id": sec.section_id,
                            "title": man.title,
                            "summary": man.description,
                            "tags": list(man.tags),
                            "media_asset_ids": media_asset_ids,
                            "media_url": media_url,
                            "media_type": media_type,
                            "link_url": man.link_url or "",
                        }
                    )
            elif sec.reference_sources or cfg.media_sources:
                extracted_docs, cat_images = await self._extract_sources_list(
                    ctx, [*sec.reference_sources, *cfg.media_sources], step_index=4
                )
                for msrc in cfg.media_sources:
                    att = _source_to_attachment(msrc)
                    if att is not None and len(cat_images) < 4:
                        cat_images.append(att)
                doc_text = "\n\n".join(
                    f"[{s.title or s.source_id}]\n{r.cleaned_markdown[:2200]}"
                    for s, r in extracted_docs
                    if r.cleaned_markdown.strip()
                )
                media_summary = [
                    {
                        "source_id": m.source_id,
                        "title": m.title or m.source_id,
                        "mime_type": _guess_media_mime(m.uri_or_ref, m.metadata.get("mime_type")),
                        "media_url": str(m.metadata.get("cdn_url") or m.uri_or_ref),
                    }
                    for m in cfg.media_sources
                ]
                prompt = (
                    f"Generate structured catalog items for collection '{col_name}' (section '{sec.title}'). "
                    "Use both the text sources and the uploaded media assets list; attach matching media_url and media_type to items when appropriate. "
                    'Return ONLY valid JSON: {"items": [{"id": "slug-1", "title": "...", "category": "...", "summary": "...", "tags": ["tag"], "media_url": "", "media_type": "", "link_url": ""}]}\n'
                    f"Section instructions: {sec.instructions or bp.general_instructions}\n"
                    f"Media assets: {json.dumps(media_summary, ensure_ascii=False)}\n"
                    f"Reference text:\n{ControlPlaneStructuredHarness.wrap_untrusted_source('catalog_refs', doc_text[:4500])}"
                )
                data = await self._invoke_creation_json(
                    ctx,
                    step_index=4,
                    widget_id="harness-catalog",
                    system_instruction=self.skills.build_system_instruction(
                        HarnessSkillId.CATALOG_MULTIMODAL,
                        base_instruction="Structure accurate catalog items paired with uploaded media assets. Output strict JSON only.",
                        include_output_contract=False,
                    ),
                    prompt=prompt,
                    multimodal_refs=cat_images[:4],
                    max_output_tokens=6144,
                )
                raw_items = data.get("items") if isinstance(data, dict) else []
                if isinstance(raw_items, list):
                    for idx, entry in enumerate(raw_items[:25]):
                        if not isinstance(entry, dict):
                            continue
                        title = str(entry.get("title") or entry.get("name") or "").strip()
                        if not title:
                            continue
                        tags_raw = entry.get("tags")
                        tags = (
                            [str(t).strip() for t in tags_raw if str(t).strip()][:10]
                            if isinstance(tags_raw, list)
                            else []
                        )
                        raw_media_url = str(entry.get("media_url") or "").strip()
                        matched_asset_ids: list[str] = []
                        if raw_media_url:
                            for aid, mref in media_seen.items():
                                if (
                                    raw_media_url == aid
                                    or raw_media_url == mref.cdn_url
                                    or raw_media_url.endswith(f"/media/{aid}")
                                ):
                                    matched_asset_ids.append(aid)
                                    break
                        cat_val = str(entry.get("category") or "").strip()[:120] or None
                        item_rec: dict[str, Any] = {
                            "id": _slugify_id(str(entry.get("id") or f"item-{idx + 1}"), f"item-{idx + 1}"),
                            "section_id": sec.section_id,
                            "title": title[:200],
                            "summary": str(entry.get("summary") or entry.get("description") or title)[:600],
                            "tags": tags,
                            "media_asset_ids": matched_asset_ids,
                            "media_url": raw_media_url,
                            "media_type": str(entry.get("media_type") or ""),
                            "link_url": str(entry.get("link_url") or ""),
                        }
                        if cat_val:
                            item_rec["category"] = cat_val
                        items.append(item_rec)
                if not items and cfg.media_sources:
                    for idx, m in enumerate(cfg.media_sources):
                        ref = _source_to_media_ref(m, site_id=bp.site_id)
                        items.append(
                            {
                                "id": _slugify_id(ref.asset_id, f"media-{idx + 1}"),
                                "section_id": sec.section_id,
                                "title": ref.alt_text_es or ref.asset_id,
                                "summary": sec.instructions or bp.site_title,
                                "tags": ["media"],
                                "media_asset_ids": [ref.asset_id],
                                "media_url": ref.cdn_url,
                                "media_type": ref.mime_type,
                                "link_url": "",
                            }
                        )
            elif ctx.is_iteration:
                # Preserve previously persisted collection documents when iterating without modifying catalog items
                existing_col = self.site_service.registry.collections.get(bp.site_id, {}).get(col_name)
                if existing_col:
                    items = list(existing_col)

            await self._translate_catalog_section_items(
                ctx, sec=sec, cfg=cfg, items=items
            )
            docs_by_col[col_name] = items

        ctx.collections = collections
        ctx.catalog_docs_by_collection = docs_by_col
        ctx.media_catalogue = list(media_seen.values())
        total_items = sum(len(v) for v in docs_by_col.values())
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=4,
            message=(
                f"Catálogos listos: {len(collections)} colección(es), {total_items} ítem(s) "
                f"y {len(ctx.media_catalogue)} medio(s) referenciados."
            ),
        )

    async def _translate_catalog_section_items(
        self,
        ctx: _HarnessRunContext,
        *,
        sec: SpecialSectionSpec,
        cfg: CatalogSectionConfig,
        items: list[dict[str, Any]],
    ) -> None:
        """Translate section title and selected catalog fields into secondary site locales."""
        bp = ctx.blueprint
        secondary_locales = [
            loc.value for loc in bp.supported_locales if loc != bp.default_locale
        ]
        if not secondary_locales:
            return
        allowed_fields = {
            f.value
            for f in cfg.translatable_fields
            if f
            in {
                CatalogGeneratableField.TITLE,
                CatalogGeneratableField.CATEGORY,
                CatalogGeneratableField.SUMMARY,
                CatalogGeneratableField.DESCRIPTION,
                CatalogGeneratableField.TAGS,
            }
        }
        payload_items: list[dict[str, Any]] = []
        if allowed_fields:
            for item in items[:40]:
                iid = str(item.get("item_id") or item.get("id") or "").strip()
                if not iid:
                    continue
                fields_slice: dict[str, Any] = {}
                for field_name in sorted(allowed_fields):
                    val = item.get(field_name)
                    if isinstance(val, str) and val.strip():
                        fields_slice[field_name] = val.strip()[:1200]
                    elif isinstance(val, list) and val:
                        clean_tags = [str(t).strip() for t in val if str(t).strip()][:10]
                        if clean_tags:
                            fields_slice[field_name] = clean_tags
                if fields_slice:
                    payload_items.append({"id": iid, **fields_slice})

        if not payload_items and not sec.title.strip():
            return

        by_id: dict[str, dict[str, Any]] = {
            str(it.get("item_id") or it.get("id") or ""): it for it in items
        }

        # Prefer Google Cloud Translation API v3 (fast, 0 LLM tokens)
        if self.translation_service is not None and self.translation_service.is_available():
            try:
                source_loc = bp.default_locale.value
                flat_refs: list[tuple[str, str, int | None]] = []
                flat_texts: list[str] = []
                if sec.title.strip():
                    flat_refs.append(("__sec__", "title", None))
                    flat_texts.append(sec.title.strip()[:200])
                for p_item in payload_items:
                    iid = str(p_item["id"])
                    for field_name in sorted(allowed_fields):
                        val = p_item.get(field_name)
                        if field_name == CatalogGeneratableField.TAGS.value and isinstance(val, list):
                            for tag_idx, tag_str in enumerate(val):
                                flat_refs.append((iid, field_name, tag_idx))
                                flat_texts.append(str(tag_str))
                        elif isinstance(val, str) and val.strip():
                            flat_refs.append((iid, field_name, None))
                            flat_texts.append(val)

                if flat_texts:
                    for loc_key in secondary_locales:
                        tr_list = await self.translation_service.translate_texts(
                            flat_texts,
                            source_locale=source_loc,
                            target_locale=loc_key,
                            mime_type="text/plain",
                        )
                        tag_buckets: dict[str, list[str]] = {}
                        for (ref_id, field_name, tag_idx), tr_val in zip(
                            flat_refs, tr_list, strict=True
                        ):
                            clean_val = tr_val.strip()
                            if not clean_val:
                                continue
                            if ref_id == "__sec__":
                                sec_map = ctx.section_titles_i18n.setdefault(sec.section_id, {})
                                if sec.title.strip():
                                    sec_map.setdefault(source_loc, sec.title.strip()[:200])
                                sec_map.setdefault(loc_key, clean_val[:200])
                                continue
                            if tag_idx is not None:
                                tag_buckets.setdefault(ref_id, []).append(clean_val[:80])
                                continue
                            target_item = by_id.get(ref_id)
                            if target_item is None:
                                continue
                            item_tr = target_item.setdefault("translations", {})
                            if isinstance(item_tr, dict):
                                loc_tr = item_tr.setdefault(loc_key, {})
                                if isinstance(loc_tr, dict):
                                    loc_tr[field_name] = clean_val[:4000]
                        for ref_id, tags_list in tag_buckets.items():
                            target_item = by_id.get(ref_id)
                            if target_item is not None and tags_list:
                                item_tr = target_item.setdefault("translations", {})
                                if isinstance(item_tr, dict):
                                    loc_tr = item_tr.setdefault(loc_key, {})
                                    if isinstance(loc_tr, dict):
                                        loc_tr[CatalogGeneratableField.TAGS.value] = tags_list[:10]

                await self._emit(
                    ctx,
                    kind=HarnessEventKind.THINKING,
                    step_index=4,
                    message=(
                        f"Traducción de catálogo '{sec.title or sec.section_id}' completada vía "
                        "Google Cloud Translation API (0 tokens LLM)."
                    ),
                )
                return
            except ProviderExecutionError as exc:
                await self._emit(
                    ctx,
                    kind=HarnessEventKind.WARNING,
                    step_index=4,
                    message=f"Cloud Translation API no disponible para catálogo ({exc}); usando fallback LLM.",
                )

        payload_obj = {
            "source_locale": bp.default_locale.value,
            "target_locales": secondary_locales,
            "section_title": sec.title,
            "fields_to_translate": sorted(allowed_fields),
            "items": payload_items,
        }
        prompt = (
            "Translate the section title and ONLY the listed `fields_to_translate` for each catalog item "
            f"from '{bp.default_locale.value}' into {secondary_locales}.\n"
            "Do NOT invent fields outside `fields_to_translate`. Preserve proper nouns when appropriate.\n"
            'Return ONLY valid JSON: {"section_title": {"<loc>": "..."}, '
            '"items": [{"id": "<id>", "<loc>": {"<field>": "..."}}]}\n'
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('catalog_i18n', json.dumps(payload_obj, ensure_ascii=False))}"
        )
        try:
            data = await self._invoke_creation_json(
                ctx,
                step_index=4,
                widget_id="harness-catalog-i18n",
                system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                    "You are a precise multilingual catalog translator. Output strict JSON only."
                ),
                prompt=prompt,
                max_output_tokens=8192,
                temperature=0.1,
                mechanical=True,
            )
        except (ProviderExecutionError, ValueError) as exc:
            await self._emit(
                ctx,
                kind=HarnessEventKind.WARNING,
                step_index=4,
                message=f"Traducción de catálogo '{sec.title or sec.section_id}' omitida ({exc}).",
            )
            return

        if isinstance(data.get("section_title"), dict):
            sec_map = ctx.section_titles_i18n.setdefault(sec.section_id, {})
            if sec.title.strip():
                sec_map.setdefault(bp.default_locale.value, sec.title.strip()[:200])
            for loc_key in secondary_locales:
                tr_title = data["section_title"].get(loc_key)
                if isinstance(tr_title, str) and tr_title.strip():
                    sec_map.setdefault(loc_key, tr_title.strip()[:200])

        if not allowed_fields:
            return
        raw_items = data.get("items") if isinstance(data.get("items"), list) else []
        for entry in raw_items:
            if not isinstance(entry, dict):
                continue
            iid = str(entry.get("id") or entry.get("item_id") or "").strip()
            target_item = by_id.get(iid)
            if target_item is None:
                continue
            item_translations = target_item.get("translations")
            if not isinstance(item_translations, dict):
                item_translations = {}
                target_item["translations"] = item_translations
            for loc_key in secondary_locales:
                loc_data = entry.get(loc_key)
                if not isinstance(loc_data, dict):
                    continue
                cleaned_loc: dict[str, Any] = {}
                for field_name in allowed_fields:
                    val = loc_data.get(field_name)
                    if field_name == CatalogGeneratableField.TAGS.value:
                        if isinstance(val, list):
                            cleaned_tags = [str(t).strip()[:80] for t in val if str(t).strip()][:10]
                            if cleaned_tags:
                                cleaned_loc[field_name] = cleaned_tags
                    elif isinstance(val, str) and val.strip():
                        cleaned_loc[field_name] = val.strip()[:4000]
                if cleaned_loc:
                    existing_loc = item_translations.get(loc_key)
                    if isinstance(existing_loc, dict):
                        existing_loc.update(cleaned_loc)
                    else:
                        item_translations[loc_key] = cleaned_loc

    @staticmethod
    def _parse_compiled_evaluator_payload(
        data: dict[str, Any],
        *,
        section_title: str,
        fallback_prompt: str,
        supports_comparison: bool,
        explicit_criteria: list[EvaluatorCriterionSpec],
    ) -> tuple[list[DecisionQuestionSpec], EvaluatorInputSchema | None, str, str]:
        compiled: list[DecisionQuestionSpec] = []
        seen_qids: set[str] = set()
        raw_qs = data.get("decision_questions") if isinstance(data, dict) else []
        if isinstance(raw_qs, list):
            for idx, item in enumerate(raw_qs[:15]):
                if not isinstance(item, dict):
                    continue
                qid = _snake_id(str(item.get("question_id") or f"q_{idx + 1}"), f"q_{idx + 1}")
                if qid in seen_qids:
                    qid = f"{qid}_{idx + 1}"
                seen_qids.add(qid)
                raw_role = str(item.get("criterion_role") or "component").strip().lower()
                if raw_role not in {r.value for r in DecisionCriterionRole}:
                    raw_role = DecisionCriterionRole.COMPONENT.value
                q_type = str(item.get("type") or "score").strip().lower()
                default_weight = 0.0 if raw_role in {"alert", "verdict"} else 1.0
                weight_val = item.get("weight")
                if weight_val is None and idx < len(explicit_criteria):
                    weight_val = explicit_criteria[idx].weight
                try:
                    weight = max(0.0, float(weight_val if weight_val is not None else default_weight))
                except (TypeError, ValueError):
                    weight = default_weight
                if raw_role == DecisionCriterionRole.COMPONENT.value and weight <= 0.0:
                    weight = 1.0
                cand = {
                    "question_id": qid,
                    "type": q_type,
                    "criterion_role": raw_role,
                    "label": str(item.get("label") or item.get("title_es") or item.get("instructions") or qid)[:120],
                    "title_es": str(item.get("title_es") or item.get("label") or qid)[:120],
                    "title_en": str(item.get("title_en") or item.get("label") or qid)[:120],
                    "weight": weight,
                    "instructions": str(item.get("instructions") or fallback_prompt or section_title)[:4000],
                    "noul_true_description": item.get("noul_true_description"),
                    "noul_false_description": item.get("noul_false_description"),
                    "choice_criteria": item.get("choice_criteria"),
                    "score_criteria": item.get("score_criteria"),
                }
                try:
                    compiled.append(DecisionQuestionSpec.model_validate(cand))
                except ValidationError:
                    continue

        parsed_schema: EvaluatorInputSchema | None = None
        if isinstance(data, dict) and isinstance(data.get("evaluator_input_schema"), dict):
            try:
                raw_schema = dict(data["evaluator_input_schema"])
                if supports_comparison:
                    raw_schema["supports_comparison"] = True
                parsed_schema = EvaluatorInputSchema.model_validate(raw_schema)
            except ValidationError as exc:
                logger.debug("Skipping invalid evaluator_input_schema for %s: %s", section_title, exc)

        summary_es = str(data.get("summary_es") or "").strip()[:600] if isinstance(data, dict) else ""
        summary_en = str(data.get("summary_en") or "").strip()[:600] if isinstance(data, dict) else ""
        return compiled, parsed_schema, summary_es, summary_en

    async def compile_evaluator_rubric(
        self,
        body: CompileEvaluatorRubricRequest,
    ) -> CompileEvaluatorRubricResponse:
        """Compile an admin rubric/instructions into editable weighted criteria and input schema."""
        creation_conn = self._resolve_optional_connection(
            body.creation_connection_id, ConnectionRole.CREATION
        )
        if creation_conn is not None:
            provider = GenerativeProvider(creation_conn.provider)
            model_name = creation_conn.model_name
            effort = creation_conn.reasoning_effort
            ok, miss = check_connection_ready(
                creation_conn.provider,
                endpoint_url=creation_conn.endpoint_url,
                model_name=model_name,
                api_key=creation_conn.api_key,
                cloudflare_account_id=creation_conn.cloudflare_account_id,
                gcp_project_id=creation_conn.gcp_project_id,
                settings=self.settings,
            )
        else:
            provider = self.settings.creation_default_provider
            model_name = (
                self.settings.creation_default_model.strip()
                or self.gateway.generative_gateway.default_model_for(
                    provider, InferencePlane.CONTROL_PLANE, ModelTier.HIGH
                )
            )
            effort = self.settings.creation_default_effort
            ok, miss = check_generative_provider_ready(
                self.settings, provider, vault_service=self.vault_service
            )
            if not model_name.strip():
                ok = False
                if "MODEL_NAME" not in miss:
                    miss.append("MODEL_NAME")
        if not ok:
            raise DomainError(
                f"Motor de Creación ({provider.value}) no configurado: faltan {', '.join(miss)}.",
                status_code=422,
                error_code="missing_prerequisites",
                details={"missing": miss},
            )
        effort = clamp_reasoning_effort(
            model_name,
            effort,
            model_tier=ModelTier.HIGH,
            provider=provider.value,
        )

        ref_parts: list[str] = []
        for src in body.reference_sources[:6]:
            try:
                res = await self.site_service.ingestion_service.extract_source(src)
                if res.cleaned_markdown.strip():
                    ref_parts.append(f"[{src.title or src.source_id}]\n{res.cleaned_markdown[:2500]}")
            except (DomainError, ProviderExecutionError, ValueError, OSError):
                continue
        combined_rubric = "\n\n".join(
            part
            for part in (
                body.rubric_markdown.strip(),
                *ref_parts,
            )
            if part
        )[:8000]

        web_mode_hint = (
            "Live web URL fetch / search enrichment is ENABLED: design a clean UNIFIED input schema "
            "(1 main `item_or_url` textarea/text field accepting URL, model name, or specs + at most 2 compact context fields like price/profile)."
            if (body.enable_url_fetch or body.enable_web_search)
            else "Design domain-tailored visitor input fields matching the rubric."
        )
        prompt = (
            "Compile weighted System 1 decision criteria and adaptive visitor input schema from this evaluation rubric.\n"
            f"{web_mode_hint}\n"
            "Classify every criterion with `criterion_role` in ['component', 'alert', 'verdict'].\n"
            "Return ONLY valid JSON matching the expected output contract.\n\n"
            f"Section title: {body.section_title}\n"
            f"Instructions: {body.instructions}\n"
            f"Decisions summary: {body.decisions_prompt}\n"
            f"Supports A vs B comparison: {body.supports_comparison}\n"
            f"Rubric and references:\n{ControlPlaneStructuredHarness.wrap_untrusted_source('rubric', combined_rubric)}"
        )
        req = GenerativeSynthesisRequest(
            site_id="compile-rubric",
            widget_id="compile-rubric",
            plane=InferencePlane.CONTROL_PLANE,
            connection_id=creation_conn.connection_id if creation_conn else body.creation_connection_id,
            provider=provider,
            model_name=model_name,
            model_tier=ModelTier.HIGH,
            reasoning_effort=effort,
            use_vertex_ai=(provider == GenerativeProvider.VERTEX_AI),
            system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                self.skills.build_system_instruction(
                    HarnessSkillId.SYSTEM1_RUBRIC,
                    base_instruction="Design weighted calibrated System 1 decision questions with criterion_role and adaptive input schema. Output strict JSON only.",
                    include_output_contract=True,
                )
            ),
            prompt=prompt,
            temperature=0.15,
            max_output_tokens=6144,
            fallback_providers=[],
            use_cache=False,
        )
        parsed, _ = await ControlPlaneStructuredHarness.invoke_json_with_repair(
            self.gateway,
            req,
            max_repair_attempts=1,
        )
        compiled_qs, eval_schema, summary_es, summary_en = self._parse_compiled_evaluator_payload(
            parsed,
            section_title=body.section_title or "Evaluador",
            fallback_prompt=body.decisions_prompt or body.instructions,
            supports_comparison=body.supports_comparison,
            explicit_criteria=[],
        )
        if eval_schema is None:
            eval_schema = EvaluatorInputSchema(supports_comparison=body.supports_comparison)
        criteria = [
            EvaluatorCriterionSpec(question=q, weight=q.weight)
            for q in compiled_qs
        ]
        return CompileEvaluatorRubricResponse(
            criteria=criteria,
            evaluator_input_schema=eval_schema,
            summary_es=summary_es or f"{len(criteria)} criterios compilados.",
            summary_en=summary_en or f"{len(criteria)} compiled criteria.",
        )

    async def _step_5_compile_evaluators(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        q_by_sec: dict[str, list[DecisionQuestionSpec]] = {}
        sum_by_sec: dict[str, str] = {}
        img_by_sec: dict[str, list[MultimodalAttachment]] = {}

        for sec in ctx.special_sections:
            if sec.kind != SpecialSectionKind.EVALUATOR:
                continue
            cfg = sec.evaluator_config or EvaluatorSectionConfig(
                decisions_prompt=sec.instructions or sec.title
            )
            if ctx.is_iteration and ctx.existing_spec is not None and ctx.prior_blueprint is not None:
                prev_sec = next(
                    (
                        s
                        for s in ctx.prior_blueprint.special_sections
                        if s.section_id == sec.section_id and s.kind == SpecialSectionKind.EVALUATOR
                    ),
                    None,
                )
                prev_binding = next(
                    (
                        b
                        for b in ctx.existing_spec.inference_bindings
                        if b.section_id == sec.section_id
                        and b.engine_type == InferenceEngineType.DECISION_MODEL
                        and b.decision_questions
                    ),
                    None,
                )
                prev_cfg = prev_sec.evaluator_config if prev_sec else None
                unchanged = (
                    prev_sec is not None
                    and prev_binding is not None
                    and prev_sec.instructions.strip() == sec.instructions.strip()
                    and (prev_cfg.decisions_prompt.strip() if prev_cfg else "") == cfg.decisions_prompt.strip()
                    and (prev_cfg.rubric_markdown.strip() if prev_cfg else "") == cfg.rubric_markdown.strip()
                    and [r.source_id for r in prev_sec.reference_sources] == [r.source_id for r in sec.reference_sources]
                    and (prev_cfg.supports_comparison if prev_cfg else False) == cfg.supports_comparison
                    and (prev_cfg.criteria if prev_cfg else []) == cfg.criteria
                )
                if unchanged and prev_binding is not None:
                    q_by_sec[sec.section_id] = list(prev_binding.decision_questions)
                    if prev_binding.evaluator_input_schema is not None:
                        ctx.evaluator_schemas_by_section[sec.section_id] = prev_binding.evaluator_input_schema
                    sum_by_sec[sec.section_id] = prev_binding.reference_context_text or cfg.stored_reference_summary or ""
                    img_by_sec[sec.section_id] = list(prev_binding.reference_images)
                    continue
            extracted_docs, eval_images = await self._extract_sources_list(
                ctx, sec.reference_sources, step_index=5
            )
            ref_text = "\n\n".join(
                f"[{s.title or s.source_id}]\n{r.cleaned_markdown[:2200]}"
                for s, r in extracted_docs
                if r.cleaned_markdown.strip()
            )
            combined_ref = "\n\n".join(
                p for p in (cfg.rubric_markdown.strip(), ref_text, cfg.stored_reference_summary.strip()) if p
            )
            summary_text = combined_ref[:6000]
            sum_by_sec[sec.section_id] = summary_text
            img_by_sec[sec.section_id] = eval_images[:4]

            # Preserve explicit admin-authored/compiled criteria when present!
            if cfg.criteria:
                preserved_qs: list[DecisionQuestionSpec] = []
                for crit in cfg.criteria:
                    q = crit.question.model_copy(update={"weight": crit.weight})
                    preserved_qs.append(q)
                q_by_sec[sec.section_id] = preserved_qs
                if cfg.evaluator_input_schema is not None:
                    eval_schema = cfg.evaluator_input_schema
                    if cfg.supports_comparison and not eval_schema.supports_comparison:
                        eval_schema = eval_schema.model_copy(update={"supports_comparison": True})
                    ctx.evaluator_schemas_by_section[sec.section_id] = eval_schema
                continue

            web_cfg = cfg.web_context_config
            web_mode_hint = (
                "Live web URL fetch / search enrichment is ENABLED: keep `evaluator_input_schema` unified "
                "(1 main `item_or_url` field + max 2 short context fields)."
                if (web_cfg.enable_url_fetch or web_cfg.enable_web_search)
                else ""
            )
            prompt = (
                "Compile weighted System 1 decision criteria for the public evaluator widget. "
                "Classify every criterion with `criterion_role` ('component', 'alert', or 'verdict'). "
                f"{web_mode_hint}\n"
                "Return ONLY valid JSON:\n"
                '{"decision_questions": [{"question_id": "fit_score", "type": "score", "criterion_role": "component", "label": "Global Fit", "title_es": "...", "title_en": "...", "weight": 2.0, "instructions": "...", "noul_true_description": null, "noul_false_description": null, "choice_criteria": null, "score_criteria": ["Weak", "Medium", "Strong"]}]}\n\n'
                f"Section title: {sec.title}\n"
                f"Instructions: {sec.instructions}\n"
                f"Decisions to perform: {cfg.decisions_prompt}\n"
                f"Reference docs & rubric:\n{ControlPlaneStructuredHarness.wrap_untrusted_source('eval_refs', summary_text[:5000])}"
            )
            data = await self._invoke_creation_json(
                ctx,
                step_index=5,
                widget_id="harness-evaluator",
                system_instruction=self.skills.build_system_instruction(
                    HarnessSkillId.SYSTEM1_RUBRIC,
                    base_instruction="Design weighted calibrated System 1 decision questions and adaptive input schema. Output strict JSON only.",
                    include_output_contract=False,
                ),
                prompt=prompt,
                multimodal_refs=eval_images[:3],
                max_output_tokens=6144,
            )
            compiled, parsed_schema, _, _ = self._parse_compiled_evaluator_payload(
                data,
                section_title=sec.title,
                fallback_prompt=cfg.decisions_prompt or sec.instructions,
                supports_comparison=cfg.supports_comparison,
                explicit_criteria=cfg.criteria,
            )
            if parsed_schema is not None:
                ctx.evaluator_schemas_by_section[sec.section_id] = parsed_schema
            if sec.section_id not in ctx.evaluator_schemas_by_section and cfg.evaluator_input_schema is not None:
                ctx.evaluator_schemas_by_section[sec.section_id] = cfg.evaluator_input_schema

            if not compiled:
                compiled.append(
                    DecisionQuestionSpec(
                        question_id="overall_alignment",
                        type=DecisionQuestionType.SCORE,
                        criterion_role=DecisionCriterionRole.COMPONENT,
                        label=sec.title[:120],
                        title_es=sec.title[:120],
                        title_en=sec.title[:120],
                        weight=1.0,
                        instructions=cfg.decisions_prompt or sec.instructions or bp.site_title,
                        score_criteria=["Weak", "Medium", "Strong"],
                    )
                )
            q_by_sec[sec.section_id] = compiled

        ctx.evaluator_questions_by_section = q_by_sec
        ctx.evaluator_summary_by_section = sum_by_sec
        ctx.evaluator_images_by_section = img_by_sec
        total_questions = sum(len(qs) for qs in q_by_sec.values())
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=5,
            message=(
                f"Evaluadores System 1 compilados: {len(q_by_sec)} evaluador(es) "
                f"con {total_questions} criterio(s) ponderado(s)."
            ),
        )

    async def _step_6_index_rag_sections(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        rag_indexes: list[RagIndexConfig] = []
        all_indexed_chunks: list[dict[str, Any]] = []
        rag_images: dict[str, list[MultimodalAttachment]] = {}

        for sec in ctx.special_sections:
            if sec.kind == SpecialSectionKind.RAG:
                cfg = sec.rag_config or RagSectionConfig(
                    rag_index_id=f"rag_{_snake_id(sec.section_id, 'assistant')}",
                    task_guardrail_instructions=sec.instructions,
                )
                index_id = cfg.rag_index_id or f"rag_{_snake_id(sec.section_id, 'assistant')}"
                extracted_docs, sec_images = await self._extract_sources_list(
                    ctx, sec.reference_sources, step_index=6
                )
                rag_images[sec.section_id] = sec_images[:4]
                raw_chunks: list[dict[str, Any]] = []
                for src, res in extracted_docs:
                    if not res.chunks and res.cleaned_markdown.strip():
                        for ch in chunk_markdown_by_sections(src.source_id, res.cleaned_markdown):
                            raw_chunks.append(
                                {
                                    "chunk_id": f"{sec.section_id}-{ch.chunk_id}",
                                    "site_id": bp.site_id,
                                    "section_id": sec.section_id,
                                    "rag_index_id": index_id,
                                    "source_id": src.source_id,
                                    "section_title": ch.section_title,
                                    "text": ch.text,
                                    "content_sha256": ch.content_sha256,
                                }
                            )
                    else:
                        for idx, ch in enumerate(res.chunks):
                            raw_chunks.append(
                                {
                                    "chunk_id": f"{sec.section_id}-{ch.chunk_id}-{idx}",
                                    "site_id": bp.site_id,
                                    "section_id": sec.section_id,
                                    "rag_index_id": index_id,
                                    "source_id": src.source_id,
                                    "section_title": ch.section_title,
                                    "text": ch.text,
                                    "content_sha256": ch.content_sha256,
                                }
                            )
                if not raw_chunks:
                    fallback_text = (
                        f"{sec.title}: {sec.instructions or bp.site_description or bp.site_title}"
                    )
                    raw_chunks.append(
                        {
                            "chunk_id": f"{sec.section_id}-overview",
                            "site_id": bp.site_id,
                            "section_id": sec.section_id,
                            "rag_index_id": index_id,
                            "source_id": f"section:{sec.section_id}",
                            "section_title": sec.title,
                            "text": fallback_text,
                            "content_sha256": hashlib.sha256(
                                fallback_text.encode("utf-8")
                            ).hexdigest(),
                        }
                    )
                indexed = await self.site_service._index_site_rag_chunks(
                    bp.site_id,
                    raw_chunks,
                    connection_id=bp.web_connection_id,
                    section_id=sec.section_id,
                    rag_index_id=index_id,
                )
                all_indexed_chunks.extend(indexed)
                rag_indexes.append(
                    RagIndexConfig(
                        index_id=index_id,
                        collection_name=f"sites/{bp.site_id}/rag_chunks",
                        section_id=sec.section_id,
                        source_ids=[s.source_id for s in sec.reference_sources],
                    )
                )
            elif sec.kind == SpecialSectionKind.SYNC_SOURCES and sec.sync_config is not None:
                extracted_docs, _ = await self._extract_sources_list(
                    ctx, sec.sync_config.source_urls, step_index=6
                )
                sync_chunks: list[dict[str, Any]] = []
                for src, res in extracted_docs:
                    for idx, ch in enumerate(res.chunks):
                        sync_chunks.append(
                            {
                                "chunk_id": f"{sec.section_id}-{ch.chunk_id}-{idx}",
                                "site_id": bp.site_id,
                                "section_id": sec.section_id,
                                "rag_index_id": f"sync_{sec.section_id}",
                                "source_id": src.source_id,
                                "section_title": ch.section_title,
                                "text": ch.text,
                                "content_sha256": ch.content_sha256,
                            }
                        )
                if sync_chunks:
                    indexed = await self.site_service._index_site_rag_chunks(
                        bp.site_id,
                        sync_chunks,
                        connection_id=bp.web_connection_id,
                        section_id=sec.section_id,
                        rag_index_id=f"sync_{sec.section_id}",
                    )
                    all_indexed_chunks.extend(indexed)
                delta = _interval_delta(sec.sync_config.sync_interval)
                if delta is not None:
                    sec.sync_config = sec.sync_config.model_copy(
                        update={"next_sync_at": datetime.now(UTC) + delta}
                    )

        ctx.rag_indexes = rag_indexes
        ctx.rag_chunks = all_indexed_chunks
        ctx.rag_images_by_section = rag_images
        await self._emit(
            ctx,
            kind=HarnessEventKind.THINKING,
            step_index=6,
            message=(
                f"Indexación completada: {len(rag_indexes)} índice(s) RAG "
                f"y {len(all_indexed_chunks)} fragmento(s) vectorizados."
            ),
        )

    async def _step_7_publish_and_version(self, ctx: _HarnessRunContext) -> None:
        bp = ctx.blueprint
        existing_spec = self.site_service.registry.specs.get(bp.site_id)
        next_version = (existing_spec.version + 1) if existing_spec else 1
        preserved_is_root = existing_spec.is_root_portfolio if existing_spec else False
        preserved_maintenance = existing_spec.maintenance_mode if existing_spec else False

        effective_target = (
            bp.deployment_target
            if existing_spec is None
            else existing_spec.deployment_target
        )
        custom_domain = (
            ctx.request.custom_domain
            or (existing_spec.custom_domain if existing_spec else None)
        )

        # Persist catalog collections in registry (+ Firestore when configured)
        col_names = [c.collection_name for c in ctx.collections]
        self.site_service.registry.ensure_site_collections(bp.site_id, col_names)
        for col_name, items in ctx.catalog_docs_by_collection.items():
            self.site_service.registry.collections[bp.site_id][col_name] = list(items)
            if self.site_service.firestore.is_remote_enabled():
                for item in items:
                    await self.site_service.firestore.upsert_document(
                        firestore_collection_item_doc_path(
                            bp.site_id, col_name, str(item["id"])
                        ),
                        item,
                    )

        # Build InferenceBindings & ComponentSpecs per SpecialSection
        sec_map = {s.section_id: s for s in ctx.special_sections}
        bindings: list[InferenceBinding] = []
        comp_by_section: dict[str, ComponentSpec] = {}
        updated_special_sections: list[SpecialSectionSpec] = []

        def _localized_section_titles(sec_obj: SpecialSectionSpec) -> tuple[str, str]:
            base_clean = sanitize_public_copy(sec_obj.title)
            loc_map = ctx.section_titles_i18n.get(sec_obj.section_id) or {}
            default_loc_val = bp.default_locale.value
            if default_loc_val == LocaleCode.ES.value:
                es_t = base_clean or sanitize_public_copy(str(loc_map.get("es") or ""))
                en_t = sanitize_public_copy(str(loc_map.get("en") or "")) or base_clean
            elif default_loc_val == LocaleCode.EN.value:
                es_t = sanitize_public_copy(str(loc_map.get("es") or "")) or base_clean
                en_t = base_clean or sanitize_public_copy(str(loc_map.get("en") or ""))
            else:
                es_t = sanitize_public_copy(str(loc_map.get("es") or "")) or base_clean
                en_t = sanitize_public_copy(str(loc_map.get("en") or "")) or base_clean
            return es_t, en_t

        for sec in ctx.special_sections:
            binding_id = f"bind-{sec.section_id}"
            title_es, title_en = _localized_section_titles(sec)
            if sec.kind == SpecialSectionKind.CATALOG:
                cfg = sec.catalog_config or CatalogSectionConfig(mode=CatalogMode.AI_AUTO)
                col_name = _snake_id(cfg.collection_name or sec.section_id, f"catalog_{sec.section_id}")
                bindings.append(
                    InferenceBinding(
                        binding_id=binding_id,
                        widget_id=sec.section_id,
                        plane=InferencePlane.DATA_PLANE,
                        engine_type=InferenceEngineType.DATABASE_ONLY,
                        section_id=sec.section_id,
                        primary_provider="firestore_native",
                        model_name="firestore-native",
                        system_instructions=sec.instructions,
                        rate_limit=RateLimitPolicy(
                            requests_per_minute=bp.visitor_rate_limit_per_min,
                            requests_per_day=max(bp.visitor_rate_limit_per_min * 60, 1000),
                        ),
                    )
                )
                comp_by_section[sec.section_id] = ComponentSpec(
                    component_id=f"comp-{sec.section_id}",
                    widget_id=sec.section_id,
                    component_kind="CatalogIsland",
                    engine_type=InferenceEngineType.DATABASE_ONLY,
                    binding_id=binding_id,
                    collection_name=col_name,
                    props={
                        "section_id": sec.section_id,
                        "title": title_en if bp.default_locale == LocaleCode.EN else title_es,
                        "title_es": title_es,
                        "title_en": title_en,
                        "instructions": sec.instructions,
                        "mode": cfg.mode.value,
                        "collection_name": col_name,
                        "detail_modal_mode": cfg.detail_modal_mode,
                        "supported_locales": [loc.value for loc in bp.supported_locales],
                        "default_locale": bp.default_locale.value,
                    },
                )
                updated_special_sections.append(sec)

            elif sec.kind == SpecialSectionKind.EVALUATOR:
                cfg = sec.evaluator_config or EvaluatorSectionConfig(decisions_prompt=sec.title)
                compiled_qs = ctx.evaluator_questions_by_section.get(sec.section_id, [])
                eval_schema = ctx.evaluator_schemas_by_section.get(sec.section_id) or cfg.evaluator_input_schema
                if eval_schema is None and cfg.supports_comparison:
                    eval_schema = EvaluatorInputSchema(supports_comparison=True)
                elif eval_schema is not None and cfg.supports_comparison and not eval_schema.supports_comparison:
                    eval_schema = eval_schema.model_copy(update={"supports_comparison": True})
                ref_summary = ctx.evaluator_summary_by_section.get(sec.section_id, "")
                eval_imgs = ctx.evaluator_images_by_section.get(sec.section_id, [])
                bindings.append(
                    InferenceBinding(
                        binding_id=binding_id,
                        widget_id=sec.section_id,
                        plane=InferencePlane.DATA_PLANE,
                        engine_type=InferenceEngineType.DECISION_MODEL,
                        connection_id=bp.decision_connection_id,
                        connection_name=bp.decision_connection_name,
                        section_id=sec.section_id,
                        primary_provider=ctx.decision_provider.value,
                        model_name=ctx.decision_model,
                        system_instructions=sec.instructions or cfg.decisions_prompt,
                        decision_questions=compiled_qs,
                        evaluator_input_schema=eval_schema,
                        reference_context_text=ref_summary or None,
                        reference_images=eval_imgs,
                        pass_images_at_runtime=cfg.pass_images_at_runtime,
                        web_context_config=cfg.web_context_config,
                        rate_limit=RateLimitPolicy(
                            requests_per_minute=bp.visitor_rate_limit_per_min,
                            requests_per_day=max(bp.visitor_rate_limit_per_min * 60, 1000),
                        ),
                    )
                )
                comp_by_section[sec.section_id] = ComponentSpec(
                    component_id=f"comp-{sec.section_id}",
                    widget_id=sec.section_id,
                    component_kind="SemaphoreEvaluator",
                    engine_type=InferenceEngineType.DECISION_MODEL,
                    binding_id=binding_id,
                    evaluator_input_schema=eval_schema,
                    props={
                        "section_id": sec.section_id,
                        "title": title_en if bp.default_locale == LocaleCode.EN else title_es,
                        "title_es": title_es,
                        "title_en": title_en,
                        "instructions": sec.instructions,
                        "decisions_prompt": cfg.decisions_prompt,
                        "criteria": [q.model_dump(mode="json") for q in compiled_qs],
                        "sample_input_es": cfg.sample_input_es,
                        "sample_input_en": cfg.sample_input_en,
                        "supported_locales": [loc.value for loc in bp.supported_locales],
                        "default_locale": bp.default_locale.value,
                    },
                )
                updated_special_sections.append(
                    sec.model_copy(
                        update={
                            "evaluator_config": cfg.model_copy(
                                update={
                                    "stored_reference_summary": ref_summary or "",
                                    "evaluator_input_schema": eval_schema,
                                }
                            )
                        }
                    )
                )

            elif sec.kind == SpecialSectionKind.RAG:
                cfg = sec.rag_config or RagSectionConfig(
                    rag_index_id=f"rag_{_snake_id(sec.section_id, 'assistant')}",
                    task_guardrail_instructions=sec.instructions,
                )
                rag_id = cfg.rag_index_id or f"rag_{_snake_id(sec.section_id, 'assistant')}"
                rag_imgs = ctx.rag_images_by_section.get(sec.section_id, [])
                rag_sys_instr = sec.instructions or cfg.task_guardrail_instructions
                if cfg.latex_pdf_mode or cfg.rag_mode == RagMode.LATEX_DOCUMENT:
                    rag_sys_instr = self.skills.build_system_instruction(
                        HarnessSkillId.LATEX_CV,
                        base_instruction=rag_sys_instr,
                        include_output_contract=True,
                    )
                bindings.append(
                    InferenceBinding(
                        binding_id=binding_id,
                        widget_id=sec.section_id,
                        plane=InferencePlane.DATA_PLANE,
                        engine_type=InferenceEngineType.GENERATIVE_RAG,
                        connection_id=bp.web_connection_id,
                        connection_name=bp.web_connection_name,
                        connection_ids=list(bp.web_connection_ids),
                        connection_names=list(bp.web_connection_names),
                        section_id=sec.section_id,
                        primary_provider=ctx.web_provider.value,
                        model_name=ctx.web_model,
                        reasoning_effort=ctx.web_effort,
                        use_vertex_ai=(ctx.web_provider == GenerativeProvider.VERTEX_AI),
                        system_instructions=rag_sys_instr[:4000],
                        rag_mode=cfg.rag_mode,
                        latex_pdf_mode=cfg.latex_pdf_mode,
                        latex_template=cfg.latex_template,
                        reference_images=rag_imgs,
                        pass_images_at_runtime=cfg.pass_images_at_runtime,
                        task_guardrail_instructions=cfg.task_guardrail_instructions or sec.instructions,
                        guardrail_system1_enabled=cfg.guardrail_system1_enabled,
                        guardrail_connection_id=(cfg.guardrail_connection_id or bp.guardrail_connection_id),
                        guardrail_failure_policy=cfg.guardrail_failure_policy,
                        web_context_config=cfg.web_context_config,
                        include_sync_sources=cfg.include_sync_sources,
                        rag_collection=rag_id,
                        max_output_tokens=(
                            16384
                            if (cfg.latex_pdf_mode or cfg.rag_mode == RagMode.LATEX_DOCUMENT)
                            else 8192
                        ),
                        rate_limit=RateLimitPolicy(
                            requests_per_minute=bp.visitor_rate_limit_per_min,
                            requests_per_day=max(bp.visitor_rate_limit_per_min * 60, 1000),
                        ),
                    )
                )
                comp_by_section[sec.section_id] = ComponentSpec(
                    component_id=f"comp-{sec.section_id}",
                    widget_id=sec.section_id,
                    component_kind="RagSynthesisBox",
                    engine_type=InferenceEngineType.GENERATIVE_RAG,
                    binding_id=binding_id,
                    rag_mode=cfg.rag_mode,
                    latex_pdf_mode=cfg.latex_pdf_mode,
                    props={
                        "section_id": sec.section_id,
                        "title": title_en if bp.default_locale == LocaleCode.EN else title_es,
                        "title_es": title_es,
                        "title_en": title_en,
                        "instructions": sec.instructions,
                        "rag_index_id": rag_id,
                        "rag_mode": cfg.rag_mode.value,
                        "latex_pdf_mode": cfg.latex_pdf_mode,
                        "task_guardrail_instructions": cfg.task_guardrail_instructions or sec.instructions,
                        "guardrail_system1_enabled": cfg.guardrail_system1_enabled,
                        "guardrail_failure_policy": cfg.guardrail_failure_policy.value,
                        "supported_locales": [loc.value for loc in bp.supported_locales],
                        "default_locale": bp.default_locale.value,
                    },
                )
                updated_special_sections.append(sec)

            else:
                updated_special_sections.append(sec)

        # Assemble PageBlockSpec + compatibility PageSectionSpec
        page_blocks: list[PageBlockSpec] = []
        compat_sections: list[PageSectionSpec] = []
        for idx, raw_blk in enumerate(ctx.planned_blocks):
            kind = PageBlockKind(raw_blk["kind"])
            if kind == PageBlockKind.FREE_HTML:
                page_blocks.append(
                    PageBlockSpec(
                        block_id=raw_blk["block_id"],
                        kind=PageBlockKind.FREE_HTML,
                        order=idx,
                        source_section_id=raw_blk.get("source_section_id"),
                        html_i18n=dict(raw_blk.get("html_i18n") or {}),
                        scoped_css=str(raw_blk.get("scoped_css") or ""),
                    )
                )
            elif kind == PageBlockKind.SPECIAL_SLOT:
                slot_id = str(raw_blk.get("slot_section_id") or "")
                comp = comp_by_section.get(slot_id)
                sec_obj = sec_map.get(slot_id)
                if comp is None or sec_obj is None:
                    continue
                page_blocks.append(
                    PageBlockSpec(
                        block_id=raw_blk["block_id"],
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=idx,
                        slot_section_id=slot_id,
                        component=comp,
                    )
                )
                sec_title_es, sec_title_en = _localized_section_titles(sec_obj)
                compat_sections.append(
                    PageSectionSpec(
                        section_id=slot_id,
                        order=idx,
                        title_i18n={
                            LocaleCode.ES.value: sec_title_es,
                            LocaleCode.EN.value: sec_title_en,
                        },
                        layout_variant="interactive-island",
                        components=[comp],
                    )
                )
            elif kind == PageBlockKind.SANDBOX_IFRAME:
                sb_cfg = SandboxIframeConfig(
                    enabled=True,
                    html_content=str(raw_blk.get("html_content") or ""),
                    title_es=raw_blk.get("title_es"),
                    title_en=raw_blk.get("title_en"),
                    frameless=bool(raw_blk.get("frameless", False)),
                    height_px=int(raw_blk.get("height_px") or 320),
                )
                page_blocks.append(
                    PageBlockSpec(
                        block_id=raw_blk["block_id"],
                        kind=PageBlockKind.SANDBOX_IFRAME,
                        order=idx,
                        sandbox_iframe=sb_cfg,
                    )
                )

        default_loc = bp.default_locale.value
        es_copy = ctx.i18n_copy.get("es") or {"site_title": bp.site_title, "meta_description": ctx.site_description or bp.site_title}
        en_copy = ctx.i18n_copy.get("en") or {"site_title": bp.site_title, "meta_description": ctx.site_description or bp.site_title}
        page = PageSpec(
            page_id="home",
            slug="/",
            title_i18n={
                "es": es_copy.get("site_title", bp.site_title),
                "en": en_copy.get("site_title", bp.site_title),
            },
            meta_description_i18n={
                "es": es_copy.get("meta_description", ctx.site_description or bp.site_title),
                "en": en_copy.get("meta_description", ctx.site_description or bp.site_title),
            },
            sections=compat_sections,
            blocks=page_blocks,
        )

        # Design tokens: resolve custom style_id when set, preserve custom DESIGN.md/css_vars, or apply preset
        all_styles: list[CustomStyleTheme] = []
        style_service = getattr(self.site_service, "style_service", None)
        if style_service is not None:
            styles_resp = await style_service.list_styles()
            all_styles = list(styles_resp.styles)

        base_tokens = design_tokens_for_theme(bp.recommended_theme)
        has_custom_tokens = bool(
            bp.custom_design_md
            or bp.design_tokens.custom_design_md
            or bp.design_tokens.custom_css_vars
        )
        layout_theme_prefs = {
            "auto_system_theme": bp.design_tokens.auto_system_theme,
            "light_style_id": bp.design_tokens.light_style_id,
            "dark_style_id": bp.design_tokens.dark_style_id,
            "layout_width": bp.design_tokens.layout_width,
            "layout_density": bp.design_tokens.layout_density,
            "desktop_layout": bp.design_tokens.desktop_layout,
        }
        if has_custom_tokens:
            merged_tokens = bp.design_tokens.model_copy(
                update={
                    "theme": bp.recommended_theme,
                    "custom_design_md": bp.custom_design_md or bp.design_tokens.custom_design_md,
                    **layout_theme_prefs,
                }
            )
        elif style_service is not None and bp.style_id:
            merged_tokens = (
                await style_service.resolve_design_tokens(bp.recommended_theme, bp.style_id)
            ).model_copy(update=layout_theme_prefs)
        elif bp.design_tokens.theme == bp.recommended_theme:
            merged_tokens = bp.design_tokens
        else:
            palette = THEME_PRESETS[bp.recommended_theme]
            merged_tokens = base_tokens.model_copy(
                update={
                    "primary_color": palette.primary_color,
                    "accent_color": palette.accent_color,
                    "background_color": palette.background_color,
                    "surface_color": palette.surface_color,
                    "text_color": palette.text_color,
                    "muted_color": palette.muted_color,
                    "active_bg_color": palette.active_bg_color,
                    "active_text_color": palette.active_text_color,
                    "border_color": palette.border_color,
                    **layout_theme_prefs,
                }
            )

        active_style_id = merged_tokens.style_id or bp.style_id or bp.recommended_theme.value
        if style_service is not None:
            available_styles = style_service.filter_available_styles(
                all_styles,
                bp.selectable_style_ids,
                active_style_id,
                extra_required_ids=[
                    merged_tokens.light_style_id,
                    merged_tokens.dark_style_id,
                ],
            )
        else:
            available_styles = all_styles

        translated_by_id: dict[str, dict[str, dict[str, Any]]] = {}
        for col_docs in ctx.catalog_docs_by_collection.values():
            for rec in col_docs:
                rid = str(rec.get("item_id") or rec.get("id") or "")
                tr = rec.get("translations")
                if rid and isinstance(tr, dict) and tr:
                    translated_by_id[rid] = tr
        updated_catalog_items = [
            it.model_copy(update={"translations": translated_by_id[it.item_id]})
            if it.item_id in translated_by_id
            else it
            for it in bp.catalog_items
        ]

        for cat_item in updated_catalog_items:
            target_col = cat_item.collection_name
            if len(ctx.collections) == 1 and target_col in {"catalog", "projects"}:
                target_col = ctx.collections[0].collection_name
            self.site_service._upsert_in_memory_collection_record(
                bp.site_id,
                target_col,
                self.site_service._catalog_item_to_record(
                    cat_item.model_copy(update={"collection_name": target_col})
                ),
            )

        spec = self.site_service._with_computed_live_urls(
            SiteSpec(
                spec_id=f"spec-{bp.site_id}-v{next_version}",
                site_id=bp.site_id,
                blueprint_id=bp.blueprint_id,
                version=next_version,
                status=SiteStatus.PUBLISHED,
                subdomain=bp.subdomain,
                custom_domain=custom_domain,
                deployment_target=effective_target,
                is_root_portfolio=preserved_is_root,
                maintenance_mode=preserved_maintenance,
                supported_locales=bp.supported_locales,
                default_locale=LocaleCode(default_loc),
                design_tokens=merged_tokens,
                show_theme_selector=bp.show_theme_selector,
                selectable_style_ids=list(bp.selectable_style_ids),
                available_styles=available_styles,
                sources=[*bp.general_reference_sources, *bp.sources],
                pages=[page],
                collections=ctx.collections,
                rag_indexes=ctx.rag_indexes,
                inference_bindings=bindings,
                creation_connection_id=bp.creation_connection_id,
                creation_connection_name=bp.creation_connection_name,
                web_connection_id=bp.web_connection_id,
                web_connection_name=bp.web_connection_name,
                web_connection_ids=list(bp.web_connection_ids),
                web_connection_names=list(bp.web_connection_names),
                decision_connection_id=bp.decision_connection_id,
                decision_connection_name=bp.decision_connection_name,
                guardrail_connection_id=bp.guardrail_connection_id,
                guardrail_connection_name=bp.guardrail_connection_name,
                visitor_rate_limit_per_min=bp.visitor_rate_limit_per_min,
                media_catalogue=ctx.media_catalogue,
                i18n_dictionary={"es": es_copy, "en": en_copy},
                export_config=ExportConfig(deployment_target=effective_target),
                published_at=datetime.now(UTC),
            )
        )

        spec_report = validate_site_spec_deterministic(spec, catalog_items=bp.catalog_items)
        if not spec_report.passed:
            await self._emit(
                ctx,
                kind=HarnessEventKind.WARNING,
                step_index=7,
                message=f"Avisos del validador determinista: {spec_report.error_summary()[:600]}",
                details={"violations": [v.rule for v in spec_report.violations]},
            )

        # Save RAG chunks & sync source baselines before exposing live SiteSpec
        if ctx.rag_chunks or not ctx.rag_chunks_persisted_remotely:
            self.site_service.registry.rag_chunks[bp.site_id] = list(ctx.rag_chunks)
        fp_map = self.site_service.registry.source_fingerprints.setdefault(bp.site_id, {})
        for sid, res_dict in ctx.extracted_sources.items():
            sha = str(res_dict.get("content_sha256") or "")
            if sha:
                fp_map[sid] = sha

        ctx.run = ctx.run.model_copy(
            update={
                "status": HarnessRunStatus.COMPLETED,
                "last_completed_step": _TOTAL_STEPS,
                "resumable_from_step": _TOTAL_STEPS,
                "updated_at": datetime.now(UTC),
                "finished_at": datetime.now(UTC),
            }
        )
        await self.site_service.save_run_record(ctx.run)

        updated_bp = bp.model_copy(
            update={
                "site_description": ctx.site_description or bp.site_description,
                "design_tokens": merged_tokens,
                "collections": ctx.collections,
                "catalog_items": updated_catalog_items,
                "rag_indexes": ctx.rag_indexes,
                "special_sections": updated_special_sections,
                "inference_bindings": bindings,
                "status": SiteStatus.PUBLISHED,
                "site_id_locked": True,
                "last_run_id": ctx.run.run_id,
                "last_run_status": HarnessRunStatus.COMPLETED,
                "last_run_error": None,
                "updated_at": datetime.now(UTC),
            }
        )
        ctx.blueprint = updated_bp
        self.site_service.registry.plans[updated_bp.blueprint_id] = updated_bp
        self.site_service.registry.blueprints[updated_bp.site_id] = updated_bp
        self.site_service.registry.specs[updated_bp.site_id] = spec
        await self.site_service.publish_site_atomically(
            spec,
            change_summary=(
                "Iteración sobre sitio existente con Harness Agéntico v4"
                if ctx.is_iteration
                else "Generación y publicación con Harness Agéntico v4"
            ),
            blueprint=updated_bp,
            collection_schemas=ctx.collections,
        )

        if self.telegram is not None:
            await self.telegram.notify_site_built(spec)

        elapsed_total = max(0.0, time.monotonic() - ctx.started_mono)
        await self._emit(
            ctx,
            kind=HarnessEventKind.RUN_COMPLETED,
            step_index=_TOTAL_STEPS,
            message=f"Sitio '{spec.site_id}' publicado en versión v{spec.version} en {elapsed_total:.1f}s.",
            details={
                "run_id": ctx.run.run_id,
                "site_id": spec.site_id,
                "spec_id": spec.spec_id,
                "version": spec.version,
                "elapsed_s": round(elapsed_total, 1),
                "live_urls": spec.live_urls,
                "site_spec": spec.model_dump(mode="json"),
                "blueprint": updated_bp.model_dump(mode="json"),
            },
        )

    async def iterate_site_patch(
        self,
        site_id: str,
        body: IterateSitePatchRequest,
        *,
        on_progress: Callable[[str, dict[str, Any]], Awaitable[None] | None] | None = None,
    ) -> IterateSitePatchResponse:
        """Apply a surgical block-level AI iteration without re-running steps 2/4/5/6."""
        async def _emit_progress(phase: str, message: str, **extra: Any) -> None:
            if on_progress is None:
                return
            payload: dict[str, Any] = {"phase": phase, "message": message, **extra}
            res = on_progress("status", payload)
            if inspect.isawaitable(res):
                await res

        await _emit_progress(
            "preparing",
            "Analizando bloques y preparando contexto de iteración...",
        )
        if self.vault_service is not None:
            await self.vault_service.ensure_hydrated()
        await self.site_service._hydrate_site_from_firestore(site_id)
        spec = await self.site_service.get_published_spec(site_id)
        if not spec.pages:
            raise DomainError(
                f"Site '{site_id}' has no editable pages.",
                status_code=422,
                error_code="missing_pages",
            )

        linked_bp = self.site_service.registry.blueprints.get(site_id) or (
            self.site_service.registry.plans.get(spec.blueprint_id)
            if spec.blueprint_id
            else None
        )
        if linked_bp is None and spec.blueprint_id:
            with contextlib.suppress(DomainError):
                linked_bp = await self.site_service.get_plan(spec.blueprint_id)

        conn_id = (
            body.creation_connection_id
            or (linked_bp.creation_connection_id if linked_bp else None)
            or spec.creation_connection_id
        )
        creation_conn = self._resolve_optional_connection(conn_id, ConnectionRole.CREATION)
        if creation_conn is not None:
            creation_provider = GenerativeProvider(creation_conn.provider)
            creation_model = creation_conn.model_name
            creation_effort = creation_conn.reasoning_effort
            creation_ok, creation_miss = check_connection_ready(
                creation_conn.provider,
                endpoint_url=creation_conn.endpoint_url,
                model_name=creation_model,
                api_key=creation_conn.api_key,
                cloudflare_account_id=creation_conn.cloudflare_account_id,
                gcp_project_id=creation_conn.gcp_project_id,
                settings=self.settings,
            )
        else:
            creation_provider = self.settings.creation_default_provider
            creation_model = (
                self.settings.creation_default_model.strip()
                or self.gateway.generative_gateway.default_model_for(
                    creation_provider, InferencePlane.CONTROL_PLANE, ModelTier.HIGH
                )
            )
            creation_effort = self.settings.creation_default_effort
            creation_ok, creation_miss = check_generative_provider_ready(
                self.settings, creation_provider, vault_service=self.vault_service
            )
            if not creation_model.strip():
                creation_ok = False
                if "MODEL_NAME" not in creation_miss:
                    creation_miss.append("MODEL_NAME")

        if not creation_ok:
            raise DomainError(
                f"Motor de Creación ({creation_provider.value}) no configurado: faltan {', '.join(creation_miss)}.",
                status_code=422,
                error_code="missing_prerequisites",
                details={"missing": creation_miss},
            )

        creation_effort = clamp_reasoning_effort(
            creation_model,
            creation_effort,
            model_tier=ModelTier.HIGH,
            provider=creation_provider.value,
        )

        default_loc = spec.default_locale.value
        locales = [loc.value for loc in spec.supported_locales] or [default_loc]
        secondary_locales = [loc for loc in locales if loc != default_loc]

        existing_page = spec.pages[0]
        sorted_blocks = sorted(existing_page.blocks, key=lambda b: b.order)
        target_id_filter = {bid.strip() for bid in body.target_block_ids if bid.strip()}

        block_index_rows: list[dict[str, Any]] = []
        blocks_for_prompt: list[PageBlockSpec] = []
        for blk in sorted_blocks:
            plain_excerpt = ""
            if blk.kind == PageBlockKind.FREE_HTML:
                raw_h = blk.html_i18n.get(default_loc) or next(
                    (v for v in blk.html_i18n.values() if str(v or "").strip()), ""
                )
                plain_excerpt = re.sub(r"<[^>]+>", " ", raw_h)
                plain_excerpt = re.sub(r"\s+", " ", plain_excerpt).strip()[:120]
            block_index_rows.append(
                {
                    "block_id": blk.block_id,
                    "kind": blk.kind.value,
                    "order": blk.order,
                    "slot_section_id": blk.slot_section_id,
                    "excerpt": plain_excerpt,
                }
            )
            if target_id_filter:
                if blk.block_id in target_id_filter:
                    blocks_for_prompt.append(blk)
            elif blk.kind != PageBlockKind.SPECIAL_SLOT:
                blocks_for_prompt.append(blk)

        if not blocks_for_prompt:
            blocks_for_prompt = [
                blk for blk in sorted_blocks if blk.kind != PageBlockKind.SPECIAL_SLOT
            ] or list(sorted_blocks)

        delimited_editable = format_blocks_as_delimited(
            blocks_for_prompt, default_locale=default_loc
        )
        media_manifest = [
            {
                "asset_id": m.asset_id,
                "title": m.alt_text_es or m.asset_id,
                "mime_type": m.mime_type,
                "proxy_url": f"/api/sites/{site_id}/media/{m.asset_id}",
            }
            for m in spec.media_catalogue
        ]

        fx_mode = (
            body.visual_effects_mode
            if body.visual_effects_mode is not None
            else (linked_bp.visual_effects_mode if linked_bp else VisualEffectsMode.AUTO)
        )
        fx_enabled = (
            body.enabled_visual_effects
            if body.enabled_visual_effects is not None
            else (linked_bp.enabled_visual_effects if linked_bp else [])
        )
        fx_guidance = build_visual_effects_prompt_section(fx_mode, fx_enabled)
        ephemeral_note = (
            f"Attached ephemeral visual inspiration images ({len(body.reference_images)}) are ONLY for visual style inspiration — NEVER emit <img> tags pointing to them.\n"
            if body.reference_images
            else ""
        )

        patch_prompt = (
            f"You are performing a SURGICAL BLOCK-LEVEL EDIT on an existing published website strictly in `{default_loc}`.\n"
            "Do NOT rewrite intact blocks. Emit ONLY the blocks that change, are newly inserted, or are deleted.\n"
            "Untouched blocks (and all `special_slot` widgets) will be preserved bit-for-bit automatically.\n\n"
            "OUTPUT FORMAT (clean delimited markers — do NOT output the full unchanged page):\n"
            '- Update an existing block (keep its exact `id`):\n'
            '  <!-- AWB_PATCH op="update" id="<existing_block_id>" -->\n'
            "  <style>/* optional scoped CSS */</style>\n"
            '  <section class="awb-section">...</section>\n'
            "  <!-- /AWB_PATCH -->\n"
            '- Insert a new block after a given block (`after="_start_"`, `after="_end_"`, or `after="<block_id>"`):\n'
            '  <!-- AWB_PATCH op="insert" id="<new_block_id>" after="<block_id>" kind="free_html" -->\n'
            '  <section class="awb-section">...</section>\n'
            "  <!-- /AWB_PATCH -->\n"
            '- Delete an existing free_html/sandbox block (NEVER delete a special_slot):\n'
            '  <!-- AWB_PATCH op="delete" id="<block_id>" -->\n'
            '- Optional reorder:\n'
            '  <!-- AWB_REORDER ids="hero,about,slot-catalog" -->\n'
            '- Optional metadata copy update:\n'
            '  <!-- AWB_META {"site_title": "...", "meta_description": "...", "hero_headline": "...", "hero_subtitle": "..."} -->\n\n'
            "Rules:\n"
            "- Use `.awb-*` classes and CSS custom properties `--awb-*` (`var(--awb-active-text)` on `var(--awb-active-bg)`).\n"
            "- Keep non-special `<section>` blocks frameless on `var(--awb-bg)` and never include `<script>` in `free_html`.\n"
            "- Keep existing `#slot-<section_id>` anchor links intact.\n"
            f"{fx_guidance}"
            f"{ephemeral_note}"
            f"Media manifest: {json.dumps(media_manifest, ensure_ascii=False)}\n"
            f"Requested user instructions:\n{ControlPlaneStructuredHarness.wrap_untrusted_source('iteration_instructions', body.instructions)}\n\n"
            f"Target block IDs requested by user: {sorted(target_id_filter) if target_id_filter else ['AUTO_SELECT_RELEVANT']}\n"
            f"Full page block index (in order):\n{json.dumps(block_index_rows, ensure_ascii=False)}\n\n"
            f"Full HTML/CSS of candidate blocks in `{default_loc}`:\n{delimited_editable}"
        )

        system_instruction = self.skills.build_system_instruction(
            HarnessSkillId.MODERN_UI_WEB,
            base_instruction=(
                "You are a surgical web UI editor applying minimal, high-craft HTML5/CSS patches "
                "using <!-- AWB_PATCH ... --> delimiters while keeping untouched blocks intact."
            ),
            include_output_contract=False,
        )
        req = GenerativeSynthesisRequest(
            site_id=site_id,
            widget_id="harness-iterate-patch",
            plane=InferencePlane.CONTROL_PLANE,
            connection_id=creation_conn.connection_id if creation_conn else conn_id,
            provider=creation_provider,
            model_name=creation_model,
            model_tier=ModelTier.HIGH,
            reasoning_effort=creation_effort,
            use_vertex_ai=(creation_provider == GenerativeProvider.VERTEX_AI),
            system_instruction=system_instruction,
            prompt=patch_prompt,
            multimodal_refs=list(body.reference_images)[:4],
            temperature=0.25,
            max_output_tokens=16384,
            fallback_providers=[],
            use_cache=False,
        )
        stream_cb: Any = None
        if on_progress is not None:
            async def _on_stream_progress(update: StreamProgressUpdate) -> None:
                phase_label = (
                    "Razonando cambios..."
                    if update.phase == "thinking"
                    else "Generando parche quirúrgico con IA..."
                )
                msg = (
                    f"{phase_label} (~{update.output_tokens_estimate} tok salida, "
                    f"{update.elapsed_seconds:.1f}s)"
                )
                await _emit_progress(
                    update.phase,
                    update.message or msg,
                    output_tokens_estimate=update.output_tokens_estimate,
                    thinking_tokens_estimate=update.thinking_tokens_estimate,
                    elapsed_seconds=round(update.elapsed_seconds, 1),
                    tokens_per_second=round(update.tokens_per_second, 1),
                )

            stream_cb = _on_stream_progress

        await _emit_progress(
            "generating",
            f"Consultando modelo {creation_model} en streaming...",
        )
        synth = await ControlPlaneStructuredHarness._synthesize_compat(
            self.gateway, req, stream_cb
        )
        await _emit_progress(
            "applying",
            "Saneando HTML/CSS, traduciendo bloques y publicando nueva versión...",
        )
        parsed_patch = parse_delimited_patch_response(synth.output_text)

        working_blocks: list[PageBlockSpec] = [blk.model_copy(deep=True) for blk in sorted_blocks]
        warnings: list[str] = []
        modified_ids: list[str] = []
        inserted_ids: list[str] = []
        deleted_ids: list[str] = []
        reordered = False

        for op in parsed_patch.operations:
            if op.op == "delete":
                target_idx = next(
                    (i for i, b in enumerate(working_blocks) if b.block_id == op.block_id),
                    None,
                )
                if target_idx is None:
                    continue
                if working_blocks[target_idx].kind == PageBlockKind.SPECIAL_SLOT:
                    warnings.append(
                        f"Se protegió el slot especial '{op.block_id}' frente a eliminación accidental."
                    )
                    continue
                working_blocks.pop(target_idx)
                deleted_ids.append(op.block_id)
                continue

            effective_op = op
            if op.op == "update":
                target_idx = next(
                    (i for i, b in enumerate(working_blocks) if b.block_id == op.block_id),
                    None,
                )
                if target_idx is None:
                    # Treat update on unknown id as append insert if safe
                    effective_op = PatchOperation(
                        op="insert",
                        block_id=op.block_id,
                        kind=op.kind,
                        after="_end_",
                        html=op.html,
                        scoped_css=op.scoped_css,
                        title=op.title,
                        frameless=op.frameless,
                        source_section_id=op.source_section_id,
                    )
                else:
                    existing_blk = working_blocks[target_idx]
                    if existing_blk.kind == PageBlockKind.SPECIAL_SLOT:
                        warnings.append(
                            f"El slot especial '{op.block_id}' no se puede sobrescribir con HTML libre."
                        )
                        continue
                    if existing_blk.kind == PageBlockKind.SANDBOX_IFRAME:
                        clean_sb = self.site_service._sanitize_sandbox_html(op.html)
                        if clean_sb:
                            sb_cfg = (existing_blk.sandbox_iframe or SandboxIframeConfig()).model_copy(
                                update={"html_content": clean_sb, "enabled": True}
                            )
                            working_blocks[target_idx] = existing_blk.model_copy(
                                update={"sandbox_iframe": sb_cfg}
                            )
                            modified_ids.append(existing_blk.block_id)
                    else:
                        clean_html = sanitize_free_html(op.html)
                        if not clean_html:
                            warnings.append(f"Bloque '{op.block_id}': HTML vacío tras saneado, conservado.")
                            continue
                        safe_css = (
                            sanitize_scoped_css(op.scoped_css, existing_blk.block_id)
                            if op.scoped_css.strip()
                            else existing_blk.scoped_css
                        )
                        working_blocks[target_idx] = existing_blk.model_copy(
                            update={
                                "html_i18n": {default_loc: clean_html},
                                "scoped_css": safe_css,
                            }
                        )
                        modified_ids.append(existing_blk.block_id)
                    continue

            if effective_op.op == "insert":
                existing_ids = {b.block_id for b in working_blocks}
                clean_bid = _slugify_id(effective_op.block_id, f"blk-{len(working_blocks) + 1}")
                if clean_bid in existing_ids:
                    clean_bid = f"{clean_bid}-{len(working_blocks) + 1}"
                if effective_op.kind == PageBlockKind.SANDBOX_IFRAME.value:
                    clean_sb = self.site_service._sanitize_sandbox_html(effective_op.html)
                    if not clean_sb:
                        continue
                    new_blk = PageBlockSpec(
                        block_id=clean_bid,
                        kind=PageBlockKind.SANDBOX_IFRAME,
                        order=len(working_blocks),
                        sandbox_iframe=SandboxIframeConfig(
                            enabled=True,
                            title_es=effective_op.title[:200] if effective_op.title else None,
                            title_en=effective_op.title[:200] if effective_op.title else None,
                            html_content=clean_sb,
                            frameless=effective_op.frameless,
                        ),
                    )
                else:
                    clean_html = sanitize_free_html(effective_op.html)
                    if not clean_html:
                        continue
                    safe_css = sanitize_scoped_css(effective_op.scoped_css, clean_bid)
                    new_blk = PageBlockSpec(
                        block_id=clean_bid,
                        kind=PageBlockKind.FREE_HTML,
                        order=len(working_blocks),
                        source_section_id=effective_op.source_section_id,
                        html_i18n={default_loc: clean_html},
                        scoped_css=safe_css,
                    )

                insert_at = len(working_blocks)
                if effective_op.after == "_start_":
                    insert_at = 0
                elif effective_op.after and effective_op.after != "_end_":
                    anchor_idx = next(
                        (i for i, b in enumerate(working_blocks) if b.block_id == effective_op.after),
                        None,
                    )
                    if anchor_idx is not None:
                        insert_at = anchor_idx + 1
                working_blocks.insert(insert_at, new_blk)
                inserted_ids.append(clean_bid)

        if parsed_patch.reorder_ids:
            by_id = {b.block_id: b for b in working_blocks}
            ordered_blocks: list[PageBlockSpec] = []
            seen_reorder: set[str] = set()
            for rid in parsed_patch.reorder_ids:
                if rid in by_id and rid not in seen_reorder:
                    ordered_blocks.append(by_id[rid])
                    seen_reorder.add(rid)
            for b in working_blocks:
                if b.block_id not in seen_reorder:
                    ordered_blocks.append(b)
            if [b.block_id for b in ordered_blocks] != [b.block_id for b in working_blocks]:
                working_blocks = ordered_blocks
                reordered = True

        # Translate ONLY modified/inserted blocks + optional meta updates into secondary locales
        touched_free_ids = set(modified_ids) | set(inserted_ids)
        translated_via = "none"
        updated_title_i18n = dict(existing_page.title_i18n)
        updated_meta_desc_i18n = dict(existing_page.meta_description_i18n)
        updated_i18n_dict = {
            k: dict(v) for k, v in spec.i18n_dictionary.items() if isinstance(v, dict)
        }

        meta = parsed_patch.meta or {}
        meta_base_updates: dict[str, str] = {}
        for mkey in ("site_title", "meta_description", "hero_headline", "hero_subtitle"):
            if isinstance(meta.get(mkey), str) and meta[mkey].strip():
                meta_base_updates[mkey] = meta[mkey].strip()[:500]
        if "site_title" in meta_base_updates:
            updated_title_i18n[default_loc] = meta_base_updates["site_title"][:200]
        if "meta_description" in meta_base_updates:
            updated_meta_desc_i18n[default_loc] = meta_base_updates["meta_description"][:500]
        if meta_base_updates:
            updated_i18n_dict.setdefault(default_loc, {}).update(meta_base_updates)

        blocks_needing_tr = [
            b
            for b in working_blocks
            if b.block_id in touched_free_ids and b.kind == PageBlockKind.FREE_HTML
        ]

        total_in_tok = synth.input_tokens
        total_out_tok = synth.output_tokens

        if secondary_locales and (blocks_needing_tr or meta_base_updates):
            gcp_ok = False
            if self.translation_service is not None and self.translation_service.is_available():
                try:
                    for target_loc in secondary_locales:
                        if meta_base_updates:
                            m_keys = list(meta_base_updates.keys())
                            m_vals = [meta_base_updates[k] for k in m_keys]
                            tr_meta = await self.translation_service.translate_texts(
                                m_vals,
                                source_locale=default_loc,
                                target_locale=target_loc,
                                mime_type="text/plain",
                            )
                            tr_map = {k: v.strip() for k, v in zip(m_keys, tr_meta, strict=True) if v.strip()}
                            if "site_title" in tr_map:
                                updated_title_i18n[target_loc] = tr_map["site_title"][:200]
                            if "meta_description" in tr_map:
                                updated_meta_desc_i18n[target_loc] = tr_map["meta_description"][:500]
                            if tr_map:
                                updated_i18n_dict.setdefault(target_loc, {}).update(tr_map)

                        if blocks_needing_tr:
                            src_htmls = [b.html_i18n.get(default_loc, "") for b in blocks_needing_tr]
                            tr_htmls = await self.translation_service.translate_html_blocks(
                                src_htmls,
                                source_locale=default_loc,
                                target_locale=target_loc,
                            )
                            for blk, tr_h in zip(blocks_needing_tr, tr_htmls, strict=True):
                                blk.html_i18n[target_loc] = (
                                    tr_h.strip() or blk.html_i18n.get(default_loc, "")
                                )
                    translated_via = "gcp_translation"
                    gcp_ok = True
                except ProviderExecutionError as exc:
                    warnings.append(f"Cloud Translation omitido ({exc}); usando fallback LLM.")

            if not gcp_ok:
                tr_payload = {
                    "source_locale": default_loc,
                    "target_locales": secondary_locales,
                    "meta": meta_base_updates,
                    "blocks": [
                        {
                            "block_id": b.block_id,
                            "html": b.html_i18n.get(default_loc, ""),
                        }
                        for b in blocks_needing_tr
                    ],
                }
                tr_prompt = (
                    f"Translate ONLY the visible text from '{default_loc}' into {secondary_locales}, "
                    "preserving ALL HTML tags, `.awb-*` classes, `data-awb-*` attributes, and `<svg>` identically.\n"
                    'Return ONLY valid JSON: {"meta": {"<loc>": {...}}, "blocks": [{"block_id": "...", "html_i18n": {"<loc>": "..."}}]}\n'
                    f"{ControlPlaneStructuredHarness.wrap_untrusted_source('patch_i18n', json.dumps(tr_payload, ensure_ascii=False))}"
                )
                tr_req = GenerativeSynthesisRequest(
                    site_id=site_id,
                    widget_id="harness-iterate-i18n",
                    plane=InferencePlane.CONTROL_PLANE,
                    connection_id=creation_conn.connection_id if creation_conn else conn_id,
                    provider=creation_provider,
                    model_name=creation_model,
                    model_tier=ModelTier.HIGH,
                    reasoning_effort=creation_effort,
                    use_vertex_ai=(creation_provider == GenerativeProvider.VERTEX_AI),
                    system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                        "You are a precise multilingual HTML translator. Output strict JSON only."
                    ),
                    prompt=tr_prompt,
                    temperature=0.1,
                    max_output_tokens=8192,
                    fallback_providers=[],
                    use_cache=False,
                )
                try:
                    tr_parsed, tr_resp = await ControlPlaneStructuredHarness.invoke_json_with_repair(
                        self.gateway,
                        tr_req,
                        max_repair_attempts=1,
                    )
                    total_in_tok += tr_resp.input_tokens
                    total_out_tok += tr_resp.output_tokens
                    tr_meta_map = tr_parsed.get("meta") if isinstance(tr_parsed.get("meta"), dict) else {}
                    for loc in secondary_locales:
                        loc_meta = tr_meta_map.get(loc)
                        if isinstance(loc_meta, dict):
                            if isinstance(loc_meta.get("site_title"), str) and loc_meta["site_title"].strip():
                                updated_title_i18n[loc] = loc_meta["site_title"].strip()[:200]
                            if isinstance(loc_meta.get("meta_description"), str) and loc_meta["meta_description"].strip():
                                updated_meta_desc_i18n[loc] = loc_meta["meta_description"].strip()[:500]
                            updated_i18n_dict.setdefault(loc, {}).update(
                                {
                                    str(k): str(v).strip()[:500]
                                    for k, v in loc_meta.items()
                                    if isinstance(v, str) and v.strip()
                                }
                            )
                    by_tr_id = {b.block_id: b for b in blocks_needing_tr}
                    for item in tr_parsed.get("blocks") or []:
                        if not isinstance(item, dict):
                            continue
                        target_b = by_tr_id.get(str(item.get("block_id") or "").strip())
                        if target_b is None:
                            continue
                        hmap = item.get("html_i18n") if isinstance(item.get("html_i18n"), dict) else {}
                        for loc in secondary_locales:
                            tr_h = str(hmap.get(loc) or "").strip()
                            if tr_h:
                                target_b.html_i18n[loc] = sanitize_free_html(tr_h) or target_b.html_i18n.get(default_loc, "")
                    translated_via = "llm"
                except (ProviderExecutionError, ValueError) as exc:
                    warnings.append(f"Traducción de bloques modificados omitida ({exc}).")

        # Ensure every touched free_html block has fallback copy for all supported locales
        final_blocks: list[PageBlockSpec] = []
        for idx, blk in enumerate(working_blocks):
            if blk.kind == PageBlockKind.FREE_HTML:
                hi18n = dict(blk.html_i18n)
                base_h = hi18n.get(default_loc) or next((v for v in hi18n.values() if v.strip()), "")
                for loc in locales:
                    if not str(hi18n.get(loc) or "").strip() and base_h:
                        hi18n[loc] = base_h
                final_blocks.append(blk.model_copy(update={"order": idx, "html_i18n": hi18n}))
            else:
                final_blocks.append(blk.model_copy(update={"order": idx}))

        updated_page = existing_page.model_copy(
            update={
                "title_i18n": updated_title_i18n,
                "meta_description_i18n": updated_meta_desc_i18n,
                "blocks": final_blocks,
            }
        )
        previous_version = spec.version
        next_version = previous_version + 1
        updated_spec = self.site_service._with_computed_live_urls(
            spec.model_copy(
                update={
                    "spec_id": f"spec-{site_id}-v{next_version}",
                    "version": next_version,
                    "pages": [updated_page, *spec.pages[1:]],
                    "i18n_dictionary": updated_i18n_dict,
                    "published_at": datetime.now(UTC),
                }
            )
        )
        if linked_bp is not None and (
            body.visual_effects_mode is not None or body.enabled_visual_effects is not None
        ):
            linked_bp = linked_bp.model_copy(
                update={
                    "visual_effects_mode": fx_mode,
                    "enabled_visual_effects": list(fx_enabled),
                    "updated_at": datetime.now(UTC),
                }
            )
            self.site_service.registry.plans[linked_bp.blueprint_id] = linked_bp
            self.site_service.registry.blueprints[site_id] = linked_bp

        self.site_service.registry.specs[site_id] = updated_spec
        summary_text = (body.change_summary or "").strip() or (
            f"Iteración quirúrgica IA: {body.instructions.strip()[:140]}"
        )
        await self.site_service.publish_site_atomically(
            updated_spec,
            change_summary=summary_text,
            blueprint=linked_bp,
        )

        return IterateSitePatchResponse(
            site_spec=updated_spec,
            previous_version=previous_version,
            modified_block_ids=modified_ids,
            inserted_block_ids=inserted_ids,
            deleted_block_ids=deleted_ids,
            reordered=reordered,
            translated_via=translated_via,
            input_tokens=total_in_tok,
            output_tokens=total_out_tok,
            warnings=warnings,
        )

    async def iterate_site_patch_stream(
        self,
        site_id: str,
        body: IterateSitePatchRequest,
        *,
        is_disconnected: Callable[[], Awaitable[bool]] | None = None,
    ) -> AsyncIterator[str]:
        """Run surgical block-level AI iteration while streaming SSE status & keepalive heartbeats."""
        queue: asyncio.Queue[tuple[str, dict[str, Any]] | None] = asyncio.Queue()
        started_mono = time.monotonic()

        def _format_frame(event_name: str, payload: dict[str, Any]) -> str:
            return f"event: {event_name}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"

        async def _on_progress(event_name: str, payload: dict[str, Any]) -> None:
            await queue.put((event_name, payload))

        async def _runner() -> None:
            try:
                result = await self.iterate_site_patch(
                    site_id,
                    body,
                    on_progress=_on_progress,
                )
                await queue.put(("done", result.model_dump(mode="json")))
            except DomainError as exc:
                await queue.put(
                    (
                        "error",
                        {
                            "status_code": exc.status_code,
                            "error_code": exc.error_code,
                            "message": exc.message,
                            "details": exc.details,
                        },
                    )
                )
            except Exception as exc:
                logger.exception("iterate_site_patch_stream failed for site '%s': %s", site_id, exc)
                await queue.put(
                    (
                        "error",
                        {
                            "status_code": 500,
                            "error_code": "iterate_stream_error",
                            "message": str(exc) or type(exc).__name__,
                        },
                    )
                )
            finally:
                await queue.put(None)

        yield _format_frame(
            "status",
            {
                "phase": "started",
                "message": "Iniciando iteración quirúrgica con IA...",
            },
        )
        worker_task = asyncio.create_task(_runner())
        try:
            while True:
                try:
                    item = await asyncio.wait_for(
                        queue.get(),
                        timeout=self.heartbeat_interval_seconds,
                    )
                except TimeoutError:
                    if is_disconnected is not None and await is_disconnected():
                        worker_task.cancel()
                        break
                    yield _format_frame(
                        "heartbeat",
                        {
                            "keepalive": True,
                            "elapsed_seconds": round(time.monotonic() - started_mono, 1),
                        },
                    )
                    continue
                if item is None:
                    break
                event_name, payload = item
                yield _format_frame(event_name, payload)
        finally:
            if not worker_task.done():
                worker_task.cancel()
            with contextlib.suppress(asyncio.CancelledError, Exception):
                await worker_task


__all__ = ["HarnessService"]
