"""Direct Dual Inference Gateway endpoints (System 1 Decision, System 2 Generative, Embeddings)."""

from typing import Annotated

from fastapi import APIRouter, Depends, Request

from app.api.v1.dependencies import get_dual_gateway
from app.core.security import extract_client_ip, verify_admin_oidc_token
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionEvaluationResponse,
    EmbeddingRequest,
    EmbeddingResponse,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
)

router = APIRouter(
    prefix="/gateways",
    tags=["Dual Inference Gateways"],
    dependencies=[Depends(verify_admin_oidc_token)],
)


@router.post(
    "/decision",
    response_model=DecisionEvaluationResponse,
    summary="Evaluate System 1 Decision Questions (0 output tokens)",
)
async def evaluate_decision(
    body: DecisionEvaluationRequest,
    http_request: Request,
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
) -> DecisionEvaluationResponse:
    """Run closed-world noul/choice/score evaluation via gemini-decision-1, Clef, Jev, or fallback."""
    effective_req = body.model_copy(
        update={
            "client_ip": extract_client_ip(http_request),
            "rate_limit_per_min_override": None,
        }
    )
    return await gateway.evaluate_decision(effective_req)


@router.post(
    "/generative",
    response_model=GenerativeSynthesisResponse,
    summary="Execute System 2 Generative Synthesis",
)
async def run_generative_synthesis(
    body: GenerativeSynthesisRequest,
    http_request: Request,
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
) -> GenerativeSynthesisResponse:
    """Run text generation or RAG synthesis via Gemini (AI Studio/Vertex), Ollama, or BYOK."""
    effective_req = body.model_copy(
        update={
            "client_ip": extract_client_ip(http_request),
            "rate_limit_per_min_override": None,
        }
    )
    return await gateway.synthesize(effective_req)


@router.post(
    "/embeddings",
    response_model=EmbeddingResponse,
    summary="Generate Dense Embeddings for Firestore Vector Search",
)
async def create_embeddings(
    body: EmbeddingRequest,
    http_request: Request,
    gateway: Annotated[DualInferenceGateway, Depends(get_dual_gateway)],
) -> EmbeddingResponse:
    """Compute vector embeddings via Gemini, Ollama, or deterministic fallback."""
    effective_req = body.model_copy(
        update={"client_ip": extract_client_ip(http_request)}
    )
    return await gateway.generate_embeddings(effective_req)
