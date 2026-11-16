"""FastAPI application entrypoint exporting strict OpenAPI 3.1 contracts."""

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1.dependencies import InMemorySiteRegistry
from app.api.v1.health import router as health_router
from app.api.v1.router import api_v1_router
from app.core.config import Settings, get_settings
from app.core.exceptions import register_exception_handlers
from app.gateways.dual_gateway import DualInferenceGateway


def create_app(settings: Settings | None = None) -> FastAPI:
    """Build and configure the FastAPI application with OpenAPI 3.1.0 enabled."""
    resolved_settings = settings or get_settings()

    application = FastAPI(
        title="AI Web & Portfolio Engine API",
        version="0.1.0",
        description=(
            "Backend API and Dual Inference Gateway (System 1 Decision Models: "
            "Gemini Decisions API / Clef / Jev + System 2 Generative RAG: "
            "Gemini / Vertex AI / Ollama / BYOK) for AI Web & Portfolio Engine."
        ),
        license_info={"name": "MIT"},
    )
    application.openapi_version = "3.1.0"

    application.state.settings = resolved_settings
    application.state.dual_gateway = DualInferenceGateway(resolved_settings)
    application.state.site_registry = InMemorySiteRegistry()

    application.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_exception_handlers(application)
    application.include_router(health_router)
    application.include_router(api_v1_router)

    return application


app = create_app()
