"""Data Plane public endpoints serving Astro + React websites with strict quota isolation."""

from __future__ import annotations

import time
from typing import Annotated

from fastapi import APIRouter, Depends, Query, Request

from app.api.v1.dependencies import (
    get_dual_gateway,
    get_rag_service,
    get_secret_vault_service,
    get_site_service,
)
from app.core.exceptions import DomainError, ResourceNotFoundError
from app.core.security import extract_client_ip
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    CollectionQueryResponse,
    ResolveSiteResponse,
    VisitorAIActionRequest,
    VisitorAIActionResponse,
)
from app.schemas.common import (
    DecisionProvider,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    GenerativeSynthesisRequest,
)
from app.schemas.site_spec import SiteSpec
from app.services.guardrail_service import DataPlaneGuardrailService
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import RAGService, SiteService

router = APIRouter(prefix="/sites", tags=["Data Plane (Public Web Engine)"])


@router.get(
    "/resolve",
    response_model=ResolveSiteResponse,
    summary="Resolve Public Site by Root or Subdomain",
)
async def resolve_public_site(
    site_service: Annotated[SiteService, Depends(get_site_service)],
    subdomain: Annotated[str | None, Query(max_length=63)] = None,
    root: Annotated[bool, Query()] = False,
    site_id: Annotated[str | None, Query(max_length=128)] = None,
) -> ResolveSiteResponse:
    """Resolve active or maintenance status for apex root portfolio or dynamic subdomain."""
    return await site_service.resolve_public_site(
        subdomain=subdomain,
        root=root,
        site_id=site_id,
    )


@router.get("/{site_id}/spec", response_model=SiteSpec, summary="Get Published SiteSpec")
async def get_published_site_spec(
    site_id: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> SiteSpec:
    """Return immutable published SiteSpec consumed by Astro + React multisite engine."""
    return await site_service.get_published_spec(site_id)


@router.get(
    "/{site_id}/collections/{name}",
    response_model=CollectionQueryResponse,
    summary="Query Firestore Collection (0 Tokens)",
)
async def query_site_collection(
    site_id: str,
    name: str,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    tag: Annotated[str | None, Query(max_length=64)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
) -> CollectionQueryResponse:
    """Query structured collection entries directly at zero AI token cost."""
    return await site_service.query_collection(
        site_id,
        name,
        tag=tag,
        limit=limit,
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
        det_decision = DataPlaneGuardrailService.screen_deterministic(body.input_text)
        if det_decision.blocked:
            raise DomainError(
                "Visitor input blocked by deterministic guardrail.",
                status_code=400,
                error_code="guardrail_blocked",
                details={"stage": det_decision.stage, "reason": det_decision.reason},
            )
        eval_input = body.input_text
        if binding.reference_context_text and binding.reference_context_text.strip():
            eval_input = (
                f"<reference_context>\n{binding.reference_context_text.strip()}\n"
                f"</reference_context>\n\n{body.input_text}"
            )
        questions = body.decision_questions or binding.decision_questions
        provider = (
            DecisionProvider(binding.primary_provider)
            if binding.primary_provider in {p.value for p in DecisionProvider}
            else DecisionProvider.GEMINI_DECISIONS
        )
        dec_resp = await gateway.evaluate_decision(
            DecisionEvaluationRequest(
                site_id=site_id,
                widget_id=body.widget_id,
                plane=InferencePlane.DATA_PLANE,
                provider=provider,
                connection_id=binding.connection_id or spec.decision_connection_id,
                model_name=binding.model_name,
                input_text=eval_input,
                multimodal_refs=(
                    binding.reference_images if binding.pass_images_at_runtime else []
                ),
                questions=questions,
                use_cache=binding.cache.enabled,
                client_ip=client_ip,
                rate_limit_per_min_override=spec.visitor_rate_limit_per_min,
            )
        )
        return VisitorAIActionResponse(
            site_id=site_id,
            widget_id=body.widget_id,
            engine_used=InferenceEngineType.DECISION_MODEL,
            provider_used=dec_resp.provider_used.value,
            model_used=dec_resp.model_used,
            cached=dec_resp.cached,
            latency_ms=dec_resp.latency_ms,
            input_tokens=dec_resp.input_tokens,
            output_tokens=0,
            decision_answers=dec_resp.answers,
            global_score=dec_resp.global_score,
        )

    # GENERATIVE_RAG / SCHEDULED_EXTRACTOR
    det_guardrail = DataPlaneGuardrailService.screen_deterministic(body.input_text)
    if det_guardrail.blocked:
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
            generated_text=DataPlaneGuardrailService.safe_refusal_message(body.locale),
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
    web_connection_id = binding.connection_id or spec.web_connection_id
    raw_rag_context = (
        await rag_service.query(
            site_id,
            body.input_text,
            top_k=binding.top_k,
            connection_id=web_connection_id,
            section_id=binding.section_id,
            rag_index_id=binding.rag_collection,
        )
        if binding.engine_type == InferenceEngineType.GENERATIVE_RAG
        else []
    )
    rag_context = DataPlaneGuardrailService.sanitize_rag_chunks(raw_rag_context)
    hardened_system_instruction = DataPlaneGuardrailService.build_hardened_system_instruction(
        binding.system_instructions,
        site_id=site_id,
        locale=body.locale,
        task_instructions=binding.task_guardrail_instructions,
    )
    isolated_prompt = DataPlaneGuardrailService.wrap_visitor_prompt(
        body.input_text,
        rag_context,
        body.locale,
    )
    gen_resp = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id=site_id,
            widget_id=body.widget_id,
            plane=InferencePlane.DATA_PLANE,
            provider=gen_provider,
            connection_id=web_connection_id,
            model_name=binding.model_name,
            model_tier=binding.model_tier,
            reasoning_effort=binding.reasoning_effort,
            use_vertex_ai=binding.use_vertex_ai,
            system_instruction=hardened_system_instruction,
            prompt=isolated_prompt,
            multimodal_refs=(
                binding.reference_images if binding.pass_images_at_runtime else []
            ),
            rag_context=rag_context,
            response_locale=body.locale,
            temperature=binding.temperature,
            max_output_tokens=binding.max_output_tokens,
            use_cache=binding.cache.enabled,
            client_ip=client_ip,
            rate_limit_per_min_override=spec.visitor_rate_limit_per_min,
        )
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
        generated_text=DataPlaneGuardrailService.scrub_output(gen_resp.output_text),
    )
