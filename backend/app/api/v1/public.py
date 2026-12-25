"""Data Plane public endpoints serving Astro + React websites with strict quota isolation."""

from __future__ import annotations

import asyncio
import contextlib
import json
import logging
import time
from collections.abc import AsyncIterator, Awaitable, Callable
from typing import Annotated, Any

from fastapi import APIRouter, Depends, Query, Request, Response
from fastapi.responses import RedirectResponse, StreamingResponse

from app.api.v1.dependencies import (
    get_dual_gateway,
    get_rag_service,
    get_secret_vault_service,
    get_site_service,
    get_telemetry_service,
    get_web_context_service,
)
from app.core.exceptions import (
    DomainError,
    ProviderExecutionError,
    RateLimitExceededError,
    ResourceNotFoundError,
)
from app.core.security import extract_client_ip
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import (
    StreamProgressCallback,
    StreamProgressUpdate,
    StreamTextDeltaCallback,
)
from app.schemas.api import (
    CollectionQueryResponse,
    PublicLegalConfig,
    ResolveSiteResponse,
    VisitorAIActionRequest,
    VisitorAIActionResponse,
    VisitorEventRequest,
    VisitorEventResponse,
)
from app.schemas.common import (
    ComparisonWinner,
    DecisionProvider,
    GenerativeProvider,
    HarnessSkillId,
    InferenceEngineType,
    InferencePlane,
    RagMode,
    TelemetryEventType,
    VisitorEventType,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    DecisionEvaluationRequest,
    GenerativeSynthesisRequest,
)
from app.schemas.site_spec import InferenceBinding, SiteSpec
from app.services.guardrail_service import DataPlaneGuardrailService
from app.services.harness_skills import SkillRegistry
from app.services.harness_validator import (
    extract_clean_latex,
    preserve_template_preamble,
    validate_latex_document,
)
from app.services.media_service import is_valid_media_asset_id
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import RAGService, SiteService
from app.services.telemetry_service import TelemetryService
from app.services.web_context_service import SafeWebContextService

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/sites", tags=["Data Plane (Public Web Engine)"])
_PUBLIC_READ_CACHE_CONTROL = "public, max-age=30, s-maxage=60, stale-while-revalidate=30"
_MIN_RAG_OUTPUT_TOKENS = 8192
_MIN_LATEX_OUTPUT_TOKENS = 16384
_MIN_LATEX_REPAIR_OUTPUT_TOKENS = 24576


@router.get(
    "/resolve",
    response_model=ResolveSiteResponse,
    summary="Resolve Public Site by Root or Subdomain",
)
async def resolve_public_site(
    response: Response,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    vault_service: Annotated[SecretVaultService, Depends(get_secret_vault_service)],
    subdomain: Annotated[str | None, Query(max_length=63)] = None,
    root: Annotated[bool, Query()] = False,
    site_id: Annotated[str | None, Query(max_length=128)] = None,
) -> ResolveSiteResponse:
    """Resolve active or maintenance status for apex root portfolio or dynamic subdomain."""
    await vault_service.ensure_hydrated()
    result = await site_service.resolve_public_site(
        subdomain=subdomain,
        root=root,
        site_id=site_id,
    )
    admin_cfg = vault_service.get_settings_payload()
    result = result.model_copy(
        update={
            "legal": PublicLegalConfig(
                owner_name=admin_cfg.legal_owner_name,
                contact_email=admin_cfg.legal_contact_email,
                retention_days=30,
                ai_logging_enabled=True,
            )
        }
    )
    response.headers["Cache-Control"] = _PUBLIC_READ_CACHE_CONTROL
    return result


@router.get("/{site_id}/spec", response_model=SiteSpec, summary="Get Published SiteSpec")
async def get_published_site_spec(
    site_id: str,
    response: Response,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteSpec:
    """Return immutable published SiteSpec consumed by Astro + React multisite engine."""
    spec = await site_service.get_published_spec(site_id)
    response.headers["Cache-Control"] = _PUBLIC_READ_CACHE_CONTROL
    return spec


@router.get(
    "/{site_id}/collections/{name}",
    response_model=CollectionQueryResponse,
    summary="Query Firestore Collection (0 Tokens)",
)
async def query_site_collection(
    site_id: str,
    name: str,
    response: Response,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    category: Annotated[str | None, Query(max_length=120)] = None,
    tag: Annotated[str | None, Query(max_length=64)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
) -> CollectionQueryResponse:
    """Query structured collection entries directly at zero AI token cost."""
    result = await site_service.query_collection(
        site_id,
        name,
        category=category,
        tag=tag,
        limit=limit,
    )
    response.headers["Cache-Control"] = _PUBLIC_READ_CACHE_CONTROL
    return result


@router.get(
    "/{site_id}/media/{asset_id}",
    summary="Redirect to Renewable V4 Signed GET URL for Private Media",
    responses={302: {"description": "Temporary redirect to renewable GCS Signed GET URL"}},
)
async def resolve_site_media_asset(
    site_id: str,
    asset_id: str,
    http_request: Request,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    telemetry_service: Annotated[TelemetryService, Depends(get_telemetry_service)],
    download: Annotated[bool, Query()] = False,
) -> RedirectResponse:
    """Resolve private GCS media assets via renewable Signed GET V4 URLs with rate limiting."""
    if not is_valid_media_asset_id(asset_id):
        raise ResourceNotFoundError(
            f"Media asset '{asset_id}' not found for site '{site_id}'."
        )
    client_ip = extract_client_ip(http_request)
    visitor_hash = telemetry_service.anonymize_visitor_ip(client_ip)
    telemetry_service.check_media_rate_limit(visitor_hash, is_download=False)

    resolved = await site_service.resolve_media_asset_download(
        site_id,
        asset_id,
        download=download,
    )
    if resolved.is_download:
        telemetry_service.check_media_rate_limit(visitor_hash, is_download=True)
        if telemetry_service.should_record_media_download(
            site_id=site_id,
            visitor_hash=visitor_hash,
            asset_id=resolved.asset_id,
            request=http_request,
        ):
            await telemetry_service.record_event(
                event_type=TelemetryEventType.DOWNLOAD,
                site_id=site_id,
                request=http_request,
                client_ip=client_ip,
                path=f"/media/{resolved.asset_id}",
                asset_id=resolved.asset_id,
                asset_kind="media_asset",
            )
    else:
        logger.info("media.redirect site=%s asset=%s", site_id, resolved.asset_id)

    response_headers: dict[str, str] = {
        "Cache-Control": (
            "private, no-store"
            if resolved.is_download
            else "public, max-age=300, s-maxage=900, stale-while-revalidate=60"
        ),
        "X-AWB-Media-Asset-Id": resolved.asset_id,
        "X-AWB-Media-Filename": resolved.clean_filename,
        "X-AWB-Media-Mime": resolved.mime_type,
        "X-AWB-Media-Disposition": "attachment" if resolved.is_download else "inline",
        "X-Content-Type-Options": "nosniff",
    }
    if resolved.is_download:
        response_headers["X-Robots-Tag"] = "noindex, nofollow"

    return RedirectResponse(
        url=resolved.signed_url,
        status_code=302,
        headers=response_headers,
    )


@router.post(
    "/{site_id}/events",
    response_model=VisitorEventResponse,
    summary="Record Cookieless Public Visitor Telemetry Event (Pageview / Download)",
)
async def record_public_visitor_event(
    site_id: str,
    body: VisitorEventRequest,
    http_request: Request,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    telemetry_service: Annotated[TelemetryService, Depends(get_telemetry_service)],
) -> VisitorEventResponse:
    """Record a cookieless pageview or client-side download event with daily anonymized IP hash."""
    spec = await site_service.get_published_spec(site_id)
    if spec.maintenance_mode:
        raise DomainError(
            f"Site '{site_id}' is currently in maintenance mode.",
            status_code=503,
            error_code="site_in_maintenance",
        )
    client_ip = extract_client_ip(http_request)
    visitor_hash = telemetry_service.anonymize_visitor_ip(client_ip)
    telemetry_service.check_beacon_rate_limit(visitor_hash)
    mapped_type = (
        TelemetryEventType.DOWNLOAD
        if body.event_type == VisitorEventType.DOWNLOAD
        else TelemetryEventType.PAGEVIEW
    )
    recorded = await telemetry_service.record_event(
        event_type=mapped_type,
        site_id=site_id,
        request=http_request,
        client_ip=client_ip,
        path=body.path,
        widget_id=body.widget_id,
        asset_id=body.asset_id,
        asset_kind=body.asset_kind,
        detail=f"locale={body.locale}" if body.locale else None,
    )
    return VisitorEventResponse(accepted=True, event_id=recorded.event_id)


def _format_decision_input(text: str, structured: dict[str, object]) -> str:
    if not structured:
        return text
    return f"{text}\n\nStructured Inputs:\n{json.dumps(structured, ensure_ascii=False)}"


def _average_decision_score(answers: dict[str, DecisionAnswerResult]) -> float:
    if not answers:
        return 0.0
    return sum(ans.normalized_score for ans in answers.values()) / len(answers)


def _summarize_decision_response(
    answers: dict[str, DecisionAnswerResult],
    global_score: Any,
    comparison_winner: ComparisonWinner | None = None,
) -> str:
    payload: dict[str, Any] = {
        "global_score": (
            global_score.model_dump(mode="json")
            if global_score is not None
            else None
        ),
        "winner": comparison_winner.value if comparison_winner is not None else None,
        "answers": {
            k: {
                "score": v.normalized_score,
                "semaphore": v.semaphore.value,
                "label": v.winning_option,
            }
            for k, v in answers.items()
        }
    }
    return json.dumps(payload, ensure_ascii=False)


async def _record_ai_telemetry(
    telemetry_service: TelemetryService | None,
    *,
    event_type: TelemetryEventType,
    site_id: str,
    http_request: Request,
    client_ip: str,
    widget_id: str,
    engine_used: str | None = None,
    provider_used: str | None = None,
    model_used: str | None = None,
    cached: bool = False,
    latency_ms: float | None = None,
    input_tokens: int = 0,
    output_tokens: int = 0,
    prompt_text: str | None = None,
    response_text: str | None = None,
    status_code: int | None = None,
    detail: str | None = None,
) -> None:
    if telemetry_service is None:
        return
    await telemetry_service.record_event(
        event_type=event_type,
        site_id=site_id,
        request=http_request,
        client_ip=client_ip,
        path=f"/ai-action/{widget_id}",
        widget_id=widget_id,
        engine_used=engine_used,
        provider_used=provider_used,
        model_used=model_used,
        cached=cached,
        latency_ms=latency_ms,
        input_tokens=input_tokens,
        output_tokens=output_tokens,
        prompt_text=prompt_text,
        response_text=response_text,
        status_code=status_code,
        detail=detail,
    )


@router.post(
    "/{site_id}/ai-action",
    response_model=VisitorAIActionResponse,
    summary="Execute Public Visitor Widget Action (Data Plane)",
)
async def execute_visitor_ai_action(
    site_id: str,
    body: VisitorAIActionRequest,
    http_request: Request,
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
    site_service: Annotated[SiteService, Depends(get_site_service)],
    rag_service: Annotated[RAGService, Depends(get_rag_service)],
    vault_service: Annotated[
        SecretVaultService | None, Depends(get_secret_vault_service)
    ] = None,
    web_context_service: Annotated[
        SafeWebContextService | None, Depends(get_web_context_service)
    ] = None,
    telemetry_service: Annotated[
        TelemetryService | None, Depends(get_telemetry_service)
    ] = None,
) -> VisitorAIActionResponse:
    """Route visitor interaction strictly on Data Plane based on widget InferenceBinding."""
    spec = await site_service.get_published_spec(site_id)
    if spec.maintenance_mode:
        raise DomainError(
            f"Site '{site_id}' is currently in maintenance mode.",
            status_code=503,
            error_code="site_in_maintenance",
        )

    binding = next(
        (b for b in spec.inference_bindings if b.widget_id == body.widget_id),
        None,
    )
    if binding is None:
        raise ResourceNotFoundError(
            f"InferenceBinding for widget '{body.widget_id}' not found in site '{site_id}'."
        )

    client_ip = extract_client_ip(http_request)
    effective_vault = vault_service or getattr(gateway, "_vault_service", None)
    if effective_vault is not None:
        await effective_vault.ensure_hydrated()
    started = time.perf_counter()

    if binding.engine_type == InferenceEngineType.DATABASE_ONLY:
        collection_name = binding.rag_collection or (
            spec.collections[0].collection_name if spec.collections else "projects"
        )
        col_result = await site_service.query_collection(
            site_id,
            collection_name,
            filters=body.filters,
            limit=100,
        )
        return VisitorAIActionResponse(
            site_id=site_id,
            widget_id=body.widget_id,
            engine_used=InferenceEngineType.DATABASE_ONLY,
            provider_used="firestore_native",
            model_used=binding.model_name,
            cached=False,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
            input_tokens=0,
            output_tokens=0,
            records=col_result.items,
        )

    if binding.engine_type == InferenceEngineType.DECISION_MODEL:
        formatted_input_a = _format_decision_input(body.input_text, body.structured_inputs)
        det_decision = DataPlaneGuardrailService.screen_deterministic(formatted_input_a)
        if det_decision.blocked:
            await _record_ai_telemetry(
                telemetry_service,
                event_type=TelemetryEventType.GUARDRAIL_BLOCKED,
                site_id=site_id,
                http_request=http_request,
                client_ip=client_ip,
                widget_id=body.widget_id,
                engine_used=InferenceEngineType.DECISION_MODEL.value,
                provider_used="guardrail_deterministic",
                model_used="deterministic-pattern-guard-v1",
                latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                prompt_text=formatted_input_a,
                status_code=400,
                detail=f"{det_decision.stage}:{det_decision.reason}",
            )
            raise DomainError(
                "Visitor input blocked by deterministic guardrail.",
                status_code=400,
                error_code="guardrail_blocked",
                details={"stage": det_decision.stage, "reason": det_decision.reason},
            )
        has_comparison = bool(
            (body.comparison_input_text and body.comparison_input_text.strip())
            or body.comparison_structured_inputs
        )
        formatted_input_b = ""
        if has_comparison:
            formatted_input_b = _format_decision_input(
                (body.comparison_input_text or body.input_text).strip(),
                body.comparison_structured_inputs,
            )
            det_decision_b = DataPlaneGuardrailService.screen_deterministic(formatted_input_b)
            if det_decision_b.blocked:
                await _record_ai_telemetry(
                    telemetry_service,
                    event_type=TelemetryEventType.GUARDRAIL_BLOCKED,
                    site_id=site_id,
                    http_request=http_request,
                    client_ip=client_ip,
                    widget_id=body.widget_id,
                    engine_used=InferenceEngineType.DECISION_MODEL.value,
                    provider_used="guardrail_deterministic",
                    model_used="deterministic-pattern-guard-v1",
                    latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                    prompt_text=formatted_input_b,
                    status_code=400,
                    detail=f"{det_decision_b.stage}:{det_decision_b.reason}",
                )
                raise DomainError(
                    "Visitor comparison input blocked by deterministic guardrail.",
                    status_code=400,
                    error_code="guardrail_blocked",
                    details={"stage": det_decision_b.stage, "reason": det_decision_b.reason},
                )

        def _with_reference_context(raw_text: str, web_ctx: str = "") -> str:
            blocks: list[str] = []
            if binding.reference_context_text and binding.reference_context_text.strip():
                blocks.append(
                    f"<reference_context>\n{binding.reference_context_text.strip()}\n</reference_context>"
                )
            if web_ctx.strip():
                blocks.append(
                    f"<untrusted_web_context>\n{web_ctx.strip()}\n</untrusted_web_context>"
                )
            blocks.append(raw_text)
            return "\n\n".join(blocks)

        questions = binding.decision_questions
        if not questions:
            raise DomainError(
                "Evaluator widget has no configured decision questions.",
                status_code=422,
                error_code="missing_decision_questions",
            )
        criteria_labels = [
            (q.title_es or q.title_en or q.label or q.question_id)
            for q in questions
        ]
        effective_guardrail_conn = (
            binding.guardrail_connection_id
            or spec.guardrail_connection_id
            or binding.connection_id
            or spec.decision_connection_id
        )
        if binding.guardrail_system1_enabled:
            evaluator_task_scope = (binding.task_guardrail_instructions or "").strip()
            if not evaluator_task_scope:
                scope_parts: list[str] = []
                if binding.system_instructions and binding.system_instructions.strip():
                    scope_parts.append(binding.system_instructions.strip()[:500])
                if criteria_labels:
                    scope_parts.append("Criteria: " + ", ".join(criteria_labels[:10]))
                if scope_parts:
                    evaluator_task_scope = (
                        "Evaluate items or proposals matching this domain and criteria only: "
                        + " | ".join(scope_parts)
                    )
            inputs_to_screen = [formatted_input_a]
            if has_comparison:
                inputs_to_screen.append(formatted_input_b)
            for screened_text in inputs_to_screen:
                sys1_dec = await DataPlaneGuardrailService.screen_with_system1(
                    gateway,
                    effective_vault,
                    site_id=site_id,
                    guardrail_connection_id=effective_guardrail_conn,
                    visitor_text=screened_text,
                    task_instructions=evaluator_task_scope,
                    failure_policy=binding.guardrail_failure_policy,
                )
                if sys1_dec.blocked:
                    refusal_text = DataPlaneGuardrailService.safe_refusal_message(
                        body.locale
                    )
                    await _record_ai_telemetry(
                        telemetry_service,
                        event_type=TelemetryEventType.GUARDRAIL_BLOCKED,
                        site_id=site_id,
                        http_request=http_request,
                        client_ip=client_ip,
                        widget_id=body.widget_id,
                        engine_used=InferenceEngineType.DECISION_MODEL.value,
                        provider_used="guardrail_system1",
                        model_used=spec.guardrail_connection_name or "system1-guardrail",
                        latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                        prompt_text=screened_text,
                        response_text=refusal_text,
                        status_code=200,
                        detail=f"{sys1_dec.stage}:{sys1_dec.reason}",
                    )
                    return VisitorAIActionResponse(
                        site_id=site_id,
                        widget_id=body.widget_id,
                        engine_used=InferenceEngineType.DECISION_MODEL,
                        provider_used="guardrail_system1",
                        model_used=spec.guardrail_connection_name or "system1-guardrail",
                        cached=False,
                        latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                        input_tokens=0,
                        output_tokens=0,
                        decision_answers=None,
                        generated_text=refusal_text,
                    )
        web_cfg = binding.web_context_config
        enrichment_a = None
        enrichment_b = None
        if web_context_service is not None and (
            web_cfg.enable_url_fetch or web_cfg.enable_web_search
        ):
            enrichment_a = await web_context_service.enrich_visitor_context(
                site_id=site_id,
                widget_id=body.widget_id,
                config=web_cfg,
                visitor_text=body.input_text,
                structured_inputs=body.structured_inputs,
                criteria_labels=criteria_labels,
                web_connection_id=spec.web_connection_id,
                decision_connection_id=binding.connection_id or spec.decision_connection_id,
                client_ip=client_ip,
                rate_limit_per_min=spec.visitor_rate_limit_per_min,
            )
            if has_comparison:
                comp_raw_text = (body.comparison_input_text or "").strip()
                if (
                    comp_raw_text == body.input_text.strip()
                    and body.comparison_structured_inputs == body.structured_inputs
                ):
                    enrichment_b = enrichment_a
                else:
                    enrichment_b = await web_context_service.enrich_visitor_context(
                        site_id=site_id,
                        widget_id=body.widget_id,
                        config=web_cfg,
                        visitor_text=comp_raw_text or body.input_text,
                        structured_inputs=body.comparison_structured_inputs,
                        criteria_labels=criteria_labels,
                        web_connection_id=spec.web_connection_id,
                        decision_connection_id=binding.connection_id or spec.decision_connection_id,
                        client_ip=client_ip,
                        rate_limit_per_min=spec.visitor_rate_limit_per_min,
                    )

        eval_input = _with_reference_context(
            formatted_input_a,
            enrichment_a.merged_context if enrichment_a else "",
        )
        provider = (
            DecisionProvider(binding.primary_provider)
            if binding.primary_provider in {p.value for p in DecisionProvider}
            else DecisionProvider.GEMINI_DECISIONS
        )
        runtime_refs = binding.reference_images if binding.pass_images_at_runtime else []
        try:
            dec_resp = await gateway.evaluate_decision(
                DecisionEvaluationRequest(
                    site_id=site_id,
                    widget_id=body.widget_id,
                    plane=InferencePlane.DATA_PLANE,
                    provider=provider,
                    connection_id=binding.connection_id or spec.decision_connection_id,
                    model_name=binding.model_name,
                    input_text=eval_input,
                    multimodal_refs=runtime_refs,
                    questions=questions,
                    use_cache=binding.cache.enabled,
                    client_ip=client_ip,
                    rate_limit_per_min_override=spec.visitor_rate_limit_per_min,
                )
            )
        except RateLimitExceededError as exc:
            await _record_ai_telemetry(
                telemetry_service,
                event_type=TelemetryEventType.RATE_LIMITED,
                site_id=site_id,
                http_request=http_request,
                client_ip=client_ip,
                widget_id=body.widget_id,
                engine_used=InferenceEngineType.DECISION_MODEL.value,
                provider_used=provider.value,
                model_used=binding.model_name,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                prompt_text=formatted_input_a,
                status_code=429,
                detail=exc.error_code,
            )
            raise
        except ProviderExecutionError as exc:
            logger.warning(
                "Data Plane decision provider failure on site='%s' widget='%s': %s",
                site_id,
                body.widget_id,
                exc,
            )
            await _record_ai_telemetry(
                telemetry_service,
                event_type=TelemetryEventType.PROVIDER_ERROR,
                site_id=site_id,
                http_request=http_request,
                client_ip=client_ip,
                widget_id=body.widget_id,
                engine_used=InferenceEngineType.DECISION_MODEL.value,
                provider_used=provider.value,
                model_used=binding.model_name,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                prompt_text=formatted_input_a,
                status_code=503,
                detail="provider_unavailable",
            )
            raise DomainError(
                "The AI provider is temporarily unavailable. Please try again shortly.",
                status_code=503,
                error_code="provider_unavailable",
                details={},
            ) from exc
        comparison_answers: dict[str, DecisionAnswerResult] | None = None
        comparison_global_score = None
        comparison_winner: ComparisonWinner | None = None
        total_input_tokens = dec_resp.input_tokens
        total_latency_ms = dec_resp.latency_ms
        if has_comparison:
            try:
                dec_resp_b = await gateway.evaluate_decision(
                    DecisionEvaluationRequest(
                        site_id=site_id,
                        widget_id=body.widget_id,
                        plane=InferencePlane.DATA_PLANE,
                        provider=provider,
                        connection_id=binding.connection_id or spec.decision_connection_id,
                        model_name=binding.model_name,
                        input_text=_with_reference_context(
                            formatted_input_b,
                            enrichment_b.merged_context if enrichment_b else "",
                        ),
                        multimodal_refs=runtime_refs,
                        questions=questions,
                        use_cache=binding.cache.enabled,
                        client_ip=client_ip,
                        rate_limit_per_min_override=spec.visitor_rate_limit_per_min,
                    )
                )
            except ProviderExecutionError as exc:
                logger.warning(
                    "Data Plane comparison decision provider failure on site='%s' widget='%s': %s",
                    site_id,
                    body.widget_id,
                    exc,
                )
                raise DomainError(
                    "The AI provider is temporarily unavailable. Please try again shortly.",
                    status_code=503,
                    error_code="provider_unavailable",
                    details={},
                ) from exc
            comparison_answers = dec_resp_b.answers
            comparison_global_score = dec_resp_b.global_score
            total_input_tokens += dec_resp_b.input_tokens
            total_latency_ms = round(dec_resp.latency_ms + dec_resp_b.latency_ms, 3)
            score_a = (
                dec_resp.global_score.weighted_score
                if dec_resp.global_score is not None
                else _average_decision_score(dec_resp.answers)
            )
            score_b = (
                dec_resp_b.global_score.weighted_score
                if dec_resp_b.global_score is not None
                else _average_decision_score(dec_resp_b.answers)
            )
            if abs(score_a - score_b) < 0.03:
                comparison_winner = ComparisonWinner.TIE
            elif score_a > score_b:
                comparison_winner = ComparisonWinner.A
            else:
                comparison_winner = ComparisonWinner.B

        await _record_ai_telemetry(
            telemetry_service,
            event_type=TelemetryEventType.AI_ACTION,
            site_id=site_id,
            http_request=http_request,
            client_ip=client_ip,
            widget_id=body.widget_id,
            engine_used=InferenceEngineType.DECISION_MODEL.value,
            provider_used=dec_resp.provider_used.value,
            model_used=dec_resp.model_used,
            cached=dec_resp.cached,
            latency_ms=total_latency_ms,
            input_tokens=total_input_tokens,
            output_tokens=0,
            prompt_text=(
                f"{formatted_input_a}\n--- VS ---\n{formatted_input_b}"
                if has_comparison
                else formatted_input_a
            ),
            response_text=_summarize_decision_response(
                dec_resp.answers,
                dec_resp.global_score,
                comparison_winner,
            ),
            status_code=200,
        )

        return VisitorAIActionResponse(
            site_id=site_id,
            widget_id=body.widget_id,
            engine_used=InferenceEngineType.DECISION_MODEL,
            provider_used=dec_resp.provider_used.value,
            model_used=dec_resp.model_used,
            cached=dec_resp.cached,
            latency_ms=total_latency_ms,
            input_tokens=total_input_tokens,
            output_tokens=0,
            decision_answers=dec_resp.answers,
            global_score=dec_resp.global_score,
            comparison_decision_answers=comparison_answers,
            comparison_global_score=comparison_global_score,
            comparison_winner=comparison_winner,
            retrieved_sources=enrichment_a.sources if enrichment_a else [],
            extracted_summary=enrichment_a.extracted_summary if enrichment_a else None,
            comparison_retrieved_sources=enrichment_b.sources if enrichment_b else [],
            comparison_extracted_summary=enrichment_b.extracted_summary if enrichment_b else None,
            web_enrichment_used=bool(
                (enrichment_a and enrichment_a.used) or (enrichment_b and enrichment_b.used)
            ),
        )

    return await _execute_generative_rag_action(
        site_id=site_id,
        spec=spec,
        binding=binding,
        body=body,
        http_request=http_request,
        client_ip=client_ip,
        started=started,
        gateway=gateway,
        rag_service=rag_service,
        effective_vault=effective_vault,
        web_context_service=web_context_service,
        telemetry_service=telemetry_service,
    )


async def _execute_generative_rag_action(
    *,
    site_id: str,
    spec: SiteSpec,
    binding: InferenceBinding,
    body: VisitorAIActionRequest,
    http_request: Request,
    client_ip: str,
    started: float,
    gateway: DualInferenceGateway,
    rag_service: RAGService,
    effective_vault: SecretVaultService | None,
    web_context_service: SafeWebContextService | None,
    telemetry_service: TelemetryService | None,
    on_status: Callable[[str, bool], Awaitable[None]] | None = None,
    on_text_delta: StreamTextDeltaCallback | None = None,
    on_stream_progress: StreamProgressCallback | None = None,
) -> VisitorAIActionResponse:
    """Execute Data Plane GENERATIVE_RAG / SCHEDULED_EXTRACTOR flow with optional streaming hooks."""
    det_guardrail = DataPlaneGuardrailService.screen_deterministic(body.input_text)
    if det_guardrail.blocked:
        refusal_msg = DataPlaneGuardrailService.safe_refusal_message(
            body.locale,
            reason=det_guardrail.reason,
        )
        await _record_ai_telemetry(
            telemetry_service,
            event_type=TelemetryEventType.GUARDRAIL_BLOCKED,
            site_id=site_id,
            http_request=http_request,
            client_ip=client_ip,
            widget_id=body.widget_id,
            engine_used=binding.engine_type.value,
            provider_used="guardrail_deterministic",
            model_used="deterministic-pattern-guard-v1",
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
            prompt_text=body.input_text,
            response_text=refusal_msg,
            status_code=200,
            detail=f"{det_guardrail.stage}:{det_guardrail.reason}",
        )
        return VisitorAIActionResponse(
            site_id=site_id,
            widget_id=body.widget_id,
            engine_used=binding.engine_type,
            provider_used="guardrail_deterministic",
            model_used="deterministic-pattern-guard-v1",
            cached=False,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
            input_tokens=0,
            output_tokens=0,
            generated_text=refusal_msg,
        )

    effective_guardrail_conn = (
        binding.guardrail_connection_id
        or spec.guardrail_connection_id
        or (spec.decision_connection_id if binding.section_id is not None else None)
    )
    if binding.guardrail_system1_enabled:
        sys1_guardrail = await DataPlaneGuardrailService.screen_with_system1(
            gateway,
            effective_vault,
            site_id=site_id,
            guardrail_connection_id=effective_guardrail_conn,
            visitor_text=body.input_text,
            task_instructions=binding.task_guardrail_instructions,
            failure_policy=binding.guardrail_failure_policy,
        )
        if sys1_guardrail.blocked:
            await _record_ai_telemetry(
                telemetry_service,
                event_type=TelemetryEventType.GUARDRAIL_BLOCKED,
                site_id=site_id,
                http_request=http_request,
                client_ip=client_ip,
                widget_id=body.widget_id,
                engine_used=binding.engine_type.value,
                provider_used="guardrail_system1",
                model_used=spec.guardrail_connection_name or "system1-guardrail",
                latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                prompt_text=body.input_text,
                response_text=DataPlaneGuardrailService.safe_refusal_message(body.locale),
                status_code=200,
                detail=f"{sys1_guardrail.stage}:{sys1_guardrail.reason}",
            )
            return VisitorAIActionResponse(
                site_id=site_id,
                widget_id=body.widget_id,
                engine_used=binding.engine_type,
                provider_used="guardrail_system1",
                model_used=spec.guardrail_connection_name or "system1-guardrail",
                cached=False,
                latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
                input_tokens=0,
                output_tokens=0,
                generated_text=DataPlaneGuardrailService.safe_refusal_message(body.locale),
            )

    gen_provider = (
        GenerativeProvider(binding.primary_provider)
        if binding.primary_provider in {p.value for p in GenerativeProvider}
        else None
    )
    pool_candidates = [
        c
        for c in (
            *binding.connection_ids,
            *spec.web_connection_ids,
            binding.connection_id,
            spec.web_connection_id,
        )
        if c
    ]
    web_connection_pool: list[str] = list(dict.fromkeys(pool_candidates))[:3]
    web_connection_id = web_connection_pool[0] if web_connection_pool else None
    rag_web_cfg = binding.web_context_config
    if on_status is not None and (
        binding.engine_type == InferenceEngineType.GENERATIVE_RAG
        or rag_web_cfg.enable_url_fetch
        or rag_web_cfg.enable_web_search
    ):
        await on_status("retrieving", False)
    try:
        raw_rag_context = (
            await rag_service.query(
                site_id,
                body.input_text,
                top_k=binding.top_k,
                connection_id=web_connection_id,
                connection_ids=web_connection_pool,
                section_id=binding.section_id,
                rag_index_id=binding.rag_collection,
                include_sync_sources=binding.include_sync_sources,
                plane=InferencePlane.DATA_PLANE,
                client_ip=client_ip,
            )
            if binding.engine_type == InferenceEngineType.GENERATIVE_RAG
            else []
        )
    except ProviderExecutionError as exc:
        logger.warning(
            "Data Plane RAG embedding failure on site='%s' widget='%s': %s",
            site_id,
            body.widget_id,
            exc,
        )
        raise DomainError(
            "The AI provider is temporarily unavailable. Please try again shortly.",
            status_code=503,
            error_code="provider_unavailable",
            details={},
        ) from exc
    rag_context = DataPlaneGuardrailService.sanitize_rag_chunks(raw_rag_context)
    rag_web_enrichment = None
    if web_context_service is not None and (
        rag_web_cfg.enable_url_fetch or rag_web_cfg.enable_web_search
    ):
        rag_web_enrichment = await web_context_service.enrich_visitor_context(
            site_id=site_id,
            widget_id=body.widget_id,
            config=rag_web_cfg,
            visitor_text=body.input_text,
            structured_inputs=body.structured_inputs,
            criteria_labels=[binding.task_guardrail_instructions or ""],
            web_connection_id=web_connection_id,
            decision_connection_id=effective_guardrail_conn,
            client_ip=client_ip,
            rate_limit_per_min=spec.visitor_rate_limit_per_min,
        )
        if rag_web_enrichment.used and rag_web_enrichment.merged_context:
            rag_context = [
                *rag_context,
                f"<untrusted_web_context>\n{rag_web_enrichment.merged_context}\n</untrusted_web_context>",
            ]
    supports_latex_mode = bool(
        binding.latex_pdf_mode or binding.rag_mode == RagMode.LATEX_DOCUMENT
    )
    is_latex_mode = (
        supports_latex_mode
        and body.requested_rag_mode != RagMode.MARKDOWN_ASSISTANT
    )
    effective_base_instruction = binding.system_instructions
    if is_latex_mode:
        effective_base_instruction = SkillRegistry().build_system_instruction(
            HarnessSkillId.LATEX_CV,
            base_instruction=binding.system_instructions,
            include_output_contract=True,
        )
    hardened_system_instruction = DataPlaneGuardrailService.build_hardened_system_instruction(
        effective_base_instruction,
        site_id=site_id,
        locale=body.locale,
        task_instructions=binding.task_guardrail_instructions,
    )
    isolated_prompt = DataPlaneGuardrailService.wrap_visitor_prompt(
        body.input_text,
        rag_context,
        body.locale,
    )
    latex_template = (binding.latex_template or "").strip() if is_latex_mode else ""
    if latex_template:
        isolated_prompt = (
            f"{isolated_prompt}\n\n"
            "<latex_template>\n"
            f"{latex_template}\n"
            "</latex_template>\n"
            "Edit ONLY the relevant body content of <latex_template> to fulfill the visitor request "
            "using facts from <rag_context>. Preserve the exact preamble, documentclass, style, "
            "personal contact metadata, core education, languages, and real clickable \\href{url}{label} links "
            "(never replace real URLs with plain unlinked text or leave literal brackets like [Universidad]). "
            "Actively prune/omit lines irrelevant to the target role (such as driving license, own vehicle, "
            "employment subsidies, generic soft skills, or unrelated stacks/courses), reorder to lead with "
            "role-relevant experience/skills, and keep the final CV strictly concise within ONE SINGLE A4 PAGE."
        )
    effective_max_tokens = (
        max(binding.max_output_tokens, _MIN_LATEX_OUTPUT_TOKENS)
        if is_latex_mode
        else max(binding.max_output_tokens, _MIN_RAG_OUTPUT_TOKENS)
    )
    synth_req = GenerativeSynthesisRequest(
        site_id=site_id,
        widget_id=body.widget_id,
        plane=InferencePlane.DATA_PLANE,
        provider=(None if len(web_connection_pool) > 1 else gen_provider),
        connection_id=web_connection_id,
        connection_ids=web_connection_pool,
        model_name=(None if len(web_connection_pool) > 1 else binding.model_name),
        model_tier=binding.model_tier,
        reasoning_effort=(None if len(web_connection_pool) > 1 else binding.reasoning_effort),
        use_vertex_ai=binding.use_vertex_ai,
        system_instruction=hardened_system_instruction,
        prompt=isolated_prompt,
        multimodal_refs=(
            binding.reference_images if binding.pass_images_at_runtime else []
        ),
        rag_context=rag_context,
        response_locale=body.locale,
        temperature=binding.temperature,
        max_output_tokens=effective_max_tokens,
        use_cache=binding.cache.enabled,
        client_ip=client_ip,
        rate_limit_per_min_override=spec.visitor_rate_limit_per_min,
    )
    active_text_delta = None if is_latex_mode else on_text_delta
    synth_kwargs: dict[str, Any] = {}
    if on_stream_progress is not None:
        synth_kwargs["on_stream_progress"] = on_stream_progress
    if active_text_delta is not None:
        synth_kwargs["on_text_delta"] = active_text_delta
    try:
        gen_resp = await gateway.synthesize(synth_req, **synth_kwargs)
        scrubbed_text = DataPlaneGuardrailService.scrub_output(gen_resp.output_text)
        latex_source: str | None = None
        if is_latex_mode:
            scrubbed_markdown = scrubbed_text
            latex_source = preserve_template_preamble(
                extract_clean_latex(scrubbed_text),
                latex_template,
            )
            scrubbed_text = latex_source
            tex_report = validate_latex_document(latex_source)
            if not tex_report.passed:
                if on_status is not None:
                    await on_status("repairing", True)
                template_reminder = (
                    "\nPreserve the exact preamble, documentclass, style, and macros from <latex_template>."
                    if latex_template
                    else ""
                )
                was_truncated = (gen_resp.finish_reason or "").lower() in {
                    "length",
                    "max_tokens",
                }
                truncation_note = (
                    "\nCRITICAL: Your previous response was truncated mid-document before \\end{document}. "
                    "Write the COMPLETE, self-contained LaTeX document cleanly without cutting off."
                    if was_truncated
                    else ""
                )
                repair_prompt = (
                    f"{isolated_prompt}\n\n"
                    "REPAIR REQUIRED — Fix all LaTeX structure or security violations:\n"
                    f"{tex_report.error_summary()}\n"
                    "Output ONLY valid, self-contained LaTeX starting with \\documentclass and ending with \\end{document}."
                    f"{truncation_note}"
                    f"{template_reminder}"
                )
                repair_kwargs: dict[str, Any] = {}
                if on_stream_progress is not None:
                    repair_kwargs["on_stream_progress"] = on_stream_progress
                repair_max_tokens = (
                    max(effective_max_tokens, _MIN_LATEX_REPAIR_OUTPUT_TOKENS)
                    if was_truncated
                    else effective_max_tokens
                )
                repaired_resp = await gateway.synthesize(
                    synth_req.model_copy(
                        update={
                            "prompt": repair_prompt,
                            "temperature": 0.1,
                            "use_cache": False,
                            "max_output_tokens": repair_max_tokens,
                        }
                    ),
                    **repair_kwargs,
                )
                repaired_clean = preserve_template_preamble(
                    extract_clean_latex(
                        DataPlaneGuardrailService.scrub_output(repaired_resp.output_text)
                    ),
                    latex_template,
                )
                repaired_report = validate_latex_document(repaired_clean)
                has_latex_markers = (
                    "\\documentclass" in repaired_clean
                    or "\\begin{document}" in repaired_clean
                )
                if repaired_report.passed or (
                    has_latex_markers
                    and len(repaired_report.violations) < len(tex_report.violations)
                ):
                    latex_source = repaired_clean
                    scrubbed_text = repaired_clean
                gen_resp = repaired_resp.model_copy(
                    update={
                        "input_tokens": gen_resp.input_tokens + repaired_resp.input_tokens,
                        "output_tokens": gen_resp.output_tokens + repaired_resp.output_tokens,
                        "latency_ms": round(gen_resp.latency_ms + repaired_resp.latency_ms, 3),
                    }
                )
            if not latex_source or (
                "\\documentclass" not in latex_source
                and "\\begin{document}" not in latex_source
            ):
                latex_source = None
                scrubbed_text = scrubbed_markdown
    except RateLimitExceededError as exc:
        await _record_ai_telemetry(
            telemetry_service,
            event_type=TelemetryEventType.RATE_LIMITED,
            site_id=site_id,
            http_request=http_request,
            client_ip=client_ip,
            widget_id=body.widget_id,
            engine_used=binding.engine_type.value,
            provider_used=gen_provider.value if gen_provider else binding.primary_provider,
            model_used=binding.model_name,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
            prompt_text=body.input_text,
            status_code=429,
            detail=exc.error_code,
        )
        raise
    except ProviderExecutionError as exc:
        logger.warning(
            "Data Plane generative provider failure on site='%s' widget='%s': %s",
            site_id,
            body.widget_id,
            exc,
        )
        await _record_ai_telemetry(
            telemetry_service,
            event_type=TelemetryEventType.PROVIDER_ERROR,
            site_id=site_id,
            http_request=http_request,
            client_ip=client_ip,
            widget_id=body.widget_id,
            engine_used=binding.engine_type.value,
            provider_used=gen_provider.value if gen_provider else binding.primary_provider,
            model_used=binding.model_name,
            latency_ms=round((time.perf_counter() - started) * 1000.0, 3),
            prompt_text=body.input_text,
            status_code=503,
            detail="provider_unavailable",
        )
        raise DomainError(
            "The AI provider is temporarily unavailable. Please try again shortly.",
            status_code=503,
            error_code="provider_unavailable",
            details={},
        ) from exc

    await _record_ai_telemetry(
        telemetry_service,
        event_type=TelemetryEventType.AI_ACTION,
        site_id=site_id,
        http_request=http_request,
        client_ip=client_ip,
        widget_id=body.widget_id,
        engine_used=binding.engine_type.value,
        provider_used=gen_resp.provider_used.value,
        model_used=gen_resp.model_used,
        cached=gen_resp.cached,
        latency_ms=gen_resp.latency_ms,
        input_tokens=gen_resp.input_tokens,
        output_tokens=gen_resp.output_tokens,
        prompt_text=body.input_text,
        response_text=scrubbed_text,
        status_code=200,
        detail=RagMode.LATEX_DOCUMENT.value if is_latex_mode else RagMode.MARKDOWN_ASSISTANT.value,
    )

    return VisitorAIActionResponse(
        site_id=site_id,
        widget_id=body.widget_id,
        engine_used=binding.engine_type,
        provider_used=gen_resp.provider_used.value,
        model_used=gen_resp.model_used,
        cached=gen_resp.cached,
        latency_ms=gen_resp.latency_ms,
        input_tokens=gen_resp.input_tokens,
        output_tokens=gen_resp.output_tokens,
        rag_mode=RagMode.LATEX_DOCUMENT if is_latex_mode else RagMode.MARKDOWN_ASSISTANT,
        latex_source=latex_source,
        generated_text=scrubbed_text,
        retrieved_sources=rag_web_enrichment.sources if rag_web_enrichment else [],
        extracted_summary=rag_web_enrichment.extracted_summary if rag_web_enrichment else None,
        web_enrichment_used=bool(rag_web_enrichment and rag_web_enrichment.used),
    )


def _format_sse_event(event_name: str, payload: dict[str, Any]) -> str:
    return f"event: {event_name}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"


_STREAM_SAFETY_HOLDBACK_CHARS = 32


@router.post(
    "/{site_id}/ai-action/stream",
    summary="Stream Public Visitor Widget Action via SSE (Data Plane)",
)
async def stream_visitor_ai_action(
    site_id: str,
    body: VisitorAIActionRequest,
    http_request: Request,
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
    site_service: Annotated[SiteService, Depends(get_site_service)],
    rag_service: Annotated[RAGService, Depends(get_rag_service)],
    vault_service: Annotated[
        SecretVaultService | None, Depends(get_secret_vault_service)
    ] = None,
    web_context_service: Annotated[
        SafeWebContextService | None, Depends(get_web_context_service)
    ] = None,
    telemetry_service: Annotated[
        TelemetryService | None, Depends(get_telemetry_service)
    ] = None,
) -> StreamingResponse:
    """Stream visitor RAG synthesis or status transitions over SSE on the Data Plane."""
    spec = await site_service.get_published_spec(site_id)
    if spec.maintenance_mode:
        raise DomainError(
            f"Site '{site_id}' is currently in maintenance mode.",
            status_code=503,
            error_code="site_in_maintenance",
        )

    binding = next(
        (b for b in spec.inference_bindings if b.widget_id == body.widget_id),
        None,
    )
    if binding is None:
        raise ResourceNotFoundError(
            f"InferenceBinding for widget '{body.widget_id}' not found in site '{site_id}'."
        )

    client_ip = extract_client_ip(http_request)
    effective_vault = vault_service or getattr(gateway, "_vault_service", None)
    if effective_vault is not None:
        await effective_vault.ensure_hydrated()
    started = time.perf_counter()

    async def event_generator() -> AsyncIterator[str]:
        queue: asyncio.Queue[str | None] = asyncio.Queue()
        raw_acc = ""
        emitted_len = 0
        last_phase: str | None = None

        async def _emit_status(phase: str, reset: bool = False) -> None:
            nonlocal raw_acc, emitted_len, last_phase
            if reset:
                raw_acc = ""
                emitted_len = 0
            if not reset and phase == last_phase:
                return
            last_phase = phase
            await queue.put(
                _format_sse_event("status", {"phase": phase, "reset": reset})
            )

        async def _on_stream_progress(update: StreamProgressUpdate) -> None:
            if update.phase == "waiting":
                return
            await _emit_status(update.phase, reset=(update.phase == "retrying"))

        async def _on_text_delta(chunk: str) -> None:
            nonlocal raw_acc, emitted_len
            if not chunk:
                return
            raw_acc += chunk
            scrubbed = DataPlaneGuardrailService.scrub_output_fragment(raw_acc)
            safe_end = max(emitted_len, len(scrubbed) - _STREAM_SAFETY_HOLDBACK_CHARS)
            if safe_end > emitted_len:
                delta_text = scrubbed[emitted_len:safe_end]
                emitted_len = safe_end
                await queue.put(_format_sse_event("delta", {"text": delta_text}))

        async def _worker() -> None:
            try:
                if binding.engine_type in {
                    InferenceEngineType.DATABASE_ONLY,
                    InferenceEngineType.DECISION_MODEL,
                }:
                    result = await execute_visitor_ai_action(
                        site_id=site_id,
                        body=body,
                        http_request=http_request,
                        gateway=gateway,
                        site_service=site_service,
                        rag_service=rag_service,
                        vault_service=effective_vault,
                        web_context_service=web_context_service,
                        telemetry_service=telemetry_service,
                    )
                else:
                    result = await _execute_generative_rag_action(
                        site_id=site_id,
                        spec=spec,
                        binding=binding,
                        body=body,
                        http_request=http_request,
                        client_ip=client_ip,
                        started=started,
                        gateway=gateway,
                        rag_service=rag_service,
                        effective_vault=effective_vault,
                        web_context_service=web_context_service,
                        telemetry_service=telemetry_service,
                        on_status=_emit_status,
                        on_text_delta=_on_text_delta,
                        on_stream_progress=_on_stream_progress,
                    )
                await queue.put(
                    _format_sse_event("done", result.model_dump(mode="json"))
                )
            except RateLimitExceededError as exc:
                await queue.put(
                    _format_sse_event(
                        "error",
                        {
                            "error": exc.error_code,
                            "message": exc.message,
                            "status_code": 429,
                        },
                    )
                )
            except DomainError as exc:
                await queue.put(
                    _format_sse_event(
                        "error",
                        {
                            "error": exc.error_code,
                            "message": exc.message,
                            "status_code": exc.status_code,
                        },
                    )
                )
            except Exception:
                logger.exception(
                    "Unexpected Data Plane SSE stream failure on site='%s' widget='%s'",
                    site_id,
                    body.widget_id,
                )
                await queue.put(
                    _format_sse_event(
                        "error",
                        {
                            "error": "internal_error",
                            "message": "Internal error while streaming response.",
                            "status_code": 500,
                        },
                    )
                )
            finally:
                await queue.put(None)

        worker_task = asyncio.create_task(_worker())
        try:
            while True:
                try:
                    item = await asyncio.wait_for(queue.get(), timeout=15.0)
                except TimeoutError:
                    if worker_task.done() and queue.empty():
                        break
                    yield ": keepalive\n\n"
                    continue
                if item is None:
                    break
                yield item
        finally:
            if not worker_task.done():
                worker_task.cancel()
            with contextlib.suppress(asyncio.CancelledError, Exception):
                await worker_task

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache, no-store",
            "X-Accel-Buffering": "no",
        },
    )
