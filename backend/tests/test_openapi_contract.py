"""Contract tests ensuring openapi.json stays frozen and synchronized with FastAPI."""

import json
from pathlib import Path

from app.main import app

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent


def test_exported_openapi_files_match_app_schema() -> None:
    """Verify root and backend openapi.json files match live app.openapi()."""
    live_schema = app.openapi()
    assert live_schema["openapi"] == "3.1.0"

    for openapi_path in [BACKEND_DIR / "openapi.json", REPO_ROOT / "openapi.json"]:
        assert openapi_path.exists(), f"Missing exported contract: {openapi_path}"
        disk_schema = json.loads(openapi_path.read_text(encoding="utf-8"))
        assert disk_schema == live_schema


def test_openapi_contains_sacred_domain_schemas_and_endpoints() -> None:
    """Ensure Astro and Flutter typed codegens have all required schemas and paths."""
    schema = json.loads((REPO_ROOT / "openapi.json").read_text(encoding="utf-8"))
    components = schema["components"]["schemas"]
    paths = schema["paths"]

    required_schemas = {
        "SiteBlueprint",
        "SiteSpec",
        "InferenceBinding",
        "ModelTier",
        "ReasoningEffort",
        "DecisionQuestionSpec",
        "DecisionEvaluationRequest",
        "DecisionEvaluationResponse",
        "GenerativeSynthesisRequest",
        "GenerativeSynthesisResponse",
        "EmbeddingRequest",
        "EmbeddingResponse",
        "PlanSiteRequest",
        "PlanSiteResponse",
        "BuildSiteRequest",
        "BuildSiteResponse",
        "SignedUrlRequest",
        "SignedUrlResponse",
        "VisitorAIActionRequest",
        "VisitorAIActionResponse",
        "HealthResponse",
    }
    missing_schemas = required_schemas - set(components.keys())
    assert not missing_schemas, f"Missing schemas in openapi.json: {missing_schemas}"

    required_paths = {
        "/health",
        "/api/v1/gateways/decision",
        "/api/v1/gateways/generative",
        "/api/v1/gateways/embeddings",
        "/api/v1/admin/sites",
        "/api/v1/admin/sites/plan",
        "/api/v1/admin/sites/build",
        "/api/v1/admin/sites/{site_id}/sync",
        "/api/v1/admin/media/signed-url",
        "/api/v1/admin/chaos/trigger-500",
        "/api/v1/sites/{site_id}/spec",
        "/api/v1/sites/{site_id}/export.zip",
        "/api/v1/sites/{site_id}/collections/{name}",
        "/api/v1/sites/{site_id}/ai-action",
    }
    missing_paths = required_paths - set(paths.keys())
    assert not missing_paths, f"Missing endpoints in openapi.json: {missing_paths}"
