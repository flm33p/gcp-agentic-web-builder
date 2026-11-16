"""Data Plane public endpoints serving Astro + React websites with strict quota isolation."""

from __future__ import annotations

import time
from typing import Annotated, Any

from fastapi import APIRouter, Depends, Query, Request

from app.api.v1.dependencies import (
    InMemorySiteRegistry,
    get_dual_gateway,
    get_site_registry,
)
from app.core.exceptions import ResourceNotFoundError
from app.core.security import extract_client_ip
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    CollectionQueryResponse,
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

router = APIRouter(prefix="/sites", tags=["Data Plane (Public Web Engine)"])


@router.get("/{site_id}/spec", response_model=SiteSpec, summary="Get Published SiteSpec")
async def get_published_site_spec(
    site_id: str,
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
) -> SiteSpec:
    """Return immutable published SiteSpec consumed by Astro + React multisite engine."""
    spec = registry.specs.get(site_id)
    if spec is None:
        raise ResourceNotFoundError(f"Published SiteSpec not found for site '{site_id}'.")
    return spec


@router.get(
    "/{site_id}/collections/{name}",
    response_model=CollectionQueryResponse,
    summary="Query Firestore Collection (0 Tokens)",
)
async def query_site_collection(
    site_id: str,
    name: str,
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
    tag: Annotated[str | None, Query(max_length=64)] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
) -> CollectionQueryResponse:
    """Query structured collection entries directly at zero AI token cost."""
    site_cols = registry.collections.get(site_id)
    if site_cols is None or name not in site_cols:
        raise ResourceNotFoundError(
            f"Collection '{name}' not found for site '{site_id}'."
        )
    items = site_cols[name]
    if tag:
        tag_lower = tag.lower()
        items = [
            item
            for item in items
            if tag_lower in [str(t).lower() for t in item.get("tags", [])]
        ]
    sliced = items[:limit]
    return CollectionQueryResponse(
        site_id=site_id,
        collection_name=name,
        items=sliced,
        total=len(items),
        tokens_consumed=0,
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
    registry: Annotated[InMemorySiteRegistry, Depends(get_site_registry)],
) -> VisitorAIActionResponse:
    """Route visitor interaction strictly on Data Plane based on widget InferenceBinding."""
    spec = registry.specs.get(site_id)
    if spec is None:
        raise ResourceNotFoundError(f"Published SiteSpec not found for site '{site_id}'.")

    binding = next(
        (b for b in spec.inference_bindings if b.widget_id == body.widget_id),
        None,
    )
    if binding is None:
        raise ResourceNotFoundError(
            f"InferenceBinding for widget '{body.widget_id}' not found in site '{site_id}'."
        )

    client_ip = extract_client_ip(http_request)

    if binding.engine_type == InferenceEngineType.DATABASE_ONLY:
        started = time.perf_counter()
        collection_name = binding.rag_collection or (
            spec.collections[0].collection_name if spec.collections else "projects"
        )
        site_cols = registry.collections.get(site_id, {})
        records: list[dict[str, Any]] = list(site_cols.get(collection_name, []))
        if body.filters:
            records = [
                rec
                for rec in records
                if all(
                    str(rec.get(k, "")).lower() == v.lower()
                    for k, v in body.filters.items()
                )
            ]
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
            records=records,
        )

    if binding.engine_type == InferenceEngineType.DECISION_MODEL:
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
                model_name=binding.model_name,
                input_text=body.input_text,
                questions=questions,
                use_cache=binding.cache.enabled,
                client_ip=client_ip,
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
        )

    # GENERATIVE_RAG / SCHEDULED_EXTRACTOR
    gen_provider = (
        GenerativeProvider(binding.primary_provider)
        if binding.primary_provider in {p.value for p in GenerativeProvider}
        else None
    )
    byok_key = body.byok_api_key if binding.allow_visitor_byok else None
    gen_resp = await gateway.synthesize(
        GenerativeSynthesisRequest(
            site_id=site_id,
            widget_id=body.widget_id,
            plane=InferencePlane.DATA_PLANE,
            provider=gen_provider,
            model_name=binding.model_name,
            model_tier=binding.model_tier,
            reasoning_effort=binding.reasoning_effort,
            use_vertex_ai=binding.use_vertex_ai,
            system_instruction=binding.system_instructions,
            prompt=body.input_text,
            response_locale=body.locale,
            temperature=binding.temperature,
            max_output_tokens=binding.max_output_tokens,
            byok_api_key=byok_key,
            use_cache=binding.cache.enabled,
            client_ip=client_ip,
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
        generated_text=gen_resp.output_text,
    )
