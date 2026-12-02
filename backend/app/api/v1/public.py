"""Data Plane public endpoints serving Astro + React websites with strict quota isolation."""

from __future__ import annotations

import json
import logging
import time
from typing import Annotated

from fastapi import APIRouter, Depends, Query, Request, Response
from fastapi.responses import RedirectResponse

from app.api.v1.dependencies import (
    get_dual_gateway,
    get_rag_service,
    get_secret_vault_service,
    get_site_service,
    get_web_context_service,
)
from app.core.exceptions import (
    DomainError,
    ProviderExecutionError,
    ResourceNotFoundError,
)
from app.core.security import extract_client_ip
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    CollectionQueryResponse,
    ResolveSiteResponse,
    VisitorAIActionRequest,
    VisitorAIActionResponse,
)
from app.schemas.common import (
    ComparisonWinner,
    DecisionProvider,
    GenerativeProvider,
    HarnessSkillId,
    InferenceEngineType,
    InferencePlane,
    RagMode,
)
from app.schemas.inference import (
    DecisionAnswerResult,
    DecisionEvaluationRequest,
    GenerativeSynthesisRequest,
)
from app.schemas.site_spec import SiteSpec
from app.services.guardrail_service import DataPlaneGuardrailService
from app.services.harness_skills import SkillRegistry
from app.services.harness_validator import extract_clean_latex, validate_latex_document
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import RAGService, SiteService
from app.services.web_context_service import SafeWebContextService

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/sites", tags=["Data Plane (Public Web Engine)"])
_PUBLIC_READ_CACHE_CONTROL = "public, max-age=30, s-maxage=60, stale-while-revalidate=30"


@router.get(
    "/resolve",
    response_model=ResolveSiteResponse,
    summary="Resolve Public Site by Root or Subdomain",
)
async def resolve_public_site(
    response: Response,
    site_service: Annotated[SiteService, Depends(get_site_service)],
    subdomain: Annotated[str | None, Query(max_length=63)] = None,
    root: Annotated[bool, Query()] = False,
    site_id: Annotated[str | None, Query(max_length=128)] = None,
) -> ResolveSiteResponse:
    """Resolve active or maintenance status for apex root portfolio or dynamic subdomain."""
    result = await site_service.resolve_public_site(
        subdomain=subdomain,
        root=root,
        site_id=site_id,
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
    site_service: Annotated[SiteService, Depends(get_site_service)],
) -> RedirectResponse:
    """Resolve private GCS media assets via renewable Signed GET V4 URLs with CDN caching."""
    signed_get_url = await site_service.resolve_media_signed_get_url(site_id, asset_id)
    return RedirectResponse(
        url=signed_get_url,
        status_code=302,
        headers={
            "Cache-Control": "public, max-age=300, s-maxage=600, stale-while-revalidate=60",
            "X-AWB-Media-Asset-Id": asset_id,
        },
    )


def _format_decision_input(text: str, structured: dict[str, object]) -> str:
    if not structured:
        return text
    return f"{text}\n\nStructured Inputs:\n{json.dumps(structured, ensure_ascii=False)}"


def _average_decision_score(answers: dict[str, DecisionAnswerResult]) -> float:
    if not answers:
        return 0.0
    return sum(ans.normalized_score for ans in answers.values()) / len(answers)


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
        except ProviderExecutionError as exc:
            logger.warning(
                "Data Plane decision provider failure on site='%s' widget='%s': %s",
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
    try:
        raw_rag_context = (
            await rag_service.query(
                site_id,
                body.input_text,
                top_k=binding.top_k,
                connection_id=web_connection_id,
                section_id=binding.section_id,
                rag_index_id=binding.rag_collection,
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
    rag_web_cfg = binding.web_context_config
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
    is_latex_mode = bool(
        binding.latex_pdf_mode or binding.rag_mode == RagMode.LATEX_DOCUMENT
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
    synth_req = GenerativeSynthesisRequest(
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
    try:
        gen_resp = await gateway.synthesize(synth_req)
        scrubbed_text = DataPlaneGuardrailService.scrub_output(gen_resp.output_text)
        latex_source: str | None = None
        if is_latex_mode:
            latex_source = extract_clean_latex(scrubbed_text)
            tex_report = validate_latex_document(latex_source)
            if not tex_report.passed:
                repair_prompt = (
                    f"{isolated_prompt}\n\n"
                    "REPAIR REQUIRED — Fix all LaTeX structure or security violations:\n"
                    f"{tex_report.error_summary()}\n"
                    "Output ONLY valid, self-contained LaTeX starting with \\documentclass and ending with \\end{document}."
                )
                repaired_resp = await gateway.synthesize(
                    synth_req.model_copy(
                        update={"prompt": repair_prompt, "temperature": 0.1, "use_cache": False}
                    )
                )
                repaired_clean = extract_clean_latex(
                    DataPlaneGuardrailService.scrub_output(repaired_resp.output_text)
                )
                if validate_latex_document(repaired_clean).passed:
                    latex_source = repaired_clean
                    scrubbed_text = repaired_clean
                gen_resp = repaired_resp
    except ProviderExecutionError as exc:
        logger.warning(
            "Data Plane generative provider failure on site='%s' widget='%s': %s",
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
