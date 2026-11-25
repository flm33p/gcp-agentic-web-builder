"""Contract tests ensuring openapi.json stays frozen and synchronized with FastAPI and Dart."""

import json
import re
import sys
from pathlib import Path

from app.main import app

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from scripts.generate_dart_models import generate_dart_source  # noqa: E402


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
        "SecretStorageTarget",
        "SecretProviderKey",
        "DeploymentTarget",
        "PlannedSectionType",
        "EvaluatorInputFieldType",
        "EvaluatorInputField",
        "EvaluatorInputSchema",
        "RagMode",
        "ComparisonWinner",
        "CatalogItem",
        "CustomStyleTheme",
        "SecretStatusItem",
        "UpsertSecretRequest",
        "AdminSettingsPayload",
        "AdminSettingsResponse",
        "DiscoveredModelInfo",
        "EndpointProbeRequest",
        "EndpointProbeResponse",
        "CapabilityReadiness",
        "PlanSummary",
        "ListPlansResponse",
        "DuplicatePlanRequest",
        "UpdateSiteStateRequest",
        "SiteStateUpdateResponse",
        "DeleteResourceResponse",
        "ResolveSiteResponse",
        "HarnessSkillId",
        "CatalogGeneratableField",
        "MediaInputPart",
        "UpsertCatalogItemRequest",
        "CatalogItemsListResponse",
        "CatalogBatchGenerateRequest",
        "CatalogBatchGenerateResponse",
        "ListStylesResponse",
        "CreateStyleRequest",
        "GenerateStyleRequest",
        "GenerateStyleResponse",
        "SiteSourcesResponse",
        "UpdateSiteSourcesRequest",
        "HarnessSkillDescriptor",
    }
    missing_schemas = required_schemas - set(components.keys())
    assert not missing_schemas, f"Missing schemas in openapi.json: {missing_schemas}"
    assert "ollama_local" in components["DecisionProvider"]["enum"]
    assert components["SecretStorageTarget"]["enum"] == ["firestore_aes256_gcm"]
    assert components["DeploymentTarget"]["enum"] == [
        "gcp_primary",
        "hybrid_load_balanced",
    ]

    required_paths = {
        "/health",
        "/api/v1/gateways/decision",
        "/api/v1/gateways/generative",
        "/api/v1/gateways/embeddings",
        "/api/v1/admin/sites",
        "/api/v1/admin/sites/plan",
        "/api/v1/admin/sites/build",
        "/api/v1/admin/sites/{site_id}",
        "/api/v1/admin/sites/{site_id}/state",
        "/api/v1/admin/sites/{site_id}/sync",
        "/api/v1/admin/sites/{site_id}/export.zip",
        "/api/v1/admin/sites/{site_id}/catalog",
        "/api/v1/admin/sites/{site_id}/catalog/{item_id}",
        "/api/v1/admin/sites/{site_id}/catalog/ai-generate",
        "/api/v1/admin/sites/{site_id}/sources",
        "/api/v1/admin/plans",
        "/api/v1/admin/plans/{blueprint_id}",
        "/api/v1/admin/plans/{blueprint_id}/duplicate",
        "/api/v1/admin/plans/{blueprint_id}/catalog/ai-generate",
        "/api/v1/admin/styles",
        "/api/v1/admin/styles/generate",
        "/api/v1/admin/styles/{style_id}",
        "/api/v1/admin/harness/skills",
        "/api/v1/admin/media/signed-url",
        "/api/v1/admin/chaos/trigger-500",
        "/api/v1/admin/settings",
        "/api/v1/admin/settings/secrets",
        "/api/v1/admin/settings/secrets/{secret_key}",
        "/api/v1/admin/endpoints/probe",
        "/api/v1/sites/resolve",
        "/api/v1/sites/{site_id}/spec",
        "/api/v1/sites/{site_id}/collections/{name}",
        "/api/v1/sites/{site_id}/media/{asset_id}",
        "/api/v1/sites/{site_id}/ai-action",
    }
    missing_paths = required_paths - set(paths.keys())
    assert not missing_paths, f"Missing endpoints in openapi.json: {missing_paths}"
    assert "/api/v1/sites/{site_id}/export.zip" not in paths


def test_dart_openapi_models_match_backend_openapi_schema() -> None:
    """Verify Flutter Dart models stay deterministically synced 1:1 with backend/openapi.json."""
    openapi_schema = json.loads(
        (BACKEND_DIR / "openapi.json").read_text(encoding="utf-8")
    )
    dart_models_path = (
        REPO_ROOT / "admin_panel" / "lib" / "data" / "models" / "openapi_models.dart"
    )
    assert dart_models_path.exists(), f"Missing Dart models: {dart_models_path}"

    actual_dart = dart_models_path.read_text(encoding="utf-8").replace("\r\n", "\n")
    expected_dart = generate_dart_source(openapi_schema)
    assert actual_dart == expected_dart, (
        "admin_panel/lib/data/models/openapi_models.dart is out of date. "
        "Re-run backend/scripts/generate_dart_models.py."
    )

    schemas = openapi_schema["components"]["schemas"]
    for schema_name, schema_def in schemas.items():
        if "enum" in schema_def:
            assert f"enum {schema_name} {{" in actual_dart
            for enum_val in schema_def["enum"]:
                assert f"'{enum_val}'" in actual_dart
            enum_block = actual_dart.split(f"enum {schema_name} {{", 1)[1].split(";", 1)[0]
            for raw_member in enum_block.split(","):
                member_name = raw_member.strip().split("(", 1)[0].strip()
                assert re.match(r"^[a-zA-Z_][a-zA-Z0-9_]*$", member_name), (
                    f"Invalid Dart enum identifier '{member_name}' in {schema_name}"
                )
        else:
            assert f"class {schema_name} {{" in actual_dart
            for prop_key in schema_def.get("properties", {}):
                assert f"'{prop_key}'" in actual_dart

    assert "enum CollectionFieldType {" in actual_dart
    assert "enum RagDistanceMeasure {" in actual_dart
    assert "void validateModelAndEffort(" in actual_dart
    assert "abstract final class PrimaryProviderConstants {" in actual_dart
