"""Checkpointed SSE agentic harness service for unified 1-step site creation & publishing."""

from __future__ import annotations

import asyncio
import contextlib
import copy
import hashlib
import html
import json
import logging
import re
import time
import uuid
from collections.abc import AsyncGenerator, Awaitable, Callable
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
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    EvaluatorInputSchema,
    GenerativeSynthesisRequest,
    InferenceBinding,
    MultimodalAttachment,
    RateLimitPolicy,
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

logger = logging.getLogger(__name__)

_TOTAL_STEPS = 7
_DESIGN_BATCH_SIZE = 2
_DESIGN_I18N_BATCH_SIZE = 3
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
        heartbeat_interval_seconds: float = 15.0,
    ) -> None:
        self.settings = settings
        self.gateway = gateway
        self.site_service = site_service
        self.vault_service = vault_service
        self.telegram = telegram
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

        run_id = f"run-{uuid.uuid4().hex[:12]}"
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
        finally:
            await ctx.queue.put(None)

    async def _save_step_checkpoint(self, ctx: _HarnessRunContext, step_idx: int) -> None:
        cp = dict(ctx.run.checkpoint_state)
        cp["_meta_elapsed_seconds"] = round(self._total_elapsed_seconds(ctx), 2)
        if step_idx == 1:
            cp["step_1"] = {"validated": True}
        elif step_idx == 2:
            cp["step_2"] = {
                "extracted_sources": ctx.extracted_sources,
                "general_context_text": ctx.general_context_text,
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
        allowed_c = supported_efforts_for_model(
            ctx.creation_model, ModelTier.HIGH, provider=ctx.creation_provider.value
        )
        if not allowed_c:
            ctx.creation_effort = None
        elif ctx.creation_effort is not None and ctx.creation_effort not in allowed_c:
            ctx.creation_effort = allowed_c[0]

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
                    if blk["block_id"] in seen_ids:
                        blk = {**blk, "block_id": f"{blk['block_id']}-sync"}
                    normalized.append(blk)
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

    async def _materialize_outline_batches(
        self,
        ctx: _HarnessRunContext,
        *,
        outline: list[Any],
        design_system_notes: str,
        slot_specs: list[dict[str, Any]],
        ephemeral_guidance: str,
        media_guidance: str,
        system_instruction: str,
        combined_refs: list[MultimodalAttachment],
        fallback_blocks: list[dict[str, Any]],
    ) -> list[dict[str, Any]]:
        """Generate HTML/CSS/SVG for planned outline entries in small batches in default_locale only."""
        bp = ctx.blueprint
        default_loc = bp.default_locale.value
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

        ordered_items: list[dict[str, Any]] = []
        non_slot_indices: list[int] = []
        seen_slots: set[str] = set()
        seen_ids: set[str] = set()

        for idx, raw_entry in enumerate(outline[:24]):
            if not isinstance(raw_entry, dict):
                continue
            kind_raw = str(raw_entry.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
            if kind_raw == PageBlockKind.SPECIAL_SLOT.value:
                slot_id = str(raw_entry.get("slot_section_id") or "").strip()
                if not slot_id or slot_id not in slot_targets or slot_id in seen_slots:
                    continue
                seen_slots.add(slot_id)
                bid = _slugify_id(
                    str(raw_entry.get("block_id") or f"slot-{slot_id}"),
                    f"slot-{slot_id}",
                )
                if bid in seen_ids:
                    bid = f"slot-{slot_id}"
                seen_ids.add(bid)
                ordered_items.append(
                    {
                        "block_id": bid,
                        "kind": PageBlockKind.SPECIAL_SLOT.value,
                        "slot_section_id": slot_id,
                    }
                )
            else:
                if len(non_slot_indices) >= 8:
                    continue
                norm_kind = (
                    PageBlockKind.SANDBOX_IFRAME.value
                    if kind_raw == PageBlockKind.SANDBOX_IFRAME.value
                    else PageBlockKind.FREE_HTML.value
                )
                bid = _slugify_id(
                    str(raw_entry.get("block_id") or f"blk-{idx + 1}"),
                    f"blk-{idx + 1}",
                )
                if bid in seen_ids:
                    bid = f"{bid}-{idx + 1}"
                seen_ids.add(bid)
                src_sec = raw_entry.get("source_section_id")
                src_sec_clean = str(src_sec).strip() if src_sec else None
                if src_sec_clean not in sync_targets:
                    src_sec_clean = None
                entry_spec = {
                    "block_id": bid,
                    "kind": norm_kind,
                    "source_section_id": src_sec_clean,
                    "purpose": str(raw_entry.get("purpose") or "").strip()[:400],
                    "visual_style": str(raw_entry.get("visual_style") or "").strip()[:240],
                    "needs_svg": bool(raw_entry.get("needs_svg", False)),
                }
                non_slot_indices.append(len(ordered_items))
                ordered_items.append(entry_spec)

        if not non_slot_indices:
            return list(fallback_blocks)

        all_outline_block_ids = [
            f"blk-{item['block_id']}"
            for item in ordered_items
            if item.get("kind") != PageBlockKind.SPECIAL_SLOT.value
        ]
        fallback_by_sync = {
            str(b.get("source_section_id")): b
            for b in fallback_blocks
            if b.get("source_section_id")
        }

        generated_by_pos: dict[int, dict[str, Any]] = {}
        for batch_num, start in enumerate(range(0, len(non_slot_indices), _DESIGN_BATCH_SIZE)):
            batch_positions = non_slot_indices[start : start + _DESIGN_BATCH_SIZE]
            batch_specs = [ordered_items[pos] for pos in batch_positions]
            batch_prompt = (
                f"Generate HTML5/CSS/SVG ONLY for the {len(batch_specs)} block(s) listed in `batch_blocks` below.\n"
                f"Write ALL visible copy strictly in `{default_loc}` ONLY (do NOT include secondary locales).\n"
                "Use sanitized HTML5 `.awb-*` classes (`.awb-hero`, `.awb-hero-split`, `.awb-eyebrow`, `.awb-title`, "
                "`.awb-subtitle`, `.awb-actions`, `.awb-showcase-stage`, `.awb-window`, `.awb-window-bar`, `.awb-window-dots`, "
                "`.awb-bento`, `.awb-bento-1-2`, `.awb-bento-wide`, `.awb-bento-tall`, `.awb-grid`, `.awb-grid-2`, `.awb-grid-3`, "
                "`.awb-card`, `.awb-glass`, `.awb-kpi-strip`, `.awb-kpi-card`, `.awb-kpi`, `.awb-kpi-label`, `.awb-timeline`, "
                "`.awb-timeline-item`, `.awb-prompt-grid`, `.awb-prompt-card`, `.awb-copy-btn`, `.awb-faq`, `.awb-quote`, "
                "`.awb-logo-grid`, `.awb-badge`, `.awb-cta`, `.awb-cta-secondary`, `.awb-media-frame`, `.awb-doc-card`, `.awb-fade-up`), "
                "crisp inline `<svg>` accents where `needs_svg=true`, CSS custom properties `--awb-*`, expressive `scoped_css` "
                "(no `<script>` in `free_html`, never raw theme badges, `var(--awb-active-text)` on `var(--awb-active-bg)`, "
                "keep non-special `<section>` blocks frameless on `var(--awb-bg)` without outer section boxes or duplicate `id=\"blk-...\"`).\n"
                "Every CTA linking to a special section MUST use its exact `anchor_href` (`#slot-<section_id>`).\n"
                f"{ephemeral_guidance}"
                f"{media_guidance}"
                "Return ONLY valid JSON keeping each block's exact `block_id`:\n"
                "{\n"
                '  "blocks": [\n'
                f'    {{"block_id": "<exact block_id>", "kind": "free_html", "source_section_id": null, "html_i18n": {{"{default_loc}": "..."}}, "scoped_css": "..."}}\n'
                "  ]\n"
                "}\n\n"
                f"site_id={bp.site_id} | title={bp.site_title} | theme={bp.recommended_theme.value} | default_locale={default_loc}\n"
                f"design_system_notes={design_system_notes[:1200]}\n"
                f"general_instructions={bp.general_instructions or ctx.site_description}\n"
                f"analysis={json.dumps(ctx.analysis_summary, ensure_ascii=False)[:1400]}\n"
                f"special_sections={json.dumps(slot_specs, ensure_ascii=False)}\n"
                f"all_block_anchors={json.dumps(all_outline_block_ids)}\n"
                f"batch_blocks={json.dumps(batch_specs, ensure_ascii=False)}\n"
                f"design_md={ControlPlaneStructuredHarness.wrap_untrusted_source('design_md', (bp.custom_design_md or bp.design_tokens.custom_design_md or '')[:1200])}"
            )
            try:
                batch_resp = await self._invoke_creation_json(
                    ctx,
                    step_index=3,
                    widget_id="harness-design-batch",
                    system_instruction=system_instruction,
                    prompt=batch_prompt,
                    multimodal_refs=(combined_refs if batch_num == 0 else None),
                    max_output_tokens=16384,
                    temperature=0.25,
                )
                returned = batch_resp.get("blocks")
                if not isinstance(returned, list) or not returned:
                    raise ValueError("Batch response missing non-empty 'blocks' list.")
                by_id: dict[str, dict[str, Any]] = {}
                ordered_ret: list[dict[str, Any]] = []
                for ret_item in returned:
                    if not isinstance(ret_item, dict):
                        continue
                    ordered_ret.append(ret_item)
                    rid = _slugify_id(str(ret_item.get("block_id") or ""), "")
                    if rid:
                        by_id[rid] = ret_item
                for local_idx, pos in enumerate(batch_positions):
                    spec_entry = ordered_items[pos]
                    bid = spec_entry["block_id"]
                    chosen = by_id.get(bid)
                    if chosen is None and local_idx < len(ordered_ret):
                        chosen = {**ordered_ret[local_idx], "block_id": bid}
                    if chosen is not None:
                        if spec_entry.get("source_section_id") and not chosen.get("source_section_id"):
                            chosen = {**chosen, "source_section_id": spec_entry["source_section_id"]}
                        generated_by_pos[pos] = chosen
            except (ProviderExecutionError, ValueError) as exc:
                await self._emit(
                    ctx,
                    kind=HarnessEventKind.WARNING,
                    step_index=3,
                    message=(
                        f"Lote {batch_num + 1} de diseño omitido ({exc}); "
                        "conservando bloques generados y respaldo mínimo para este lote."
                    ),
                )
                for pos in batch_positions:
                    spec_entry = ordered_items[pos]
                    src_id = spec_entry.get("source_section_id")
                    if src_id and src_id in fallback_by_sync:
                        generated_by_pos[pos] = {
                            **fallback_by_sync[src_id],
                            "block_id": spec_entry["block_id"],
                        }
                    elif pos == 0 and fallback_blocks:
                        generated_by_pos[pos] = {
                            **fallback_blocks[0],
                            "block_id": spec_entry["block_id"],
                        }

        assembled: list[dict[str, Any]] = []
        for pos, spec_entry in enumerate(ordered_items):
            if spec_entry.get("kind") == PageBlockKind.SPECIAL_SLOT.value:
                assembled.append(spec_entry)
            elif pos in generated_by_pos:
                assembled.append(generated_by_pos[pos])

        if not any(
            str(b.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
            == PageBlockKind.FREE_HTML.value
            for b in assembled
        ):
            return list(fallback_blocks)
        return assembled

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

        block_chunks = [
            blocks_to_translate[i : i + _DESIGN_I18N_BATCH_SIZE]
            for i in range(0, len(blocks_to_translate), _DESIGN_I18N_BATCH_SIZE)
        ] or [[]]

        sys_inst = ControlPlaneStructuredHarness.hardened_json_system_instruction(
            "You are a precise multilingual HTML/copy translator. Output strict JSON only."
        )
        block_idx_by_id: dict[str, int] = {
            str(entry.get("block_id") or f"blk-{i + 1}").strip(): i
            for i, entry in enumerate(raw_blocks)
            if isinstance(entry, dict)
        }

        for chunk_num, chunk in enumerate(block_chunks):
            payload_obj: dict[str, Any] = {
                "source_locale": default_loc,
                "target_locales": secondary_locales,
                "blocks": [item for _, item in chunk],
            }
            if chunk_num == 0:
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
                    message=f"Traducción de layout (lote {chunk_num + 1}) omitida ({exc}); usando idioma base como respaldo.",
                )
                continue

            if chunk_num == 0:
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
            existing_blocks_payload = []
            for blk in sorted(existing_page.blocks, key=lambda b: b.order):
                base_html = blk.html_i18n.get(default_loc) or next(
                    (v for v in blk.html_i18n.values() if str(v or "").strip()),
                    "",
                )
                existing_blocks_payload.append(
                    {
                        "block_id": blk.block_id,
                        "kind": blk.kind.value,
                        "source_section_id": blk.source_section_id,
                        "slot_section_id": blk.slot_section_id,
                        "html_i18n": ({default_loc: base_html} if base_html else {}),
                        "scoped_css": blk.scoped_css,
                        "html_content": blk.sandbox_iframe.html_content if blk.sandbox_iframe else None,
                    }
                )
            base_existing_i18n = {
                default_loc: ctx.existing_spec.i18n_dictionary.get(default_loc, {})
            }
            iteration_context = (
                "\nMODE: ITERATE ON EXISTING WEBSITE (do NOT discard intact sections unless requested).\n"
                f"Iteration instructions: {ctx.iteration_instructions or 'Apply subtle polish and reflect updated sources/config.'}\n"
                "Existing blocks JSON to evolve:\n"
                f"{json.dumps(existing_blocks_payload, ensure_ascii=False)[:9000]}\n"
                f"Existing i18n copy: {json.dumps(base_existing_i18n, ensure_ascii=False)[:1200]}\n"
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

        if is_iterate:
            design_prompt = (
                f"Evolve this cohesive modern editorial web layout strictly in `{default_loc}` ONLY "
                "(secondary locales will be translated separately).\n"
                "Use sanitized HTML5 `.awb-*` classes, crisp inline `<svg>` accents, CSS custom properties `--awb-*`, "
                "ordered `special_slot` placements for EVERY catalog/evaluator/rag section_id below, and optional `sandbox_iframe` blocks.\n"
                "Do NOT use `<script>` inside `free_html`. Never output raw theme names (BRUTALIST, BENTO, MINIMAL, SHOWCASE, etc.) as badges.\n"
                "Place the Hero block FIRST (blocks[0]). Every CTA linking to a special section MUST use `#slot-<section_id>`.\n"
                "Tag any `free_html` block summarizing an entry of kind='sync_sources' with `source_section_id` equal to that sync section's `section_id`.\n"
                f"{ephemeral_guidance}"
                f"{media_guidance}"
                f"{iteration_context}"
                "Return ONLY valid JSON:\n"
                "{\n"
                f'  "i18n": {{"{default_loc}": {{"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "..."}}}},\n'
                f'  "section_titles": {{"{default_loc}": {{"<section_id>": "..."}}}},\n'
                '  "blocks": [\n'
                f'    {{"block_id": "hero", "kind": "free_html", "source_section_id": null, "html_i18n": {{"{default_loc}": "..."}}, "scoped_css": "..."}},\n'
                '    {"block_id": "slot-1", "kind": "special_slot", "slot_section_id": "<exact section_id>"}\n'
                "  ]\n"
                "}\n\n"
                f"site_id={bp.site_id} | title={bp.site_title} | theme={bp.recommended_theme.value}\n"
                f"default_locale={default_loc}\n"
                f"general_instructions={bp.general_instructions or ctx.site_description}\n"
                f"analysis={json.dumps(ctx.analysis_summary, ensure_ascii=False)[:1800]}\n"
                f"special_sections={json.dumps(slot_specs, ensure_ascii=False)}\n"
                f"design_md={ControlPlaneStructuredHarness.wrap_untrusted_source('design_md', (bp.custom_design_md or bp.design_tokens.custom_design_md or '')[:1500])}"
            )
            design_max_tokens = 16384
        else:
            design_prompt = (
                "Plan the architecture and section outline of a cohesive, modern editorial website "
                f"strictly in `{default_loc}` ONLY (do NOT generate full HTML yet; blocks will be rendered in focused batches next).\n"
                "Plan 5-7 narrative `free_html` blocks (plus ordered `special_slot` entries for EVERY catalog/evaluator/rag section_id below, "
                "and optional `sandbox_iframe` blocks when interactive JS/Canvas genuinely helps).\n"
                "Place the Hero block FIRST (`outline[0]`). Tag any `free_html` outline summarizing an entry of kind='sync_sources' "
                "with `source_section_id` equal to that sync section's `section_id`.\n"
                f"{ephemeral_guidance}"
                f"{media_guidance}"
                "Return ONLY valid JSON:\n"
                "{\n"
                f'  "i18n": {{"{default_loc}": {{"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "..."}}}},\n'
                f'  "section_titles": {{"{default_loc}": {{"<section_id>": "..."}}}},\n'
                '  "design_system_notes": "Cohesive visual hierarchy, palette usage, typography, and SVG motif notes...",\n'
                '  "outline": [\n'
                '    {"block_id": "hero", "kind": "free_html", "source_section_id": null, "purpose": "...", "visual_style": "...", "needs_svg": true},\n'
                '    {"block_id": "slot-1", "kind": "special_slot", "slot_section_id": "<exact section_id>"}\n'
                "  ]\n"
                "}\n\n"
                f"site_id={bp.site_id} | title={bp.site_title} | theme={bp.recommended_theme.value}\n"
                f"default_locale={default_loc}\n"
                f"general_instructions={bp.general_instructions or ctx.site_description}\n"
                f"analysis={json.dumps(ctx.analysis_summary, ensure_ascii=False)[:1800]}\n"
                f"special_sections={json.dumps(slot_specs, ensure_ascii=False)}\n"
                f"design_md={ControlPlaneStructuredHarness.wrap_untrusted_source('design_md', (bp.custom_design_md or bp.design_tokens.custom_design_md or '')[:1500])}"
            )
            design_max_tokens = 8192

        system_instruction = self.skills.build_system_instruction(
            HarnessSkillId.MODERN_UI_WEB,
            base_instruction=(
                "You are an award-winning web UI/UX architect crafting expressive HTML5, SVG accents, scoped CSS variables (--awb-*), "
                "and slot placement JSON. Output strict JSON only."
            ),
            include_output_contract=False,
        )
        combined_refs = [*ctx.ephemeral_reference_images, *ctx.general_multimodal][:5]
        parsed = await self._invoke_creation_json(
            ctx,
            step_index=3,
            widget_id="harness-design",
            system_instruction=system_instruction,
            prompt=design_prompt,
            multimodal_refs=combined_refs,
            max_output_tokens=design_max_tokens,
        )

        raw_i18n = dict(parsed.get("i18n")) if isinstance(parsed.get("i18n"), dict) else {}
        raw_section_titles = (
            dict(parsed.get("section_titles"))
            if isinstance(parsed.get("section_titles"), dict)
            else {}
        )

        if isinstance(parsed.get("blocks"), list) and parsed.get("blocks"):
            raw_blocks = list(parsed["blocks"])
        elif isinstance(parsed.get("outline"), list) and parsed.get("outline"):
            raw_blocks = await self._materialize_outline_batches(
                ctx,
                outline=parsed["outline"],
                design_system_notes=str(parsed.get("design_system_notes") or ""),
                slot_specs=slot_specs,
                ephemeral_guidance=ephemeral_guidance,
                media_guidance=media_guidance,
                system_instruction=system_instruction,
                combined_refs=combined_refs,
                fallback_blocks=fallback_blocks,
            )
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
                "Return ONLY valid JSON with key 'blocks' containing the repaired versions of ONLY those blocks "
                "(keep each block's exact `block_id`), fixing ALL errors above, "
                "using /api/sites/{site_id}/media/{asset_id} for private media, "
                "var(--awb-active-text) on var(--awb-active-bg), and zero technical noise.\n"
                f"Target blocks={json.dumps(target_blocks, ensure_ascii=False)[:24000]}"
            )
            try:
                repaired = await self._invoke_creation_json(
                    ctx,
                    step_index=3,
                    widget_id="harness-repair-layout",
                    system_instruction=system_instruction,
                    prompt=repair_prompt,
                    max_output_tokens=16384,
                    temperature=0.1,
                    mechanical=True,
                )
                repaired_raw = repaired.get("blocks")
                if isinstance(repaired_raw, list) and repaired_raw:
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
        by_id: dict[str, dict[str, Any]] = {
            str(it.get("item_id") or it.get("id") or ""): it for it in items
        }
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
        allowed_c = supported_efforts_for_model(
            model_name, ModelTier.HIGH, provider=provider.value
        )
        if not allowed_c:
            effort = None
        elif effort is not None and effort not in allowed_c:
            effort = allowed_c[0]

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
                        "title": title_es,
                        "title_es": title_es,
                        "title_en": title_en,
                        "instructions": sec.instructions,
                        "mode": cfg.mode.value,
                        "collection_name": col_name,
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
                        "title": title_es,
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
                        section_id=sec.section_id,
                        primary_provider=ctx.web_provider.value,
                        model_name=ctx.web_model,
                        reasoning_effort=ctx.web_effort,
                        use_vertex_ai=(ctx.web_provider == GenerativeProvider.VERTEX_AI),
                        system_instructions=rag_sys_instr[:4000],
                        rag_mode=cfg.rag_mode,
                        latex_pdf_mode=cfg.latex_pdf_mode,
                        reference_images=rag_imgs,
                        pass_images_at_runtime=cfg.pass_images_at_runtime,
                        task_guardrail_instructions=cfg.task_guardrail_instructions or sec.instructions,
                        guardrail_system1_enabled=cfg.guardrail_system1_enabled,
                        guardrail_connection_id=(cfg.guardrail_connection_id or bp.guardrail_connection_id),
                        guardrail_failure_policy=cfg.guardrail_failure_policy,
                        web_context_config=cfg.web_context_config,
                        rag_collection=rag_id,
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
                        "title": title_es,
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
        if has_custom_tokens:
            merged_tokens = bp.design_tokens.model_copy(
                update={
                    "theme": bp.recommended_theme,
                    "custom_design_md": bp.custom_design_md or bp.design_tokens.custom_design_md,
                }
            )
        elif style_service is not None and bp.style_id:
            merged_tokens = await style_service.resolve_design_tokens(
                bp.recommended_theme, bp.style_id
            )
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
                }
            )

        active_style_id = merged_tokens.style_id or bp.style_id or bp.recommended_theme.value
        if style_service is not None:
            available_styles = style_service.filter_available_styles(
                all_styles, bp.selectable_style_ids, active_style_id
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


__all__ = ["HarnessService"]
