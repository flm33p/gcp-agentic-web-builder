"""Shared Firestore persistence, SiteService, RAGService, and SyncService."""

from __future__ import annotations

import contextlib
import hashlib
import html
import io
import json
import logging
import math
import os
import re
import uuid
import zipfile
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import TYPE_CHECKING, Any

import httpx
from pydantic import ValidationError

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError, ResourceNotFoundError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    BuildSiteRequest,
    BuildSiteResponse,
    CatalogBatchGenerateRequest,
    CatalogBatchGenerateResponse,
    CatalogItemsListResponse,
    CollectionQueryResponse,
    DeleteResourceResponse,
    DuplicatePlanRequest,
    ListPlansResponse,
    ListSitesResponse,
    PlanSummary,
    ResolveSiteResponse,
    SiteSourcesResponse,
    SiteStateUpdateResponse,
    SiteSummary,
    SyncSiteRequest,
    SyncSiteResponse,
    UpdateSiteSourcesRequest,
    UpdateSiteStateRequest,
    UpsertCatalogItemRequest,
)
from app.schemas.blueprint import (
    CatalogItem,
    ContextSource,
    SectionBlueprint,
    SiteBlueprint,
    WidgetBlueprint,
)
from app.schemas.common import (
    ConnectionRole,
    DeploymentTarget,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    ModelTier,
    PlannedSectionType,
    ReasoningEffort,
    SiteStatus,
    SourceType,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionQuestionSpec,
    EmbeddingRequest,
    GenerativeSynthesisRequest,
    InferenceBinding,
    supported_efforts_for_model,
)
from app.schemas.site_spec import (
    ComponentSpec,
    DesignTokens,
    ExportConfig,
    MediaAssetRef,
    PageSectionSpec,
    PageSpec,
    SandboxIframeConfig,
    SiteSpec,
)
from app.services.gcp_auth import GcpMetadataTokenProvider
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.harness_engine import HarnessOrchestrator, unify_blueprint_sources
from app.services.harness_validator import (
    canonical_slot_for_section,
    sanitize_public_copy,
    validate_site_spec_deterministic,
)
from app.services.ingestion_service import ExtractedSourceResult, IngestionService
from app.services.readiness import check_connection_ready, check_generative_provider_ready
from app.services.telegram_service import TelegramNotifier

if TYPE_CHECKING:
    from app.services.media_service import MediaService
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )
    from app.services.style_service import StyleService

logger = logging.getLogger(__name__)

_ADMIN_PLANS_COLLECTION = "_admin_plans"

_EXTERNAL_SCRIPT_SRC_RE = re.compile(
    r"<script\b[^>]*\bsrc\s*=[^>]*>.*?</script>|<script\b[^>]*\bsrc\s*=[^>]*/?>",
    re.IGNORECASE | re.DOTALL,
)
_BASE_OR_META_REFRESH_RE = re.compile(
    r"<(?:base|meta\b[^>]*http-equiv)\b[^>]*>",
    re.IGNORECASE,
)
_UNSAFE_SANDBOX_EMBED_RE = re.compile(
    r"<iframe\b[^>]*>.*?</iframe>|<iframe\b[^>]*/?>|"
    r"<object\b[^>]*>.*?</object>|<object\b[^>]*/?>|"
    r"<embed\b[^>]*>.*?</embed>|<embed\b[^>]*/?>",
    re.IGNORECASE | re.DOTALL,
)
_EXTERNAL_LINK_OR_FORM_RE = re.compile(
    r"<link\b[^>]*\bhref\s*=\s*['\"]?https?://[^>]*>|"
    r"<form\b[^>]*\baction\s*=\s*['\"]?https?://[^>]*>",
    re.IGNORECASE,
)
_DOM_ESCAPE_RE = re.compile(
    r"\b(?:document\s*\.\s*cookie|window\s*\.\s*top|window\s*\.\s*parent|"
    r"parent\s*\.\s*postMessage|top\s*\.\s*location)\b",
    re.IGNORECASE,
)

_THEME_PALETTES: dict[StyleTheme, tuple[str, str, str, str]] = {
    StyleTheme.MINIMAL: ("#18181B", "#3B82F6", "#FFFFFF", "#F4F4F5"),
    StyleTheme.TERMINAL: ("#22C55E", "#10B981", "#09090B", "#18181B"),
    StyleTheme.BENTO: ("#2563EB", "#10B981", "#0B0F19", "#111827"),
    StyleTheme.BRUTALIST: ("#EF4444", "#FACC15", "#FFFBEB", "#FEF3C7"),
}


@dataclass
class InMemorySiteRegistry:
    """In-process cache and offline store backed by Firestore persistence."""

    plans: dict[str, SiteBlueprint] = field(default_factory=dict)
    blueprints: dict[str, SiteBlueprint] = field(default_factory=dict)
    specs: dict[str, SiteSpec] = field(default_factory=dict)
    collections: dict[str, dict[str, list[dict[str, Any]]]] = field(default_factory=dict)
    last_synced: dict[str, datetime] = field(default_factory=dict)
    rag_chunks: dict[str, list[dict[str, Any]]] = field(default_factory=dict)
    source_fingerprints: dict[str, dict[str, str]] = field(default_factory=dict)
    source_last_modified: dict[str, dict[str, str]] = field(default_factory=dict)
    source_spec_signatures: dict[str, dict[str, str]] = field(default_factory=dict)

    def ensure_site_collections(self, site_id: str, collection_names: list[str]) -> None:
        """Initialize empty lists for declared dynamic collections."""
        site_cols = self.collections.setdefault(site_id, {})
        for name in collection_names:
            site_cols.setdefault(name, [])

    def record_sync(self, site_id: str) -> datetime:
        """Record UTC timestamp of the latest source synchronization."""
        now = datetime.now(UTC)
        self.last_synced[site_id] = now
        return now


def to_firestore_value(value: Any) -> dict[str, Any]:
    """Convert a Python value into a Firestore REST API v1 typed Value."""
    if value is None:
        return {"nullValue": None}
    if isinstance(value, bool):
        return {"booleanValue": value}
    if isinstance(value, int):
        return {"integerValue": str(value)}
    if isinstance(value, float):
        return {"doubleValue": value}
    if isinstance(value, datetime):
        return {"stringValue": value.isoformat()}
    if isinstance(value, str):
        return {"stringValue": value}
    if isinstance(value, (list, tuple)):
        return {"arrayValue": {"values": [to_firestore_value(v) for v in value]}}
    if isinstance(value, dict):
        return {"mapValue": {"fields": to_firestore_fields(value)}}
    return {"stringValue": str(value)}


def from_firestore_value(raw: dict[str, Any]) -> Any:
    """Decode a Firestore REST API v1 typed Value back to Python primitives."""
    if "nullValue" in raw:
        return None
    if "booleanValue" in raw:
        return bool(raw["booleanValue"])
    if "integerValue" in raw:
        return int(raw["integerValue"])
    if "doubleValue" in raw:
        return float(raw["doubleValue"])
    if "timestampValue" in raw:
        return raw["timestampValue"]
    if "stringValue" in raw:
        return raw["stringValue"]
    if "arrayValue" in raw:
        return [from_firestore_value(item) for item in raw["arrayValue"].get("values", [])]
    if "mapValue" in raw:
        return from_firestore_fields(raw["mapValue"].get("fields", {}))
    return None


def to_firestore_fields(data: dict[str, Any]) -> dict[str, Any]:
    """Encode a Python dictionary into Firestore REST v1 document fields."""
    return {str(k): to_firestore_value(v) for k, v in data.items()}


def from_firestore_fields(fields: dict[str, Any]) -> dict[str, Any]:
    """Decode Firestore REST v1 document fields into a plain dictionary."""
    return {str(k): from_firestore_value(v) for k, v in fields.items()}


class FirestoreRepository:
    """Lightweight async REST v1 client for GCP Firestore and local Emulator."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
        token_provider: GcpMetadataTokenProvider | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._token_provider = token_provider or GcpMetadataTokenProvider(settings)

    def _emulator_host(self) -> str | None:
        return self._settings.firestore_emulator_host or os.environ.get("FIRESTORE_EMULATOR_HOST")

    def is_remote_enabled(self) -> bool:
        """Return True when Firestore emulator, Metadata Server auth, or HTTP client is set."""
        return bool(
            self._emulator_host()
            or self._http_client is not None
            or self._token_provider.is_enabled()
        )

    def _documents_base_url(self) -> tuple[str, dict[str, str]]:
        emulator_host = self._emulator_host()
        project_id = self._settings.gcp_project_id
        database = self._settings.firestore_database or "(default)"
        if emulator_host:
            cleaned = emulator_host.strip().rstrip("/")
            origin = cleaned if cleaned.startswith(("http://", "https://")) else f"http://{cleaned}"
            headers = {"Authorization": "Bearer owner"}
        else:
            origin = "https://firestore.googleapis.com"
            headers = {}
        return (
            f"{origin}/v1/projects/{project_id}/databases/{database}/documents",
            headers,
        )

    async def _documents_base_url_and_headers(self) -> tuple[str, dict[str, str]]:
        base_url, headers = self._documents_base_url()
        if not self._emulator_host() and self._token_provider.is_enabled():
            token = await self._token_provider.get_access_token()
            headers = {**headers, "Authorization": f"Bearer {token}"}
        return base_url, headers

    async def upsert_document(self, doc_path: str, data: dict[str, Any]) -> bool:
        """Create or replace a Firestore document via REST v1 PATCH."""
        if not self.is_remote_enabled():
            return False
        payload = {"fields": to_firestore_fields(data)}
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{doc_path.lstrip('/')}"
            if self._http_client is not None:
                resp = await self._http_client.patch(url, json=payload, headers=headers)
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await client.patch(url, json=payload, headers=headers)
            if resp.status_code >= 400:
                logger.warning(
                    "Firestore PATCH %s returned status %s",
                    doc_path,
                    resp.status_code,
                )
                return False
            return True
        except (httpx.HTTPError, DomainError) as exc:
            logger.warning("Firestore upsert failed for '%s': %s", doc_path, exc)
            return False

    async def get_document(self, doc_path: str) -> dict[str, Any] | None:
        """Fetch a single Firestore document and decode its fields."""
        if not self.is_remote_enabled():
            return None
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{doc_path.lstrip('/')}"
            if self._http_client is not None:
                resp = await self._http_client.get(url, headers=headers)
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await client.get(url, headers=headers)
            if resp.status_code == 404:
                return None
            if resp.status_code >= 400:
                logger.warning(
                    "Firestore GET %s returned status %s",
                    doc_path,
                    resp.status_code,
                )
                return None
            payload = resp.json()
            return from_firestore_fields(payload.get("fields", {}))
        except (httpx.HTTPError, DomainError) as exc:
            logger.warning("Firestore get failed for '%s': %s", doc_path, exc)
            return None

    async def list_documents(
        self, collection_path: str, page_size: int = 100
    ) -> list[dict[str, Any]]:
        """List documents in a Firestore collection path."""
        if not self.is_remote_enabled():
            return []
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{collection_path.lstrip('/')}"
            if self._http_client is not None:
                resp = await self._http_client.get(
                    url, params={"pageSize": page_size}, headers=headers
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await client.get(url, params={"pageSize": page_size}, headers=headers)
            if resp.status_code == 404:
                return []
            if resp.status_code >= 400:
                logger.warning(
                    "Firestore LIST %s returned status %s",
                    collection_path,
                    resp.status_code,
                )
                return []
            payload = resp.json()
            return [
                from_firestore_fields(doc.get("fields", {})) for doc in payload.get("documents", [])
            ]
        except (httpx.HTTPError, DomainError) as exc:
            logger.warning("Firestore list failed for '%s': %s", collection_path, exc)
            return []

    async def delete_document(self, doc_path: str) -> bool:
        """Delete a Firestore document via REST v1 DELETE (treating 404 as idempotent)."""
        if not self.is_remote_enabled():
            return False
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{doc_path.lstrip('/')}"
            if self._http_client is not None:
                resp = await self._http_client.delete(url, headers=headers)
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await client.delete(url, headers=headers)
            if resp.status_code == 404:
                return True
            if resp.status_code >= 400:
                logger.warning(
                    "Firestore DELETE %s returned status %s",
                    doc_path,
                    resp.status_code,
                )
                return False
            return True
        except (httpx.HTTPError, DomainError) as exc:
            logger.warning("Firestore delete failed for '%s': %s", doc_path, exc)
            return False


def _cosine_similarity(vec_a: list[float], vec_b: list[float]) -> float:
    if not vec_a or not vec_b or len(vec_a) != len(vec_b):
        return 0.0
    dot = sum(a * b for a, b in zip(vec_a, vec_b, strict=False))
    norm_a = math.sqrt(sum(a * a for a in vec_a))
    norm_b = math.sqrt(sum(b * b for b in vec_b))
    if norm_a == 0.0 or norm_b == 0.0:
        return 0.0
    return dot / (norm_a * norm_b)


def _source_text(source: ContextSource) -> str:
    meta_str = ", ".join(f"{k}={v}" for k, v in sorted(source.metadata.items()))
    title_part = f" ({source.title})" if source.title else ""
    meta_part = f" | metadata: {meta_str}" if meta_str else ""
    return (
        f"[{source.source_type.value}] {source.source_id}{title_part}: "
        f"{source.uri_or_ref}{meta_part}"
    )


def _source_sha256(source: ContextSource) -> str:
    if source.content_sha256:
        return source.content_sha256
    return hashlib.sha256(_source_text(source).encode("utf-8")).hexdigest()


def _source_spec_signature(source: ContextSource) -> str:
    """Stable signature of Admin-configured source fields to detect blueprint edits."""
    meta_hash = hashlib.sha256(
        json.dumps(source.metadata, sort_keys=True, ensure_ascii=False).encode("utf-8")
    ).hexdigest()
    return f"{source.uri_or_ref}|{source.etag or ''}|{source.content_sha256 or ''}|{meta_hash}"


def _parse_fingerprint(fp: str) -> tuple[str, str]:
    """Split a stored `<etag>:<sha256>` fingerprint cleanly from the right."""
    if ":" not in fp:
        return "", fp
    etag_part, _, sha_part = fp.rpartition(":")
    return etag_part, sha_part


def _sanitize_legacy_binding_dict(raw: dict[str, Any]) -> dict[str, Any]:
    """Strip removed legacy keys and invalid reasoning_effort from Firestore InferenceBinding dicts."""
    cleaned = {k: v for k, v in raw.items() if k in InferenceBinding.model_fields}
    engine = str(cleaned.get("engine_type") or "").strip().upper()
    if engine in {
        InferenceEngineType.DATABASE_ONLY.value,
        InferenceEngineType.DECISION_MODEL.value,
    }:
        cleaned["reasoning_effort"] = None
    elif cleaned.get("reasoning_effort") is not None:
        raw_tier = str(cleaned.get("model_tier") or ModelTier.LOW.value).strip().lower()
        try:
            tier = ModelTier(raw_tier)
        except ValueError:
            tier = ModelTier.LOW
        allowed = supported_efforts_for_model(
            str(cleaned.get("model_name") or ""),
            tier,
            provider=str(cleaned.get("primary_provider") or ""),
        )
        if not allowed or str(cleaned["reasoning_effort"]).strip().lower() not in {
            e.value for e in allowed
        }:
            cleaned["reasoning_effort"] = None
    return cleaned


def _migrate_legacy_deployment_target(value: Any) -> Any:
    """Map retired deployment_target values ('cloudflare_edge') to hybrid_load_balanced."""
    if isinstance(value, str) and value.strip().lower() == "cloudflare_edge":
        return DeploymentTarget.HYBRID_LOAD_BALANCED.value
    return value


def _sanitize_legacy_blueprint_dict(raw: dict[str, Any]) -> dict[str, Any]:
    """Migrate older Firestore SiteBlueprint docs safely under Pydantic extra='forbid'."""
    cleaned = {k: v for k, v in raw.items() if k in SiteBlueprint.model_fields}
    if "deployment_target" in cleaned:
        cleaned["deployment_target"] = _migrate_legacy_deployment_target(
            cleaned["deployment_target"]
        )
    raw_sections = cleaned.get("sections")
    if isinstance(raw_sections, list):
        migrated_sections: list[dict[str, Any]] = []
        for sec in raw_sections:
            if not isinstance(sec, dict):
                continue
            sec_clean = {k: v for k, v in sec.items() if k in SectionBlueprint.model_fields}
            raw_widgets = sec_clean.get("widgets")
            if isinstance(raw_widgets, list):
                sec_clean["widgets"] = [
                    {k: v for k, v in w.items() if k in WidgetBlueprint.model_fields}
                    for w in raw_widgets
                    if isinstance(w, dict)
                ]
            migrated_sections.append(sec_clean)
        cleaned["sections"] = migrated_sections
    raw_bindings = cleaned.get("inference_bindings")
    if isinstance(raw_bindings, list):
        cleaned["inference_bindings"] = [
            _sanitize_legacy_binding_dict(b)
            for b in raw_bindings
            if isinstance(b, dict)
        ]
    return cleaned


def _sanitize_legacy_site_spec_dict(raw: dict[str, Any]) -> dict[str, Any]:
    """Migrate older Firestore SiteSpec docs safely under Pydantic extra='forbid'."""
    cleaned = {k: v for k, v in raw.items() if k in SiteSpec.model_fields}
    if "deployment_target" in cleaned:
        cleaned["deployment_target"] = _migrate_legacy_deployment_target(
            cleaned["deployment_target"]
        )
    raw_bindings = cleaned.get("inference_bindings")
    if isinstance(raw_bindings, list):
        cleaned["inference_bindings"] = [
            _sanitize_legacy_binding_dict(b)
            for b in raw_bindings
            if isinstance(b, dict)
        ]
    raw_export = cleaned.get("export_config")
    if isinstance(raw_export, dict):
        export_clean = {
            k: v for k, v in raw_export.items() if k in ExportConfig.model_fields
        }
        if "deployment_target" in export_clean:
            export_clean["deployment_target"] = _migrate_legacy_deployment_target(
                export_clean["deployment_target"]
            )
        cleaned["export_config"] = export_clean
    return cleaned


class SiteService:
    """Shared service orchestrating Blueprints, SiteSpecs, Collections, RAG, and Sync."""

    def __init__(
        self,
        settings: Settings,
        registry: InMemorySiteRegistry,
        gateway: DualInferenceGateway,
        telegram: TelegramNotifier,
        firestore: FirestoreRepository | None = None,
        ingestion_service: IngestionService | None = None,
        vault_service: SecretVaultService | None = None,
        style_service: StyleService | None = None,
        media_service: MediaService | None = None,
        harness_orchestrator: HarnessOrchestrator | None = None,
    ) -> None:
        self.settings = settings
        self.registry = registry
        self.gateway = gateway
        self.telegram = telegram
        self.firestore = firestore or FirestoreRepository(settings)
        self.ingestion_service = ingestion_service or IngestionService(settings)
        self.vault_service = vault_service
        self.style_service = style_service
        self.media_service = media_service
        self.harness = harness_orchestrator or HarnessOrchestrator(
            settings,
            gateway,
            media_service=media_service,
            vault_service=vault_service,
        )

    def _ingest_site_document(self, doc: dict[str, Any]) -> str | None:
        site_id = doc.get("site_id")
        if not isinstance(site_id, str) or not site_id:
            return None

        raw_bp = doc.get("blueprint")
        if isinstance(raw_bp, dict):
            try:
                bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(raw_bp))
                self.registry.blueprints[site_id] = bp
                self.registry.plans[bp.blueprint_id] = bp
                self.registry.ensure_site_collections(
                    site_id, [c.collection_name for c in bp.collections]
                )
            except ValidationError as exc:
                logger.warning(
                    "Skipping invalid blueprint inside Firestore site '%s': %s",
                    site_id,
                    exc,
                )

        raw_spec = doc.get("site_spec")
        if isinstance(raw_spec, dict):
            try:
                spec = self._with_computed_live_urls(
                    SiteSpec.model_validate(_sanitize_legacy_site_spec_dict(raw_spec))
                )
                self.registry.specs[site_id] = spec
                self.registry.ensure_site_collections(
                    site_id, [c.collection_name for c in spec.collections]
                )
            except ValidationError as exc:
                logger.warning(
                    "Skipping invalid site_spec inside Firestore site '%s': %s",
                    site_id,
                    exc,
                )

        raw_synced = doc.get("last_synced_at")
        if isinstance(raw_synced, str) and raw_synced:
            with contextlib.suppress(ValueError):
                self.registry.last_synced[site_id] = datetime.fromisoformat(raw_synced)

        raw_fp = doc.get("source_fingerprints")
        if isinstance(raw_fp, dict):
            self.registry.source_fingerprints[site_id] = {str(k): str(v) for k, v in raw_fp.items()}

        raw_lm = doc.get("source_last_modified")
        if isinstance(raw_lm, dict):
            self.registry.source_last_modified[site_id] = {str(k): str(v) for k, v in raw_lm.items()}

        raw_sig = doc.get("source_spec_signatures")
        if isinstance(raw_sig, dict):
            self.registry.source_spec_signatures[site_id] = {
                str(k): str(v) for k, v in raw_sig.items()
            }
        return site_id

    def compute_live_urls(
        self,
        *,
        site_id: str,
        subdomain: str,
        deployment_target: DeploymentTarget,
        is_root_portfolio: bool,
        custom_domain: str | None = None,
    ) -> list[str]:
        """Compute clickable public URLs based on topology, root assignment, and configured domains."""
        base_domain = (
            (self.settings.public_base_domain or "")
            .strip()
            .lower()
            .removeprefix("https://")
            .removeprefix("http://")
            .strip("/")
        )
        web_engine_url = (self.settings.web_engine_public_url or "").strip().rstrip("/")
        clean_custom = (
            (custom_domain or "")
            .strip()
            .lower()
            .removeprefix("https://")
            .removeprefix("http://")
            .strip("/")
        )

        urls: list[str] = []
        if is_root_portfolio:
            if base_domain:
                urls.append(f"https://{base_domain}")
                urls.append(f"https://www.{base_domain}")
            if clean_custom:
                urls.append(f"https://{clean_custom}")
            if web_engine_url:
                urls.append(f"{web_engine_url}/sites/{site_id}")
        elif deployment_target == DeploymentTarget.HYBRID_LOAD_BALANCED:
            if base_domain:
                urls.append(f"https://{subdomain}.{base_domain}")
            if clean_custom:
                urls.append(f"https://{clean_custom}")
            if web_engine_url:
                urls.append(f"{web_engine_url}/sites/{site_id}")
        else:
            if web_engine_url:
                urls.append(f"{web_engine_url}/sites/{site_id}")
            elif base_domain:
                urls.append(f"https://{subdomain}.{base_domain}")
            if clean_custom:
                urls.append(f"https://{clean_custom}")

        return list(dict.fromkeys(urls))

    def _with_computed_live_urls(self, spec: SiteSpec) -> SiteSpec:
        computed = self.compute_live_urls(
            site_id=spec.site_id,
            subdomain=spec.subdomain,
            deployment_target=spec.deployment_target,
            is_root_portfolio=spec.is_root_portfolio,
            custom_domain=spec.custom_domain,
        )
        if computed != spec.live_urls:
            return spec.model_copy(update={"live_urls": computed})
        return spec

    async def _hydrate_site_from_firestore(self, site_id: str) -> bool:
        if not self.firestore.is_remote_enabled():
            return False
        doc = await self.firestore.get_document(f"sites/{site_id}")
        if not doc:
            return False
        return self._ingest_site_document(doc) is not None

    async def _hydrate_all_sites_from_firestore(self) -> None:
        if not self.firestore.is_remote_enabled():
            return
        docs = await self.firestore.list_documents("sites")
        for doc in docs:
            self._ingest_site_document(doc)

    async def _hydrate_plans_from_firestore(self) -> None:
        if not self.firestore.is_remote_enabled():
            return
        plan_docs = await self.firestore.list_documents(_ADMIN_PLANS_COLLECTION)
        for doc in plan_docs:
            if not isinstance(doc, dict) or not doc.get("blueprint_id"):
                continue
            try:
                bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(doc))
                self.registry.plans[bp.blueprint_id] = bp
            except ValidationError as exc:
                logger.warning("Skipping invalid plan document in Firestore: %s", exc)

        # Also index any blueprints nested in sites/ not yet present in plans
        site_docs = await self.firestore.list_documents("sites")
        for doc in site_docs:
            raw_bp = doc.get("blueprint") if isinstance(doc, dict) else None
            if isinstance(raw_bp, dict):
                try:
                    bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(raw_bp))
                    self.registry.plans.setdefault(bp.blueprint_id, bp)
                except ValidationError:
                    continue

    async def _persist_site_state(self, site_id: str) -> bool:
        if not self.firestore.is_remote_enabled():
            return False
        bp = self.registry.blueprints.get(site_id)
        spec = self.registry.specs.get(site_id)
        synced = self.registry.last_synced.get(site_id)

        payload: dict[str, Any] = {
            "site_id": site_id,
            "subdomain": (spec.subdomain if spec else (bp.subdomain if bp else site_id)),
            "site_title": bp.site_title if bp else (spec.subdomain if spec else site_id),
            "status": spec.status.value if spec else SiteStatus.PLANNED.value,
            "theme": (
                spec.design_tokens.theme.value
                if spec
                else (bp.recommended_theme.value if bp else StyleTheme.BENTO.value)
            ),
            "is_root_portfolio": spec.is_root_portfolio if spec else False,
            "maintenance_mode": spec.maintenance_mode if spec else False,
            "published_version": spec.version if spec else None,
            "estimated_monthly_cost_usd": (bp.estimated_monthly_cost_usd if bp else 0.0),
            "last_synced_at": synced.isoformat() if synced else None,
            "source_fingerprints": self.registry.source_fingerprints.get(site_id, {}),
            "source_last_modified": self.registry.source_last_modified.get(site_id, {}),
            "source_spec_signatures": self.registry.source_spec_signatures.get(site_id, {}),
            "blueprint": bp.model_dump(mode="json") if bp else None,
            "site_spec": spec.model_dump(mode="json") if spec else None,
        }
        return await self.firestore.upsert_document(f"sites/{site_id}", payload)

    def _build_site_summary(self, sid: str) -> SiteSummary | None:
        spec = self.registry.specs.get(sid)
        bp = self.registry.blueprints.get(sid)
        if spec is not None:
            resolved_spec = self._with_computed_live_urls(spec)
            self.registry.specs[sid] = resolved_spec
            site_title = (
                resolved_spec.i18n_dictionary.get(
                    resolved_spec.default_locale.value, {}
                ).get("site_title")
                or (bp.site_title if bp else resolved_spec.subdomain)
            )
            return SiteSummary(
                site_id=sid,
                blueprint_id=resolved_spec.blueprint_id,
                subdomain=resolved_spec.subdomain,
                site_title=site_title,
                status=resolved_spec.status,
                theme=resolved_spec.design_tokens.theme,
                deployment_target=resolved_spec.deployment_target,
                is_root_portfolio=resolved_spec.is_root_portfolio,
                maintenance_mode=resolved_spec.maintenance_mode,
                live_urls=resolved_spec.live_urls,
                last_synced_at=self.registry.last_synced.get(sid),
                published_version=resolved_spec.version,
                estimated_monthly_cost_usd=0.0,
            )
        if bp is not None:
            return SiteSummary(
                site_id=sid,
                blueprint_id=bp.blueprint_id,
                subdomain=bp.subdomain,
                site_title=bp.site_title,
                status=SiteStatus.PLANNED,
                theme=bp.recommended_theme,
                deployment_target=bp.deployment_target,
                is_root_portfolio=False,
                maintenance_mode=False,
                live_urls=[],
                last_synced_at=self.registry.last_synced.get(sid),
                published_version=None,
                estimated_monthly_cost_usd=bp.estimated_monthly_cost_usd,
            )
        return None

    async def list_sites(self, *, published_only: bool = False) -> ListSitesResponse:
        """List planned and published sites hydrated with Firestore state."""
        await self._hydrate_all_sites_from_firestore()

        site_ids = sorted(set(self.registry.blueprints.keys()) | set(self.registry.specs.keys()))
        summaries: list[SiteSummary] = []
        for sid in site_ids:
            spec = self.registry.specs.get(sid)
            if published_only and (spec is None or spec.status != SiteStatus.PUBLISHED):
                continue
            summary = self._build_site_summary(sid)
            if summary is not None:
                summaries.append(summary)
        return ListSitesResponse(sites=summaries, total=len(summaries))

    async def get_blueprint(self, site_id: str) -> SiteBlueprint:
        """Return a site's latest SiteBlueprint from cache or Firestore."""
        bp = self.registry.blueprints.get(site_id)
        if bp is None and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(site_id)
            bp = self.registry.blueprints.get(site_id)
        if bp is None:
            raise ResourceNotFoundError(f"Blueprint not found for site '{site_id}'.")
        return bp

    async def save_blueprint(self, blueprint: SiteBlueprint) -> SiteBlueprint:
        """Persist a SiteBlueprint in memory and Firestore."""
        if blueprint.site_id not in self.registry.specs and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(blueprint.site_id)

        self.registry.plans[blueprint.blueprint_id] = blueprint
        self.registry.blueprints[blueprint.site_id] = blueprint
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_ADMIN_PLANS_COLLECTION}/{blueprint.blueprint_id}",
                blueprint.model_dump(mode="json"),
            )
            await self._persist_site_state(blueprint.site_id)
            await self.firestore.upsert_document(
                f"sites/{blueprint.site_id}/blueprints/{blueprint.blueprint_id}",
                blueprint.model_dump(mode="json"),
            )
        return blueprint

    async def list_plans(self) -> ListPlansResponse:
        """List all persisted SiteBlueprints ordered by updated_at descending."""
        await self._hydrate_plans_from_firestore()
        ordered = sorted(
            self.registry.plans.values(),
            key=lambda bp: bp.updated_at,
            reverse=True,
        )
        summaries = [
            PlanSummary(
                blueprint_id=bp.blueprint_id,
                site_id=bp.site_id,
                subdomain=bp.subdomain,
                site_title=bp.site_title,
                recommended_theme=bp.recommended_theme,
                deployment_target=bp.deployment_target,
                sections_count=len(bp.sections),
                sources_count=len(bp.sources),
                has_published_site=bp.site_id in self.registry.specs,
                created_at=bp.created_at,
                updated_at=bp.updated_at,
            )
            for bp in ordered
        ]
        return ListPlansResponse(plans=summaries, total=len(summaries))

    async def get_plan(self, blueprint_id: str) -> SiteBlueprint:
        """Fetch a persisted SiteBlueprint by blueprint_id."""
        bp = self.registry.plans.get(blueprint_id)
        if bp is None and self.firestore.is_remote_enabled():
            doc = await self.firestore.get_document(
                f"{_ADMIN_PLANS_COLLECTION}/{blueprint_id}"
            )
            if isinstance(doc, dict) and doc.get("blueprint_id"):
                try:
                    bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(doc))
                    self.registry.plans[bp.blueprint_id] = bp
                except ValidationError as exc:
                    logger.warning("Skipping invalid plan '%s' in Firestore: %s", blueprint_id, exc)
            else:
                await self._hydrate_plans_from_firestore()
                bp = self.registry.plans.get(blueprint_id)
        if bp is None:
            raise ResourceNotFoundError(f"Plan '{blueprint_id}' not found.")
        return bp

    async def update_plan(
        self, blueprint_id: str, updated: SiteBlueprint
    ) -> SiteBlueprint:
        """Update an existing persisted SiteBlueprint by blueprint_id."""
        existing = await self.get_plan(blueprint_id)
        normalized = updated.model_copy(
            update={
                "blueprint_id": blueprint_id,
                "created_at": existing.created_at,
                "updated_at": datetime.now(UTC),
            }
        )
        return await self.save_blueprint(normalized)

    async def duplicate_plan(
        self, blueprint_id: str, body: DuplicatePlanRequest | None = None
    ) -> SiteBlueprint:
        """Clone an existing SiteBlueprint with a fresh blueprint_id and remapped IDs."""
        src = await self.get_plan(blueprint_id)
        req = body or DuplicatePlanRequest()
        now = datetime.now(UTC)
        new_bp_id = f"bp-{uuid.uuid4().hex[:12]}"
        new_site_id = req.new_site_id or f"{src.site_id}-copy-{uuid.uuid4().hex[:4]}"
        derived_sub = re.sub(r"[^a-z0-9-]+", "-", new_site_id.lower()).strip("-")[:63].strip("-")
        new_subdomain = req.new_subdomain or derived_sub or "site-copy"
        new_title = req.new_site_title or f"{src.site_title} (Copia)"

        binding_id_map: dict[str, str] = {}
        new_bindings: list[InferenceBinding] = []
        for binding in src.inference_bindings:
            new_b_id = (
                binding.binding_id.replace(src.site_id, new_site_id, 1)
                if src.site_id in binding.binding_id
                else f"{new_site_id}-{binding.binding_id}"
            )[:128]
            binding_id_map[binding.binding_id] = new_b_id
            new_bindings.append(binding.model_copy(update={"binding_id": new_b_id}))

        rag_id_map: dict[str, str] = {}
        new_rag_indexes = []
        for rag_idx in src.rag_indexes:
            new_r_id = (
                rag_idx.index_id.replace(src.site_id, new_site_id, 1)
                if src.site_id in rag_idx.index_id
                else f"{new_site_id}-{rag_idx.index_id}"
            )[:128]
            rag_id_map[rag_idx.index_id] = new_r_id
            new_rag_indexes.append(rag_idx.model_copy(update={"index_id": new_r_id}))

        new_collections = [
            col.model_copy(
                update={
                    "firestore_path_template": f"sites/{new_site_id}/collections/{col.collection_name}"
                }
            )
            for col in src.collections
        ]
        new_sections = [
            sec.model_copy(
                update={
                    "widgets": [
                        w.model_copy(
                            update={
                                "binding_id": binding_id_map.get(w.binding_id, w.binding_id),
                                "rag_index_id": (
                                    rag_id_map.get(w.rag_index_id, w.rag_index_id)
                                    if w.rag_index_id
                                    else None
                                ),
                            }
                        )
                        for w in sec.widgets
                    ]
                }
            )
            for sec in src.sections
        ]

        cloned = src.model_copy(
            update={
                "blueprint_id": new_bp_id,
                "site_id": new_site_id,
                "subdomain": new_subdomain,
                "site_title": new_title,
                "collections": new_collections,
                "rag_indexes": new_rag_indexes,
                "sections": new_sections,
                "inference_bindings": new_bindings,
                "created_at": now,
                "updated_at": now,
            }
        )
        return await self.save_blueprint(cloned)

    async def delete_plan(self, blueprint_id: str) -> DeleteResourceResponse:
        """Delete a persisted SiteBlueprint from memory and Firestore."""
        bp = await self.get_plan(blueprint_id)
        self.registry.plans.pop(blueprint_id, None)

        current_site_bp = self.registry.blueprints.get(bp.site_id)
        if current_site_bp and current_site_bp.blueprint_id == blueprint_id:
            remaining = sorted(
                (p for p in self.registry.plans.values() if p.site_id == bp.site_id),
                key=lambda p: p.updated_at,
                reverse=True,
            )
            if remaining:
                self.registry.blueprints[bp.site_id] = remaining[0]
            else:
                self.registry.blueprints.pop(bp.site_id, None)

        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(f"{_ADMIN_PLANS_COLLECTION}/{blueprint_id}")
            await self.firestore.delete_document(
                f"sites/{bp.site_id}/blueprints/{blueprint_id}"
            )
            if bp.site_id in self.registry.specs or bp.site_id in self.registry.blueprints:
                await self._persist_site_state(bp.site_id)
            else:
                await self.firestore.delete_document(f"sites/{bp.site_id}")

        return DeleteResourceResponse(
            deleted=True,
            resource_id=blueprint_id,
            resource_type="plan",
            message=f"Plan '{blueprint_id}' deleted.",
        )

    async def get_published_spec(self, site_id: str) -> SiteSpec:
        """Return a site's published SiteSpec from cache or Firestore."""
        spec = self.registry.specs.get(site_id)
        if spec is None and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(site_id)
            spec = self.registry.specs.get(site_id)
        if spec is None:
            raise ResourceNotFoundError(f"Published SiteSpec not found for site '{site_id}'.")
        resolved = self._with_computed_live_urls(spec)
        self.registry.specs[site_id] = resolved
        return resolved

    async def resolve_public_site(
        self,
        *,
        subdomain: str | None = None,
        root: bool = False,
        site_id: str | None = None,
    ) -> ResolveSiteResponse:
        """Resolve a published site for public rendering by root flag, subdomain, or site_id."""
        if not root and not (subdomain or "").strip() and not (site_id or "").strip():
            raise DomainError(
                "Provide 'root=true', 'subdomain', or 'site_id' to resolve a public site.",
                status_code=422,
                error_code="invalid_resolve_query",
            )

        await self._hydrate_all_sites_from_firestore()
        published_specs = [
            s for s in self.registry.specs.values() if s.status == SiteStatus.PUBLISHED
        ]

        match: SiteSpec | None = None
        if root:
            match = next((s for s in published_specs if s.is_root_portfolio), None)
            if match is None:
                return ResolveSiteResponse(
                    found=False,
                    maintenance_mode=True,
                    is_root_portfolio=False,
                    reason="root_unassigned",
                    site_spec=None,
                )
        elif subdomain and subdomain.strip():
            needle = subdomain.strip().lower()
            match = next((s for s in published_specs if s.subdomain.lower() == needle), None)
            if match is None:
                return ResolveSiteResponse(
                    found=False,
                    maintenance_mode=True,
                    is_root_portfolio=False,
                    reason="not_found",
                    subdomain=needle,
                    site_spec=None,
                )
        elif site_id and site_id.strip():
            needle = site_id.strip().lower()
            match = next((s for s in published_specs if s.site_id.lower() == needle), None)
            if match is None:
                return ResolveSiteResponse(
                    found=False,
                    maintenance_mode=True,
                    is_root_portfolio=False,
                    reason="not_found",
                    site_id=needle,
                    site_spec=None,
                )

        if match is None:
            return ResolveSiteResponse(
                found=False,
                maintenance_mode=True,
                is_root_portfolio=False,
                reason="not_found",
                site_spec=None,
            )
        resolved_spec = self._with_computed_live_urls(match)
        self.registry.specs[resolved_spec.site_id] = resolved_spec
        bp = self.registry.blueprints.get(resolved_spec.site_id)
        title = (
            resolved_spec.i18n_dictionary.get(
                resolved_spec.default_locale.value, {}
            ).get("site_title")
            or (bp.site_title if bp else resolved_spec.subdomain)
        )
        if resolved_spec.maintenance_mode:
            return ResolveSiteResponse(
                found=True,
                maintenance_mode=True,
                is_root_portfolio=resolved_spec.is_root_portfolio,
                reason="maintenance",
                site_id=resolved_spec.site_id,
                subdomain=resolved_spec.subdomain,
                site_title=title,
                site_spec=None,
            )

        return ResolveSiteResponse(
            found=True,
            maintenance_mode=False,
            is_root_portfolio=resolved_spec.is_root_portfolio,
            reason="ok",
            site_id=resolved_spec.site_id,
            subdomain=resolved_spec.subdomain,
            site_title=title,
            site_spec=resolved_spec,
        )

    async def update_site_state(
        self, site_id: str, body: UpdateSiteStateRequest
    ) -> SiteStateUpdateResponse:
        """Toggle maintenance mode or atomically assign the single root portfolio tick."""
        await self._hydrate_all_sites_from_firestore()
        spec = await self.get_published_spec(site_id)

        previous_root_site_id: str | None = None
        new_maintenance = (
            spec.maintenance_mode
            if body.maintenance_mode is None
            else body.maintenance_mode
        )
        new_is_root = (
            spec.is_root_portfolio
            if body.is_root_portfolio is None
            else body.is_root_portfolio
        )
        new_target = spec.deployment_target
        new_show_theme_selector = (
            spec.show_theme_selector
            if body.show_theme_selector is None
            else body.show_theme_selector
        )

        if body.is_root_portfolio is True:
            for other_id, other_spec in list(self.registry.specs.items()):
                if other_id != site_id and other_spec.is_root_portfolio:
                    previous_root_site_id = other_id
                    demoted = self._with_computed_live_urls(
                        other_spec.model_copy(update={"is_root_portfolio": False})
                    )
                    self.registry.specs[other_id] = demoted
                    if self.firestore.is_remote_enabled():
                        await self._persist_site_state(other_id)
                        await self.firestore.upsert_document(
                            f"sites/{other_id}/specs/{demoted.spec_id}",
                            demoted.model_dump(mode="json"),
                        )
            new_target = DeploymentTarget.HYBRID_LOAD_BALANCED
            if site_id in self.registry.blueprints:
                bp = self.registry.blueprints[site_id]
                if bp.deployment_target != DeploymentTarget.HYBRID_LOAD_BALANCED:
                    updated_bp = bp.model_copy(
                        update={"deployment_target": DeploymentTarget.HYBRID_LOAD_BALANCED}
                    )
                    self.registry.blueprints[site_id] = updated_bp
                    if updated_bp.blueprint_id in self.registry.plans:
                        self.registry.plans[updated_bp.blueprint_id] = updated_bp

        updated_spec = self._with_computed_live_urls(
            spec.model_copy(
                update={
                    "is_root_portfolio": new_is_root,
                    "maintenance_mode": new_maintenance,
                    "show_theme_selector": new_show_theme_selector,
                    "deployment_target": new_target,
                    "export_config": spec.export_config.model_copy(
                        update={"deployment_target": new_target}
                    ),
                }
            )
        )
        self.registry.specs[site_id] = updated_spec
        if self.firestore.is_remote_enabled():
            await self._persist_site_state(site_id)
            await self.firestore.upsert_document(
                f"sites/{site_id}/specs/{updated_spec.spec_id}",
                updated_spec.model_dump(mode="json"),
            )

        summary = self._build_site_summary(site_id)
        if summary is None:
            raise ResourceNotFoundError(f"Site '{site_id}' not found.")
        return SiteStateUpdateResponse(
            site_spec=updated_spec,
            summary=summary,
            previous_root_site_id=previous_root_site_id,
            cloudflare_republished=False,
        )

    async def delete_site(self, site_id: str) -> DeleteResourceResponse:
        """Delete a managed website from memory and Firestore."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)

        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
        ):
            raise ResourceNotFoundError(f"Site '{site_id}' not found.")

        self.registry.specs.pop(site_id, None)
        self.registry.blueprints.pop(site_id, None)
        self.registry.collections.pop(site_id, None)
        self.registry.rag_chunks.pop(site_id, None)
        self.registry.last_synced.pop(site_id, None)
        self.registry.source_fingerprints.pop(site_id, None)
        self.registry.source_last_modified.pop(site_id, None)
        self.registry.source_spec_signatures.pop(site_id, None)

        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(f"sites/{site_id}")

        return DeleteResourceResponse(
            deleted=True,
            resource_id=site_id,
            resource_type="site",
            message=f"Site '{site_id}' deleted.",
        )

    @staticmethod
    def _build_maintenance_static_files(spec: SiteSpec) -> dict[str, tuple[bytes, str]]:
        """Render lightweight static maintenance page when publishing maintenance state to Pages."""
        title = html.escape(
            spec.i18n_dictionary.get(spec.default_locale.value, {}).get("site_title")
            or spec.subdomain
        )
        page = (
            "<!doctype html>\n"
            '<html lang="es">\n<head><meta charset="utf-8" />'
            f"<title>{title} · En mantenimiento</title>"
            "<style>body{margin:0;min-height:100vh;display:grid;place-items:center;"
            "background:#090d16;color:#f8fafc;font-family:system-ui,sans-serif;text-align:center;"
            "padding:2rem}main{max-width:520px;padding:2rem;border:1px solid rgba(148,163,184,.25);"
            "border-radius:16px;background:#111827}</style></head>\n"
            f"<body><main><h1>{title}</h1>"
            "<p>Sitio temporalmente en mantenimiento. Volveremos enseguida.</p>"
            "</main></body></html>\n"
        )
        return {"index.html": (page.encode("utf-8"), "text/html; charset=utf-8")}

    async def _index_site_rag_chunks(
        self,
        site_id: str,
        chunks_meta: list[dict[str, Any]],
        *,
        connection_id: str | None = None,
    ) -> list[dict[str, Any]]:
        if not chunks_meta:
            return []
        texts = [str(c["text"]) for c in chunks_meta]
        emb_resp = await self.gateway.generate_embeddings(
            EmbeddingRequest(
                site_id=site_id,
                plane=InferencePlane.CONTROL_PLANE,
                connection_id=connection_id,
                texts=texts,
            )
        )
        indexed: list[dict[str, Any]] = []
        for meta, vector in zip(chunks_meta, emb_resp.vectors, strict=True):
            doc = {
                **meta,
                "embedding": vector,
                "indexed_at": datetime.now(UTC).isoformat(),
            }
            indexed.append(doc)
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{site_id}/rag_chunks/{doc['chunk_id']}",
                    doc,
                )
        return indexed

    @staticmethod
    def _extract_media_catalogue(bp: SiteBlueprint) -> list[MediaAssetRef]:
        """Convert uploaded MEDIA_ASSET ContextSources into renewable SiteSpec MediaAssetRefs."""
        assets: list[MediaAssetRef] = []
        for src in bp.sources:
            if src.source_type != SourceType.MEDIA_ASSET:
                continue
            mime = src.metadata.get("mime_type") or (
                "video/mp4"
                if src.uri_or_ref.lower().endswith((".mp4", ".webm", ".mov"))
                else "image/webp"
            )
            raw_size = src.metadata.get("size_bytes", "0")
            try:
                size_bytes = max(0, int(raw_size))
            except ValueError:
                size_bytes = 0
            gcs_path = (
                src.metadata.get("gcs_object_path")
                or f"sites/{bp.site_id}/media/{src.source_id}"
            )
            alt_es = src.metadata.get("alt_text_es") or src.title or src.source_id
            alt_en = src.metadata.get("alt_text_en") or src.title or src.source_id
            assets.append(
                MediaAssetRef(
                    asset_id=src.source_id,
                    gcs_object_path=gcs_path,
                    cdn_url=f"/api/sites/{bp.site_id}/media/{src.source_id}",
                    mime_type=mime,
                    size_bytes=size_bytes,
                    alt_text_es=alt_es,
                    alt_text_en=alt_en,
                )
            )
        return assets

    async def resolve_media_asset(self, site_id: str, asset_id: str) -> MediaAssetRef:
        """Resolve a site's MediaAssetRef for renewable Signed GET V4 proxy delivery."""
        spec = self.registry.specs.get(site_id)
        if spec is None and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(site_id)
            spec = self.registry.specs.get(site_id)
        if spec is not None:
            for asset in spec.media_catalogue:
                if asset.asset_id == asset_id:
                    return asset
        bp = self.registry.blueprints.get(site_id)
        if bp is not None:
            for asset in self._extract_media_catalogue(bp):
                if asset.asset_id == asset_id:
                    return asset
        raise ResourceNotFoundError(
            f"Media asset '{asset_id}' not found for site '{site_id}'."
        )

    @staticmethod
    def _sanitize_sandbox_html(raw_html: str) -> str:
        """Strip unsafe external tags, nested embeds, and DOM-escape primitives from sandbox HTML."""
        cleaned = _EXTERNAL_SCRIPT_SRC_RE.sub("", raw_html or "")
        cleaned = _BASE_OR_META_REFRESH_RE.sub("", cleaned)
        cleaned = _UNSAFE_SANDBOX_EMBED_RE.sub("", cleaned)
        cleaned = _EXTERNAL_LINK_OR_FORM_RE.sub("", cleaned)
        cleaned = _DOM_ESCAPE_RE.sub("", cleaned)
        return cleaned.strip()

    def _resolve_creation_connection_for_site(
        self,
        *,
        site_id: str,
        connection_id: str | None = None,
    ) -> ResolvedConnectionCredentials | None:
        if self.vault_service is None:
            return None
        bp = self.registry.blueprints.get(site_id)
        spec = self.registry.specs.get(site_id)
        eff_id = connection_id or (bp.creation_connection_id if bp else None) or (
            spec.creation_connection_id if spec else None
        )
        if eff_id:
            return self.vault_service.resolve_connection(eff_id)
        for item in self.vault_service.list_connections(role=ConnectionRole.CREATION):
            if item.configured:
                return self.vault_service.resolve_connection(item.connection_id)
        return None

    async def _try_creation_llm_json(
        self,
        *,
        site_id: str,
        widget_id: str,
        system_instruction: str,
        prompt: str,
        max_output_tokens: int = 2048,
        connection_id: str | None = None,
    ) -> dict[str, Any] | None:
        """Invoke the configured Creation LLM returning a parsed JSON object, or None if unavailable."""
        conn = self._resolve_creation_connection_for_site(
            site_id=site_id,
            connection_id=connection_id,
        )
        if conn is not None:
            provider = GenerativeProvider(conn.provider)
            model_name = conn.model_name
            ready, _ = check_connection_ready(
                conn.provider,
                endpoint_url=conn.endpoint_url,
                model_name=model_name,
                api_key=conn.api_key,
                cloudflare_account_id=conn.cloudflare_account_id,
                gcp_project_id=conn.gcp_project_id,
                settings=self.settings,
            )
            if not ready:
                return None
            effort = conn.reasoning_effort
        else:
            provider = self.settings.creation_default_provider
            model_name = self.settings.creation_default_model
            ready, _ = check_generative_provider_ready(self.settings, provider)
            if not ready or not model_name.strip():
                return None
            effort = self.settings.creation_default_effort

        allowed = supported_efforts_for_model(
            model_name, ModelTier.LOW, provider=provider.value
        )
        if not allowed:
            effort = None
        elif effort is not None and effort not in allowed:
            effort = (
                ReasoningEffort.MEDIUM
                if ReasoningEffort.MEDIUM in allowed
                else allowed[0]
            )
        try:
            synth_req = GenerativeSynthesisRequest(
                site_id=site_id,
                widget_id=widget_id,
                plane=InferencePlane.CONTROL_PLANE,
                provider=provider,
                connection_id=conn.connection_id if conn else None,
                model_name=model_name,
                model_tier=ModelTier.LOW,
                reasoning_effort=effort,
                system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                    system_instruction
                ),
                prompt=prompt,
                temperature=0.2,
                max_output_tokens=max_output_tokens,
                fallback_providers=[],
                use_cache=False,
            )
            parsed, _ = await ControlPlaneStructuredHarness.invoke_json_with_repair(
                self.gateway, synth_req
            )
            return parsed
        except (ProviderExecutionError, ValueError) as exc:
            logger.warning(
                "Creation LLM helper skipped for site='%s' widget='%s': %s",
                site_id,
                widget_id,
                exc,
            )
            return None

    async def _generate_bilingual_copy(
        self,
        bp: SiteBlueprint,
        active_sections: list[Any],
        corpus_excerpt: str,
    ) -> dict[str, Any] | None:
        sections_brief = [
            {
                "section_id": s.section_id,
                "section_type": s.section_type.value,
                "title_es": s.title_es,
                "title_en": s.title_en,
                "purpose": s.purpose_instructions,
            }
            for s in active_sections
        ]
        prompt = (
            "Generate bilingual ES/EN marketing copy and localized section titles for this website. "
            "Return ONLY valid JSON:\n"
            "{\n"
            '  "i18n": {\n'
            '    "es": {"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "...", "cta_explore": "..."},\n'
            '    "en": {"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "...", "cta_explore": "..."}\n'
            "  },\n"
            '  "sections": {\n'
            '    "<section_id>": {"title_es": "...", "title_en": "...", "subtitle_es": "...", "subtitle_en": "..."}\n'
            "  }\n"
            "}\n\n"
            f"Site title: {bp.site_title}\n"
            f"Description: {bp.site_description}\n"
            f"Sections: {json.dumps(sections_brief, ensure_ascii=False)}\n"
            f"Context excerpt:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('corpus_excerpt', corpus_excerpt[:3000])}"
        )
        return await self._try_creation_llm_json(
            site_id=bp.site_id,
            widget_id="build-bilingual-copy",
            system_instruction="You are a bilingual ES/EN UX copywriter. Output strict JSON only.",
            prompt=prompt,
            max_output_tokens=1500,
            connection_id=bp.creation_connection_id,
        )

    async def _structure_catalog_items_with_ai(
        self,
        bp: SiteBlueprint,
        target_col_schema: Any,
        extracted_docs: list[tuple[ContextSource, ExtractedSourceResult]],
    ) -> list[dict[str, Any]]:
        doc_snippets = "\n\n".join(
            f"--- Source {src.source_id} ({src.source_type.value}) ---\n{res.cleaned_markdown[:2500]}"
            for src, res in extracted_docs
            if res.cleaned_markdown.strip()
        )
        fields_spec = [
            {
                "name": f.name,
                "type": f.field_type,
                "description": f.description,
            }
            for f in target_col_schema.fields
        ]
        return await self.harness.run_catalog_structuring_worker(
            bp,
            collection_name=target_col_schema.collection_name,
            collection_purpose=target_col_schema.purpose,
            fields_spec=fields_spec,
            doc_snippets=doc_snippets,
            invoke_json=self._try_creation_llm_json,
        )

    async def _synthesize_evaluator_criteria(
        self,
        bp: SiteBlueprint,
        purpose_text: str,
        reference_docs_text: str,
    ) -> list[DecisionQuestionSpec]:
        prompt = (
            "Synthesize structured Decision Model (System 1) evaluation criteria from the user's "
            "purpose instructions and reference documents. Use typed questions: 'noul' (boolean), "
            "'choice' (single-select with >=2 options in choice_criteria dict), and 'score' "
            "(ordered rubric list of 2..5 levels in score_criteria). Return ONLY valid JSON:\n"
            "{\n"
            '  "decision_questions": [\n'
            "    {\n"
            '      "question_id": "snake_case_id",\n'
            '      "type": "noul|choice|score",\n'
            '      "instructions": "...",\n'
            '      "noul_true_description": null,\n'
            '      "noul_false_description": null,\n'
            '      "choice_criteria": null,\n'
            '      "score_criteria": ["Weak", "Medium", "Strong"]\n'
            "    }\n"
            "  ]\n"
            "}\n\n"
            f"Site: {bp.site_title}\n"
            f"Purpose instructions: {purpose_text}\n"
            f"Reference materials:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('evaluator_references', reference_docs_text[:6000])}"
        )
        data = await self._try_creation_llm_json(
            site_id=bp.site_id,
            widget_id="build-synthesize-evaluator",
            system_instruction="You design calibrated System 1 decision rubrics. Output strict JSON only.",
            prompt=prompt,
            max_output_tokens=2048,
            connection_id=bp.creation_connection_id,
        )
        raw_questions = data.get("decision_questions") if isinstance(data, dict) else None
        if not isinstance(raw_questions, list):
            return []

        synthesized: list[DecisionQuestionSpec] = []
        seen_ids: set[str] = set()
        for idx, item in enumerate(raw_questions[:12]):
            if not isinstance(item, dict):
                continue
            raw_qid = str(item.get("question_id") or f"eval_{idx + 1}")
            qid = re.sub(r"[^a-zA-Z0-9_-]+", "_", raw_qid).strip("_-")[:64]
            if not qid or qid in seen_ids:
                qid = f"eval_{idx + 1}"
            seen_ids.add(qid)
            candidate = {
                "question_id": qid,
                "type": str(item.get("type") or "score").strip().lower(),
                "instructions": str(item.get("instructions") or purpose_text).strip()[:4000],
                "noul_true_description": item.get("noul_true_description"),
                "noul_false_description": item.get("noul_false_description"),
                "choice_criteria": item.get("choice_criteria"),
                "score_criteria": item.get("score_criteria"),
            }
            try:
                synthesized.append(DecisionQuestionSpec.model_validate(candidate))
            except ValidationError:
                continue
        return synthesized

    async def _generate_sandbox_html(
        self,
        bp: SiteBlueprint,
        *,
        title_es: str,
        purpose_text: str,
        palette: tuple[str, str, str, str],
    ) -> str:
        primary, accent, bg, surface = palette
        fallback_html = (
            f"<div style='padding:16px;font-family:system-ui,sans-serif;"
            f"background:{surface};color:#f8fafc;border-radius:12px;"
            f"border:1px solid {primary}'>"
            f"<h4 style='margin:0 0 8px 0;color:{accent}'>{html.escape(title_es)}</h4>"
            f"<p style='margin:0;opacity:0.85'>{html.escape(purpose_text or bp.site_description)}</p>"
            "</div>"
        )
        prompt = (
            "Generate a self-contained interactive HTML5/CSS/inline-JS snippet for a CSP sandboxed iframe "
            "(allow-scripts only, NO external script/link URLs, NO <base>). "
            "Return ONLY valid JSON: {\"html_content\": \"<div ...>...</div>\"}\n"
            f"Site: {bp.site_title}\n"
            f"Widget title: {title_es}\n"
            f"Purpose: {purpose_text or bp.site_description}\n"
            f"Theme palette: theme={bp.recommended_theme.value}, primary={primary}, accent={accent}, bg={bg}, surface={surface}"
        )
        data = await self._try_creation_llm_json(
            site_id=bp.site_id,
            widget_id="build-sandbox-html",
            system_instruction="Generate self-contained safe HTML/CSS/JS widgets. Output strict JSON only.",
            prompt=prompt,
            max_output_tokens=2048,
            connection_id=bp.creation_connection_id,
        )
        if isinstance(data, dict) and isinstance(data.get("html_content"), str):
            sanitized = self._sanitize_sandbox_html(data["html_content"])
            if sanitized:
                return sanitized
        return fallback_html

    async def build_site(self, body: BuildSiteRequest) -> BuildSiteResponse:
        """Validate blueprint, run 6-layer Harness workers & deterministic validator, and publish SiteSpec."""
        raw_bp = body.blueprint
        unified_sources = unify_blueprint_sources(raw_bp)
        bp = raw_bp.model_copy(update={"sources": unified_sources})
        if bp.site_id not in self.registry.specs and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(bp.site_id)

        active_sections = [sec for sec in bp.sections if sec.enabled]
        if not active_sections:
            active_sections = list(bp.sections)

        collection_names = [c.collection_name for c in bp.collections]
        self.registry.ensure_site_collections(bp.site_id, collection_names)

        # 0. Seed manually curated CatalogItems from SiteBlueprint into Firestore & registry
        for cat_item in bp.catalog_items:
            col_target = cat_item.collection_name
            if col_target not in collection_names and collection_names:
                col_target = collection_names[0]
            self.registry.collections.setdefault(bp.site_id, {}).setdefault(col_target, [])
            rec = self._catalog_item_to_record(
                cat_item.model_copy(update={"collection_name": col_target})
            )
            self._upsert_in_memory_collection_record(bp.site_id, col_target, rec)
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{bp.site_id}/collections/{col_target}/{cat_item.item_id}",
                    rec,
                )

        # 1. Extract unified global context sources upfront for RAG, collections, and AI enrichment
        overview_text = (
            f"{bp.site_title} ({bp.subdomain}): {bp.site_description}. {bp.planner_rationale}"
        )
        chunks_to_index: list[dict[str, Any]] = [
            {
                "chunk_id": f"site-{bp.site_id}-overview",
                "site_id": bp.site_id,
                "source_id": "__site__",
                "section_title": "Overview",
                "text": overview_text,
                "content_sha256": hashlib.sha256(overview_text.encode("utf-8")).hexdigest(),
            }
        ]
        fp_map = self.registry.source_fingerprints.setdefault(bp.site_id, {})
        last_mod_map = self.registry.source_last_modified.setdefault(bp.site_id, {})
        spec_sig_map = self.registry.source_spec_signatures.setdefault(bp.site_id, {})

        extracted_non_media: list[tuple[ContextSource, ExtractedSourceResult]] = []
        structured_items_populated = False

        for src in bp.sources:
            extracted = await self.ingestion_service.extract_source(src)
            eff_etag = extracted.etag if extracted.etag is not None else (src.etag or "")
            eff_sha = extracted.content_sha256 or _source_sha256(src)
            fp_map[src.source_id] = f"{eff_etag}:{eff_sha}"
            spec_sig_map[src.source_id] = _source_spec_signature(src)
            if extracted.last_modified:
                last_mod_map[src.source_id] = extracted.last_modified

            for chunk in extracted.chunks:
                chunks_to_index.append(
                    {
                        "chunk_id": chunk.chunk_id,
                        "site_id": bp.site_id,
                        "source_id": src.source_id,
                        "section_title": chunk.section_title,
                        "text": chunk.text,
                        "content_sha256": chunk.content_sha256,
                    }
                )
            if extracted.from_live_source and extracted.structured_items and collection_names:
                structured_items_populated = True
            await self._populate_extracted_collections(
                bp.site_id, collection_names, src, extracted
            )
            if src.source_type != SourceType.MEDIA_ASSET:
                extracted_non_media.append((src, extracted))

        # 2. Worker 1 (Catalog): Structure catalog items when sources had no pre-structured records
        if (
            bp.collections
            and extracted_non_media
            and not structured_items_populated
        ):
            target_col_schema = bp.collections[0]
            ai_items = await self._structure_catalog_items_with_ai(
                bp, target_col_schema, extracted_non_media
            )
            if ai_items:
                site_cols = self.registry.collections.setdefault(bp.site_id, {})
                existing_items = site_cols.setdefault(target_col_schema.collection_name, [])
                by_id = {
                    str(it.get("id") or it.get("item_id") or it.get("title") or ""): it
                    for it in existing_items
                    if it.get("id") or it.get("item_id") or it.get("title")
                }
                for item in ai_items:
                    item_id = str(item["id"])
                    existing_rec = by_id.get(item_id)
                    if existing_rec and existing_rec.get("manually_edited"):
                        continue
                    by_id[item_id] = item
                    if self.firestore.is_remote_enabled():
                        await self.firestore.upsert_document(
                            f"sites/{bp.site_id}/collections/{target_col_schema.collection_name}/{item_id}",
                            item,
                        )
                site_cols[target_col_schema.collection_name] = list(by_id.values())

        # 3. Worker 2 (Evaluator) & Worker 4 (LaTeX RAG): Enrich bindings via Skills + 1x repair
        total_repair_attempts = 0
        validation_warnings: list[str] = []
        bindings_by_id = {b.binding_id: b for b in bp.inference_bindings}
        updated_sections_bp: list[SectionBlueprint] = []

        for sec in bp.sections:
            if not sec.enabled and sec not in active_sections:
                updated_sections_bp.append(sec)
                continue

            new_widgets: list[WidgetBlueprint] = []
            for w in sec.widgets:
                binding = bindings_by_id.get(w.binding_id)
                if (
                    sec.section_type == PlannedSectionType.DECISION_EVALUATOR
                    or w.engine_type == InferenceEngineType.DECISION_MODEL
                ) and binding is not None:
                    scoped_global = [
                        s
                        for s in bp.sources
                        if s.source_type != SourceType.MEDIA_ASSET
                        and (not s.applies_to_sections or sec.section_id in s.applies_to_sections)
                    ]
                    seen_ref_ids: set[str] = set()
                    ref_sources: list[ContextSource] = []
                    for candidate_src in [*sec.reference_sources, *w.reference_sources, *scoped_global]:
                        if candidate_src.source_id not in seen_ref_ids:
                            seen_ref_ids.add(candidate_src.source_id)
                            ref_sources.append(candidate_src)

                    purpose_text = (
                        w.purpose_instructions
                        or sec.purpose_instructions
                        or binding.system_instructions
                        or bp.site_description
                    ).strip()
                    if purpose_text or ref_sources:
                        ref_texts: list[str] = []
                        for r_src in ref_sources:
                            r_ext = await self.ingestion_service.extract_source(r_src)
                            if r_ext.cleaned_markdown.strip():
                                ref_texts.append(
                                    f"### {r_src.title or r_src.source_id}\n{r_ext.cleaned_markdown}"
                                )
                        eval_res = await self.harness.run_evaluator_worker(
                            bp,
                            purpose_text=purpose_text,
                            reference_docs_text="\n\n".join(ref_texts),
                            existing_schema=w.evaluator_input_schema or binding.evaluator_input_schema,
                            invoke_json=self._try_creation_llm_json,
                        )
                        total_repair_attempts += eval_res.repair_attempts
                        validation_warnings.extend(eval_res.warnings)
                        effective_qs = eval_res.decision_questions or binding.decision_questions
                        effective_schema = (
                            eval_res.evaluator_input_schema
                            or w.evaluator_input_schema
                            or binding.evaluator_input_schema
                        )
                        bindings_by_id[binding.binding_id] = binding.model_copy(
                            update={
                                "decision_questions": effective_qs,
                                "evaluator_input_schema": effective_schema,
                                "system_instructions": purpose_text[:4000] or binding.system_instructions,
                            }
                        )
                        if effective_schema is not None:
                            w = w.model_copy(update={"evaluator_input_schema": effective_schema})
                elif (
                    w.engine_type == InferenceEngineType.GENERATIVE_RAG
                    and binding is not None
                    and (w.latex_pdf_mode or binding.latex_pdf_mode)
                ):
                    bindings_by_id[binding.binding_id] = binding.model_copy(
                        update={
                            "latex_pdf_mode": True,
                            "system_instructions": self.harness.build_rag_system_instruction(
                                binding.system_instructions or w.purpose_instructions,
                                latex_pdf_mode=True,
                            )[:4000],
                        }
                    )
                new_widgets.append(w)

            updated_sections_bp.append(sec.model_copy(update={"widgets": new_widgets}))

        bp = bp.model_copy(update={"sections": updated_sections_bp})
        active_sections = [sec for sec in bp.sections if sec.enabled] or list(bp.sections)
        updated_bindings = [
            bindings_by_id.get(b.binding_id, b) for b in bp.inference_bindings
        ]

        # 4. Worker 4 (Editorial): Bilingual ES/EN copy free of internal technical noise
        corpus_excerpt = "\n".join(str(c["text"]) for c in chunks_to_index[:6])
        bilingual_copy = await self.harness.run_editorial_worker(
            bp,
            active_sections=active_sections,
            corpus_excerpt=corpus_excerpt,
            invoke_json=self._try_creation_llm_json,
        )
        raw_i18n = (
            bilingual_copy.get("i18n")
            if isinstance(bilingual_copy, dict)
            and isinstance(bilingual_copy.get("i18n"), dict)
            else {}
        )
        raw_sec_copy = (
            bilingual_copy.get("sections")
            if isinstance(bilingual_copy, dict)
            and isinstance(bilingual_copy.get("sections"), dict)
            else {}
        )

        es_dict = {
            "site_title": sanitize_public_copy(bp.site_title),
            "cta_explore": "Explorar",
            "meta_description": sanitize_public_copy(bp.site_description[:160]),
        }
        en_dict = {
            "site_title": sanitize_public_copy(bp.site_title),
            "cta_explore": "Explore",
            "meta_description": sanitize_public_copy(bp.site_description[:160]),
        }
        if isinstance(raw_i18n.get("es"), dict):
            for k, v in raw_i18n["es"].items():
                if isinstance(v, str) and v.strip():
                    es_dict[str(k)] = sanitize_public_copy(v)
        if isinstance(raw_i18n.get("en"), dict):
            for k, v in raw_i18n["en"].items():
                if isinstance(v, str) and v.strip():
                    en_dict[str(k)] = sanitize_public_copy(v)
        i18n_dictionary = {"es": es_dict, "en": en_dict}

        # 5. Worker 3 (Hybrid UI) + Styles + Sandbox HTML + Deterministic Pre-Publication Check
        media_catalogue = self._extract_media_catalogue(bp)
        available_styles = []
        if self.style_service is not None:
            styles_resp = await self.style_service.list_styles()
            available_styles = list(styles_resp.styles)
            design_tokens = await self.style_service.resolve_design_tokens(
                bp.recommended_theme, bp.style_id
            )
            palette = (
                design_tokens.primary_color,
                design_tokens.accent_color,
                design_tokens.background_color,
                design_tokens.surface_color,
            )
        else:
            palette = _THEME_PALETTES[bp.recommended_theme]
            primary, accent, bg, surface = palette
            design_tokens = DesignTokens(
                theme=bp.recommended_theme,
                style_id=bp.style_id,
                primary_color=primary,
                accent_color=accent,
                background_color=bg,
                surface_color=surface,
            )

        page_sections: list[PageSectionSpec] = []
        for idx, sec in enumerate(active_sections):
            sec_override = (
                raw_sec_copy.get(sec.section_id)
                if isinstance(raw_sec_copy.get(sec.section_id), dict)
                else {}
            )
            sec_title_es = sanitize_public_copy(
                str(sec_override.get("title_es") or sec.title_es)
            )
            sec_title_en = sanitize_public_copy(
                str(sec_override.get("title_en") or sec.title_en)
            )
            sub_es = sanitize_public_copy(str(sec_override.get("subtitle_es") or ""))
            sub_en = sanitize_public_copy(str(sec_override.get("subtitle_en") or ""))

            hybrid_res = await self.harness.run_hybrid_ui_worker(
                bp,
                section=sec,
                title_es=sec_title_es or sec.section_id,
                title_en=sec_title_en or sec.section_id,
                subtitle_es=sub_es,
                subtitle_en=sub_en,
                media_assets=media_catalogue,
                invoke_json=self._try_creation_llm_json,
            )
            total_repair_attempts += hybrid_res.repair_attempts
            validation_warnings.extend(hybrid_res.warnings)

            comp_specs: list[ComponentSpec] = []
            for w in sec.widgets:
                sandbox_cfg: SandboxIframeConfig | None = None
                if w.widget_type in {"SandboxIframeBlock", "sandbox_iframe"}:
                    sandbox_html = await self._generate_sandbox_html(
                        bp,
                        title_es=w.title_es,
                        purpose_text=w.purpose_instructions or sec.purpose_instructions,
                        palette=palette,
                    )
                    sandbox_cfg = SandboxIframeConfig(
                        enabled=True,
                        html_content=sandbox_html,
                        sandbox_attributes=["allow-scripts"],
                    )
                props: dict[str, Any] = {
                    "title_es": sanitize_public_copy(w.title_es),
                    "title_en": sanitize_public_copy(w.title_en),
                }
                if sub_es:
                    props["subtitle_es"] = sub_es
                if sub_en:
                    props["subtitle_en"] = sub_en
                if w.purpose_instructions or sec.purpose_instructions:
                    props["purpose_instructions"] = (
                        w.purpose_instructions or sec.purpose_instructions
                    )

                resolved_binding = bindings_by_id.get(w.binding_id)
                comp_specs.append(
                    ComponentSpec(
                        component_id=f"comp-{w.widget_id}",
                        widget_id=w.widget_id,
                        component_kind=w.widget_type,
                        engine_type=w.engine_type,
                        binding_id=w.binding_id,
                        collection_name=w.collection_name,
                        props=props,
                        evaluator_input_schema=(
                            w.evaluator_input_schema
                            or (resolved_binding.evaluator_input_schema if resolved_binding else None)
                        ),
                        rag_mode=w.rag_mode,
                        latex_pdf_mode=w.latex_pdf_mode,
                        sandbox_iframe=sandbox_cfg,
                    )
                )

            page_sections.append(
                PageSectionSpec(
                    section_id=sec.section_id,
                    order=idx,
                    title_i18n={"es": sec_title_es, "en": sec_title_en},
                    layout_variant=sec.layout_variant,
                    html_template_es=hybrid_res.html_template_es,
                    html_template_en=hybrid_res.html_template_en,
                    slot_ids=hybrid_res.slot_ids or [canonical_slot_for_section(sec.section_type)],
                    components=comp_specs,
                )
            )

        pages = [
            PageSpec(
                page_id="page-home",
                slug="/",
                title_i18n={"es": es_dict["site_title"], "en": en_dict["site_title"]},
                meta_description_i18n={
                    "es": es_dict.get("meta_description", bp.site_description)[:160],
                    "en": en_dict.get("meta_description", bp.site_description)[:160],
                },
                sections=page_sections,
            )
        ]

        existing_spec = self.registry.specs.get(bp.site_id)
        next_version = (existing_spec.version + 1) if existing_spec else 1
        preserved_is_root = existing_spec.is_root_portfolio if existing_spec else False
        preserved_maintenance = existing_spec.maintenance_mode if existing_spec else False
        effective_target = (
            DeploymentTarget.HYBRID_LOAD_BALANCED
            if preserved_is_root
            else bp.deployment_target
        )

        spec = self._with_computed_live_urls(
            SiteSpec(
                spec_id=f"spec-{bp.site_id}-v{next_version}",
                site_id=bp.site_id,
                blueprint_id=bp.blueprint_id,
                version=next_version,
                status=(SiteStatus.PUBLISHED if body.publish_immediately else SiteStatus.DRAFT),
                subdomain=bp.subdomain,
                custom_domain=body.custom_domain,
                deployment_target=effective_target,
                is_root_portfolio=preserved_is_root,
                maintenance_mode=preserved_maintenance,
                supported_locales=bp.supported_locales,
                default_locale=bp.default_locale,
                show_theme_selector=bp.show_theme_selector,
                design_tokens=design_tokens,
                available_styles=available_styles,
                pages=pages,
                sources=list(bp.sources),
                collections=bp.collections,
                rag_indexes=bp.rag_indexes,
                inference_bindings=updated_bindings,
                creation_connection_id=bp.creation_connection_id,
                creation_connection_name=bp.creation_connection_name,
                web_connection_id=bp.web_connection_id,
                web_connection_name=bp.web_connection_name,
                decision_connection_id=bp.decision_connection_id,
                decision_connection_name=bp.decision_connection_name,
                guardrail_connection_id=bp.guardrail_connection_id,
                guardrail_connection_name=bp.guardrail_connection_name,
                visitor_rate_limit_per_min=bp.visitor_rate_limit_per_min,
                media_catalogue=media_catalogue,
                i18n_dictionary=i18n_dictionary,
                export_config=ExportConfig(deployment_target=effective_target),
                published_at=datetime.now(UTC),
            )
        )

        # 6. Layer 4 Final Deterministic Pre-Publication Check (0 tokens)
        site_catalog_items = [
            self._record_to_catalog_item(rec, col_name)
            for col_name, recs in self.registry.collections.get(bp.site_id, {}).items()
            for rec in recs
        ]
        final_report = validate_site_spec_deterministic(
            spec, catalog_items=site_catalog_items
        )
        if not final_report.passed:
            for violation in final_report.violations:
                validation_warnings.append(f"{violation.rule}: {violation.message}")

        updated_bp = bp.model_copy(update={"inference_bindings": updated_bindings})
        self.registry.plans[updated_bp.blueprint_id] = updated_bp
        self.registry.blueprints[updated_bp.site_id] = updated_bp
        self.registry.specs[updated_bp.site_id] = spec

        indexed_chunks = await self._index_site_rag_chunks(
            bp.site_id,
            chunks_to_index,
            connection_id=bp.web_connection_id,
        )
        self.registry.rag_chunks[bp.site_id] = indexed_chunks

        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_ADMIN_PLANS_COLLECTION}/{updated_bp.blueprint_id}",
                updated_bp.model_dump(mode="json"),
            )
            await self._persist_site_state(bp.site_id)
            await self.firestore.upsert_document(
                f"sites/{bp.site_id}/specs/{spec.spec_id}",
                spec.model_dump(mode="json"),
            )
            for col in bp.collections:
                await self.firestore.upsert_document(
                    f"sites/{bp.site_id}/collection_schemas/{col.collection_name}",
                    col.model_dump(mode="json"),
                )

        telegram_notified = await self.telegram.notify_site_built(spec)
        return BuildSiteResponse(
            site_spec=spec,
            collections_provisioned=collection_names,
            rag_indexes_configured=[r.index_id for r in bp.rag_indexes],
            telegram_notified=telegram_notified,
            validation_warnings=validation_warnings,
            repair_attempts=total_repair_attempts,
        )

    @staticmethod
    def _record_to_catalog_item(rec: dict[str, Any], default_collection: str) -> CatalogItem:
        """Convert a Firestore collection record into a validated CatalogItem."""
        item_id = str(rec.get("item_id") or rec.get("id") or f"item-{uuid.uuid4().hex[:8]}")
        col_name = str(rec.get("collection_name") or default_collection or "catalog")
        if not re.match(r"^[a-z][a-z0-9_]*$", col_name):
            col_name = "catalog"
        reserved = {
            "id",
            "item_id",
            "collection_name",
            "title",
            "name",
            "summary",
            "description",
            "url",
            "tags",
            "media_asset_ids",
            "attributes",
            "manually_edited",
            "updated_at",
        }
        attrs = dict(rec.get("attributes") or {}) if isinstance(rec.get("attributes"), dict) else {}
        for k, v in rec.items():
            if k not in reserved and v is not None:
                attrs.setdefault(k, v)
        tags_raw = rec.get("tags")
        tags = [str(t).strip() for t in tags_raw if str(t).strip()] if isinstance(tags_raw, list) else []
        media_raw = rec.get("media_asset_ids")
        media_ids = (
            [str(m).strip() for m in media_raw if str(m).strip()]
            if isinstance(media_raw, list)
            else []
        )
        title = rec.get("title") or rec.get("name")
        summary = rec.get("summary")
        description = rec.get("description")
        url = rec.get("url")
        if not any(
            [
                isinstance(title, str) and title.strip(),
                isinstance(summary, str) and summary.strip(),
                isinstance(description, str) and description.strip(),
                isinstance(url, str) and url.strip(),
                tags,
                media_ids,
                attrs,
            ]
        ):
            title = item_id
        updated_at = rec.get("updated_at")
        parsed_dt: datetime | None = None
        if isinstance(updated_at, datetime):
            parsed_dt = updated_at
        elif isinstance(updated_at, str) and updated_at.strip():
            with contextlib.suppress(ValueError):
                parsed_dt = datetime.fromisoformat(updated_at)
        return CatalogItem(
            item_id=item_id,
            collection_name=col_name,
            title=str(title)[:256] if title else None,
            summary=str(summary)[:4000] if summary else None,
            description=str(description)[:10000] if description else None,
            url=str(url)[:2048] if url else None,
            tags=tags,
            media_asset_ids=media_ids,
            attributes=attrs,
            manually_edited=bool(rec.get("manually_edited", False)),
            updated_at=parsed_dt,
        )

    @staticmethod
    def _catalog_item_to_record(item: CatalogItem) -> dict[str, Any]:
        """Serialize a CatalogItem into a Firestore-compatible record dictionary."""
        now_iso = (item.updated_at or datetime.now(UTC)).isoformat()
        rec: dict[str, Any] = {
            "id": item.item_id,
            "item_id": item.item_id,
            "collection_name": item.collection_name,
            "title": item.title,
            "summary": item.summary,
            "description": item.description,
            "url": item.url,
            "tags": list(item.tags),
            "media_asset_ids": list(item.media_asset_ids),
            "attributes": dict(item.attributes),
            "manually_edited": item.manually_edited,
            "updated_at": now_iso,
        }
        return {k: v for k, v in rec.items() if v is not None}

    def _upsert_in_memory_collection_record(
        self, site_id: str, collection_name: str, rec: dict[str, Any]
    ) -> None:
        site_cols = self.registry.collections.setdefault(site_id, {})
        items = site_cols.setdefault(collection_name, [])
        target_id = str(rec.get("item_id") or rec.get("id") or "")
        for idx, existing in enumerate(items):
            if str(existing.get("item_id") or existing.get("id") or "") == target_id:
                items[idx] = rec
                return
        items.append(rec)

    def _resolve_default_catalog_collection(self, site_id: str) -> str:
        spec = self.registry.specs.get(site_id)
        if spec and spec.collections:
            return spec.collections[0].collection_name
        bp = self.registry.blueprints.get(site_id)
        if bp and bp.collections:
            return bp.collections[0].collection_name
        site_cols = self.registry.collections.get(site_id)
        if site_cols:
            return next(iter(site_cols.keys()))
        return "catalog"

    async def _sync_catalog_item_into_blueprint(
        self, site_id: str, item: CatalogItem
    ) -> None:
        bp = self.registry.blueprints.get(site_id)
        if bp is None:
            return
        updated_list = [
            it for it in bp.catalog_items if it.item_id != item.item_id
        ]
        updated_list.append(item)
        updated_bp = bp.model_copy(
            update={"catalog_items": updated_list, "updated_at": datetime.now(UTC)}
        )
        await self.save_blueprint(updated_bp)

    async def list_catalog_items(
        self, site_id: str, *, collection_name: str | None = None
    ) -> CatalogItemsListResponse:
        """List individual CatalogItems for a planned or published site."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        if site_id not in self.registry.specs and site_id not in self.registry.blueprints:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        col = collection_name or self._resolve_default_catalog_collection(site_id)
        try:
            col_res = await self.query_collection(site_id, col, limit=200)
            items = list(col_res.catalog_items)
        except ResourceNotFoundError:
            bp = self.registry.blueprints.get(site_id)
            items = (
                [it for it in bp.catalog_items if not collection_name or it.collection_name == col]
                if bp
                else []
            )
        return CatalogItemsListResponse(
            site_id=site_id,
            collection_name=col,
            items=items,
            total=len(items),
        )

    async def create_catalog_item(
        self, site_id: str, body: UpsertCatalogItemRequest
    ) -> CatalogItem:
        """Create an individual manually-curated CatalogItem for a site."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        if site_id not in self.registry.specs and site_id not in self.registry.blueprints:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        col = body.collection_name or self._resolve_default_catalog_collection(site_id)
        now = datetime.now(UTC)
        item = CatalogItem(
            item_id=f"item-{uuid.uuid4().hex[:10]}",
            collection_name=col,
            title=body.title,
            summary=body.summary,
            description=body.description,
            url=body.url,
            tags=list(body.tags),
            media_asset_ids=list(body.media_asset_ids),
            attributes=dict(body.attributes),
            manually_edited=body.manually_edited,
            updated_at=now,
        )
        rec = self._catalog_item_to_record(item)
        self._upsert_in_memory_collection_record(site_id, col, rec)
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"sites/{site_id}/collections/{col}/{item.item_id}",
                rec,
            )
        await self._sync_catalog_item_into_blueprint(site_id, item)
        return item

    async def update_catalog_item(
        self, site_id: str, item_id: str, body: UpsertCatalogItemRequest
    ) -> CatalogItem:
        """Update an existing individual CatalogItem and mark it manually edited by default."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        if site_id not in self.registry.specs and site_id not in self.registry.blueprints:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        col = body.collection_name or self._resolve_default_catalog_collection(site_id)
        existing_list = await self.list_catalog_items(site_id, collection_name=col)
        if not any(it.item_id == item_id for it in existing_list.items):
            raise ResourceNotFoundError(
                f"Catalog item '{item_id}' not found in site '{site_id}' collection '{col}'."
            )

        now = datetime.now(UTC)
        item = CatalogItem(
            item_id=item_id,
            collection_name=col,
            title=body.title,
            summary=body.summary,
            description=body.description,
            url=body.url,
            tags=list(body.tags),
            media_asset_ids=list(body.media_asset_ids),
            attributes=dict(body.attributes),
            manually_edited=body.manually_edited,
            updated_at=now,
        )
        rec = self._catalog_item_to_record(item)
        self._upsert_in_memory_collection_record(site_id, col, rec)
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"sites/{site_id}/collections/{col}/{item_id}",
                rec,
            )
        await self._sync_catalog_item_into_blueprint(site_id, item)
        return item

    async def delete_catalog_item(
        self,
        site_id: str,
        item_id: str,
        *,
        collection_name: str | None = None,
    ) -> DeleteResourceResponse:
        """Delete an individual CatalogItem from Firestore, registry, and blueprint."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        if site_id not in self.registry.specs and site_id not in self.registry.blueprints:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        col = collection_name or self._resolve_default_catalog_collection(site_id)
        existing_list = await self.list_catalog_items(site_id, collection_name=col)
        if not any(it.item_id == item_id for it in existing_list.items):
            raise ResourceNotFoundError(
                f"Catalog item '{item_id}' not found in site '{site_id}' collection '{col}'."
            )

        site_cols = self.registry.collections.setdefault(site_id, {})
        site_cols[col] = [
            r
            for r in site_cols.get(col, [])
            if str(r.get("item_id") or r.get("id") or "") != item_id
        ]
        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(
                f"sites/{site_id}/collections/{col}/{item_id}"
            )
        bp = self.registry.blueprints.get(site_id)
        if bp is not None:
            updated_bp = bp.model_copy(
                update={
                    "catalog_items": [it for it in bp.catalog_items if it.item_id != item_id],
                    "updated_at": datetime.now(UTC),
                }
            )
            await self.save_blueprint(updated_bp)

        return DeleteResourceResponse(
            deleted=True,
            resource_id=item_id,
            resource_type="catalog_item",
            message=f"Catalog item '{item_id}' deleted.",
        )

    async def batch_generate_catalog_items(
        self, site_id: str, body: CatalogBatchGenerateRequest
    ) -> CatalogBatchGenerateResponse:
        """Run AI batch generation for selected columns across catalog items."""
        listing = await self.list_catalog_items(site_id, collection_name=body.collection_name)
        spec = self.registry.specs.get(site_id)
        bp = self.registry.blueprints.get(site_id)
        media_assets = (
            list(spec.media_catalogue)
            if spec is not None
            else (self._extract_media_catalogue(bp) if bp is not None else [])
        )
        media_by_id = {a.asset_id: a for a in media_assets}
        creation_conn_id = (
            (bp.creation_connection_id if bp else None)
            or (spec.creation_connection_id if spec else None)
        )
        decision_conn_id = (
            (bp.decision_connection_id if bp else None)
            or (spec.decision_connection_id if spec else None)
        )

        resp = await self.harness.run_catalog_batch_worker(
            site_id=site_id,
            collection_name=listing.collection_name,
            items=listing.items,
            media_assets_by_id=media_by_id,
            body=body,
            creation_connection_id=creation_conn_id,
            decision_connection_id=decision_conn_id,
        )

        for updated_item in resp.updated_items:
            rec = self._catalog_item_to_record(updated_item)
            self._upsert_in_memory_collection_record(site_id, listing.collection_name, rec)
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{site_id}/collections/{listing.collection_name}/{updated_item.item_id}",
                    rec,
                )
            await self._sync_catalog_item_into_blueprint(site_id, updated_item)

        return resp

    async def batch_generate_plan_catalog_items(
        self, blueprint_id: str, body: CatalogBatchGenerateRequest
    ) -> CatalogBatchGenerateResponse:
        """Run AI batch column generation targeting a persisted SiteBlueprint in Revisar Planes."""
        bp = await self.get_plan(blueprint_id)
        self.registry.blueprints[bp.site_id] = bp
        if bp.collections:
            self.registry.ensure_site_collections(
                bp.site_id, [c.collection_name for c in bp.collections]
            )
        for item in bp.catalog_items:
            self._upsert_in_memory_collection_record(
                bp.site_id,
                item.collection_name,
                self._catalog_item_to_record(item),
            )
        return await self.batch_generate_catalog_items(bp.site_id, body)

    async def get_site_sources(self, site_id: str) -> SiteSourcesResponse:
        """Return unified global ContextSources for a planned or published site."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        spec = self.registry.specs.get(site_id)
        bp = self.registry.blueprints.get(site_id)
        if spec is None and bp is None:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        if bp is not None:
            sources = unify_blueprint_sources(bp)
        else:
            sources = list(spec.sources) if spec is not None else []
        return SiteSourcesResponse(site_id=site_id, sources=sources, total=len(sources))

    async def update_site_sources(
        self, site_id: str, body: UpdateSiteSourcesRequest
    ) -> SiteSourcesResponse:
        """Replace unified global ContextSources on blueprint, published SiteSpec, and RAG indexes."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        spec = self.registry.specs.get(site_id)
        bp = self.registry.blueprints.get(site_id)
        if spec is None and bp is None:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        seen: dict[str, ContextSource] = {}
        for src in body.sources:
            seen[src.source_id] = src
        unified = list(seen.values())
        source_ids = [s.source_id for s in unified]

        if bp is not None:
            updated_rag = [
                r.model_copy(update={"source_ids": source_ids}) for r in bp.rag_indexes
            ]
            updated_bp = bp.model_copy(
                update={
                    "sources": unified,
                    "rag_indexes": updated_rag,
                    "updated_at": datetime.now(UTC),
                }
            )
            await self.save_blueprint(updated_bp)

        if spec is not None:
            updated_spec_rag = [
                r.model_copy(update={"source_ids": source_ids}) for r in spec.rag_indexes
            ]
            updated_spec = spec.model_copy(
                update={"sources": unified, "rag_indexes": updated_spec_rag}
            )
            self.registry.specs[site_id] = updated_spec
            if self.firestore.is_remote_enabled():
                await self._persist_site_state(site_id)
                await self.firestore.upsert_document(
                    f"sites/{site_id}/specs/{updated_spec.spec_id}",
                    updated_spec.model_dump(mode="json"),
                )

        return SiteSourcesResponse(site_id=site_id, sources=unified, total=len(unified))

    async def query_collection(
        self,
        site_id: str,
        name: str,
        *,
        tag: str | None = None,
        filters: dict[str, str] | None = None,
        limit: int = 20,
    ) -> CollectionQueryResponse:
        """Query structured Firestore collection entries at zero AI token cost."""
        site_cols = self.registry.collections.get(site_id)
        if self.firestore.is_remote_enabled():
            if site_cols is None or name not in site_cols:
                await self._hydrate_site_from_firestore(site_id)
                site_cols = self.registry.collections.get(site_id)

            if not (site_cols and site_cols.get(name)):
                docs = await self.firestore.list_documents(f"sites/{site_id}/collections/{name}")
                if docs:
                    self.registry.collections.setdefault(site_id, {})[name] = docs
                elif site_cols is None or name not in site_cols:
                    schema_doc = await self.firestore.get_document(
                        f"sites/{site_id}/collection_schemas/{name}"
                    )
                    spec = self.registry.specs.get(site_id)
                    bp = self.registry.blueprints.get(site_id)
                    declared_in_spec = bool(
                        spec and any(c.collection_name == name for c in spec.collections)
                    )
                    declared_in_bp = bool(
                        bp and any(c.collection_name == name for c in bp.collections)
                    )
                    if schema_doc is not None or declared_in_spec or declared_in_bp:
                        self.registry.collections.setdefault(site_id, {})[name] = []
                site_cols = self.registry.collections.get(site_id)

        if site_cols is None or name not in site_cols:
            raise ResourceNotFoundError(f"Collection '{name}' not found for site '{site_id}'.")

        items = list(site_cols[name])
        if tag:
            tag_lower = tag.lower()
            items = [
                item
                for item in items
                if tag_lower in [str(t).lower() for t in item.get("tags", [])]
            ]
        if filters:
            items = [
                rec
                for rec in items
                if all(str(rec.get(k, "")).lower() == v.lower() for k, v in filters.items())
            ]
        sliced = items[:limit]
        catalog_items = [self._record_to_catalog_item(rec, name) for rec in sliced]
        return CollectionQueryResponse(
            site_id=site_id,
            collection_name=name,
            items=sliced,
            catalog_items=catalog_items,
            total=len(items),
            tokens_consumed=0,
        )

    async def query_site_rag(
        self,
        site_id: str,
        query: str,
        top_k: int = 4,
        *,
        connection_id: str | None = None,
    ) -> list[str]:
        """Execute vector similarity search (find_nearest) over site RAG chunks."""
        if site_id not in self.registry.blueprints and site_id not in self.registry.specs:
            hydrated = await self._hydrate_site_from_firestore(site_id)
            if not hydrated:
                raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        bounded_k = max(1, min(top_k, 20))
        chunks = self.registry.rag_chunks.get(site_id)
        if not chunks and self.firestore.is_remote_enabled():
            chunks = await self.firestore.list_documents(f"sites/{site_id}/rag_chunks")
            if chunks:
                self.registry.rag_chunks[site_id] = chunks

        if not chunks:
            return []

        spec = self.registry.specs.get(site_id)
        bp = self.registry.blueprints.get(site_id)
        effective_conn_id = (
            connection_id
            or (spec.web_connection_id if spec else None)
            or (bp.web_connection_id if bp else None)
        )
        emb_resp = await self.gateway.generate_embeddings(
            EmbeddingRequest(
                site_id=site_id,
                plane=InferencePlane.CONTROL_PLANE,
                connection_id=effective_conn_id,
                texts=[query],
            )
        )
        query_vector = emb_resp.vectors[0]

        scored: list[tuple[float, dict[str, Any]]] = []
        for chunk in chunks:
            raw_vec = chunk.get("embedding") or []
            vec = [float(x) for x in raw_vec]
            scored.append((_cosine_similarity(query_vector, vec), chunk))

        scored.sort(key=lambda pair: pair[0], reverse=True)
        return [str(chunk.get("text", "")) for _, chunk in scored[:bounded_k]]

    async def _populate_extracted_collections(
        self,
        site_id: str,
        collection_names: list[str],
        source: ContextSource,
        extracted: ExtractedSourceResult,
    ) -> tuple[int, int]:
        """Upsert live extracted records into Firestore while strictly preserving manually_edited items."""
        if not extracted.from_live_source or not extracted.structured_items or not collection_names:
            return 0, 0

        explicit_col = source.metadata.get("collection_name")
        if explicit_col and explicit_col in collection_names:
            target_col = explicit_col
        elif source.source_type == SourceType.GITHUB_REPO and "projects" in collection_names:
            target_col = "projects"
        elif source.source_type == SourceType.MARKDOWN_URL and "news" in collection_names:
            target_col = "news"
        else:
            target_col = collection_names[0]

        site_cols = self.registry.collections.setdefault(site_id, {})
        existing_items = site_cols.setdefault(target_col, [])
        by_key: dict[str, dict[str, Any]] = {}
        for item in existing_items:
            key = str(item.get("item_id") or item.get("id") or item.get("title") or "")
            if key:
                by_key[key] = item

        updated_count = 0
        preserved_manual = 0
        for idx, new_item in enumerate(extracted.structured_items):
            item_id = str(
                new_item.get("item_id") or new_item.get("id") or f"{source.source_id}-{idx}"
            )
            existing = by_key.get(item_id)
            if existing is not None and bool(existing.get("manually_edited")):
                preserved_manual += 1
                continue
            by_key[item_id] = {**new_item, "id": item_id, "item_id": item_id}
            updated_count += 1
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{site_id}/collections/{target_col}/{item_id}",
                    by_key[item_id],
                )

        site_cols[target_col] = list(by_key.values())
        return updated_count, preserved_manual

    async def sync_site(
        self,
        site_id: str,
        body: SyncSiteRequest,
        *,
        notify_telegram: bool = True,
    ) -> SyncSiteResponse:
        """Detect ETag/SHA-256 deltas on global site sources and propagate cascading updates."""
        if site_id not in self.registry.blueprints and site_id not in self.registry.specs:
            hydrated = await self._hydrate_site_from_firestore(site_id)
            if not hydrated:
                raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        bp = self.registry.blueprints.get(site_id)
        spec = self.registry.specs.get(site_id)
        collection_names = (
            [c.collection_name for c in bp.collections]
            if bp
            else ([c.collection_name for c in spec.collections] if spec else [])
        )
        sources = (
            unify_blueprint_sources(bp)
            if bp is not None
            else (list(spec.sources) if spec is not None else [])
        )
        if body.source_ids:
            target_sources = [s for s in sources if s.source_id in body.source_ids]
        else:
            target_sources = [s for s in sources if s.sync_enabled]

        existing_chunks = self.registry.rag_chunks.get(site_id)
        if existing_chunks is None and self.firestore.is_remote_enabled():
            existing_chunks = await self.firestore.list_documents(f"sites/{site_id}/rag_chunks")
            if existing_chunks:
                self.registry.rag_chunks[site_id] = existing_chunks
        existing_chunks = list(existing_chunks or [])

        fingerprints = self.registry.source_fingerprints.setdefault(site_id, {})
        last_mods = self.registry.source_last_modified.setdefault(site_id, {})
        spec_sigs = self.registry.source_spec_signatures.setdefault(site_id, {})

        changed_chunks: list[dict[str, Any]] = []
        replaced_source_ids: set[str] = set()
        retained_chunk_ids_by_source: dict[str, set[str]] = {}
        updated = 0
        skipped = 0
        catalog_items_updated = 0
        catalog_items_preserved_manual = 0
        updated_source_summaries: list[str] = []

        for src in target_sources:
            prev_fp = fingerprints.get(src.source_id, "")
            prev_etag, prev_sha = _parse_fingerprint(prev_fp)
            cur_spec_sig = _source_spec_signature(src)
            admin_mutated = (
                src.source_id in spec_sigs and spec_sigs[src.source_id] != cur_spec_sig
            )

            extracted = await self.ingestion_service.extract_source(
                src,
                stored_etag=None if admin_mutated else (prev_etag or None),
                stored_last_modified=last_mods.get(src.source_id),
                force=body.force,
            )

            # Stage 1: HTTP 304 Not Modified -> 0 embeddings, 0 DB writes
            if extracted.not_modified and not body.force:
                if extracted.etag:
                    fingerprints[src.source_id] = f"{extracted.etag}:{prev_sha}"
                if extracted.last_modified:
                    last_mods[src.source_id] = extracted.last_modified
                spec_sigs[src.source_id] = cur_spec_sig
                skipped += 1
                continue

            # Stage 2: Per-chunk SHA-256 comparison after dynamic noise removal
            existing_for_source = {
                str(c.get("chunk_id")): c
                for c in existing_chunks
                if c.get("source_id") == src.source_id
            }

            delta_chunks: list[dict[str, Any]] = []
            for chunk in extracted.chunks:
                prev_chunk = existing_for_source.get(chunk.chunk_id)
                prev_chunk_sha = str(prev_chunk.get("content_sha256", "")) if prev_chunk else ""
                if body.force or prev_chunk is None or prev_chunk_sha != chunk.content_sha256:
                    delta_chunks.append(
                        {
                            "chunk_id": chunk.chunk_id,
                            "site_id": site_id,
                            "source_id": src.source_id,
                            "section_title": chunk.section_title,
                            "text": chunk.text,
                            "content_sha256": chunk.content_sha256,
                        }
                    )

            new_etag = extracted.etag if extracted.etag is not None else prev_etag
            if not body.force and not delta_chunks and (
                not existing_for_source
                and prev_sha == extracted.content_sha256
                or bool(existing_for_source)
                and {c.chunk_id for c in extracted.chunks} == set(existing_for_source.keys())
            ):
                # Dynamic noise / timestamp only changed on remote page -> skip re-indexing
                fingerprints[src.source_id] = f"{new_etag}:{extracted.content_sha256}"
                if extracted.last_modified:
                    last_mods[src.source_id] = extracted.last_modified
                spec_sigs[src.source_id] = cur_spec_sig
                skipped += 1
                continue

            updated += 1
            fingerprints[src.source_id] = f"{new_etag}:{extracted.content_sha256}"
            if extracted.last_modified:
                last_mods[src.source_id] = extracted.last_modified
            spec_sigs[src.source_id] = cur_spec_sig
            replaced_source_ids.add(src.source_id)
            retained_chunk_ids_by_source[src.source_id] = {c.chunk_id for c in extracted.chunks}
            changed_chunks.extend(delta_chunks)
            if extracted.cleaned_markdown.strip():
                updated_source_summaries.append(
                    f"[{src.source_id}] {extracted.cleaned_markdown[:800]}"
                )

            col_upd, col_pres = await self._populate_extracted_collections(
                site_id, collection_names, src, extracted
            )
            catalog_items_updated += col_upd
            catalog_items_preserved_manual += col_pres

        # Also count any manually edited catalog items in memory when delta occurred
        if updated > 0 and catalog_items_preserved_manual == 0:
            for col_recs in self.registry.collections.get(site_id, {}).values():
                catalog_items_preserved_manual += sum(
                    1 for rec in col_recs if bool(rec.get("manually_edited"))
                )

        embeddings_recomputed = 0
        if changed_chunks:
            web_conn_id = (
                (bp.web_connection_id if bp else None)
                or (spec.web_connection_id if spec else None)
            )
            new_indexed = await self._index_site_rag_chunks(
                site_id,
                changed_chunks,
                connection_id=web_conn_id,
            )
            embeddings_recomputed = len(new_indexed)
            by_id: dict[str, dict[str, Any]] = {}
            for chunk in existing_chunks:
                cid = str(chunk.get("chunk_id"))
                sid = str(chunk.get("source_id", ""))
                if sid in replaced_source_ids and cid not in retained_chunk_ids_by_source.get(
                    sid, set()
                ):
                    continue
                by_id[cid] = chunk
            for item in new_indexed:
                by_id[str(item["chunk_id"])] = item
            self.registry.rag_chunks[site_id] = list(by_id.values())
        elif replaced_source_ids:
            # Prune removed chunks without recomputing unchanged embeddings
            self.registry.rag_chunks[site_id] = [
                c
                for c in existing_chunks
                if str(c.get("source_id", "")) not in replaced_source_ids
                or str(c.get("chunk_id"))
                in retained_chunk_ids_by_source.get(str(c.get("source_id", "")), set())
            ]

        # Stage 3 (Cascading Sync): Dynamically refresh published SiteSpec only when sources changed
        spec_refreshed = False
        new_spec_version: int | None = None
        if updated > 0 and spec is not None:
            refreshed_sources = []
            for src in sources:
                etag_val, sha_val = _parse_fingerprint(fingerprints.get(src.source_id, ""))
                refreshed_sources.append(
                    src.model_copy(
                        update={
                            "etag": etag_val or src.etag,
                            "content_sha256": sha_val or src.content_sha256,
                        }
                    )
                )

            new_i18n = {
                loc: dict(entries) for loc, entries in spec.i18n_dictionary.items()
            }
            if updated_source_summaries:
                refresh_prompt = (
                    "Refresh ONLY the dynamic hero_subtitle and meta_description in ES and EN "
                    "to reflect the newly synced content below. Return ONLY valid JSON:\n"
                    '{"es": {"hero_subtitle": "...", "meta_description": "..."}, '
                    '"en": {"hero_subtitle": "...", "meta_description": "..."}}\n\n'
                    f"Updated sources:\n"
                    f"{ControlPlaneStructuredHarness.wrap_untrusted_source('sync_delta', chr(10).join(updated_source_summaries)[:3000])}"
                )
                refreshed_copy = await self._try_creation_llm_json(
                    site_id=site_id,
                    widget_id="sync-refresh-copy",
                    system_instruction="Update concise ES/EN website summary copy from synced source changes. Output strict JSON only.",
                    prompt=refresh_prompt,
                    max_output_tokens=800,
                    connection_id=spec.creation_connection_id,
                )
                if isinstance(refreshed_copy, dict):
                    for loc_key in ("es", "en"):
                        loc_patch = refreshed_copy.get(loc_key)
                        if isinstance(loc_patch, dict):
                            loc_dict = new_i18n.setdefault(loc_key, {})
                            for field_key in ("hero_subtitle", "meta_description"):
                                val = loc_patch.get(field_key)
                                if isinstance(val, str) and val.strip():
                                    loc_dict[field_key] = sanitize_public_copy(val)[:300]

            next_ver = spec.version + 1
            refreshed_spec = self._with_computed_live_urls(
                spec.model_copy(
                    update={
                        "spec_id": f"spec-{site_id}-v{next_ver}",
                        "version": next_ver,
                        "sources": refreshed_sources,
                        "i18n_dictionary": new_i18n,
                        "published_at": datetime.now(UTC),
                    }
                )
            )
            self.registry.specs[site_id] = refreshed_spec
            if bp is not None:
                updated_bp = bp.model_copy(
                    update={"sources": refreshed_sources, "updated_at": datetime.now(UTC)}
                )
                self.registry.blueprints[site_id] = updated_bp
                self.registry.plans[updated_bp.blueprint_id] = updated_bp
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{site_id}/specs/{refreshed_spec.spec_id}",
                    refreshed_spec.model_dump(mode="json"),
                )
            spec_refreshed = True
            new_spec_version = next_ver

        synced_at = self.registry.record_sync(site_id)
        if self.firestore.is_remote_enabled():
            await self._persist_site_state(site_id)

        sync_result = SyncSiteResponse(
            site_id=site_id,
            checked_sources=len(target_sources),
            updated_sources=updated,
            skipped_unchanged=skipped,
            embeddings_recomputed=embeddings_recomputed,
            catalog_items_updated=catalog_items_updated,
            catalog_items_preserved_manual=catalog_items_preserved_manual,
            spec_refreshed=spec_refreshed,
            new_spec_version=new_spec_version,
            synced_at=synced_at,
        )
        if notify_telegram and (updated > 0 or body.force):
            await self.telegram.notify_site_synced(sync_result)
        return sync_result

    def _build_static_site_files(
        self,
        spec: SiteSpec,
        collections_data: dict[str, list[dict[str, Any]]],
    ) -> dict[str, tuple[bytes, str]]:
        """Render portable HTML/CSS/JSON static assets for ZIP export & Cloudflare Pages."""
        tokens = spec.design_tokens
        refero_css = (
            ":root {\n"
            f"  --refero-primary: {tokens.primary_color};\n"
            f"  --refero-accent: {tokens.accent_color};\n"
            f"  --refero-bg: {tokens.background_color};\n"
            f"  --refero-surface: {tokens.surface_color};\n"
            f"  --refero-radius: {tokens.border_radius_px}px;\n"
            f"  --refero-font-heading: '{tokens.font_heading}', system-ui, sans-serif;\n"
            f"  --refero-font-body: '{tokens.font_body}', system-ui, sans-serif;\n"
            "}\n"
            "body { margin: 0; padding: 2rem; background: var(--refero-bg); color: #f8fafc; font-family: var(--refero-font-body); line-height: 1.6; }\n"
            "main { max-width: 1080px; margin: 0 auto; }\n"
            ".grid { display: grid; gap: 1rem; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); }\n"
            ".refero-card { background: var(--refero-surface); border-radius: var(--refero-radius); padding: 1.25rem; border: 1px solid rgba(148,163,184,0.2); }\n"
            ".refero-tag { display: inline-block; padding: 0.15rem 0.5rem; margin-right: 0.35rem; font-size: 0.75rem; border-radius: 999px; background: rgba(37,99,235,0.18); color: var(--refero-accent); }\n"
            "img, video { max-width: 100%; border-radius: var(--refero-radius); margin-top: 0.5rem; }\n"
        )

        def _render_locale_html(locale_str: str) -> str:
            page = spec.pages[0] if spec.pages else None
            page_title = (
                page.title_i18n.get(locale_str) or spec.subdomain
                if page
                else spec.subdomain
            )
            page_desc = (
                page.meta_description_i18n.get(locale_str) or ""
                if page
                else ""
            )
            sec_blocks: list[str] = []
            if page:
                for sec in sorted(page.sections, key=lambda s: s.order):
                    sec_title = html.escape(sec.title_i18n.get(locale_str) or sec.section_id)
                    comp_html: list[str] = []
                    for comp in sec.components:
                        c_title = html.escape(
                            str(comp.props.get(f"title_{locale_str}") or comp.component_kind)
                        )
                        extra_items = ""
                        if comp.collection_name and comp.collection_name in collections_data:
                            cards: list[str] = []
                            for item in collections_data[comp.collection_name][:12]:
                                i_title = html.escape(
                                    str(item.get("title") or item.get("name") or item.get("id") or "")
                                )
                                i_desc = html.escape(
                                    str(item.get("summary") or item.get("description") or "")
                                )
                                raw_tags = item.get("tags") or []
                                tags_html = "".join(
                                    f'<span class="refero-tag">{html.escape(str(tag))}</span>'
                                    for tag in raw_tags[:5]
                                )
                                cards.append(
                                    f'<div class="refero-card"><h4>{i_title}</h4>'
                                    f"<p>{i_desc}</p>{tags_html}</div>"
                                )
                            if cards:
                                extra_items = f'<div class="grid">{"".join(cards)}</div>'
                        elif comp.component_kind == "MediaGalleryIsland" and spec.media_catalogue:
                            media_cards: list[str] = []
                            for asset in spec.media_catalogue[:12]:
                                alt = html.escape(
                                    asset.alt_text_es if locale_str == "es" else asset.alt_text_en
                                )
                                safe_url = html.escape(asset.cdn_url, quote=True)
                                if asset.mime_type.startswith("video/"):
                                    media_tag = f'<video controls src="{safe_url}"></video>'
                                else:
                                    media_tag = f'<img src="{safe_url}" alt="{alt}" loading="lazy" />'
                                media_cards.append(f'<div class="refero-card">{media_tag}</div>')
                            extra_items = f'<div class="grid">{"".join(media_cards)}</div>'
                        elif (
                            comp.sandbox_iframe
                            and comp.sandbox_iframe.enabled
                            and comp.sandbox_iframe.html_content
                        ):
                            safe_srcdoc = html.escape(comp.sandbox_iframe.html_content, quote=True)
                            extra_items = (
                                '<iframe sandbox="allow-scripts" '
                                f'srcdoc="{safe_srcdoc}" '
                                'style="width:100%;min-height:240px;border:0;border-radius:var(--refero-radius)"></iframe>'
                            )
                        comp_html.append(
                            f'<article class="refero-card"><h3>{c_title}</h3>'
                            f"<p>Engine: <code>{html.escape(comp.engine_type.value)}</code></p>"
                            f"{extra_items}</article>"
                        )
                    sec_blocks.append(
                        f"<section><h2>{sec_title}</h2>"
                        f'<div class="grid">{"".join(comp_html)}</div></section>'
                    )
            return (
                "<!doctype html>\n"
                f'<html lang="{html.escape(locale_str)}" data-theme="{html.escape(tokens.theme.value)}">\n'
                "<head>\n"
                '  <meta charset="utf-8" />\n'
                '  <meta name="viewport" content="width=device-width, initial-scale=1" />\n'
                f"  <title>{html.escape(page_title)}</title>\n"
                f'  <meta name="description" content="{html.escape(page_desc)}" />\n'
                '  <link rel="stylesheet" href="/styles/refero-theme.css" />\n'
                "</head>\n"
                "<body>\n"
                f"  <main><h1>{html.escape(page_title)}</h1>{''.join(sec_blocks)}</main>\n"
                "</body>\n"
                "</html>\n"
            )

        files: dict[str, tuple[bytes, str]] = {
            "styles/refero-theme.css": (refero_css.encode("utf-8"), "text/css; charset=utf-8"),
            "data/site-spec.json": (
                spec.model_dump_json(indent=2).encode("utf-8"),
                "application/json",
            ),
        }
        for col_name, items in collections_data.items():
            files[f"data/collections/{col_name}.json"] = (
                json.dumps(items, indent=2, ensure_ascii=False).encode("utf-8"),
                "application/json",
            )
        default_loc = spec.default_locale.value
        files["index.html"] = (
            _render_locale_html(default_loc).encode("utf-8"),
            "text/html; charset=utf-8",
        )
        for loc in spec.supported_locales:
            files[f"{loc.value}/index.html"] = (
                _render_locale_html(loc.value).encode("utf-8"),
                "text/html; charset=utf-8",
            )
        return files

    async def export_site_zip(self, site_id: str) -> bytes:
        """Package a published SiteSpec, collections, and Styles Refero assets as a portable .zip."""
        spec = await self.get_published_spec(site_id)
        collections_data: dict[str, list[dict[str, Any]]] = {}
        for col in spec.collections:
            try:
                res = await self.query_collection(site_id, col.collection_name, limit=100)
                collections_data[col.collection_name] = res.items
            except ResourceNotFoundError:
                collections_data[col.collection_name] = []

        tokens = spec.design_tokens
        static_files = self._build_static_site_files(spec, collections_data)

        pkg_json = json.dumps(
            {
                "name": f"site-{spec.subdomain}",
                "version": f"0.1.{spec.version}",
                "private": True,
                "scripts": {"dev": "astro dev", "build": "astro build"},
            },
            indent=2,
        )
        wrangler_toml = (
            f'name = "{spec.subdomain}"\n'
            'compatibility_date = "2026-01-01"\n'
            'pages_build_output_dir = "dist"\n'
        )
        readme_md = (
            f"# {spec.subdomain} (Exported Site Package)\n\n"
            f"- Site ID: `{spec.site_id}`\n"
            f"- Theme (*Styles Refero*): `{tokens.theme.value}`\n"
            f"- Locales: `{', '.join(loc.value for loc in spec.supported_locales)}`\n"
        )

        buf = io.BytesIO()
        fixed_dt = (2026, 11, 17, 0, 0, 0)
        with zipfile.ZipFile(buf, mode="w", compression=zipfile.ZIP_DEFLATED) as zf:

            def _add(path: str, content: bytes) -> None:
                info = zipfile.ZipInfo(path, date_time=fixed_dt)
                zf.writestr(info, content)

            _add("README.md", readme_md.encode("utf-8"))
            _add("package.json", pkg_json.encode("utf-8"))
            _add("wrangler.toml", wrangler_toml.encode("utf-8"))
            for path, (raw_bytes, _ctype) in static_files.items():
                _add(path, raw_bytes)

        return buf.getvalue()


class RAGService:
    """Facade exposing site-scoped RAG vector indexing and retrieval."""

    def __init__(self, site_service: SiteService) -> None:
        self._site_service = site_service

    async def query(
        self,
        site_id: str,
        query: str,
        top_k: int = 4,
        *,
        connection_id: str | None = None,
    ) -> list[str]:
        """Run similarity search over indexed site context chunks."""
        return await self._site_service.query_site_rag(
            site_id,
            query,
            top_k=top_k,
            connection_id=connection_id,
        )


class SyncService:
    """Facade exposing ETag + SHA-256 delta synchronization for site sources."""

    def __init__(self, site_service: SiteService) -> None:
        self._site_service = site_service

    async def sync_site(
        self,
        site_id: str,
        body: SyncSiteRequest,
        *,
        notify_telegram: bool = True,
    ) -> SyncSiteResponse:
        """Synchronize sources and update Firestore/RAG chunks only on delta."""
        return await self._site_service.sync_site(site_id, body, notify_telegram=notify_telegram)
