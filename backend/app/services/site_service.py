"""Shared Firestore persistence, SiteService, RAGService, and SyncService."""

from __future__ import annotations

import asyncio
import contextlib
import hashlib
import html
import io
import json
import logging
import math
import os
import re
import time
import uuid
import zipfile
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from typing import TYPE_CHECKING, Any, NoReturn

import httpx
from pydantic import ValidationError

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError, ResourceNotFoundError
from app.core.retry import execute_with_retry
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    ApplyConfigNoAiRequest,
    ApplyConfigNoAiResponse,
    ApproveSiteEditProposalResponse,
    BuildSiteRequest,
    BuildSiteResponse,
    CatalogBatchFieldDiff,
    CatalogBatchGenerateRequest,
    CatalogBatchGenerateResponse,
    CatalogItemsListResponse,
    CollectionQueryResponse,
    CreateSiteEditProposalRequest,
    DeleteResourceResponse,
    DispatchSyncResponse,
    DuplicatePlanRequest,
    ListPlansResponse,
    ListRunsResponse,
    ListSiteEditProposalsResponse,
    ListSitesResponse,
    ListSiteVersionsResponse,
    MediaReplaceSignedUrlRequest,
    PlanSummary,
    RejectSiteEditProposalResponse,
    ResolveSiteResponse,
    RestoreVersionResponse,
    SignedUrlRequest,
    SignedUrlResponse,
    SiteEditProposal,
    SiteEditProposalBlockDiff,
    SiteSourcesResponse,
    SiteStateUpdateResponse,
    SiteSummary,
    SourceSyncDetail,
    SyncSiteRequest,
    SyncSiteResponse,
    UpdateSiteContentRequest,
    UpdateSiteContentResponse,
    UpdateSiteSourcesRequest,
    UpdateSiteStateRequest,
    UpsertCatalogItemRequest,
)
from app.schemas.blueprint import (
    CatalogItem,
    CatalogManualItem,
    CatalogSectionConfig,
    ContextSource,
    EvaluatorCriterionSpec,
    EvaluatorSectionConfig,
    HarnessBudgetLimits,
    HarnessRunRecord,
    RagSectionConfig,
    SectionBlueprint,
    SiteBlueprint,
    SpecialSectionSpec,
    SyncSourcesSectionConfig,
    WidgetBlueprint,
)
from app.schemas.common import (
    BlockPatchOp,
    CatalogGeneratableField,
    CatalogMode,
    ConnectionRole,
    DecisionProvider,
    DecisionQuestionType,
    DeploymentTarget,
    DesignTokens,
    EditProposalStatus,
    GenerativeProvider,
    HarnessRunStatus,
    HarnessSkillId,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    ModelTier,
    PageBlockKind,
    PlannedSectionType,
    ReasoningEffort,
    SiteStatus,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
    SyncInterval,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    EmbeddingRequest,
    GenerativeSynthesisRequest,
    InferenceBinding,
    MultimodalAttachment,
    clamp_reasoning_effort,
    supported_efforts_for_model,
)
from app.schemas.site_spec import (
    ComponentSpec,
    CustomStyleTheme,
    ExportConfig,
    MediaAssetRef,
    PageBlockSpec,
    PageSectionSpec,
    PageSpec,
    SandboxIframeConfig,
    SiteSpec,
    SiteVersionSummary,
)
from app.services.design_tokens_service import (
    build_google_fonts_stylesheet_url,
    design_tokens_for_theme,
)
from app.services.gcp_auth import GcpMetadataTokenProvider
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.harness_skills import SkillRegistry
from app.services.html_sanitizer import sanitize_free_html, sanitize_scoped_css
from app.services.ingestion_service import ExtractedSourceResult, IngestionService
from app.services.media_service import (
    _SIGNED_DOWNLOAD_EXPIRES_SECONDS,
    _SIGNED_GET_EXPIRES_SECONDS,
    extract_clean_media_filename,
    infer_mime_type_from_path,
    is_strict_hex_asset_id,
    is_valid_media_asset_id,
    validate_upload_content_type,
)
from app.services.readiness import (
    check_connection_ready,
    check_decision_provider_ready,
    check_generative_provider_ready,
)
from app.services.telegram_service import TelegramNotifier

if TYPE_CHECKING:
    from app.services.media_service import MediaService
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )
    from app.services.style_service import StyleService

logger = logging.getLogger(__name__)

@dataclass(frozen=True)
class ResolvedMediaDownload:
    """Resolved media asset metadata + renewable GCS V4 Signed GET URL."""

    signed_url: str
    asset_id: str
    clean_filename: str
    mime_type: str
    is_download: bool
    size_bytes: int = 0


_ADMIN_PLANS_COLLECTION = "_admin_plans"
_ADMIN_RUNS_COLLECTION = "_admin_runs"
_ADMIN_PROPOSALS_COLLECTION = "_admin_edit_proposals"
_MAX_SITE_VERSION_SNAPSHOTS = 10
_EMBEDDING_BATCH_MAX_ITEMS = 50
_EMBEDDING_BATCH_MAX_CHARS = 40_000
_FIRESTORE_COMMIT_MAX_WRITES = 450
_FIRESTORE_COMMIT_MAX_BYTES = 6_000_000


def _iter_embedding_batches(
    texts: list[str],
    *,
    max_items: int = _EMBEDDING_BATCH_MAX_ITEMS,
    max_chars: int = _EMBEDDING_BATCH_MAX_CHARS,
) -> list[list[str]]:
    """Split texts into batches bounded by item count and total character budget."""
    batches: list[list[str]] = []
    current: list[str] = []
    current_chars = 0
    for text in texts:
        text_len = len(text)
        if current and (len(current) >= max_items or current_chars + text_len > max_chars):
            batches.append(current)
            current = []
            current_chars = 0
        current.append(text)
        current_chars += text_len
    if current:
        batches.append(current)
    return batches


def _safe_firestore_segment(value: str, fallback: str) -> str:
    cleaned = value.strip().replace("/", "_")
    return cleaned or fallback


def firestore_collection_items_path(site_id: str, collection_name: str) -> str:
    """Return a valid 5-segment (odd) Firestore collection path for catalog items."""
    safe_site = _safe_firestore_segment(site_id, "site")
    safe_col = _safe_firestore_segment(collection_name, "catalog")
    return f"sites/{safe_site}/collections/{safe_col}/items"


def firestore_collection_item_doc_path(
    site_id: str, collection_name: str, item_id: str
) -> str:
    """Return a valid 6-segment (even) Firestore document path for a catalog item."""
    safe_item = _safe_firestore_segment(item_id, "item")
    return f"{firestore_collection_items_path(site_id, collection_name)}/{safe_item}"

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
    StyleTheme.OBSIDIAN: ("#635BFF", "#10B981", "#101319", "#171B23"),
    StyleTheme.EDITORIAL: ("#9F1239", "#D97706", "#FAF7F2", "#FFFFFF"),
    StyleTheme.SWISS: ("#DC2626", "#111827", "#F5F5F4", "#FFFFFF"),
    StyleTheme.NORDIC: ("#0284C7", "#14B8A6", "#F1F5F9", "#FFFFFF"),
    StyleTheme.SHOWCASE: ("#111111", "#2563EB", "#FFFFFF", "#F5F5F5"),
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
    versions: dict[str, dict[int, SiteSpec]] = field(default_factory=dict)
    version_summaries: dict[str, dict[int, SiteVersionSummary]] = field(default_factory=dict)
    runs: dict[str, HarnessRunRecord] = field(default_factory=dict)
    media_assets: dict[str, dict[str, MediaAssetRef]] = field(default_factory=dict)
    edit_proposals: dict[str, SiteEditProposal] = field(default_factory=dict)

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


@dataclass(frozen=True)
class FirestoreVector:
    """Wrapper representing a native Firestore vector field for REST v1 encoding."""

    values: list[float]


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
    if isinstance(value, FirestoreVector):
        return {
            "mapValue": {
                "fields": {
                    "__type__": {"stringValue": "__vector__"},
                    "value": {
                        "arrayValue": {
                            "values": [{"doubleValue": float(v)} for v in value.values]
                        }
                    },
                }
            }
        }
    if isinstance(value, datetime):
        dt_utc = (
            value.astimezone(UTC) if value.tzinfo is not None else value.replace(tzinfo=UTC)
        )
        return {"timestampValue": dt_utc.isoformat().replace("+00:00", "Z")}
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
        fields = raw["mapValue"].get("fields", {})
        type_marker = fields.get("__type__") if isinstance(fields, dict) else None
        if (
            isinstance(type_marker, dict)
            and type_marker.get("stringValue") == "__vector__"
            and isinstance(fields.get("value"), dict)
        ):
            raw_vals = fields["value"].get("arrayValue", {}).get("values", [])
            return [float(from_firestore_value(v)) for v in raw_vals]
        return from_firestore_fields(fields)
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
        self._shared_http_client: httpx.AsyncClient | None = None
        self._token_provider = token_provider or GcpMetadataTokenProvider(
            settings, http_client=http_client
        )

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client
        self._token_provider.set_shared_http_client(client)

    def _emulator_host(self) -> str | None:
        return self._settings.firestore_emulator_host or os.environ.get("FIRESTORE_EMULATOR_HOST")

    def is_remote_enabled(self) -> bool:
        """Return True when Firestore emulator, Metadata Server auth, or HTTP client is set."""
        return bool(
            self._emulator_host()
            or self._http_client is not None
            or self._token_provider.is_enabled()
        )

    def is_production_gcp(self) -> bool:
        """Return True when targeting managed GCP Firestore rather than a local emulator."""
        return self.is_remote_enabled() and not bool((self._emulator_host() or "").strip())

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

    def document_resource_name(self, doc_path: str) -> str:
        """Build full Firestore document resource name for atomic :commit writes."""
        project_id = self._settings.gcp_project_id
        database = self._settings.firestore_database or "(default)"
        return f"projects/{project_id}/databases/{database}/documents/{doc_path.lstrip('/')}"

    def build_update_write(
        self,
        doc_path: str,
        data: dict[str, Any],
        *,
        update_mask: list[str] | None = None,
    ) -> dict[str, Any]:
        """Construct a Firestore REST v1 Write.update object."""
        write: dict[str, Any] = {
            "update": {
                "name": self.document_resource_name(doc_path),
                "fields": to_firestore_fields(data),
            }
        }
        if update_mask:
            write["updateMask"] = {"fieldPaths": list(update_mask)}
        return write

    def build_delete_write(self, doc_path: str) -> dict[str, Any]:
        """Construct a Firestore REST v1 Write.delete object."""
        return {"delete": self.document_resource_name(doc_path)}

    async def _documents_base_url_and_headers(self) -> tuple[str, dict[str, str]]:
        base_url, headers = self._documents_base_url()
        if not self._emulator_host() and self._token_provider.is_enabled():
            token = await self._token_provider.get_access_token()
            headers = {**headers, "Authorization": f"Bearer {token}"}
        return base_url, headers

    @staticmethod
    def _response_excerpt(resp: Any) -> str | None:
        raw = getattr(resp, "text", None)
        if not isinstance(raw, str):
            return None
        collapsed = " ".join(raw.split())
        return collapsed[:300] if collapsed else None

    @staticmethod
    def _raise_persistence_error(
        operation: str,
        target: str,
        *,
        status_code: int | None = None,
        response_excerpt: str | None = None,
        exc: Exception | None = None,
    ) -> NoReturn:
        if status_code is not None:
            if response_excerpt:
                logger.warning(
                    "Firestore %s on '%s' returned status %s: %s",
                    operation,
                    target,
                    status_code,
                    response_excerpt,
                )
            else:
                logger.warning(
                    "Firestore %s on '%s' returned status %s",
                    operation,
                    target,
                    status_code,
                )
        else:
            logger.warning(
                "Firestore %s failed on '%s': %s",
                operation,
                target,
                exc,
            )
        raise DomainError(
            f"Firestore persistence unavailable during {operation}.",
            status_code=503,
            error_code="persistence_unavailable",
            details={"operation": operation},
        ) from exc

    async def _request(
        self,
        method: str,
        url: str,
        *,
        headers: dict[str, str],
        params: dict[str, Any] | list[tuple[str, Any]] | None = None,
        json_body: dict[str, Any] | None = None,
    ) -> httpx.Response:
        active_client = self._http_client or self._shared_http_client
        if active_client is not None:
            return await execute_with_retry(
                lambda: active_client.request(
                    method,
                    url,
                    headers=headers,
                    params=params,
                    json=json_body,
                )
            )
        async with httpx.AsyncClient(
            timeout=self._settings.request_timeout_seconds,
            trust_env=False,
        ) as client:
            return await execute_with_retry(
                lambda: client.request(
                    method,
                    url,
                    headers=headers,
                    params=params,
                    json=json_body,
                )
            )

    async def upsert_document(
        self,
        doc_path: str,
        data: dict[str, Any],
        *,
        update_mask: list[str] | None = None,
    ) -> bool:
        """Create or replace a Firestore document via REST v1 PATCH."""
        if not self.is_remote_enabled():
            return False
        payload = {"fields": to_firestore_fields(data)}
        params = (
            [("updateMask.fieldPaths", field_name) for field_name in update_mask]
            if update_mask
            else None
        )
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{doc_path.lstrip('/')}"
            resp = await self._request(
                "PATCH",
                url,
                headers=headers,
                params=params,
                json_body=payload,
            )
        except (httpx.HTTPError, DomainError) as exc:
            self._raise_persistence_error("upsert_document", doc_path, exc=exc)
        if resp.status_code >= 400:
            self._raise_persistence_error(
                "upsert_document",
                doc_path,
                status_code=resp.status_code,
                response_excerpt=self._response_excerpt(resp),
            )
        return True

    async def get_document(self, doc_path: str) -> dict[str, Any] | None:
        """Fetch a single Firestore document and decode its fields."""
        if not self.is_remote_enabled():
            return None
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{doc_path.lstrip('/')}"
            resp = await self._request("GET", url, headers=headers)
        except (httpx.HTTPError, DomainError) as exc:
            self._raise_persistence_error("get_document", doc_path, exc=exc)
        if resp.status_code == 404:
            return None
        if resp.status_code >= 400:
            self._raise_persistence_error(
                "get_document",
                doc_path,
                status_code=resp.status_code,
                response_excerpt=self._response_excerpt(resp),
            )
        try:
            payload = resp.json()
        except ValueError as exc:
            self._raise_persistence_error("get_document", doc_path, exc=exc)
        return from_firestore_fields(payload.get("fields", {}))

    async def list_documents(
        self, collection_path: str, page_size: int = 100
    ) -> list[dict[str, Any]]:
        """List all documents in a Firestore collection, following nextPageToken pagination."""
        if not self.is_remote_enabled():
            return []
        documents: list[dict[str, Any]] = []
        next_page_token: str | None = None
        seen_tokens: set[str] = set()
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{collection_path.lstrip('/')}"
            for _ in range(50):
                params: dict[str, Any] = {"pageSize": page_size}
                if next_page_token:
                    params["pageToken"] = next_page_token
                resp = await self._request("GET", url, headers=headers, params=params)
                if resp.status_code == 404:
                    return documents
                if resp.status_code >= 400:
                    self._raise_persistence_error(
                        "list_documents",
                        collection_path,
                        status_code=resp.status_code,
                        response_excerpt=self._response_excerpt(resp),
                    )
                try:
                    payload = resp.json()
                except ValueError as exc:
                    self._raise_persistence_error("list_documents", collection_path, exc=exc)
                for doc in payload.get("documents", []):
                    if isinstance(doc, dict):
                        documents.append(from_firestore_fields(doc.get("fields", {})))
                token = payload.get("nextPageToken")
                if not isinstance(token, str) or not token.strip() or token in seen_tokens:
                    break
                seen_tokens.add(token)
                next_page_token = token
        except DomainError:
            raise
        except httpx.HTTPError as exc:
            self._raise_persistence_error("list_documents", collection_path, exc=exc)
        return documents

    async def delete_document(self, doc_path: str) -> bool:
        """Delete a Firestore document via REST v1 DELETE (treating 404 as idempotent)."""
        if not self.is_remote_enabled():
            return False
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            url = f"{base_url}/{doc_path.lstrip('/')}"
            resp = await self._request("DELETE", url, headers=headers)
        except (httpx.HTTPError, DomainError) as exc:
            self._raise_persistence_error("delete_document", doc_path, exc=exc)
        if resp.status_code == 404:
            return True
        if resp.status_code >= 400:
            self._raise_persistence_error(
                "delete_document",
                doc_path,
                status_code=resp.status_code,
                response_excerpt=self._response_excerpt(resp),
            )
        return True

    async def consume_document(self, doc_path: str) -> dict[str, Any] | None:
        """Atomically read and delete a Firestore document (single-use challenge)."""
        if not self.is_remote_enabled():
            return None
        doc = await self.get_document(doc_path)
        if doc is None:
            return None
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            commit_url = f"{base_url}:commit"
            write = {
                "delete": self.document_resource_name(doc_path),
                "currentDocument": {"exists": True},
            }
            resp = await self._request(
                "POST",
                commit_url,
                headers=headers,
                json_body={"writes": [write]},
            )
        except (httpx.HTTPError, DomainError) as exc:
            self._raise_persistence_error("consume_document", doc_path, exc=exc)
        if resp.status_code in {400, 404, 409, 412}:
            return None
        if resp.status_code >= 400:
            self._raise_persistence_error(
                "consume_document",
                doc_path,
                status_code=resp.status_code,
                response_excerpt=self._response_excerpt(resp),
            )
        return doc

    async def commit_writes(self, writes: list[dict[str, Any]]) -> bool:
        """Atomically execute Firestore REST v1 writes bounded by count and payload size."""
        if not self.is_remote_enabled() or not writes:
            return False
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            commit_url = f"{base_url}:commit"
            batch: list[dict[str, Any]] = []
            batch_bytes = 0
            batch_start = 0

            async def _flush(chunk: list[dict[str, Any]], start_idx: int) -> None:
                resp = await self._request(
                    "POST",
                    commit_url,
                    headers=headers,
                    json_body={"writes": chunk},
                )
                if resp.status_code >= 400:
                    self._raise_persistence_error(
                        "commit_writes",
                        f"batch[{start_idx}:{start_idx + len(chunk)}]",
                        status_code=resp.status_code,
                        response_excerpt=self._response_excerpt(resp),
                    )

            for idx, write in enumerate(writes):
                write_bytes = len(
                    json.dumps(write, separators=(",", ":")).encode("utf-8")
                )
                if batch and (
                    len(batch) >= _FIRESTORE_COMMIT_MAX_WRITES
                    or batch_bytes + write_bytes > _FIRESTORE_COMMIT_MAX_BYTES
                ):
                    await _flush(batch, batch_start)
                    batch = []
                    batch_bytes = 0
                    batch_start = idx
                batch.append(write)
                batch_bytes += write_bytes

            if batch:
                await _flush(batch, batch_start)
        except DomainError:
            raise
        except httpx.HTTPError as exc:
            self._raise_persistence_error("commit_writes", "documents:commit", exc=exc)
        return True

    async def find_nearest_rag_chunks(
        self,
        site_id: str,
        query_vector: list[float],
        *,
        top_k: int = 4,
        section_id: str | None = None,
        rag_index_id: str | None = None,
    ) -> list[dict[str, Any]]:
        """Execute server-side vector KNN search via Firestore :runQuery findNearest."""
        if not self.is_remote_enabled() or not query_vector:
            return []
        bounded_k = max(1, min(top_k, 20))
        fetch_limit = (
            min(bounded_k * 3, 20)
            if (not section_id and rag_index_id and rag_index_id != "rag_chunks")
            else bounded_k
        )
        filters: list[dict[str, Any]] = [
            {
                "fieldFilter": {
                    "field": {"fieldPath": "site_id"},
                    "op": "EQUAL",
                    "value": {"stringValue": site_id},
                }
            }
        ]
        if section_id:
            filters.append(
                {
                    "fieldFilter": {
                        "field": {"fieldPath": "section_id"},
                        "op": "EQUAL",
                        "value": {"stringValue": section_id},
                    }
                }
            )
        where_clause: dict[str, Any] = (
            filters[0]
            if len(filters) == 1
            else {"compositeFilter": {"op": "AND", "filters": filters}}
        )
        structured_query: dict[str, Any] = {
            "from": [{"collectionId": "rag_chunks", "allDescendants": True}],
            "where": where_clause,
            "findNearest": {
                "vectorField": {"fieldPath": "embedding"},
                "queryVector": to_firestore_value(FirestoreVector(query_vector)),
                "distanceMeasure": "COSINE",
                "limit": fetch_limit,
            },
        }
        try:
            base_url, headers = await self._documents_base_url_and_headers()
            run_query_url = f"{base_url}:runQuery"
            resp = await self._request(
                "POST",
                run_query_url,
                headers=headers,
                json_body={"structuredQuery": structured_query},
            )
        except (httpx.HTTPError, DomainError) as exc:
            self._raise_persistence_error("find_nearest_rag_chunks", site_id, exc=exc)
        if resp.status_code >= 400:
            self._raise_persistence_error(
                "find_nearest_rag_chunks",
                site_id,
                status_code=resp.status_code,
                response_excerpt=self._response_excerpt(resp),
            )
        try:
            rows = resp.json()
        except ValueError as exc:
            self._raise_persistence_error("find_nearest_rag_chunks", site_id, exc=exc)
        docs: list[dict[str, Any]] = []
        if isinstance(rows, list):
            for row in rows:
                if not isinstance(row, dict):
                    continue
                doc = row.get("document")
                if isinstance(doc, dict):
                    docs.append(from_firestore_fields(doc.get("fields", {})))
        if not section_id and rag_index_id and rag_index_id != "rag_chunks":
            scoped = [
                d for d in docs if str(d.get("rag_index_id") or "") == rag_index_id
            ]
            if scoped:
                return scoped[:bounded_k]
        return docs[:bounded_k]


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


_SYNC_INTERVAL_DELTAS: dict[SyncInterval, timedelta | None] = {
    SyncInterval.MANUAL: None,
    SyncInterval.EVERY_6H: timedelta(hours=6),
    SyncInterval.EVERY_12H: timedelta(hours=12),
    SyncInterval.EVERY_24H: timedelta(hours=24),
    SyncInterval.EVERY_7D: timedelta(days=7),
}


def _sync_interval_delta(interval: SyncInterval) -> timedelta | None:
    """Return polling interval timedelta for a SyncInterval enum value, or None for manual."""
    return _SYNC_INTERVAL_DELTAS.get(interval)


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


def _sanitize_legacy_design_tokens(raw: Any) -> dict[str, Any]:
    """Strip unknown fields from legacy DesignTokens dicts stored in Firestore."""
    if not isinstance(raw, dict):
        return {}
    return {k: v for k, v in raw.items() if k in DesignTokens.model_fields}


def _sanitize_legacy_special_section(raw: dict[str, Any]) -> dict[str, Any]:
    """Strip unknown fields inside SpecialSectionSpec and nested config objects."""
    sec_clean = {k: v for k, v in raw.items() if k in SpecialSectionSpec.model_fields}
    if isinstance(sec_clean.get("catalog_config"), dict):
        cc = {
            k: v
            for k, v in sec_clean["catalog_config"].items()
            if k in CatalogSectionConfig.model_fields
        }
        if isinstance(cc.get("manual_items"), list):
            cc["manual_items"] = [
                {k: v for k, v in it.items() if k in CatalogManualItem.model_fields}
                for it in cc["manual_items"]
                if isinstance(it, dict)
            ]
        sec_clean["catalog_config"] = cc
    if isinstance(sec_clean.get("evaluator_config"), dict):
        ec = {
            k: v
            for k, v in sec_clean["evaluator_config"].items()
            if k in EvaluatorSectionConfig.model_fields
        }
        if isinstance(ec.get("criteria"), list):
            ec["criteria"] = [
                {k: v for k, v in c.items() if k in EvaluatorCriterionSpec.model_fields}
                for c in ec["criteria"]
                if isinstance(c, dict)
            ]
        sec_clean["evaluator_config"] = ec
    if isinstance(sec_clean.get("rag_config"), dict):
        sec_clean["rag_config"] = {
            k: v
            for k, v in sec_clean["rag_config"].items()
            if k in RagSectionConfig.model_fields
        }
    if isinstance(sec_clean.get("sync_config"), dict):
        sec_clean["sync_config"] = {
            k: v
            for k, v in sec_clean["sync_config"].items()
            if k in SyncSourcesSectionConfig.model_fields
        }
    return sec_clean


def _coerce_deployment_target(value: Any) -> Any:
    """Map retired deployment_target values ('cloudflare_edge') to hybrid_load_balanced."""
    if isinstance(value, str) and value.strip().lower() == "cloudflare_edge":
        return DeploymentTarget.HYBRID_LOAD_BALANCED.value
    return value


def _sanitize_legacy_blueprint_dict(raw: dict[str, Any]) -> dict[str, Any]:
    """Migrate older Firestore SiteBlueprint docs safely under Pydantic extra='forbid'."""
    cleaned = {k: v for k, v in raw.items() if k in SiteBlueprint.model_fields}
    if "deployment_target" in cleaned:
        cleaned["deployment_target"] = _coerce_deployment_target(cleaned["deployment_target"])
    if isinstance(cleaned.get("design_tokens"), dict):
        cleaned["design_tokens"] = _sanitize_legacy_design_tokens(cleaned["design_tokens"])
    if isinstance(cleaned.get("harness_limits"), dict):
        cleaned["harness_limits"] = {
            k: v
            for k, v in cleaned["harness_limits"].items()
            if k in HarnessBudgetLimits.model_fields
        }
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
    raw_special = cleaned.get("special_sections")
    if isinstance(raw_special, list):
        cleaned["special_sections"] = [
            _sanitize_legacy_special_section(s)
            for s in raw_special
            if isinstance(s, dict)
        ]
    raw_bindings = cleaned.get("inference_bindings")
    if isinstance(raw_bindings, list):
        cleaned["inference_bindings"] = [
            _sanitize_legacy_binding_dict(b)
            for b in raw_bindings
            if isinstance(b, dict)
        ]
    return cleaned


def _sanitize_legacy_component_dict(raw: dict[str, Any]) -> dict[str, Any]:
    comp = {k: v for k, v in raw.items() if k in ComponentSpec.model_fields}
    if isinstance(comp.get("sandbox_iframe"), dict):
        comp["sandbox_iframe"] = {
            k: v
            for k, v in comp["sandbox_iframe"].items()
            if k in SandboxIframeConfig.model_fields
        }
    return comp


def _sanitize_legacy_site_spec_dict(raw: dict[str, Any]) -> dict[str, Any]:
    """Migrate older Firestore SiteSpec docs safely under Pydantic extra='forbid'."""
    cleaned = {k: v for k, v in raw.items() if k in SiteSpec.model_fields}
    if "deployment_target" in cleaned:
        cleaned["deployment_target"] = _coerce_deployment_target(cleaned["deployment_target"])
    if isinstance(cleaned.get("design_tokens"), dict):
        cleaned["design_tokens"] = _sanitize_legacy_design_tokens(cleaned["design_tokens"])
    raw_pages = cleaned.get("pages")
    if isinstance(raw_pages, list):
        migrated_pages: list[dict[str, Any]] = []
        for pg in raw_pages:
            if not isinstance(pg, dict):
                continue
            pg_clean = {k: v for k, v in pg.items() if k in PageSpec.model_fields}
            if isinstance(pg_clean.get("sections"), list):
                sec_list: list[dict[str, Any]] = []
                for sec in pg_clean["sections"]:
                    if not isinstance(sec, dict):
                        continue
                    sec_clean = {k: v for k, v in sec.items() if k in PageSectionSpec.model_fields}
                    if isinstance(sec_clean.get("components"), list):
                        sec_clean["components"] = [
                            _sanitize_legacy_component_dict(c)
                            for c in sec_clean["components"]
                            if isinstance(c, dict)
                        ]
                    sec_list.append(sec_clean)
                pg_clean["sections"] = sec_list
            if isinstance(pg_clean.get("blocks"), list):
                blk_list: list[dict[str, Any]] = []
                for blk in pg_clean["blocks"]:
                    if not isinstance(blk, dict):
                        continue
                    blk_clean = {k: v for k, v in blk.items() if k in PageBlockSpec.model_fields}
                    if isinstance(blk_clean.get("component"), dict):
                        blk_clean["component"] = _sanitize_legacy_component_dict(
                            blk_clean["component"]
                        )
                    if isinstance(blk_clean.get("sandbox_iframe"), dict):
                        blk_clean["sandbox_iframe"] = {
                            k: v
                            for k, v in blk_clean["sandbox_iframe"].items()
                            if k in SandboxIframeConfig.model_fields
                        }
                    blk_list.append(blk_clean)
                pg_clean["blocks"] = blk_list
            migrated_pages.append(pg_clean)
        cleaned["pages"] = migrated_pages
    raw_bindings = cleaned.get("inference_bindings")
    if isinstance(raw_bindings, list):
        cleaned["inference_bindings"] = [
            _sanitize_legacy_binding_dict(b)
            for b in raw_bindings
            if isinstance(b, dict)
        ]
    raw_export = cleaned.get("export_config")
    if isinstance(raw_export, dict):
        exp_clean = {
            k: v for k, v in raw_export.items() if k in ExportConfig.model_fields
        }
        if "deployment_target" in exp_clean:
            exp_clean["deployment_target"] = _coerce_deployment_target(
                exp_clean["deployment_target"]
            )
        cleaned["export_config"] = exp_clean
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
        parser = getattr(self.ingestion_service, "document_parser", None)
        if (
            media_service is not None
            and parser is not None
            and getattr(parser, "media_service", None) is None
        ):
            parser.set_media_service(media_service)
        self._sites_hydration_ttl_seconds: float = 60.0
        self._last_all_sites_hydrated_mono: float | None = None

    def invalidate_sites_hydration_cache(self) -> None:
        """Force the next full-site hydration to read fresh metadata from Firestore."""
        self._last_all_sites_hydrated_mono = None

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

    async def _hydrate_all_sites_from_firestore(self, *, force: bool = False) -> None:
        if not self.firestore.is_remote_enabled():
            return
        now_mono = time.monotonic()
        if (
            not force
            and self._last_all_sites_hydrated_mono is not None
            and (now_mono - self._last_all_sites_hydrated_mono)
            < self._sites_hydration_ttl_seconds
        ):
            return
        docs = await self.firestore.list_documents("sites")
        for doc in docs:
            self._ingest_site_document(doc)
        self._last_all_sites_hydrated_mono = time.monotonic()

    async def _hydrate_plans_from_firestore(self) -> None:
        if not self.firestore.is_remote_enabled():
            return
        # Hydrate sites first so registry.specs is populated on cold start for has_published_site.
        site_docs = await self.firestore.list_documents("sites")
        for doc in site_docs:
            if isinstance(doc, dict):
                self._ingest_site_document(doc)

        # Then load _admin_plans so dedicated draft/plan edits take precedence over embedded blueprints.
        plan_docs = await self.firestore.list_documents(_ADMIN_PLANS_COLLECTION)
        for doc in plan_docs:
            if not isinstance(doc, dict) or not doc.get("blueprint_id"):
                continue
            try:
                bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(doc))
                self.registry.plans[bp.blueprint_id] = bp
            except ValidationError as exc:
                logger.warning("Skipping invalid plan document in Firestore: %s", exc)

    def _build_site_state_payload(self, site_id: str) -> dict[str, Any]:
        bp = self.registry.blueprints.get(site_id)
        spec = self.registry.specs.get(site_id)
        synced = self.registry.last_synced.get(site_id)

        return {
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
            "last_synced_at": synced,
            "source_fingerprints": self.registry.source_fingerprints.get(site_id, {}),
            "source_last_modified": self.registry.source_last_modified.get(site_id, {}),
            "source_spec_signatures": self.registry.source_spec_signatures.get(site_id, {}),
            "blueprint": bp.model_dump(mode="json") if bp else None,
            "site_spec": spec.model_dump(mode="json") if spec else None,
        }

    async def _persist_site_state(self, site_id: str) -> bool:
        self.invalidate_sites_hydration_cache()
        if not self.firestore.is_remote_enabled():
            return False
        payload = self._build_site_state_payload(site_id)
        return await self.firestore.upsert_document(f"sites/{site_id}", payload)

    async def publish_site_atomically(
        self,
        spec: SiteSpec,
        *,
        change_summary: str = "",
        blueprint: SiteBlueprint | None = None,
        collection_schemas: list[Any] | None = None,
    ) -> None:
        """Atomically record a SiteSpec version and persist site state, specs, and schemas."""
        spec, blueprint = await self._promote_draft_media_for_site(spec, blueprint)
        self.invalidate_sites_hydration_cache()
        stale_versions = self._record_in_memory_site_version(spec, change_summary=change_summary)
        if self.firestore.is_remote_enabled():
            writes: list[dict[str, Any]] = []
            if blueprint is not None:
                writes.append(
                    self.firestore.build_update_write(
                        f"{_ADMIN_PLANS_COLLECTION}/{blueprint.blueprint_id}",
                        blueprint.model_dump(mode="json"),
                    )
                )
            writes.append(
                self.firestore.build_update_write(
                    f"sites/{spec.site_id}",
                    self._build_site_state_payload(spec.site_id),
                )
            )
            writes.append(
                self.firestore.build_update_write(
                    f"sites/{spec.site_id}/versions/v{spec.version}",
                    {
                        "version": spec.version,
                        "change_summary": change_summary[:500],
                        "published_at": spec.published_at,
                        "site_spec": spec.model_dump(mode="json"),
                    },
                )
            )
            writes.append(
                self.firestore.build_update_write(
                    f"sites/{spec.site_id}/specs/{spec.spec_id}",
                    spec.model_dump(mode="json"),
                )
            )
            for col in collection_schemas or []:
                writes.append(
                    self.firestore.build_update_write(
                        f"sites/{spec.site_id}/collection_schemas/{col.collection_name}",
                        col.model_dump(mode="json"),
                    )
                )
            for stale_ver in stale_versions:
                writes.append(
                    self.firestore.build_delete_write(
                        f"sites/{spec.site_id}/versions/v{stale_ver}"
                    )
                )
            await self.firestore.commit_writes(writes)
        await self._purge_edge_mirror_cache(spec, warm=not spec.maintenance_mode)

    def _resolve_public_edge_hosts(self, spec: SiteSpec | None) -> list[str]:
        """Compute canonical Cloudflare Edge hostname(s) for a published site."""
        if spec is None:
            return []
        base_domain = (self.settings.public_base_domain or "").strip().lower().strip(".")
        if not base_domain:
            return []
        hosts: list[str] = []
        if spec.is_root_portfolio:
            hosts.append(base_domain)
        clean_sub = (spec.subdomain or "").strip().lower().strip(".")
        if clean_sub and clean_sub not in {"www", "studio", "builder"}:
            sub_host = f"{clean_sub}.{base_domain}"
            if sub_host not in hosts:
                hosts.append(sub_host)
        return hosts

    async def _purge_edge_mirror_cache(
        self,
        spec: SiteSpec | None,
        *,
        warm: bool = True,
        extra_hosts: list[str] | None = None,
    ) -> bool:
        """Best-effort purge/warm-up of Cloudflare Worker KV mirror after publish/edit/sync."""
        origin_secret = (self.settings.origin_verify_secret or "").strip()
        if not origin_secret:
            return False
        hosts = list(dict.fromkeys([*self._resolve_public_edge_hosts(spec), *(extra_hosts or [])]))
        if not hosts:
            return False

        effective_warm = bool(warm and (spec is None or not spec.maintenance_mode))
        payload = {"paths": ["/"], "warm": effective_warm}
        headers = {
            "X-AWB-Origin-Verify": origin_secret,
            "Content-Type": "application/json",
        }
        any_purged = False
        try:
            async with httpx.AsyncClient(timeout=5.0) as client:
                for host in hosts:
                    try:
                        resp = await client.post(
                            f"https://{host}/__awb_edge/purge",
                            json=payload,
                            headers=headers,
                        )
                        if resp.status_code == 200:
                            any_purged = True
                        else:
                            logger.warning(
                                "Edge KV purge returned HTTP %s for host '%s'",
                                resp.status_code,
                                host,
                            )
                    except httpx.HTTPError as exc:
                        logger.warning(
                            "Edge KV purge failed for host '%s': %s", host, exc
                        )
        except Exception as exc:  # pragma: no cover - defensive guard
            logger.warning("Edge KV purge client error: %s", exc)
        return any_purged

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
                status=bp.status,
                site_id_locked=bp.site_id_locked,
                recommended_theme=bp.recommended_theme,
                deployment_target=bp.deployment_target,
                sections_count=len(bp.sections),
                special_sections_count=len(bp.special_sections),
                sources_count=len(bp.sources) + len(bp.general_reference_sources),
                has_published_site=bp.site_id in self.registry.specs,
                last_run_id=bp.last_run_id,
                last_run_status=bp.last_run_status,
                last_run_error=bp.last_run_error,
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
                    "firestore_path_template": firestore_collection_items_path(
                        new_site_id, col.collection_name
                    )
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
        new_show_theme_selector = (
            spec.show_theme_selector
            if body.show_theme_selector is None
            else body.show_theme_selector
        )
        new_selectable_style_ids = (
            list(spec.selectable_style_ids)
            if body.selectable_style_ids is None
            else [sid.strip() for sid in body.selectable_style_ids if sid and sid.strip()]
        )
        new_visual_effects_speed = (
            spec.visual_effects_speed
            if body.visual_effects_speed is None
            else body.visual_effects_speed
        )
        new_disabled_visual_effects = (
            list(spec.disabled_visual_effects)
            if body.disabled_visual_effects is None
            else sorted({eid.strip().lower() for eid in body.disabled_visual_effects if eid and eid.strip()})
        )
        token_updates: dict[str, Any] = {}
        if body.auto_system_theme is not None:
            token_updates["auto_system_theme"] = body.auto_system_theme
        if body.light_style_id is not None:
            token_updates["light_style_id"] = body.light_style_id.strip() or None
        if body.dark_style_id is not None:
            token_updates["dark_style_id"] = body.dark_style_id.strip() or None
        if body.layout_width is not None:
            token_updates["layout_width"] = body.layout_width
        if body.layout_density is not None:
            token_updates["layout_density"] = body.layout_density
        if body.desktop_layout is not None:
            token_updates["desktop_layout"] = body.desktop_layout

        requested_style_id = (body.style_id or "").strip() or None
        base_tokens_for_update = spec.design_tokens
        if requested_style_id is not None:
            if self.style_service is not None:
                resolved_forced = await self.style_service.resolve_design_tokens(
                    spec.design_tokens.theme, requested_style_id
                )
                base_tokens_for_update = resolved_forced.model_copy(
                    update={
                        "auto_system_theme": spec.design_tokens.auto_system_theme,
                        "light_style_id": spec.design_tokens.light_style_id,
                        "dark_style_id": spec.design_tokens.dark_style_id,
                        "layout_width": spec.design_tokens.layout_width,
                        "layout_density": spec.design_tokens.layout_density,
                        "desktop_layout": spec.design_tokens.desktop_layout,
                    }
                )
            elif requested_style_id in {t.value for t in StyleTheme}:
                resolved_forced = design_tokens_for_theme(StyleTheme(requested_style_id))
                base_tokens_for_update = resolved_forced.model_copy(
                    update={
                        "auto_system_theme": spec.design_tokens.auto_system_theme,
                        "light_style_id": spec.design_tokens.light_style_id,
                        "dark_style_id": spec.design_tokens.dark_style_id,
                        "layout_width": spec.design_tokens.layout_width,
                        "layout_density": spec.design_tokens.layout_density,
                        "desktop_layout": spec.design_tokens.desktop_layout,
                    }
                )

        next_design_tokens = (
            base_tokens_for_update.model_copy(update=token_updates)
            if token_updates
            else base_tokens_for_update
        )
        active_style_id = next_design_tokens.style_id or next_design_tokens.theme.value
        extra_required_style_ids = [
            next_design_tokens.light_style_id,
            next_design_tokens.dark_style_id,
        ]
        next_available_styles = list(spec.available_styles)
        if self.style_service is not None:
            all_styles_resp = await self.style_service.list_styles()
            next_available_styles = self.style_service.filter_available_styles(
                list(all_styles_resp.styles),
                new_selectable_style_ids,
                active_style_id,
                extra_required_ids=extra_required_style_ids,
            )
        elif new_selectable_style_ids:
            allowed_ids = set(new_selectable_style_ids)
            if active_style_id:
                allowed_ids.add(active_style_id)
            for extra_id in extra_required_style_ids:
                if extra_id:
                    allowed_ids.add(extra_id)
            filtered = [s for s in spec.available_styles if s.style_id in allowed_ids]
            if filtered:
                next_available_styles = filtered
        new_target = spec.deployment_target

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
            bp_updates: dict[str, Any] = {}
            if body.show_theme_selector is not None and bp.show_theme_selector != new_show_theme_selector:
                bp_updates["show_theme_selector"] = new_show_theme_selector
            if body.selectable_style_ids is not None and bp.selectable_style_ids != new_selectable_style_ids:
                bp_updates["selectable_style_ids"] = new_selectable_style_ids
            if token_updates or requested_style_id is not None:
                bp_updates["design_tokens"] = next_design_tokens
                if requested_style_id is not None:
                    bp_updates["style_id"] = next_design_tokens.style_id
                    bp_updates["recommended_theme"] = next_design_tokens.theme
            if body.is_root_portfolio is True and bp.deployment_target != DeploymentTarget.HYBRID_LOAD_BALANCED:
                bp_updates["deployment_target"] = DeploymentTarget.HYBRID_LOAD_BALANCED
            if bp_updates:
                updated_bp = bp.model_copy(update=bp_updates)
                self.registry.blueprints[site_id] = updated_bp
                if updated_bp.blueprint_id in self.registry.plans:
                    self.registry.plans[updated_bp.blueprint_id] = updated_bp
                if self.firestore.is_remote_enabled():
                    await self.firestore.upsert_document(
                        f"plans/{updated_bp.blueprint_id}",
                        updated_bp.model_dump(mode="json"),
                    )

        updated_spec = self._with_computed_live_urls(
            spec.model_copy(
                update={
                    "is_root_portfolio": new_is_root,
                    "maintenance_mode": new_maintenance,
                    "design_tokens": next_design_tokens,
                    "show_theme_selector": new_show_theme_selector,
                    "visual_effects_speed": new_visual_effects_speed,
                    "disabled_visual_effects": new_disabled_visual_effects,
                    "selectable_style_ids": new_selectable_style_ids,
                    "available_styles": next_available_styles,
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

        extra_hosts: list[str] = []
        if previous_root_site_id and previous_root_site_id in self.registry.specs:
            extra_hosts.extend(
                self._resolve_public_edge_hosts(self.registry.specs[previous_root_site_id])
            )
        if spec.is_root_portfolio and not updated_spec.is_root_portfolio:
            extra_hosts.extend(self._resolve_public_edge_hosts(spec))
        edge_purged = await self._purge_edge_mirror_cache(
            updated_spec,
            warm=not updated_spec.maintenance_mode,
            extra_hosts=extra_hosts,
        )

        summary = self._build_site_summary(site_id)
        if summary is None:
            raise ResourceNotFoundError(f"Site '{site_id}' not found.")
        return SiteStateUpdateResponse(
            site_spec=updated_spec,
            summary=summary,
            previous_root_site_id=previous_root_site_id,
            cloudflare_republished=edge_purged,
        )

    def _sanitize_blocks_for_site(
        self,
        spec: SiteSpec,
        existing_blocks: list[PageBlockSpec],
        candidate_blocks: list[PageBlockSpec],
    ) -> tuple[list[PageBlockSpec], list[str]]:
        """Sanitize FREE_HTML/SANDBOX_IFRAME blocks and protect SPECIAL_SLOT invariants."""
        locales = [loc.value for loc in spec.supported_locales] or [spec.default_locale.value]
        existing_special_by_id: dict[str, PageBlockSpec] = {}
        existing_special_by_slot: dict[str, PageBlockSpec] = {}
        for blk in existing_blocks:
            if blk.kind == PageBlockKind.SPECIAL_SLOT:
                existing_special_by_id[blk.block_id] = blk
                if blk.slot_section_id:
                    existing_special_by_slot[blk.slot_section_id] = blk

        warnings: list[str] = []
        sanitized_blocks: list[PageBlockSpec] = []
        seen_ids: set[str] = set()

        for idx, blk in enumerate(candidate_blocks):
            clean_id = re.sub(r"[^a-zA-Z0-9_-]+", "-", blk.block_id or f"block-{idx + 1}").strip("-")
            if not clean_id:
                clean_id = f"block-{idx + 1}"
            if clean_id in seen_ids:
                clean_id = f"{clean_id}-{idx + 1}"
            seen_ids.add(clean_id)

            if blk.kind == PageBlockKind.SPECIAL_SLOT:
                existing_slot = existing_special_by_id.get(blk.block_id) or (
                    existing_special_by_slot.get(blk.slot_section_id or "")
                    if blk.slot_section_id
                    else None
                )
                if existing_slot is not None:
                    updated_comp = existing_slot.component
                    if blk.component is not None and existing_slot.component is not None:
                        old_props = existing_slot.component.props
                        incoming_props = blk.component.props
                        allowed_title_keys = {
                            "title",
                            "title_es",
                            "title_en",
                            *(f"title_{loc}" for loc in locales),
                        }
                        next_props = dict(old_props)
                        for key in allowed_title_keys:
                            raw_val = incoming_props.get(key)
                            if isinstance(raw_val, str):
                                next_props[key] = raw_val.strip()[:200]
                        default_loc_key = f"title_{spec.default_locale.value}"
                        if (
                            default_loc_key in incoming_props
                            and next_props.get(default_loc_key)
                            and next_props.get(default_loc_key) != old_props.get(default_loc_key)
                            and next_props.get("title") == old_props.get("title")
                        ):
                            next_props["title"] = str(next_props[default_loc_key])
                        updated_comp = existing_slot.component.model_copy(
                            update={"props": next_props}
                        )
                    sanitized_blocks.append(
                        existing_slot.model_copy(
                            update={
                                "order": len(sanitized_blocks),
                                "component": updated_comp,
                            }
                        )
                    )
                else:
                    sanitized_blocks.append(
                        blk.model_copy(update={"block_id": clean_id, "order": len(sanitized_blocks)})
                    )
                continue

            if blk.kind == PageBlockKind.SANDBOX_IFRAME:
                sandbox_cfg = blk.sandbox_iframe
                if sandbox_cfg is not None:
                    raw_sb = sandbox_cfg.html_content or ""
                    clean_sb = self._sanitize_sandbox_html(raw_sb)
                    if clean_sb != raw_sb:
                        warnings.append(
                            f"Bloque '{clean_id}': se eliminaron etiquetas no permitidas del sandbox."
                        )
                    sandbox_cfg = sandbox_cfg.model_copy(update={"html_content": clean_sb})
                sanitized_blocks.append(
                    blk.model_copy(
                        update={
                            "block_id": clean_id,
                            "order": len(sanitized_blocks),
                            "sandbox_iframe": sandbox_cfg,
                        }
                    )
                )
                continue

            clean_i18n: dict[str, str] = {}
            first_clean = ""
            for loc in locales:
                raw_html = str(blk.html_i18n.get(loc) or "")
                cleaned_html = sanitize_free_html(raw_html)
                if raw_html.strip() and cleaned_html.strip() != raw_html.strip():
                    warnings.append(
                        f"Bloque '{clean_id}' ({loc}): HTML saneado según lista segura nh3."
                    )
                if cleaned_html.strip():
                    clean_i18n[loc] = cleaned_html
                    if not first_clean:
                        first_clean = cleaned_html
            for loc, raw_html in blk.html_i18n.items():
                if loc in clean_i18n:
                    continue
                cleaned_html = sanitize_free_html(str(raw_html or ""))
                if cleaned_html.strip():
                    clean_i18n[loc] = cleaned_html
                    if not first_clean:
                        first_clean = cleaned_html
            for loc in locales:
                if loc not in clean_i18n and first_clean:
                    clean_i18n[loc] = first_clean

            safe_css = sanitize_scoped_css(blk.scoped_css or "", clean_id)
            if (blk.scoped_css or "").strip() and not safe_css.strip():
                warnings.append(f"Bloque '{clean_id}': reglas CSS no válidas descartadas.")
            sanitized_blocks.append(
                blk.model_copy(
                    update={
                        "block_id": clean_id,
                        "order": len(sanitized_blocks),
                        "html_i18n": clean_i18n,
                        "scoped_css": safe_css,
                    }
                )
            )
        return sanitized_blocks, warnings

    async def update_site_content(
        self, site_id: str, body: UpdateSiteContentRequest
    ) -> UpdateSiteContentResponse:
        """Manually update text, HTML5 blocks, and scoped CSS of a published site at 0 tokens."""
        await self._hydrate_site_from_firestore(site_id)
        spec = await self.get_published_spec(site_id)
        if not spec.pages:
            raise DomainError(
                f"Site '{site_id}' has no editable pages.",
                status_code=422,
                error_code="missing_pages",
            )

        page = spec.pages[0]
        sanitized_blocks, warnings = self._sanitize_blocks_for_site(
            spec, page.blocks, body.blocks
        )

        updated_page = page.model_copy(
            update={
                "title_i18n": body.title_i18n if body.title_i18n is not None else page.title_i18n,
                "meta_description_i18n": (
                    body.meta_description_i18n
                    if body.meta_description_i18n is not None
                    else page.meta_description_i18n
                ),
                "blocks": sanitized_blocks,
            }
        )
        now = datetime.now(UTC)
        next_version = spec.version + 1
        next_footer_config = spec.footer_config
        if body.footer_config is not None:
            safe_links = []
            for lnk in body.footer_config.custom_links:
                clean_url = lnk.url.strip()
                lowered_url = clean_url.lower()
                if not clean_url or not (
                    lowered_url.startswith("https://")
                    or lowered_url.startswith("http://")
                    or lowered_url.startswith("mailto:")
                    or clean_url.startswith("#")
                    or clean_url.startswith("/")
                ):
                    warnings.append(
                        f"Enlace de pie de página omitido por esquema no permitido: '{clean_url[:60]}'."
                    )
                    continue
                safe_links.append(
                    lnk.model_copy(
                        update={
                            "label_es": lnk.label_es.strip(),
                            "label_en": lnk.label_en.strip(),
                            "url": clean_url,
                        }
                    )
                )
            next_footer_config = body.footer_config.model_copy(
                update={
                    "brand_i18n": {
                        k: v.strip()
                        for k, v in body.footer_config.brand_i18n.items()
                        if v.strip()
                    },
                    "tagline_i18n": {
                        k: v.strip()
                        for k, v in body.footer_config.tagline_i18n.items()
                        if v.strip()
                    },
                    "copyright_i18n": {
                        k: v.strip()
                        for k, v in body.footer_config.copyright_i18n.items()
                        if v.strip()
                    },
                    "custom_links": safe_links,
                }
            )
        updated_spec = self._with_computed_live_urls(
            spec.model_copy(
                update={
                    "spec_id": f"spec-{site_id}-v{next_version}",
                    "version": next_version,
                    "pages": [updated_page, *spec.pages[1:]],
                    "footer_config": next_footer_config,
                    "published_at": now,
                }
            )
        )
        self.registry.specs[site_id] = updated_spec
        await self.publish_site_atomically(
            updated_spec,
            change_summary=body.change_summary or "Edición manual de contenido y código",
        )
        return UpdateSiteContentResponse(
            site_spec=updated_spec,
            version=next_version,
            warnings=warnings,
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

        deleted_spec = self.registry.specs.pop(site_id, None)
        self.registry.blueprints.pop(site_id, None)
        self.registry.collections.pop(site_id, None)
        self.registry.rag_chunks.pop(site_id, None)
        self.registry.last_synced.pop(site_id, None)
        self.registry.source_fingerprints.pop(site_id, None)
        self.registry.source_last_modified.pop(site_id, None)
        self.registry.source_spec_signatures.pop(site_id, None)
        self.invalidate_sites_hydration_cache()

        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(f"sites/{site_id}")

        await self._purge_edge_mirror_cache(deleted_spec, warm=False)

        return DeleteResourceResponse(
            deleted=True,
            resource_id=site_id,
            resource_type="site",
            message=f"Site '{site_id}' deleted.",
        )

    async def _index_site_rag_chunks(
        self,
        site_id: str,
        chunks_meta: list[dict[str, Any]],
        *,
        connection_id: str | None = None,
        section_id: str | None = None,
        rag_index_id: str | None = None,
    ) -> list[dict[str, Any]]:
        if not chunks_meta:
            return []
        texts = [
            str(c["text"])
            if str(c["text"]).strip()
            else str(c.get("section_title") or c.get("chunk_id") or " ")
            for c in chunks_meta
        ]
        all_vectors: list[list[float]] = []
        for batch_texts in _iter_embedding_batches(texts):
            emb_resp = await self.gateway.generate_embeddings(
                EmbeddingRequest(
                    site_id=site_id,
                    plane=InferencePlane.CONTROL_PLANE,
                    connection_id=connection_id,
                    texts=batch_texts,
                )
            )
            all_vectors.extend(emb_resp.vectors)
        indexed: list[dict[str, Any]] = []
        writes: list[dict[str, Any]] = []
        now = datetime.now(UTC)
        remote = self.firestore.is_remote_enabled()
        for meta, vector in zip(chunks_meta, all_vectors, strict=True):
            doc = {
                **meta,
                "site_id": meta.get("site_id") or site_id,
                "section_id": meta.get("section_id") or section_id or "",
                "rag_index_id": meta.get("rag_index_id") or rag_index_id or "",
                "embedding": vector,
                "indexed_at": now.isoformat(),
            }
            indexed.append(doc)
            if remote:
                firestore_doc = {
                    **doc,
                    "embedding": FirestoreVector(list(vector)),
                    "indexed_at": now,
                }
                writes.append(
                    self.firestore.build_update_write(
                        f"sites/{site_id}/rag_chunks/{doc['chunk_id']}",
                        firestore_doc,
                    )
                )
        if remote and writes:
            await self.firestore.commit_writes(writes)
        return indexed

    @staticmethod
    def _extract_media_catalogue(bp: SiteBlueprint) -> list[MediaAssetRef]:
        """Convert uploaded MEDIA_ASSET ContextSources into SiteSpec MediaAssetRefs."""
        assets_by_id: dict[str, MediaAssetRef] = {}
        candidate_sources: list[ContextSource] = [
            *bp.general_reference_sources,
            *bp.sources,
        ]
        for sec in bp.special_sections:
            candidate_sources.extend(sec.reference_sources)
            if sec.catalog_config is not None:
                candidate_sources.extend(sec.catalog_config.media_sources)
                for man in sec.catalog_config.manual_items:
                    if man.media_ref is not None:
                        candidate_sources.append(man.media_ref)

        for src in candidate_sources:
            mime_meta = str(src.metadata.get("mime_type") or "").lower()
            has_gcs_path = bool(str(src.metadata.get("gcs_object_path") or "").strip())
            is_downloadable_doc = has_gcs_path and (
                src.source_type == SourceType.PDF_DOCUMENT
                or mime_meta == "application/pdf"
                or src.uri_or_ref.lower().endswith(".pdf")
            )
            is_media = (
                src.source_type == SourceType.MEDIA_ASSET
                or mime_meta.startswith(("image/", "video/"))
                or src.uri_or_ref.lower().endswith(
                    (".png", ".jpg", ".jpeg", ".webp", ".gif", ".svg", ".mp4", ".webm", ".mov")
                )
                or is_downloadable_doc
            )
            if not is_media or src.source_id in assets_by_id:
                continue
            mime = src.metadata.get("mime_type") or (
                "application/pdf"
                if is_downloadable_doc
                else "video/mp4"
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
            assets_by_id[src.source_id] = MediaAssetRef(
                asset_id=src.source_id,
                gcs_object_path=gcs_path,
                cdn_url=f"/api/sites/{bp.site_id}/media/{src.source_id}",
                mime_type=mime,
                size_bytes=size_bytes,
                alt_text_es=alt_es,
                alt_text_en=alt_en,
            )
        return list(assets_by_id.values())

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
            ready, _ = check_generative_provider_ready(
                self.settings, provider, vault_service=self.vault_service
            )
            if not ready or not model_name.strip():
                return None
            effort = self.settings.creation_default_effort

        effort = clamp_reasoning_effort(
            model_name,
            effort,
            model_tier=ModelTier.LOW,
            provider=provider.value,
            preferred_fallback=(ReasoningEffort.MEDIUM,),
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
        if not doc_snippets.strip():
            return []
        fields_spec = [
            {
                "name": f.name,
                "type": f.field_type,
                "description": f.description,
            }
            for f in target_col_schema.fields
        ]
        prompt = (
            f"Extract structured catalog items for Firestore collection '{target_col_schema.collection_name}'. "
            "Return ONLY valid JSON: "
            '{"items": [{"id": "slug-1", "title": "...", "summary": "...", "tags": ["tag1"]}]}\n'
            f"Collection purpose: {target_col_schema.purpose}\n"
            f"Fields: {json.dumps(fields_spec, ensure_ascii=False)}\n"
            f"Source content:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('catalog_sources', doc_snippets[:5000])}"
        )
        data = await self._try_creation_llm_json(
            site_id=bp.site_id,
            widget_id="build-structure-items",
            system_instruction="Extract accurate structured records from provided sources. Output strict JSON only.",
            prompt=prompt,
            max_output_tokens=2048,
            connection_id=bp.creation_connection_id,
        )
        raw_items = data.get("items") if isinstance(data, dict) else None
        if not isinstance(raw_items, list):
            return []

        structured: list[dict[str, Any]] = []
        for idx, entry in enumerate(raw_items[:25]):
            if not isinstance(entry, dict):
                continue
            title = str(entry.get("title") or entry.get("name") or "").strip()
            if not title:
                continue
            item_id = re.sub(
                r"[^a-zA-Z0-9_-]+",
                "-",
                str(entry.get("id") or f"item-{idx + 1}").strip().lower(),
            ).strip("-")[:80] or f"item-{idx + 1}"
            tags_raw = entry.get("tags")
            tags = (
                [str(t).strip() for t in tags_raw if str(t).strip()][:10]
                if isinstance(tags_raw, list)
                else []
            )
            normalized_item: dict[str, Any] = {
                **entry,
                "id": item_id,
                "title": title[:200],
                "summary": str(entry.get("summary") or entry.get("description") or title)[:600],
                "tags": tags,
            }
            structured.append(normalized_item)
        return structured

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
        """Validate blueprint, run AI enrichment, provision collections, index RAG, and publish SiteSpec."""
        bp = body.blueprint
        if bp.site_id not in self.registry.specs and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(bp.site_id)

        active_sections = [sec for sec in bp.sections if sec.enabled]
        if not active_sections:
            active_sections = list(bp.sections)

        collection_names = [c.collection_name for c in bp.collections]
        self.registry.ensure_site_collections(bp.site_id, collection_names)

        # 1. Extract context sources upfront for RAG, collections, and AI enrichment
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

        # 2. Creation LLM Phase A: Structure catalog items when sources had no pre-structured records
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
                    str(it.get("id") or it.get("title") or ""): it
                    for it in existing_items
                    if it.get("id") or it.get("title")
                }
                for item in ai_items:
                    item_id = str(item["id"])
                    by_id[item_id] = item
                    if self.firestore.is_remote_enabled():
                        await self.firestore.upsert_document(
                            firestore_collection_item_doc_path(
                                bp.site_id,
                                target_col_schema.collection_name,
                                item_id,
                            ),
                            item,
                        )
                site_cols[target_col_schema.collection_name] = list(by_id.values())

        # 3. Creation LLM Phase B: Synthesize Decision Evaluator criteria from purpose + reference files
        bindings_by_id = {b.binding_id: b for b in bp.inference_bindings}
        for sec in active_sections:
            for w in sec.widgets:
                if (
                    sec.section_type == PlannedSectionType.DECISION_EVALUATOR
                    or w.engine_type == InferenceEngineType.DECISION_MODEL
                ):
                    binding = bindings_by_id.get(w.binding_id)
                    if binding is None:
                        continue
                    ref_sources = [*sec.reference_sources, *w.reference_sources]
                    purpose_text = (
                        w.purpose_instructions
                        or sec.purpose_instructions
                        or binding.system_instructions
                        or bp.site_description
                    ).strip()
                    if not (purpose_text or ref_sources):
                        continue

                    ref_texts: list[str] = []
                    for r_src in ref_sources:
                        r_ext = await self.ingestion_service.extract_source(r_src)
                        if r_ext.cleaned_markdown.strip():
                            ref_texts.append(
                                f"### {r_src.title or r_src.source_id}\n{r_ext.cleaned_markdown}"
                            )
                    synthesized_qs = await self._synthesize_evaluator_criteria(
                        bp,
                        purpose_text=purpose_text,
                        reference_docs_text="\n\n".join(ref_texts),
                    )
                    if synthesized_qs:
                        bindings_by_id[binding.binding_id] = binding.model_copy(
                            update={
                                "decision_questions": synthesized_qs,
                                "system_instructions": purpose_text[:4000] or binding.system_instructions,
                            }
                        )

        updated_bindings = [
            bindings_by_id.get(b.binding_id, b) for b in bp.inference_bindings
        ]

        # 4. Creation LLM Phase C: Generate bilingual ES/EN copy & localized section titles
        corpus_excerpt = "\n".join(str(c["text"]) for c in chunks_to_index[:6])
        bilingual_copy = await self._generate_bilingual_copy(
            bp, active_sections, corpus_excerpt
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
            "site_title": bp.site_title,
            "cta_explore": "Explorar",
            "meta_description": bp.site_description[:160],
        }
        en_dict = {
            "site_title": bp.site_title,
            "cta_explore": "Explore",
            "meta_description": bp.site_description[:160],
        }
        if isinstance(raw_i18n.get("es"), dict):
            for k, v in raw_i18n["es"].items():
                if isinstance(v, str) and v.strip():
                    es_dict[str(k)] = v.strip()
        if isinstance(raw_i18n.get("en"), dict):
            for k, v in raw_i18n["en"].items():
                if isinstance(v, str) and v.strip():
                    en_dict[str(k)] = v.strip()
        i18n_dictionary = {"es": es_dict, "en": en_dict}

        # 5. Creation LLM Phase D: Build page sections & generate Sandbox HTML when active
        palette = _THEME_PALETTES[bp.recommended_theme]
        primary, accent, bg, surface = palette
        page_sections: list[PageSectionSpec] = []
        for idx, sec in enumerate(active_sections):
            sec_override = (
                raw_sec_copy.get(sec.section_id)
                if isinstance(raw_sec_copy.get(sec.section_id), dict)
                else {}
            )
            sec_title_es = str(sec_override.get("title_es") or sec.title_es).strip()
            sec_title_en = str(sec_override.get("title_en") or sec.title_en).strip()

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
                    "title_es": w.title_es,
                    "title_en": w.title_en,
                }
                if sec_override.get("subtitle_es"):
                    props["subtitle_es"] = str(sec_override["subtitle_es"])
                if sec_override.get("subtitle_en"):
                    props["subtitle_en"] = str(sec_override["subtitle_en"])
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
                            or (
                                resolved_binding.evaluator_input_schema
                                if resolved_binding
                                else None
                            )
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

        media_catalogue = self._extract_media_catalogue(bp)
        existing_spec = self.registry.specs.get(bp.site_id)
        next_version = (existing_spec.version + 1) if existing_spec else 1
        preserved_is_root = existing_spec.is_root_portfolio if existing_spec else False
        preserved_maintenance = existing_spec.maintenance_mode if existing_spec else False
        effective_target = (
            DeploymentTarget.HYBRID_LOAD_BALANCED
            if preserved_is_root
            else bp.deployment_target
        )

        available_styles: list[CustomStyleTheme] = []
        if self.style_service is not None:
            styles_list = await self.style_service.list_styles()
            available_styles = self.style_service.filter_available_styles(
                list(styles_list.styles),
                bp.selectable_style_ids,
                bp.style_id or bp.recommended_theme.value,
                extra_required_ids=[
                    bp.design_tokens.light_style_id,
                    bp.design_tokens.dark_style_id,
                ],
            )
            if bp.style_id or not (bp.design_tokens.custom_design_md or bp.custom_design_md):
                base_tokens = await self.style_service.resolve_design_tokens(
                    bp.recommended_theme, bp.style_id
                )
            else:
                base_tokens = design_tokens_for_theme(bp.recommended_theme)
        else:
            base_tokens = design_tokens_for_theme(bp.recommended_theme)

        has_custom_md = bool(bp.design_tokens.custom_design_md or bp.custom_design_md)
        merged_tokens = bp.design_tokens.model_copy(
            update={
                "theme": base_tokens.theme,
                "style_id": base_tokens.style_id if bp.style_id else bp.design_tokens.style_id,
                "style_name": base_tokens.style_name if bp.style_id else bp.design_tokens.style_name,
                "primary_color": (
                    bp.design_tokens.primary_color
                    if has_custom_md
                    else (base_tokens.primary_color if bp.style_id else primary)
                ),
                "accent_color": (
                    bp.design_tokens.accent_color
                    if has_custom_md
                    else (base_tokens.accent_color if bp.style_id else accent)
                ),
                "background_color": (
                    bp.design_tokens.background_color
                    if has_custom_md
                    else (base_tokens.background_color if bp.style_id else bg)
                ),
                "surface_color": (
                    bp.design_tokens.surface_color
                    if has_custom_md
                    else (base_tokens.surface_color if bp.style_id else surface)
                ),
                "text_color": (
                    bp.design_tokens.text_color
                    if has_custom_md
                    else base_tokens.text_color
                ),
                "muted_color": (
                    bp.design_tokens.muted_color
                    if has_custom_md
                    else base_tokens.muted_color
                ),
                "active_bg_color": (
                    bp.design_tokens.active_bg_color
                    if has_custom_md
                    else base_tokens.active_bg_color
                ),
                "active_text_color": (
                    bp.design_tokens.active_text_color
                    if has_custom_md
                    else base_tokens.active_text_color
                ),
                "border_color": (
                    bp.design_tokens.border_color
                    if has_custom_md
                    else base_tokens.border_color
                ),
                "color_scheme": (
                    bp.design_tokens.color_scheme
                    if has_custom_md
                    else base_tokens.color_scheme
                ),
                "font_heading": base_tokens.font_heading if bp.style_id else bp.design_tokens.font_heading,
                "font_body": base_tokens.font_body if bp.style_id else bp.design_tokens.font_body,
                "border_radius_px": (
                    base_tokens.border_radius_px
                    if bp.style_id
                    else bp.design_tokens.border_radius_px
                ),
                "custom_design_md": bp.design_tokens.custom_design_md or bp.custom_design_md,
            }
        )

        for cat_item in bp.catalog_items:
            self._upsert_in_memory_collection_record(
                bp.site_id,
                cat_item.collection_name,
                self._catalog_item_to_record(cat_item),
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
                design_tokens=merged_tokens,
                show_theme_selector=bp.show_theme_selector,
                selectable_style_ids=list(bp.selectable_style_ids),
                available_styles=available_styles,
                sources=list(bp.sources),
                pages=pages,
                collections=bp.collections,
                rag_indexes=bp.rag_indexes,
                inference_bindings=updated_bindings,
                creation_connection_id=bp.creation_connection_id,
                creation_connection_name=bp.creation_connection_name,
                web_connection_id=bp.web_connection_id,
                web_connection_name=bp.web_connection_name,
                web_connection_ids=list(bp.web_connection_ids),
                web_connection_names=list(bp.web_connection_names),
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

        updated_bp = bp.model_copy(
            update={
                "inference_bindings": updated_bindings,
                "status": spec.status,
                "site_id_locked": True,
            }
        )
        self.registry.plans[updated_bp.blueprint_id] = updated_bp
        self.registry.blueprints[updated_bp.site_id] = updated_bp
        self.registry.specs[updated_bp.site_id] = spec

        indexed_chunks = await self._index_site_rag_chunks(
            bp.site_id,
            chunks_to_index,
            connection_id=bp.web_connection_id,
        )
        self.registry.rag_chunks[bp.site_id] = indexed_chunks

        await self.publish_site_atomically(
            spec,
            change_summary="Publicación vía /build",
            blueprint=updated_bp,
            collection_schemas=bp.collections,
        )

        telegram_notified = await self.telegram.notify_site_built(spec)
        return BuildSiteResponse(
            site_spec=spec,
            collections_provisioned=collection_names,
            rag_indexes_configured=[r.index_id for r in bp.rag_indexes],
            telegram_notified=telegram_notified,
        )

    async def query_collection(
        self,
        site_id: str,
        name: str,
        *,
        category: str | None = None,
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
                docs = await self.firestore.list_documents(
                    firestore_collection_items_path(site_id, name)
                )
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
        if category and category.strip():
            cat_lower = category.strip().lower()

            def _matches_category(item: dict[str, Any]) -> bool:
                base_cat = str(
                    item.get("category")
                    or (
                        item.get("attributes", {}).get("category")
                        if isinstance(item.get("attributes"), dict)
                        else ""
                    )
                    or ""
                ).strip().lower()
                if base_cat == cat_lower:
                    return True
                tr = item.get("translations")
                if isinstance(tr, dict):
                    for loc_map in tr.values():
                        if isinstance(loc_map, dict):
                            tr_cat = str(loc_map.get("category") or "").strip().lower()
                            if tr_cat == cat_lower:
                                return True
                return False

            items = [item for item in items if _matches_category(item)]
        if tag:
            tag_lower = tag.lower()

            def _matches_tag(item: dict[str, Any]) -> bool:
                if tag_lower in [str(t).strip().lower() for t in item.get("tags", [])]:
                    return True
                tr = item.get("translations")
                if isinstance(tr, dict):
                    for loc_map in tr.values():
                        if (
                            isinstance(loc_map, dict)
                            and isinstance(loc_map.get("tags"), list)
                            and tag_lower in [str(t).strip().lower() for t in loc_map["tags"]]
                        ):
                            return True
                return False

            items = [item for item in items if _matches_tag(item)]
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

    async def register_uploaded_media_targets(
        self, body: SignedUrlRequest, response: SignedUrlResponse
    ) -> list[MediaAssetRef]:
        """Register signed-URL media targets in registry, Firestore, and live SiteSpec."""
        refs: list[MediaAssetRef] = []
        site_media = self.registry.media_assets.setdefault(body.site_id, {})
        for idx, target in enumerate(response.targets):
            file_item = body.files[idx] if idx < len(body.files) else None
            mime = (
                file_item.content_type
                if file_item is not None and file_item.content_type
                else infer_mime_type_from_path(target.gcs_object_path)
            )
            size_bytes = file_item.size_bytes if file_item is not None else 0
            ref = MediaAssetRef(
                asset_id=target.asset_id,
                gcs_object_path=target.gcs_object_path,
                cdn_url=f"/api/sites/{body.site_id}/media/{target.asset_id}",
                mime_type=mime,
                size_bytes=size_bytes,
                alt_text_es=target.filename[:240],
                alt_text_en=target.filename[:240],
            )
            site_media[ref.asset_id] = ref
            refs.append(ref)
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{body.site_id}/media_assets/{ref.asset_id}",
                    ref.model_dump(mode="json"),
                )

        if not body.is_draft and refs:
            if body.site_id not in self.registry.specs and self.firestore.is_remote_enabled():
                await self._hydrate_site_from_firestore(body.site_id)
            spec = self.registry.specs.get(body.site_id)
            if spec is not None:
                existing_ids = {a.asset_id for a in spec.media_catalogue}
                additions = [r for r in refs if r.asset_id not in existing_ids]
                if additions:
                    updated_spec = spec.model_copy(
                        update={"media_catalogue": [*spec.media_catalogue, *additions]}
                    )
                    self.registry.specs[body.site_id] = updated_spec
                    await self._persist_site_state(body.site_id)
        return refs

    async def _resolve_media_asset_ref(
        self,
        site_id: str,
        asset_id: str,
        *,
        spec: SiteSpec | None = None,
    ) -> MediaAssetRef | None:
        """Resolve a MediaAssetRef from SiteSpec, registry, Blueprint, Firestore, or GCS prefix."""
        if not is_valid_media_asset_id(asset_id):
            return None
        effective_spec = spec or self.registry.specs.get(site_id)
        if effective_spec is not None:
            asset = next(
                (a for a in effective_spec.media_catalogue if a.asset_id == asset_id),
                None,
            )
            if asset is not None:
                return asset

        cached = self.registry.media_assets.get(site_id, {}).get(asset_id)
        if cached is not None:
            return cached

        bp = self.registry.blueprints.get(site_id)
        if bp is not None:
            asset = next(
                (a for a in self._extract_media_catalogue(bp) if a.asset_id == asset_id),
                None,
            )
            if asset is not None:
                self.registry.media_assets.setdefault(site_id, {})[asset_id] = asset
                return asset

        if self.firestore.is_remote_enabled():
            doc = await self.firestore.get_document(
                f"sites/{site_id}/media_assets/{asset_id}"
            )
            if isinstance(doc, dict) and doc.get("gcs_object_path"):
                with contextlib.suppress(ValidationError):
                    asset = MediaAssetRef.model_validate(doc)
                    self.registry.media_assets.setdefault(site_id, {})[asset_id] = asset
                    return asset

        if self.media_service is not None and is_strict_hex_asset_id(asset_id):
            bp_id = (
                effective_spec.blueprint_id
                if effective_spec is not None
                else (bp.blueprint_id if bp is not None else None)
            )
            found_path = await self.media_service.find_object_path_by_asset_id_async(
                site_id,
                asset_id,
                blueprint_id=bp_id,
            )
            if found_path:
                asset = MediaAssetRef(
                    asset_id=asset_id,
                    gcs_object_path=found_path,
                    cdn_url=f"/api/sites/{site_id}/media/{asset_id}",
                    mime_type=infer_mime_type_from_path(found_path),
                    size_bytes=0,
                    alt_text_es=asset_id,
                    alt_text_en=asset_id,
                )
                self.registry.media_assets.setdefault(site_id, {})[asset_id] = asset
                if self.firestore.is_remote_enabled():
                    await self.firestore.upsert_document(
                        f"sites/{site_id}/media_assets/{asset_id}",
                        asset.model_dump(mode="json"),
                    )
                return asset
        return None

    async def _sync_media_assets_into_spec(
        self, site_id: str, asset_ids: list[str]
    ) -> None:
        """Ensure any referenced catalog media_asset_ids are present on SiteSpec.media_catalogue."""
        if not asset_ids:
            return
        spec = self.registry.specs.get(site_id)
        if spec is None:
            return
        existing_ids = {a.asset_id for a in spec.media_catalogue}
        additions: list[MediaAssetRef] = []
        for raw_id in asset_ids:
            aid = raw_id.strip()
            if not aid or aid in existing_ids:
                continue
            resolved = await self._resolve_media_asset_ref(site_id, aid, spec=spec)
            if resolved is not None:
                additions.append(resolved)
                existing_ids.add(aid)
        if additions:
            updated_spec = spec.model_copy(
                update={"media_catalogue": [*spec.media_catalogue, *additions]}
            )
            self.registry.specs[site_id] = updated_spec
            await self._persist_site_state(site_id)

    async def _promote_draft_media_ref(
        self, site_id: str, asset: MediaAssetRef
    ) -> MediaAssetRef:
        """Copy a draft-prefixed GCS object into permanent sites/{site_id}/media/ storage."""
        if self.media_service is None:
            return asset
        old_path = (asset.gcs_object_path or "").lstrip("/")
        if not old_path.startswith("drafts/"):
            return asset
        filename = old_path.rsplit("/", 1)[-1].strip()
        if not filename:
            return asset
        target_path = f"sites/{site_id}/media/{filename}"
        copied = await self.media_service.copy_object_async(old_path, target_path)
        if not copied:
            return asset
        promoted = asset.model_copy(update={"gcs_object_path": target_path})
        self.registry.media_assets.setdefault(site_id, {})[promoted.asset_id] = promoted
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"sites/{site_id}/media_assets/{promoted.asset_id}",
                promoted.model_dump(mode="json"),
            )
        logger.info(
            "Promoted draft media asset '%s' for site '%s': %s -> %s",
            promoted.asset_id,
            site_id,
            old_path,
            target_path,
        )
        return promoted

    async def _promote_draft_media_for_site(
        self,
        spec: SiteSpec,
        blueprint: SiteBlueprint | None = None,
    ) -> tuple[SiteSpec, SiteBlueprint | None]:
        """Promote all draft-prefixed media assets referenced by a site before publishing."""
        site_id = spec.site_id
        catalogue_by_id: dict[str, MediaAssetRef] = {
            a.asset_id: a for a in spec.media_catalogue
        }
        # Ensure catalog items' media_asset_ids are also tracked in media_catalogue
        referenced_ids: list[str] = []
        if blueprint is not None:
            for item in blueprint.catalog_items:
                referenced_ids.extend(item.media_asset_ids)
        for col_items in self.registry.collections.get(site_id, {}).values():
            for rec in col_items:
                raw_ids = rec.get("media_asset_ids")
                if isinstance(raw_ids, list):
                    referenced_ids.extend(str(aid).strip() for aid in raw_ids if str(aid).strip())

        catalogue_changed = False
        for aid in referenced_ids:
            if aid not in catalogue_by_id:
                resolved = await self._resolve_media_asset_ref(site_id, aid, spec=spec)
                if resolved is not None:
                    catalogue_by_id[aid] = resolved
                    catalogue_changed = True

        promoted_paths: dict[str, str] = {}
        new_catalogue: list[MediaAssetRef] = []
        for asset in catalogue_by_id.values():
            old_path = (asset.gcs_object_path or "").lstrip("/")
            if old_path.startswith("drafts/"):
                promoted = await self._promote_draft_media_ref(site_id, asset)
                if promoted.gcs_object_path != asset.gcs_object_path:
                    promoted_paths[old_path] = promoted.gcs_object_path
                    catalogue_changed = True
                new_catalogue.append(promoted)
            else:
                new_catalogue.append(asset)

        def _rewrite_sources(sources: list[ContextSource]) -> tuple[list[ContextSource], bool]:
            changed = False
            rewritten: list[ContextSource] = []
            for src in sources:
                meta_path = str(src.metadata.get("gcs_object_path") or "").lstrip("/")
                new_path = promoted_paths.get(meta_path)
                if new_path:
                    new_meta = dict(src.metadata)
                    new_meta["gcs_object_path"] = new_path
                    rewritten.append(src.model_copy(update={"metadata": new_meta}))
                    changed = True
                else:
                    rewritten.append(src)
            return rewritten, changed

        updated_spec = spec
        new_spec_sources, spec_sources_changed = _rewrite_sources(list(spec.sources))
        if catalogue_changed or spec_sources_changed:
            updated_spec = spec.model_copy(
                update={
                    "media_catalogue": new_catalogue,
                    "sources": new_spec_sources,
                }
            )
            self.registry.specs[site_id] = updated_spec

        updated_bp = blueprint
        if blueprint is not None and promoted_paths:
            new_bp_sources, bp_src_changed = _rewrite_sources(list(blueprint.sources))
            new_gen_sources, gen_src_changed = _rewrite_sources(
                list(blueprint.general_reference_sources)
            )
            if bp_src_changed or gen_src_changed:
                updated_bp = blueprint.model_copy(
                    update={
                        "sources": new_bp_sources,
                        "general_reference_sources": new_gen_sources,
                    }
                )
                self.registry.plans[updated_bp.blueprint_id] = updated_bp
                self.registry.blueprints[site_id] = updated_bp
        return updated_spec, updated_bp

    async def resolve_media_asset_download(
        self,
        site_id: str,
        asset_id: str,
        *,
        download: bool = False,
    ) -> ResolvedMediaDownload:
        """Resolve a published site's media asset and sign a scoped GCS V4 GET URL."""
        if not is_valid_media_asset_id(asset_id):
            raise ResourceNotFoundError(
                f"Media asset '{asset_id}' not found for site '{site_id}'."
            )
        spec = await self.get_published_spec(site_id)
        asset = await self._resolve_media_asset_ref(site_id, asset_id, spec=spec)
        if asset is None:
            raise ResourceNotFoundError(
                f"Media asset '{asset_id}' not found for site '{site_id}'."
            )
        # Opportunistically rescue legacy published assets still living under drafts/
        if (asset.gcs_object_path or "").lstrip("/").startswith("drafts/"):
            promoted = await self._promote_draft_media_ref(site_id, asset)
            if promoted.gcs_object_path != asset.gcs_object_path:
                asset = promoted
                if any(a.asset_id == asset.asset_id for a in spec.media_catalogue):
                    updated_cat = [
                        asset if a.asset_id == asset.asset_id else a
                        for a in spec.media_catalogue
                    ]
                    self.registry.specs[site_id] = spec.model_copy(
                        update={"media_catalogue": updated_cat}
                    )
                    if self.firestore.is_remote_enabled():
                        await self._persist_site_state(site_id)
        mime_type = (asset.mime_type or "").strip().lower() or infer_mime_type_from_path(
            asset.gcs_object_path
        )
        clean_filename = extract_clean_media_filename(
            asset.gcs_object_path,
            asset.asset_id,
            fallback_mime=mime_type,
        )
        is_download = (
            download
            or mime_type == "application/pdf"
            or asset.gcs_object_path.lower().endswith(".pdf")
            or asset_id.lower().endswith(".pdf")
        )
        if self.media_service is not None:
            signed_url = await self.media_service.generate_signed_get_url_async(
                asset.gcs_object_path,
                expires_in_seconds=(
                    _SIGNED_DOWNLOAD_EXPIRES_SECONDS
                    if is_download
                    else _SIGNED_GET_EXPIRES_SECONDS
                ),
                response_content_disposition=(
                    f'attachment; filename="{clean_filename}"' if is_download else None
                ),
            )
        else:
            signed_url = asset.cdn_url
        return ResolvedMediaDownload(
            signed_url=signed_url,
            asset_id=asset.asset_id,
            clean_filename=clean_filename,
            mime_type=mime_type,
            is_download=is_download,
            size_bytes=asset.size_bytes,
        )

    async def resolve_media_signed_get_url(self, site_id: str, asset_id: str) -> str:
        """Resolve an asset_id in a site's media_catalogue and return a renewable Signed GET V4 URL."""
        resolved = await self.resolve_media_asset_download(site_id, asset_id)
        return resolved.signed_url

    async def _get_spec_for_media_admin(self, site_id: str) -> SiteSpec | None:
        if site_id not in self.registry.specs and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(site_id)
        return self.registry.specs.get(site_id)

    async def replace_media_asset(
        self,
        site_id: str,
        asset_id: str,
        body: MediaReplaceSignedUrlRequest,
    ) -> tuple[MediaAssetRef, str, int]:
        """Generate a PUT Signed URL overwriting the asset's GCS object in place.

        The asset_id and object path stay stable, so every block/catalog reference
        keeps working while the underlying image or document is swapped.
        """
        validate_upload_content_type(body.content_type)
        spec = await self._get_spec_for_media_admin(site_id)
        ref = await self._resolve_media_asset_ref(site_id, asset_id, spec=spec)
        if ref is None:
            raise ResourceNotFoundError(
                f"Media asset '{asset_id}' not found for site '{site_id}'."
            )
        if self.media_service is None:
            raise DomainError(
                "Media service unavailable.",
                status_code=503,
                error_code="media_service_unavailable",
            )
        upload_url, expires = await self.media_service.generate_replace_signed_url_async(
            ref.gcs_object_path, body.content_type
        )
        safe_name = (
            body.filename.strip().replace("/", "_").replace("\\", "_").replace("..", "_")
        )
        updated = ref.model_copy(
            update={
                "mime_type": body.content_type,
                "size_bytes": body.size_bytes,
                "alt_text_es": safe_name[:240],
                "alt_text_en": safe_name[:240],
            }
        )
        self.registry.media_assets.setdefault(site_id, {})[asset_id] = updated
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"sites/{site_id}/media_assets/{asset_id}",
                updated.model_dump(mode="json"),
            )
        if spec is not None and any(a.asset_id == asset_id for a in spec.media_catalogue):
            new_catalogue = [
                updated if a.asset_id == asset_id else a for a in spec.media_catalogue
            ]
            self.registry.specs[site_id] = spec.model_copy(
                update={"media_catalogue": new_catalogue}
            )
            await self._persist_site_state(site_id)
        self.media_service.invalidate_signed_get_cache(ref.gcs_object_path)
        return updated, upload_url, expires

    async def delete_media_asset(self, site_id: str, asset_id: str) -> None:
        """Remove a media asset from catalogue/registry/Firestore and its GCS object.

        Refuses (409) while any page block still references the asset; catalog items
        in Firestore are not scanned, so the studio UI asks for confirmation.
        """
        spec = await self._get_spec_for_media_admin(site_id)
        ref = await self._resolve_media_asset_ref(site_id, asset_id, spec=spec)
        if ref is None:
            raise ResourceNotFoundError(
                f"Media asset '{asset_id}' not found for site '{site_id}'."
            )
        if spec is not None:
            for page in spec.pages:
                for blk in page.blocks:
                    for loc, html_body in (blk.html_i18n or {}).items():
                        if asset_id in html_body:
                            raise DomainError(
                                f"Media asset '{asset_id}' is referenced by block "
                                f"'{blk.block_id}' ({loc}); remove those references first.",
                                status_code=409,
                                error_code="media_asset_in_use",
                            )
        self.registry.media_assets.get(site_id, {}).pop(asset_id, None)
        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(f"sites/{site_id}/media_assets/{asset_id}")
        if spec is not None and any(a.asset_id == asset_id for a in spec.media_catalogue):
            new_catalogue = [a for a in spec.media_catalogue if a.asset_id != asset_id]
            self.registry.specs[site_id] = spec.model_copy(
                update={"media_catalogue": new_catalogue}
            )
            await self._persist_site_state(site_id)
        if self.media_service is not None:
            deleted = await self.media_service.delete_object_async(ref.gcs_object_path)
            if not deleted:
                logger.warning(
                    "Media asset %s/%s removed from catalogue but GCS object %s was not deleted.",
                    site_id,
                    asset_id,
                    ref.gcs_object_path,
                )

    @staticmethod
    def _record_to_catalog_item(rec: dict[str, Any], col_name: str) -> CatalogItem:
        item_id = str(rec.get("item_id") or rec.get("id") or f"item-{uuid.uuid4().hex[:8]}")
        reserved = {
            "id",
            "item_id",
            "collection_name",
            "title",
            "name",
            "category",
            "summary",
            "description",
            "url",
            "tags",
            "media_asset_ids",
            "attributes",
            "translations",
            "manually_edited",
            "updated_at",
        }
        attrs = dict(rec.get("attributes") or {}) if isinstance(rec.get("attributes"), dict) else {}
        for k, v in rec.items():
            if k not in reserved and v is not None:
                attrs.setdefault(k, v)
        tags_raw = rec.get("tags")
        tags = (
            [str(t).strip() for t in tags_raw if str(t).strip()]
            if isinstance(tags_raw, list)
            else []
        )
        media_raw = rec.get("media_asset_ids")
        media_ids = (
            [str(m).strip() for m in media_raw if str(m).strip()]
            if isinstance(media_raw, list)
            else []
        )
        title = rec.get("title") or rec.get("name")
        raw_cat = rec.get("category") or attrs.pop("category", None)
        category = str(raw_cat).strip()[:120] if isinstance(raw_cat, str) and raw_cat.strip() else None
        summary = rec.get("summary")
        description = rec.get("description")
        url = rec.get("url")
        if not any(
            [
                isinstance(title, str) and title.strip(),
                category is not None,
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
        translations: dict[str, dict[str, Any]] = {}
        translations_raw = rec.get("translations")
        if isinstance(translations_raw, dict):
            for loc_key, loc_val in translations_raw.items():
                clean_loc = str(loc_key).strip().lower()
                if clean_loc and isinstance(loc_val, dict):
                    translations[clean_loc] = dict(loc_val)
        return CatalogItem(
            item_id=item_id,
            collection_name=col_name,
            title=str(title)[:256] if title else None,
            category=category,
            summary=str(summary)[:4000] if summary else None,
            description=str(description)[:10000] if description else None,
            url=str(url)[:2048] if url else None,
            tags=tags,
            media_asset_ids=media_ids,
            attributes=attrs,
            translations=translations,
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
            "category": item.category,
            "summary": item.summary,
            "description": item.description,
            "url": item.url,
            "tags": list(item.tags),
            "media_asset_ids": list(item.media_asset_ids),
            "attributes": dict(item.attributes),
            "manually_edited": item.manually_edited,
            "updated_at": now_iso,
        }
        if item.translations:
            rec["translations"] = {
                str(k): dict(v) for k, v in item.translations.items() if isinstance(v, dict)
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
        updated_list = [it for it in bp.catalog_items if it.item_id != item.item_id]
        updated_list.append(item)
        updated_bp = bp.model_copy(
            update={"catalog_items": updated_list, "updated_at": datetime.now(UTC)}
        )
        await self.save_blueprint(updated_bp)

    async def list_catalog_items(
        self, site_id: str, *, collection_name: str | None = None
    ) -> CatalogItemsListResponse:
        """Return typed individual CatalogItems for a planned or published site."""
        if (
            site_id not in self.registry.specs
            and site_id not in self.registry.blueprints
            and self.firestore.is_remote_enabled()
        ):
            await self._hydrate_site_from_firestore(site_id)
        if site_id not in self.registry.specs and site_id not in self.registry.blueprints:
            raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        col = collection_name or self._resolve_default_catalog_collection(site_id)
        site_cols = self.registry.collections.setdefault(site_id, {})
        raw_docs = list(site_cols.get(col) or [])
        if not raw_docs and self.firestore.is_remote_enabled():
            docs = await self.firestore.list_documents(
                firestore_collection_items_path(site_id, col)
            )
            if docs:
                site_cols[col] = docs
                raw_docs = list(docs)

        bp = self.registry.blueprints.get(site_id)
        if not raw_docs and bp is not None and bp.catalog_items:
            raw_docs = [
                self._catalog_item_to_record(it)
                for it in bp.catalog_items
                if it.collection_name == col or collection_name is None
            ]
            if raw_docs:
                site_cols[col] = list(raw_docs)

        items = [self._record_to_catalog_item(rec, col) for rec in raw_docs]
        return CatalogItemsListResponse(
            site_id=site_id,
            collection_name=col,
            items=items,
            total=len(items),
        )

    async def create_catalog_item(
        self, site_id: str, body: UpsertCatalogItemRequest
    ) -> CatalogItem:
        """Create an individual CatalogItem (>=1 field) and persist it in Firestore."""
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
            category=body.category,
            summary=body.summary,
            description=body.description,
            url=body.url,
            tags=list(body.tags),
            media_asset_ids=list(body.media_asset_ids),
            attributes=dict(body.attributes),
            translations=dict(body.translations),
            manually_edited=body.manually_edited,
            updated_at=now,
        )
        rec = self._catalog_item_to_record(item)
        self._upsert_in_memory_collection_record(site_id, col, rec)
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                firestore_collection_item_doc_path(site_id, col, item.item_id),
                rec,
            )
        await self._sync_catalog_item_into_blueprint(site_id, item)
        await self._sync_media_assets_into_spec(site_id, item.media_asset_ids)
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
        existing_item = next((it for it in existing_list.items if it.item_id == item_id), None)
        if existing_item is None:
            raise ResourceNotFoundError(
                f"Catalog item '{item_id}' not found in site '{site_id}' collection '{col}'."
            )

        effective_translations = (
            dict(body.translations)
            if body.translations
            else dict(existing_item.translations)
        )
        now = datetime.now(UTC)
        item = CatalogItem(
            item_id=item_id,
            collection_name=col,
            title=body.title,
            category=body.category,
            summary=body.summary,
            description=body.description,
            url=body.url,
            tags=list(body.tags),
            media_asset_ids=list(body.media_asset_ids),
            attributes=dict(body.attributes),
            translations=effective_translations,
            manually_edited=body.manually_edited,
            updated_at=now,
        )
        rec = self._catalog_item_to_record(item)
        self._upsert_in_memory_collection_record(site_id, col, rec)
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                firestore_collection_item_doc_path(site_id, col, item_id),
                rec,
            )
        await self._sync_catalog_item_into_blueprint(site_id, item)
        await self._sync_media_assets_into_spec(site_id, item.media_asset_ids)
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
                firestore_collection_item_doc_path(site_id, col, item_id)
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

    @staticmethod
    def _is_catalog_field_empty(item: CatalogItem, field: CatalogGeneratableField) -> bool:
        if field == CatalogGeneratableField.TITLE:
            return not (item.title and item.title.strip())
        if field == CatalogGeneratableField.CATEGORY:
            return not (item.category and item.category.strip())
        if field == CatalogGeneratableField.SUMMARY:
            return not (item.summary and item.summary.strip())
        if field == CatalogGeneratableField.DESCRIPTION:
            return not (item.description and item.description.strip())
        if field == CatalogGeneratableField.URL:
            return not (item.url and item.url.strip())
        if field == CatalogGeneratableField.TAGS:
            return not any(t.strip() for t in item.tags)
        if field == CatalogGeneratableField.ATTRIBUTES:
            return not bool(item.attributes)
        return False

    def _resolve_decision_for_tags(
        self, decision_connection_id: str | None
    ) -> tuple[DecisionProvider, str, str | None] | None:
        if self.vault_service is not None:
            conn = (
                self.vault_service.resolve_connection(decision_connection_id)
                if decision_connection_id
                else None
            )
            if conn is None:
                for item in self.vault_service.list_connections(role=ConnectionRole.DECISION):
                    if item.configured:
                        conn = self.vault_service.resolve_connection(item.connection_id)
                        break
            if conn is not None:
                ok, _ = check_connection_ready(
                    conn.provider,
                    endpoint_url=conn.endpoint_url,
                    model_name=conn.model_name,
                    api_key=conn.api_key,
                    cloudflare_account_id=conn.cloudflare_account_id,
                    gcp_project_id=conn.gcp_project_id,
                    settings=self.settings,
                )
                if ok:
                    return DecisionProvider(conn.provider), conn.model_name, conn.connection_id

        provider = self.settings.decision_default_provider
        ok, _ = check_decision_provider_ready(self.settings, provider)
        if ok:
            return (
                provider,
                self.settings.decision_default_model.strip()
                or self.gateway.decision_gateway.default_model_for(provider),
                None,
            )
        return None

    async def _classify_tags_with_system1(
        self,
        *,
        site_id: str,
        items_to_tag: list[CatalogItem],
        allowed_tags: list[str],
        decision_connection_id: str | None,
    ) -> tuple[dict[str, list[str]], bool]:
        cleaned_tags = [t.strip() for t in allowed_tags if t.strip()][:20]
        if not cleaned_tags or not items_to_tag:
            return {}, False
        resolved = self._resolve_decision_for_tags(decision_connection_id)
        if resolved is None:
            return {}, False

        dec_provider, dec_model, dec_conn_id = resolved
        questions = [
            DecisionQuestionSpec(
                question_id=f"tag_{idx}",
                type=DecisionQuestionType.NOUL,
                instructions=f"Does this catalog item belong to tag '{tag}'?",
                noul_true_description=f"Item matches category or tag '{tag}'",
                noul_false_description=f"Item is unrelated to '{tag}'",
            )
            for idx, tag in enumerate(cleaned_tags)
        ]

        tags_by_item: dict[str, list[str]] = {}
        for item in items_to_tag:
            context = " | ".join(
                part
                for part in (
                    item.title or "",
                    item.summary or "",
                    item.description or "",
                    json.dumps(item.attributes, ensure_ascii=False) if item.attributes else "",
                    ", ".join(item.media_asset_ids),
                )
                if part
            ) or item.item_id
            try:
                dec_resp = await self.gateway.evaluate_decision(
                    DecisionEvaluationRequest(
                        site_id=site_id,
                        widget_id="catalog-tag-classifier",
                        plane=InferencePlane.CONTROL_PLANE,
                        provider=dec_provider,
                        connection_id=dec_conn_id,
                        model_name=dec_model,
                        input_text=context[:4000],
                        questions=questions,
                        use_cache=False,
                    )
                )
                selected = [
                    cleaned_tags[idx]
                    for idx, _tag in enumerate(cleaned_tags)
                    if (ans := dec_resp.answers.get(f"tag_{idx}")) is not None
                    and ans.winning_option.upper() == "YES"
                ]
                if not selected:
                    best_idx = max(
                        range(len(cleaned_tags)),
                        key=lambda i: (
                            dec_resp.answers[f"tag_{i}"].normalized_score
                            if f"tag_{i}" in dec_resp.answers
                            else 0.0
                        ),
                    )
                    selected = [cleaned_tags[best_idx]]
                tags_by_item[item.item_id] = selected[:6]
            except (ProviderExecutionError, httpx.HTTPError, ValueError) as exc:
                logger.warning("System 1 tag classification failed for %s: %s", item.item_id, exc)
        return tags_by_item, bool(tags_by_item)

    async def _classify_category_with_system1(
        self,
        *,
        site_id: str,
        items_to_categorize: list[CatalogItem],
        allowed_categories: list[str],
        decision_connection_id: str | None,
    ) -> tuple[dict[str, str], bool]:
        cleaned_cats = [c.strip() for c in allowed_categories if c.strip()][:20]
        if not cleaned_cats or not items_to_categorize:
            return {}, False
        if len(cleaned_cats) == 1:
            return {it.item_id: cleaned_cats[0][:120] for it in items_to_categorize}, True
        resolved = self._resolve_decision_for_tags(decision_connection_id)
        if resolved is None:
            return {}, False

        dec_provider, dec_model, dec_conn_id = resolved
        option_to_cat = {f"cat_{idx}": cat for idx, cat in enumerate(cleaned_cats)}
        lower_to_cat = {cat.lower(): cat for cat in cleaned_cats}
        question = DecisionQuestionSpec(
            question_id="category_choice",
            type=DecisionQuestionType.CHOICE,
            instructions=(
                "Select the single most accurate category option for this catalog item."
            ),
            choice_criteria={
                opt_id: f"Item belongs to category '{cat}'"
                for opt_id, cat in option_to_cat.items()
            },
        )
        cats_by_item: dict[str, str] = {}
        for item in items_to_categorize:
            context = " | ".join(
                part
                for part in (
                    item.title or "",
                    item.category or "",
                    item.summary or "",
                    item.description or "",
                    ", ".join(item.tags),
                )
                if part
            ) or item.item_id
            try:
                dec_resp = await self.gateway.evaluate_decision(
                    DecisionEvaluationRequest(
                        site_id=site_id,
                        widget_id="catalog-category-classifier",
                        plane=InferencePlane.CONTROL_PLANE,
                        provider=dec_provider,
                        connection_id=dec_conn_id,
                        model_name=dec_model,
                        input_text=context[:4000],
                        questions=[question],
                        use_cache=False,
                    )
                )
                ans = dec_resp.answers.get("category_choice")
                if ans is not None and ans.winning_option.strip():
                    raw_win = ans.winning_option.strip()
                    mapped = option_to_cat.get(raw_win) or lower_to_cat.get(raw_win.lower())
                    if mapped:
                        cats_by_item[item.item_id] = mapped[:120]
            except (ProviderExecutionError, httpx.HTTPError, ValueError) as exc:
                logger.warning("System 1 category classification failed for %s: %s", item.item_id, exc)
        return cats_by_item, bool(cats_by_item)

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

        target_set = set(body.target_columns)
        selected_ids = set(body.item_ids)
        candidates = [
            it for it in listing.items if not selected_ids or it.item_id in selected_ids
        ]
        items_needing_work: list[tuple[CatalogItem, list[CatalogGeneratableField]]] = []
        for item in candidates:
            cols_for_item = [
                col
                for col in body.target_columns
                if not body.only_empty_fields or self._is_catalog_field_empty(item, col)
            ]
            if cols_for_item:
                items_needing_work.append((item, cols_for_item))

        if not items_needing_work and not body.allow_new_items:
            return CatalogBatchGenerateResponse(
                site_id=site_id,
                collection_name=listing.collection_name,
                dry_run=body.dry_run,
                updated_items=[],
                created_items=[],
                changes=[],
                items_processed=0,
                items_created=0,
                fields_filled=0,
                used_decision_model_for_tags=False,
                used_decision_model_for_category=False,
                provider_used="none",
                model_used="none",
            )

        system1_tags_map: dict[str, list[str]] = {}
        used_decision_for_tags = False
        if CatalogGeneratableField.TAGS in target_set and body.allowed_tags and items_needing_work:
            items_needing_tags = [
                it for it, cols in items_needing_work if CatalogGeneratableField.TAGS in cols
            ]
            system1_tags_map, used_decision_for_tags = await self._classify_tags_with_system1(
                site_id=site_id,
                items_to_tag=items_needing_tags,
                allowed_tags=body.allowed_tags,
                decision_connection_id=decision_conn_id,
            )

        system1_category_map: dict[str, str] = {}
        used_decision_for_category = False
        if (
            CatalogGeneratableField.CATEGORY in target_set
            and body.allowed_categories
            and items_needing_work
        ):
            items_needing_cat = [
                it for it, cols in items_needing_work if CatalogGeneratableField.CATEGORY in cols
            ]
            system1_category_map, used_decision_for_category = (
                await self._classify_category_with_system1(
                    site_id=site_id,
                    items_to_categorize=items_needing_cat,
                    allowed_categories=body.allowed_categories,
                    decision_connection_id=decision_conn_id,
                )
            )

        generative_items_payload: list[dict[str, Any]] = []
        multimodal_refs: list[MultimodalAttachment] = []
        for item, cols_for_item in items_needing_work:
            gen_cols = [
                c.value
                for c in cols_for_item
                if not (c == CatalogGeneratableField.TAGS and item.item_id in system1_tags_map)
                and not (
                    c == CatalogGeneratableField.CATEGORY and item.item_id in system1_category_map
                )
            ]
            if not gen_cols:
                continue
            item_media_info: list[dict[str, str]] = []
            for asset_id in item.media_asset_ids:
                ref = media_by_id.get(asset_id)
                if ref is None:
                    ref = await self._resolve_media_asset_ref(site_id, asset_id, spec=spec)
                    if ref is not None:
                        media_by_id[asset_id] = ref
                if ref is None:
                    continue
                item_media_info.append(
                    {
                        "asset_id": ref.asset_id,
                        "mime_type": ref.mime_type,
                        "alt_text": ref.alt_text_es if body.locale == LocaleCode.ES else ref.alt_text_en,
                        "proxy_url": f"/api/sites/{site_id}/media/{ref.asset_id}",
                    }
                )
                if (
                    self.media_service is not None
                    and ref.mime_type.startswith("image/")
                    and len(multimodal_refs) < 6
                ):
                    try:
                        signed_get = await self.media_service.generate_signed_get_url_async(
                            ref.gcs_object_path, expires_in_seconds=600
                        )
                        if signed_get.startswith("https://"):
                            multimodal_refs.append(
                                MultimodalAttachment(
                                    source_id=ref.asset_id,
                                    mime_type=ref.mime_type,
                                    gcs_object_path=ref.gcs_object_path,
                                    cdn_url=signed_get,
                                    alt_text=ref.alt_text_es,
                                )
                            )
                    except Exception as exc:
                        logger.debug(
                            "Skipping signed GET preview for catalog media %s: %s",
                            ref.asset_id,
                            exc,
                        )
            generative_items_payload.append(
                {
                    "item_id": item.item_id,
                    "columns_to_fill": gen_cols,
                    "existing_fields": {
                        "title": item.title,
                        "category": item.category,
                        "summary": item.summary,
                        "description": item.description,
                        "url": item.url,
                        "tags": item.tags,
                        "attributes": item.attributes,
                    },
                    "attached_media": item_media_info,
                }
            )

        ai_results_by_id: dict[str, dict[str, Any]] = {}
        raw_new_items: list[dict[str, Any]] = []
        provider_used = "system1"
        model_used = "decision-tag-classifier"

        if generative_items_payload or body.allow_new_items:
            skills = SkillRegistry()
            system_instruction = ControlPlaneStructuredHarness.hardened_json_system_instruction(
                skills.build_system_instruction(
                    HarnessSkillId.CATALOG_MULTIMODAL,
                    include_output_contract=True,
                )
            )
            prompt_parts = [
                f"Generate catalog fields in locale '{body.locale.value}' for site '{site_id}' (collection '{listing.collection_name}').",
                f"Extra admin instructions: {body.instructions or 'None'}",
                f"Allowed categories vocabulary (if non-empty): {json.dumps(body.allowed_categories, ensure_ascii=False)}",
                f"Allowed tags vocabulary (if non-empty): {json.dumps(body.allowed_tags, ensure_ascii=False)}",
            ]
            if generative_items_payload:
                prompt_parts.append(
                    "Items to enrich (fill ONLY columns listed in columns_to_fill):\n"
                    f"{ControlPlaneStructuredHarness.wrap_untrusted_source('catalog_batch', json.dumps(generative_items_payload, ensure_ascii=False))}"
                )
            else:
                prompt_parts.append('Return "items": [] since no existing items require enrichment.')

            if body.allow_new_items:
                site_title = (
                    bp.site_title
                    if bp is not None
                    else (spec.pages[0].title if spec is not None and spec.pages else site_id)
                )
                site_description = (
                    (bp.site_description or bp.general_instructions)
                    if bp is not None
                    else (spec.pages[0].subtitle if spec is not None and spec.pages else "")
                )
                existing_catalog_titles = [
                    {
                        "title": (it.title or "").strip(),
                        "category": (it.category or "").strip(),
                    }
                    for it in listing.items
                    if (it.title or "").strip()
                ]
                site_ctx = {
                    "site_title": site_title,
                    "site_description": site_description[:1200],
                    "collection_name": listing.collection_name,
                    "existing_catalog_titles": existing_catalog_titles,
                }
                requested_cols = [c.value for c in body.target_columns]
                prompt_parts.append(
                    f"Propose up to {body.new_items_count} brand-new non-duplicate catalog items in key \"new_items\" "
                    f"(locale '{body.locale.value}'). Always provide a concise unique \"title\" and populate the requested "
                    f"target_columns {json.dumps(requested_cols, ensure_ascii=False)}. Never repeat titles in existing_catalog_titles.\n"
                    f"{ControlPlaneStructuredHarness.wrap_untrusted_source('site_catalog_context', json.dumps(site_ctx, ensure_ascii=False))}"
                )
            prompt = "\n".join(prompt_parts)
            conn = self._resolve_creation_connection_for_site(
                site_id=site_id, connection_id=creation_conn_id
            )
            if conn is not None:
                provider = GenerativeProvider(conn.provider)
                resolved_model = conn.model_name
                effort = conn.reasoning_effort
                conn_id_final = conn.connection_id
            else:
                provider = self.settings.creation_default_provider
                resolved_model = self.settings.creation_default_model
                effort = self.settings.creation_default_effort
                conn_id_final = None
            if not (resolved_model or "").strip():
                raise DomainError(
                    "No generative model configured for catalog batch generation.",
                    status_code=422,
                    error_code="missing_prerequisites",
                    details={"missing": ["MODEL_NAME"]},
                )
            effort = clamp_reasoning_effort(
                resolved_model,
                effort,
                model_tier=ModelTier.LOW,
                provider=provider.value,
            )
            synth_req = GenerativeSynthesisRequest(
                site_id=site_id,
                widget_id="catalog-batch-generate",
                plane=InferencePlane.CONTROL_PLANE,
                provider=provider,
                connection_id=conn_id_final,
                model_name=resolved_model,
                model_tier=ModelTier.LOW,
                reasoning_effort=effort,
                system_instruction=system_instruction,
                prompt=prompt,
                multimodal_refs=multimodal_refs,
                response_locale=body.locale,
                temperature=0.2,
                max_output_tokens=4096 if body.allow_new_items else 2048,
                fallback_providers=[],
                use_cache=False,
            )
            parsed, synth_resp = await ControlPlaneStructuredHarness.invoke_json_with_repair(
                self.gateway, synth_req
            )
            provider_used = synth_resp.provider_used.value
            model_used = synth_resp.model_used
            raw_out = parsed.get("items") if isinstance(parsed, dict) else None
            if isinstance(raw_out, list):
                for entry in raw_out:
                    if isinstance(entry, dict) and entry.get("item_id"):
                        ai_results_by_id[str(entry["item_id"])] = entry
            raw_new = parsed.get("new_items") if isinstance(parsed, dict) else None
            if body.allow_new_items and isinstance(raw_new, list):
                raw_new_items = [entry for entry in raw_new if isinstance(entry, dict)]

        now = datetime.now(UTC)
        updated_items: list[CatalogItem] = []
        created_items: list[CatalogItem] = []
        changes: list[CatalogBatchFieldDiff] = []
        fields_filled = 0

        remote = self.firestore.is_remote_enabled()
        catalog_writes: list[dict[str, Any]] = []
        for item, cols_for_item in items_needing_work:
            col_set = set(cols_for_item)
            updates: dict[str, Any] = {}
            ai_entry = ai_results_by_id.get(item.item_id, {})
            item_label = (item.title or item.item_id).strip() or item.item_id

            if CatalogGeneratableField.TITLE in col_set and isinstance(ai_entry.get("title"), str):
                val = ai_entry["title"].strip()[:256]
                if val and val != (item.title or ""):
                    updates["title"] = val
                    fields_filled += 1
                    changes.append(
                        CatalogBatchFieldDiff(
                            item_id=item.item_id,
                            item_label=item_label,
                            field=CatalogGeneratableField.TITLE,
                            before_value=item.title or "",
                            after_value=val,
                        )
                    )
            if CatalogGeneratableField.CATEGORY in col_set:
                new_cat = ""
                if item.item_id in system1_category_map:
                    new_cat = system1_category_map[item.item_id]
                elif isinstance(ai_entry.get("category"), str):
                    new_cat = ai_entry["category"].strip()[:120]
                    if body.allowed_categories:
                        allowed_cat_map = {c.strip().lower(): c.strip() for c in body.allowed_categories if c.strip()}
                        if new_cat.lower() in allowed_cat_map:
                            new_cat = allowed_cat_map[new_cat.lower()]
                if new_cat and new_cat != (item.category or ""):
                    updates["category"] = new_cat
                    fields_filled += 1
                    changes.append(
                        CatalogBatchFieldDiff(
                            item_id=item.item_id,
                            item_label=item_label,
                            field=CatalogGeneratableField.CATEGORY,
                            before_value=item.category or "",
                            after_value=new_cat,
                        )
                    )
            if CatalogGeneratableField.SUMMARY in col_set and isinstance(ai_entry.get("summary"), str):
                val = ai_entry["summary"].strip()[:4000]
                if val and val != (item.summary or ""):
                    updates["summary"] = val
                    fields_filled += 1
                    changes.append(
                        CatalogBatchFieldDiff(
                            item_id=item.item_id,
                            item_label=item_label,
                            field=CatalogGeneratableField.SUMMARY,
                            before_value=item.summary or "",
                            after_value=val,
                        )
                    )
            if CatalogGeneratableField.DESCRIPTION in col_set and isinstance(ai_entry.get("description"), str):
                val = ai_entry["description"].strip()[:10000]
                if val and val != (item.description or ""):
                    updates["description"] = val
                    fields_filled += 1
                    changes.append(
                        CatalogBatchFieldDiff(
                            item_id=item.item_id,
                            item_label=item_label,
                            field=CatalogGeneratableField.DESCRIPTION,
                            before_value=item.description or "",
                            after_value=val,
                        )
                    )
            if CatalogGeneratableField.URL in col_set and isinstance(ai_entry.get("url"), str):
                val = ai_entry["url"].strip()[:2048]
                if val and val != (item.url or ""):
                    updates["url"] = val
                    fields_filled += 1
                    changes.append(
                        CatalogBatchFieldDiff(
                            item_id=item.item_id,
                            item_label=item_label,
                            field=CatalogGeneratableField.URL,
                            before_value=item.url or "",
                            after_value=val,
                        )
                    )
            if CatalogGeneratableField.TAGS in col_set:
                if item.item_id in system1_tags_map:
                    new_tags = system1_tags_map[item.item_id]
                elif isinstance(ai_entry.get("tags"), list):
                    new_tags = [str(t).strip() for t in ai_entry["tags"] if str(t).strip()][:12]
                    if body.allowed_tags:
                        allowed_map = {t.lower(): t for t in body.allowed_tags}
                        new_tags = [allowed_map[t.lower()] for t in new_tags if t.lower() in allowed_map]
                else:
                    new_tags = []
                if new_tags and new_tags != list(item.tags):
                    updates["tags"] = new_tags
                    fields_filled += 1
                    changes.append(
                        CatalogBatchFieldDiff(
                            item_id=item.item_id,
                            item_label=item_label,
                            field=CatalogGeneratableField.TAGS,
                            before_value=", ".join(item.tags),
                            after_value=", ".join(new_tags),
                        )
                    )
            if CatalogGeneratableField.ATTRIBUTES in col_set and isinstance(ai_entry.get("attributes"), dict):
                cleaned_attrs = {str(k): v for k, v in ai_entry["attributes"].items() if str(k).strip()}
                if cleaned_attrs:
                    merged_attrs = {**item.attributes, **cleaned_attrs}
                    if merged_attrs != item.attributes:
                        updates["attributes"] = merged_attrs
                        fields_filled += 1
                        changes.append(
                            CatalogBatchFieldDiff(
                                item_id=item.item_id,
                                item_label=item_label,
                                field=CatalogGeneratableField.ATTRIBUTES,
                                before_value=json.dumps(item.attributes, ensure_ascii=False)
                                if item.attributes
                                else "",
                                after_value=json.dumps(merged_attrs, ensure_ascii=False),
                            )
                        )

            if updates:
                updates["updated_at"] = now
                updated = item.model_copy(update=updates)
            else:
                updated = item
            updated_items.append(updated)
            if not body.dry_run:
                rec = self._catalog_item_to_record(updated)
                self._upsert_in_memory_collection_record(site_id, listing.collection_name, rec)
                if remote:
                    catalog_writes.append(
                        self.firestore.build_update_write(
                            firestore_collection_item_doc_path(
                                site_id, listing.collection_name, updated.item_id
                            ),
                            rec,
                        )
                    )
                await self._sync_catalog_item_into_blueprint(site_id, updated)

        if body.allow_new_items and raw_new_items:
            existing_titles_lower = {
                (it.title or "").strip().lower()
                for it in listing.items
                if (it.title or "").strip()
            }
            seen_new_titles: set[str] = set()
            allowed_cat_map = {
                c.strip().lower(): c.strip()
                for c in body.allowed_categories
                if c.strip()
            }
            allowed_tag_map = {t.strip().lower(): t.strip() for t in body.allowed_tags if t.strip()}

            candidate_new_items: list[CatalogItem] = []
            for entry in raw_new_items:
                if len(candidate_new_items) >= body.new_items_count:
                    break
                title_val = (
                    entry["title"].strip()[:256]
                    if isinstance(entry.get("title"), str)
                    else ""
                )
                title_key = title_val.lower()
                if title_key and (
                    title_key in existing_titles_lower or title_key in seen_new_titles
                ):
                    continue

                cat_val = (
                    entry["category"].strip()[:120]
                    if isinstance(entry.get("category"), str)
                    else ""
                )
                if cat_val and allowed_cat_map and cat_val.lower() in allowed_cat_map:
                    cat_val = allowed_cat_map[cat_val.lower()]
                summary_val = (
                    entry["summary"].strip()[:4000]
                    if isinstance(entry.get("summary"), str)
                    else ""
                )
                desc_val = (
                    entry["description"].strip()[:10000]
                    if isinstance(entry.get("description"), str)
                    else ""
                )
                url_val = (
                    entry["url"].strip()[:2048]
                    if isinstance(entry.get("url"), str)
                    else ""
                )
                raw_tags = entry.get("tags")
                tags_val = (
                    [str(t).strip() for t in raw_tags if str(t).strip()][:12]
                    if isinstance(raw_tags, list)
                    else []
                )
                if tags_val and allowed_tag_map:
                    tags_val = [
                        allowed_tag_map[t.lower()]
                        for t in tags_val
                        if t.lower() in allowed_tag_map
                    ]
                raw_attrs = entry.get("attributes")
                attrs_val = (
                    {str(k).strip(): v for k, v in raw_attrs.items() if str(k).strip()}
                    if isinstance(raw_attrs, dict)
                    else {}
                )
                raw_media = entry.get("media_asset_ids")
                media_ids_val = (
                    [
                        str(mid).strip()
                        for mid in raw_media
                        if isinstance(mid, str) and str(mid).strip() in media_by_id
                    ]
                    if isinstance(raw_media, list)
                    else []
                )

                if not any(
                    [title_val, cat_val, summary_val, desc_val, url_val, tags_val, attrs_val]
                ):
                    continue
                if title_key:
                    seen_new_titles.add(title_key)

                candidate_new_items.append(
                    CatalogItem(
                        item_id=f"ai-{uuid.uuid4().hex[:10]}",
                        collection_name=listing.collection_name,
                        title=title_val or None,
                        category=cat_val or None,
                        summary=summary_val or None,
                        description=desc_val or None,
                        url=url_val or None,
                        tags=tags_val,
                        media_asset_ids=media_ids_val,
                        attributes=attrs_val,
                        manually_edited=False,
                        updated_at=now,
                    )
                )

            if candidate_new_items:
                new_cat_map: dict[str, str] = {}
                if CatalogGeneratableField.CATEGORY in target_set and body.allowed_categories:
                    new_cat_map, new_cat_used = await self._classify_category_with_system1(
                        site_id=site_id,
                        items_to_categorize=candidate_new_items,
                        allowed_categories=body.allowed_categories,
                        decision_connection_id=decision_conn_id,
                    )
                    used_decision_for_category = used_decision_for_category or new_cat_used

                new_tags_map: dict[str, list[str]] = {}
                if CatalogGeneratableField.TAGS in target_set and body.allowed_tags:
                    new_tags_map, new_tags_used = await self._classify_tags_with_system1(
                        site_id=site_id,
                        items_to_tag=candidate_new_items,
                        allowed_tags=body.allowed_tags,
                        decision_connection_id=decision_conn_id,
                    )
                    used_decision_for_tags = used_decision_for_tags or new_tags_used

                for new_item in candidate_new_items:
                    item_updates: dict[str, Any] = {}
                    if new_item.item_id in new_cat_map:
                        item_updates["category"] = new_cat_map[new_item.item_id]
                    if new_item.item_id in new_tags_map:
                        item_updates["tags"] = new_tags_map[new_item.item_id]
                    finalized = (
                        new_item.model_copy(update=item_updates) if item_updates else new_item
                    )
                    created_items.append(finalized)

                    item_label = (finalized.title or finalized.item_id).strip() or finalized.item_id
                    field_values: list[tuple[CatalogGeneratableField, str]] = [
                        (CatalogGeneratableField.TITLE, finalized.title or ""),
                        (CatalogGeneratableField.CATEGORY, finalized.category or ""),
                        (CatalogGeneratableField.SUMMARY, finalized.summary or ""),
                        (CatalogGeneratableField.DESCRIPTION, finalized.description or ""),
                        (CatalogGeneratableField.URL, finalized.url or ""),
                        (CatalogGeneratableField.TAGS, ", ".join(finalized.tags)),
                        (
                            CatalogGeneratableField.ATTRIBUTES,
                            json.dumps(finalized.attributes, ensure_ascii=False)
                            if finalized.attributes
                            else "",
                        ),
                    ]
                    for field_enum, field_str in field_values:
                        if field_str.strip():
                            fields_filled += 1
                            changes.append(
                                CatalogBatchFieldDiff(
                                    item_id=finalized.item_id,
                                    item_label=item_label,
                                    field=field_enum,
                                    before_value="",
                                    after_value=field_str,
                                    is_new_item=True,
                                )
                            )

                    if not body.dry_run:
                        rec = self._catalog_item_to_record(finalized)
                        self._upsert_in_memory_collection_record(
                            site_id, listing.collection_name, rec
                        )
                        if remote:
                            catalog_writes.append(
                                self.firestore.build_update_write(
                                    firestore_collection_item_doc_path(
                                        site_id, listing.collection_name, finalized.item_id
                                    ),
                                    rec,
                                )
                            )
                        await self._sync_catalog_item_into_blueprint(site_id, finalized)

        if not body.dry_run and remote and catalog_writes:
            await self.firestore.commit_writes(catalog_writes)

        return CatalogBatchGenerateResponse(
            site_id=site_id,
            collection_name=listing.collection_name,
            dry_run=body.dry_run,
            updated_items=updated_items,
            created_items=created_items,
            changes=changes,
            items_processed=len(updated_items) + len(created_items),
            items_created=len(created_items),
            fields_filled=fields_filled,
            used_decision_model_for_tags=used_decision_for_tags,
            used_decision_model_for_category=used_decision_for_category,
            provider_used=provider_used,
            model_used=model_used,
        )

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

        sources_by_id: dict[str, ContextSource] = {}
        if bp is not None:
            for s in [*bp.general_reference_sources, *bp.sources]:
                sources_by_id[s.source_id] = s
            for sec in bp.sections:
                for s in sec.reference_sources:
                    sources_by_id.setdefault(s.source_id, s)
            for ssec in bp.special_sections:
                for s in ssec.reference_sources:
                    sources_by_id.setdefault(s.source_id, s)
        elif spec is not None:
            for s in spec.sources:
                sources_by_id[s.source_id] = s
        sources = list(sources_by_id.values())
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

    async def query_site_rag(
        self,
        site_id: str,
        query: str,
        top_k: int = 4,
        *,
        connection_id: str | None = None,
        connection_ids: list[str] | None = None,
        section_id: str | None = None,
        rag_index_id: str | None = None,
        include_sync_sources: bool = True,
        plane: InferencePlane = InferencePlane.CONTROL_PLANE,
        client_ip: str = "global",
    ) -> list[str]:
        """Execute strict Firestore :runQuery findNearest in GCP or local cosine in emulator/memory."""
        if site_id not in self.registry.blueprints and site_id not in self.registry.specs:
            hydrated = await self._hydrate_site_from_firestore(site_id)
            if not hydrated:
                raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        bounded_k = max(1, min(top_k, 20))
        spec = self.registry.specs.get(site_id)
        bp = self.registry.blueprints.get(site_id)
        if bp is None and spec is not None:
            bp = self.registry.plans.get(spec.blueprint_id)
        sync_section_ids: list[str] = (
            [
                sec.section_id
                for sec in bp.special_sections
                if sec.kind == SpecialSectionKind.SYNC_SOURCES
                and sec.section_id != section_id
            ]
            if (include_sync_sources and bp is not None)
            else []
        )
        effective_pool = list(
            dict.fromkeys(
                c
                for c in (
                    connection_id,
                    *(connection_ids or ()),
                    *(spec.web_connection_ids if spec else ()),
                    *(bp.web_connection_ids if bp else ()),
                    (spec.web_connection_id if spec else None),
                    (bp.web_connection_id if bp else None),
                )
                if c
            )
        )[:3]
        effective_conn_id = effective_pool[0] if effective_pool else None

        # Strict managed GCP Firestore path: server-side :runQuery findNearest without full scan
        if self.firestore.is_production_gcp():
            emb_resp = await self.gateway.generate_embeddings(
                EmbeddingRequest(
                    site_id=site_id,
                    plane=plane,
                    client_ip=client_ip,
                    connection_id=effective_conn_id,
                    connection_ids=effective_pool,
                    texts=[query],
                )
            )
            query_vector = emb_resp.vectors[0] if emb_resp.vectors else []
            if section_id and sync_section_ids:
                query_coros = [
                    self.firestore.find_nearest_rag_chunks(
                        site_id,
                        query_vector,
                        top_k=bounded_k,
                        section_id=section_id,
                        rag_index_id=rag_index_id,
                    ),
                    *(
                        self.firestore.find_nearest_rag_chunks(
                            site_id,
                            query_vector,
                            top_k=bounded_k,
                            section_id=sync_sec_id,
                            rag_index_id=None,
                        )
                        for sync_sec_id in sync_section_ids[:4]
                    ),
                ]
                result_groups = await asyncio.gather(*query_coros)
                merged_by_id: dict[str, dict[str, Any]] = {}
                ordered_candidates: list[dict[str, Any]] = []
                # Interleave synced chunks and section chunks so fresh synced facts are prioritized when embeddings aren't returned
                max_len = max((len(g) for g in result_groups), default=0)
                for idx in range(max_len):
                    for grp in reversed(result_groups):
                        if idx < len(grp):
                            doc = grp[idx]
                            cid = str(doc.get("chunk_id") or id(doc))
                            if cid not in merged_by_id:
                                merged_by_id[cid] = doc
                                ordered_candidates.append(doc)
                if all(isinstance(d.get("embedding"), list) and d.get("embedding") for d in ordered_candidates):
                    ordered_candidates.sort(
                        key=lambda d: _cosine_similarity(
                            query_vector, [float(x) for x in (d.get("embedding") or [])]
                        ),
                        reverse=True,
                    )
                return [str(chunk.get("text", "")) for chunk in ordered_candidates[:bounded_k]]

            nearest = await self.firestore.find_nearest_rag_chunks(
                site_id,
                query_vector,
                top_k=bounded_k,
                section_id=section_id,
                rag_index_id=rag_index_id,
            )
            return [str(chunk.get("text", "")) for chunk in nearest]

        chunks = self.registry.rag_chunks.get(site_id)
        if not chunks and self.firestore.is_remote_enabled():
            chunks = await self.firestore.list_documents(f"sites/{site_id}/rag_chunks")
            if chunks:
                self.registry.rag_chunks[site_id] = chunks

        if not chunks:
            return []

        if section_id:
            allowed_sec_ids = {section_id, *sync_section_ids}
            chunks = [
                c
                for c in chunks
                if str(c.get("section_id") or "") in allowed_sec_ids
            ]
        elif rag_index_id and rag_index_id != "rag_chunks":
            allowed_rag_ids = {rag_index_id, *(f"sync_{sid}" for sid in sync_section_ids)}
            scoped = [
                c
                for c in chunks
                if str(c.get("rag_index_id") or "") in allowed_rag_ids
            ]
            if scoped:
                chunks = scoped

        if not chunks:
            return []

        emb_resp = await self.gateway.generate_embeddings(
            EmbeddingRequest(
                site_id=site_id,
                plane=plane,
                client_ip=client_ip,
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
    ) -> None:
        """Upsert live extracted records (e.g., GitHub projects, markdown.new news) into Firestore."""
        if not extracted.from_live_source or not extracted.structured_items or not collection_names:
            return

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
            key = str(item.get("id") or item.get("title") or "")
            if key:
                by_key[key] = item

        remote = self.firestore.is_remote_enabled()
        writes: list[dict[str, Any]] = []
        for idx, new_item in enumerate(extracted.structured_items):
            item_id = str(new_item.get("id") or f"{source.source_id}-{idx}")
            by_key[item_id] = new_item
            if remote:
                writes.append(
                    self.firestore.build_update_write(
                        firestore_collection_item_doc_path(site_id, target_col, item_id),
                        new_item,
                    )
                )

        if remote and writes:
            await self.firestore.commit_writes(writes)
        site_cols[target_col] = list(by_key.values())

    async def sync_site(
        self,
        site_id: str,
        body: SyncSiteRequest,
        *,
        notify_telegram: bool = True,
    ) -> SyncSiteResponse:
        """Detect ETag/SHA-256 deltas on site sources and recompute only changed chunk embeddings."""
        if site_id not in self.registry.blueprints and site_id not in self.registry.specs:
            hydrated = await self._hydrate_site_from_firestore(site_id)
            if not hydrated:
                raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        if self.vault_service is not None:
            await self.vault_service.ensure_hydrated()

        bp = self.registry.blueprints.get(site_id)
        spec = self.registry.specs.get(site_id)
        if bp is None and spec is not None:
            bp = self.registry.plans.get(spec.blueprint_id)
        collection_names = (
            [c.collection_name for c in bp.collections]
            if bp
            else ([c.collection_name for c in spec.collections] if spec else [])
        )

        # Collect all v1/v2/v3/v4 non-sync_sources sources (deduplicated by source_id)
        sync_sections = [
            sec
            for sec in (bp.special_sections if bp else [])
            if sec.kind == SpecialSectionKind.SYNC_SOURCES
            and sec.sync_config is not None
            and sec.sync_config.source_urls
        ]
        sync_section_source_ids: set[str] = {
            src.source_id
            for sec in sync_sections
            if sec.sync_config is not None
            for src in sec.sync_config.source_urls
        }

        sources_by_id: dict[str, ContextSource] = {}
        source_scope_by_id: dict[str, tuple[str | None, str | None]] = {}
        if bp is not None:
            for src in [*bp.sources, *bp.general_reference_sources]:
                if src.source_id not in sync_section_source_ids and src.source_id not in sources_by_id:
                    sources_by_id[src.source_id] = src
                    source_scope_by_id[src.source_id] = (None, None)
            for sec in bp.special_sections:
                if sec.kind == SpecialSectionKind.SYNC_SOURCES:
                    continue
                rag_idx_id = (
                    sec.rag_config.rag_index_id
                    if sec.rag_config and sec.rag_config.rag_index_id
                    else None
                )
                for src in sec.reference_sources:
                    if src.source_id not in sync_section_source_ids and src.source_id not in sources_by_id:
                        sources_by_id[src.source_id] = src
                        source_scope_by_id[src.source_id] = (sec.section_id, rag_idx_id)

        sources = list(sources_by_id.values())
        target_sources = (
            [s for s in sources if s.source_id in body.source_ids] if body.source_ids else sources
        )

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
        failed_sources = 0
        patched_blocks = 0
        source_results: list[SourceSyncDetail] = []
        warnings: list[str] = []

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

            if not extracted.from_live_source and extracted.fetch_error:
                failed_sources += 1
                source_results.append(
                    SourceSyncDetail(
                        source_id=src.source_id,
                        url=src.uri_or_ref,
                        status="failed",
                        extractor=extracted.extractor_used,
                        http_status=extracted.http_status,
                        items_extracted=0,
                        error=extracted.fetch_error,
                    )
                )
                continue

            # Stage 1: HTTP 304 Not Modified -> 0 embeddings, 0 DB writes
            if extracted.not_modified and not body.force:
                if extracted.etag:
                    fingerprints[src.source_id] = f"{extracted.etag}:{prev_sha}"
                if extracted.last_modified:
                    last_mods[src.source_id] = extracted.last_modified
                spec_sigs[src.source_id] = cur_spec_sig
                skipped += 1
                source_results.append(
                    SourceSyncDetail(
                        source_id=src.source_id,
                        url=src.uri_or_ref,
                        status="unchanged_304",
                        extractor=extracted.extractor_used,
                        http_status=extracted.http_status or 304,
                    )
                )
                continue

            # Stage 2: Per-chunk SHA-256 comparison after dynamic noise removal
            existing_for_source = {
                str(c.get("chunk_id")): c
                for c in existing_chunks
                if c.get("source_id") == src.source_id
            }

            sec_id, rag_idx_id = source_scope_by_id.get(src.source_id, (None, None))
            delta_chunks: list[dict[str, Any]] = []
            for chunk in extracted.chunks:
                prev_chunk = existing_for_source.get(chunk.chunk_id)
                prev_chunk_sha = str(prev_chunk.get("content_sha256", "")) if prev_chunk else ""
                if body.force or prev_chunk is None or prev_chunk_sha != chunk.content_sha256:
                    chunk_doc: dict[str, Any] = {
                        "chunk_id": chunk.chunk_id,
                        "site_id": site_id,
                        "source_id": src.source_id,
                        "section_title": chunk.section_title,
                        "text": chunk.text,
                        "content_sha256": chunk.content_sha256,
                    }
                    if sec_id:
                        chunk_doc["section_id"] = sec_id
                    if rag_idx_id:
                        chunk_doc["rag_index_id"] = rag_idx_id
                    delta_chunks.append(chunk_doc)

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
                source_results.append(
                    SourceSyncDetail(
                        source_id=src.source_id,
                        url=src.uri_or_ref,
                        status="unchanged_sha",
                        extractor=extracted.extractor_used,
                        http_status=extracted.http_status,
                    )
                )
                continue

            updated += 1
            fingerprints[src.source_id] = f"{new_etag}:{extracted.content_sha256}"
            if extracted.last_modified:
                last_mods[src.source_id] = extracted.last_modified
            spec_sigs[src.source_id] = cur_spec_sig
            replaced_source_ids.add(src.source_id)
            retained_chunk_ids_by_source[src.source_id] = {c.chunk_id for c in extracted.chunks}
            changed_chunks.extend(delta_chunks)
            source_results.append(
                SourceSyncDetail(
                    source_id=src.source_id,
                    url=src.uri_or_ref,
                    status="updated",
                    extractor=extracted.extractor_used,
                    http_status=extracted.http_status,
                    items_extracted=len(extracted.structured_items),
                )
            )

            await self._populate_extracted_collections(
                site_id, collection_names, src, extracted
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

        total_checked = len(target_sources)
        failed_sections: list[dict[str, Any]] = []
        if spec is not None and sync_sections:
            for sec in sync_sections:
                sec_urls = sec.sync_config.source_urls if sec.sync_config else []
                if body.source_ids and not any(u.source_id in body.source_ids for u in sec_urls):
                    continue
                sec_res = await self.sync_sync_sources_section(
                    site_id,
                    sec.section_id,
                    force=body.force,
                    notify_telegram=False,
                )
                total_checked += int(sec_res.get("checked_sources", len(sec_urls)))
                updated += int(sec_res.get("updated_sources", 0))
                skipped += int(sec_res.get("skipped_unchanged", 0))
                failed_sources += int(sec_res.get("failed_sources", 0))
                patched_blocks += int(sec_res.get("patched_blocks", 0))
                embeddings_recomputed += int(sec_res.get("embeddings_recomputed", 0))
                for raw_sr in sec_res.get("source_results") or []:
                    if isinstance(raw_sr, SourceSyncDetail):
                        source_results.append(raw_sr)
                    elif isinstance(raw_sr, dict):
                        source_results.append(SourceSyncDetail.model_validate(raw_sr))
                for w in sec_res.get("warnings") or []:
                    if isinstance(w, str) and w not in warnings:
                        warnings.append(w)
                if sec_res.get("status") == "failed":
                    reason = str(sec_res.get("reason") or "unknown")
                    failed_sections.append(
                        {"section_id": sec.section_id, "reason": reason}
                    )
                    logger.warning(
                        "sync_site: sync_sources section '%s' failed for site '%s': %s",
                        sec.section_id,
                        site_id,
                        reason,
                    )

        synced_at = self.registry.record_sync(site_id)
        if self.firestore.is_remote_enabled():
            await self._persist_site_state(site_id)

        sync_result = SyncSiteResponse(
            site_id=site_id,
            checked_sources=total_checked,
            updated_sources=updated,
            skipped_unchanged=skipped,
            failed_sources=failed_sources,
            patched_blocks=patched_blocks,
            embeddings_recomputed=embeddings_recomputed,
            synced_at=synced_at,
            failed_sections=failed_sections,
            source_results=source_results,
            warnings=warnings,
        )
        if notify_telegram and (
            updated > 0 or body.force or failed_sources > 0 or bool(failed_sections)
        ):
            await self.telegram.notify_site_synced(sync_result)
        return sync_result

    async def _persist_sync_section_config(
        self,
        bp: SiteBlueprint,
        section_id: str,
        updated_cfg: SyncSourcesSectionConfig,
    ) -> SiteBlueprint:
        """Persist updated SyncSourcesSectionConfig on blueprint in memory and Firestore."""
        updated_sections = [
            sec.model_copy(update={"sync_config": updated_cfg})
            if sec.section_id == section_id
            else sec
            for sec in bp.special_sections
        ]
        updated_bp = bp.model_copy(
            update={"special_sections": updated_sections, "updated_at": datetime.now(UTC)}
        )
        self.registry.plans[updated_bp.blueprint_id] = updated_bp
        self.registry.blueprints[updated_bp.site_id] = updated_bp
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_ADMIN_PLANS_COLLECTION}/{updated_bp.blueprint_id}",
                updated_bp.model_dump(mode="json"),
            )
            await self._persist_site_state(updated_bp.site_id)
        return updated_bp

    async def _detect_sync_section_delta(
        self,
        site_id: str,
        section_id: str,
        cfg: SyncSourcesSectionConfig,
        *,
        force: bool,
    ) -> dict[str, Any]:
        """Run Stage 1 (ETag/304) and Stage 2 (SHA-256) delta checks for a sync_sources section."""
        fingerprints = self.registry.source_fingerprints.setdefault(site_id, {})
        last_mods = self.registry.source_last_modified.setdefault(site_id, {})
        spec_sigs = self.registry.source_spec_signatures.setdefault(site_id, {})

        existing_chunks = self.registry.rag_chunks.get(site_id)
        if existing_chunks is None and self.firestore.is_remote_enabled():
            existing_chunks = await self.firestore.list_documents(f"sites/{site_id}/rag_chunks")
            if existing_chunks:
                self.registry.rag_chunks[site_id] = existing_chunks
        existing_chunks = list(existing_chunks or [])

        changed_sources: list[tuple[ContextSource, ExtractedSourceResult]] = []
        delta_rag_chunks: list[dict[str, Any]] = []
        replaced_source_ids: set[str] = set()
        retained_chunk_ids: dict[str, set[str]] = {}
        staged_fingerprints: dict[str, str] = {}
        staged_last_mods: dict[str, str] = {}
        staged_spec_sigs: dict[str, str] = {}
        source_results: list[dict[str, Any]] = []
        skipped_count = 0
        failed_count = 0

        async def _extract_one(src: ContextSource) -> tuple[ContextSource, str, str, str, ExtractedSourceResult]:
            prev_etag, prev_sha = _parse_fingerprint(fingerprints.get(src.source_id, ""))
            cur_spec_sig = _source_spec_signature(src)
            admin_mutated = (
                src.source_id in spec_sigs and spec_sigs[src.source_id] != cur_spec_sig
            )
            extracted = await self.ingestion_service.extract_source(
                src,
                stored_etag=None if admin_mutated else (prev_etag or None),
                stored_last_modified=last_mods.get(src.source_id),
                force=force,
            )
            return src, prev_etag, prev_sha, cur_spec_sig, extracted

        sem = asyncio.Semaphore(4)

        async def _bounded_extract(src: ContextSource):
            async with sem:
                return await _extract_one(src)

        extracted_results = await asyncio.gather(
            *(_bounded_extract(src) for src in cfg.source_urls)
        )

        for src, prev_etag, prev_sha, cur_spec_sig, extracted in extracted_results:
            if not extracted.from_live_source and extracted.fetch_error:
                failed_count += 1
                source_results.append(
                    SourceSyncDetail(
                        source_id=src.source_id,
                        url=src.uri_or_ref,
                        status="failed",
                        extractor=extracted.extractor_used,
                        http_status=extracted.http_status,
                        items_extracted=0,
                        error=extracted.fetch_error,
                    ).model_dump(mode="json")
                )
                continue

            if extracted.not_modified and not force:
                if extracted.etag:
                    fingerprints[src.source_id] = f"{extracted.etag}:{prev_sha}"
                if extracted.last_modified:
                    last_mods[src.source_id] = extracted.last_modified
                spec_sigs[src.source_id] = cur_spec_sig
                skipped_count += 1
                source_results.append(
                    SourceSyncDetail(
                        source_id=src.source_id,
                        url=src.uri_or_ref,
                        status="unchanged_304",
                        extractor=extracted.extractor_used,
                        http_status=extracted.http_status or 304,
                    ).model_dump(mode="json")
                )
                continue

            new_etag = extracted.etag if extracted.etag is not None else prev_etag
            if not force and prev_sha and prev_sha == extracted.content_sha256:
                fingerprints[src.source_id] = f"{new_etag}:{extracted.content_sha256}"
                if extracted.last_modified:
                    last_mods[src.source_id] = extracted.last_modified
                spec_sigs[src.source_id] = cur_spec_sig
                skipped_count += 1
                source_results.append(
                    SourceSyncDetail(
                        source_id=src.source_id,
                        url=src.uri_or_ref,
                        status="unchanged_sha",
                        extractor=extracted.extractor_used,
                        http_status=extracted.http_status,
                    ).model_dump(mode="json")
                )
                continue

            changed_sources.append((src, extracted))
            replaced_source_ids.add(src.source_id)
            retained_chunk_ids[src.source_id] = {c.chunk_id for c in extracted.chunks}
            staged_fingerprints[src.source_id] = f"{new_etag}:{extracted.content_sha256}"
            if extracted.last_modified:
                staged_last_mods[src.source_id] = extracted.last_modified
            staged_spec_sigs[src.source_id] = cur_spec_sig
            source_results.append(
                SourceSyncDetail(
                    source_id=src.source_id,
                    url=src.uri_or_ref,
                    status="updated",
                    extractor=extracted.extractor_used,
                    http_status=extracted.http_status,
                    items_extracted=len(extracted.structured_items),
                ).model_dump(mode="json")
            )

            existing_for_source = {
                str(c.get("chunk_id")): c
                for c in existing_chunks
                if c.get("source_id") == src.source_id
            }
            for chunk in extracted.chunks:
                prev_chunk = existing_for_source.get(chunk.chunk_id)
                prev_chunk_sha = str(prev_chunk.get("content_sha256", "")) if prev_chunk else ""
                if force or prev_chunk is None or prev_chunk_sha != chunk.content_sha256:
                    delta_rag_chunks.append(
                        {
                            "chunk_id": chunk.chunk_id,
                            "site_id": site_id,
                            "source_id": src.source_id,
                            "section_id": section_id,
                            "rag_index_id": f"sync_{section_id}",
                            "section_title": chunk.section_title,
                            "text": chunk.text,
                            "content_sha256": chunk.content_sha256,
                        }
                    )

        return {
            "existing_chunks": existing_chunks,
            "changed_sources": changed_sources,
            "delta_rag_chunks": delta_rag_chunks,
            "replaced_source_ids": replaced_source_ids,
            "retained_chunk_ids": retained_chunk_ids,
            "staged_fingerprints": staged_fingerprints,
            "staged_last_mods": staged_last_mods,
            "staged_spec_sigs": staged_spec_sigs,
            "skipped_count": skipped_count,
            "failed_count": failed_count,
            "source_results": source_results,
        }

    @staticmethod
    def _format_sync_date_label(iso_date: str, locale: str) -> tuple[str, str]:
        """Return (iso_attr, human_label) for a YYYY-MM-DD date string in ES or EN."""
        clean = (iso_date or "").strip()
        m = re.match(r"^(\d{4})-(\d{2})-(\d{2})$", clean)
        if not m:
            if not clean:
                fallback = (
                    "Fecha no expuesta en el canal"
                    if locale == "es"
                    else "Date not exposed by the channel"
                )
                return "", fallback
            return "", clean[:48]
        year, month_i, day_i = int(m.group(1)), int(m.group(2)), int(m.group(3))
        months_es = (
            "", "enero", "febrero", "marzo", "abril", "mayo", "junio",
            "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
        )
        months_en = (
            "", "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December",
        )
        if 1 <= month_i <= 12 and 1 <= day_i <= 31:
            if locale == "es":
                return clean, f"{day_i} de {months_es[month_i]} de {year}"
            return clean, f"{months_en[month_i]} {day_i}, {year}"
        return clean, clean

    @classmethod
    def _render_sync_items_to_block(
        cls,
        llm_data: dict[str, Any],
        *,
        section_id: str,
        section_title: str,
        existing_block_id: str | None,
        supported_locales: list[LocaleCode],
        default_locale: LocaleCode,
    ) -> dict[str, Any] | None:
        """Deterministically render structured sync JSON items into a clean bilingual .awb-updates block."""
        raw_items = llm_data.get("items")
        if not isinstance(raw_items, list) or not raw_items:
            return None

        locales = [loc.value for loc in supported_locales] or ["es"]
        default_loc = default_locale.value

        def _pick_localized(val: Any, loc: str, fallback: str = "") -> str:
            if isinstance(val, dict):
                chosen = str(val.get(loc) or val.get(default_loc) or "").strip()
                if chosen:
                    return chosen
                for v in val.values():
                    s = str(v or "").strip()
                    if s:
                        return s
                return fallback
            s = str(val or "").strip()
            return s or fallback

        normalized_items: list[dict[str, Any]] = []
        seen_urls: set[str] = set()
        for entry in raw_items[:16]:
            if not isinstance(entry, dict):
                continue
            url = str(entry.get("url") or "").strip()
            if not url.startswith(("https://", "http://")):
                continue
            url_key = url.lower().rstrip("/")
            if url_key in seen_urls:
                continue
            seen_urls.add(url_key)
            raw_date = str(entry.get("date") or entry.get("published_at") or "").strip()
            iso_match = re.match(r"^(\d{4}-\d{2}-\d{2})", raw_date)
            sort_date = iso_match.group(1) if iso_match else ""
            source_label = str(entry.get("source") or "").strip()[:120]
            titles = {
                loc: _pick_localized(entry.get("title"), loc, str(entry.get(f"title_{loc}") or "").strip())
                for loc in locales
            }
            if not any(titles.values()):
                continue
            summaries = {
                loc: _pick_localized(entry.get("summary"), loc, str(entry.get(f"summary_{loc}") or "").strip())
                for loc in locales
            }
            normalized_items.append(
                {
                    "sort_date": sort_date,
                    "raw_date": sort_date or raw_date[:48],
                    "source": source_label,
                    "url": url[:2048],
                    "titles": titles,
                    "summaries": summaries,
                }
            )

        if not normalized_items:
            return None

        # Sort strictly newest-first (dated items first descending, dateless items after)
        normalized_items.sort(key=lambda it: (bool(it["sort_date"]), it["sort_date"]), reverse=True)
        normalized_items = normalized_items[:12]

        clean_sec_slug = re.sub(r"[^a-zA-Z0-9_-]+", "-", section_id).strip("-") or "sync"
        block_id = existing_block_id or f"{clean_sec_slug}-updates"
        heading_id = f"awb-{clean_sec_slug}-title"

        html_i18n: dict[str, str] = {}
        for loc in locales:
            default_eyebrow = "Fuentes sincronizadas" if loc == "es" else "Synced sources"
            default_heading = section_title or ("Novedades" if loc == "es" else "Latest updates")
            eyebrow = _pick_localized(llm_data.get("eyebrow"), loc, default_eyebrow)
            heading = _pick_localized(llm_data.get("heading"), loc, default_heading)
            subtitle = _pick_localized(llm_data.get("subtitle"), loc, "")

            cards_html: list[str] = []
            for item in normalized_items:
                iso_attr, date_label = cls._format_sync_date_label(item["raw_date"], loc)
                if iso_attr:
                    date_html = (
                        f'<span class="awb-updates__date">'
                        f'<time datetime="{html.escape(iso_attr, quote=True)}">'
                        f"{html.escape(date_label)}</time></span>"
                    )
                else:
                    date_html = f'<span class="awb-updates__date">{html.escape(date_label)}</span>'
                source_html = (
                    f'<span class="awb-updates__source">{html.escape(item["source"])}</span>'
                    if item["source"]
                    else ""
                )
                title_text = item["titles"].get(loc) or next(
                    (t for t in item["titles"].values() if t), item["url"]
                )
                summary_text = item["summaries"].get(loc) or next(
                    (s for s in item["summaries"].values() if s), ""
                )
                summary_html = (
                    f'\n        <p class="awb-updates__summary">{html.escape(summary_text)}</p>'
                    if summary_text
                    else ""
                )
                cards_html.append(
                    '    <li class="awb-updates__item">\n'
                    '      <article class="awb-updates__card">\n'
                    f'        <p class="awb-updates__meta">{date_html}{source_html}</p>\n'
                    f'        <h3 class="awb-updates__item-title">'
                    f'<a class="awb-updates__link" href="{html.escape(item["url"], quote=True)}" '
                    f'target="_blank" rel="noopener noreferrer">{html.escape(title_text)}</a></h3>'
                    f"{summary_html}\n"
                    "      </article>\n"
                    "    </li>"
                )

            subtitle_html = (
                f'\n    <p class="awb-updates__subtitle">{html.escape(subtitle)}</p>'
                if subtitle
                else ""
            )
            html_i18n[loc] = (
                f'<section class="awb-section awb-updates" aria-labelledby="{html.escape(heading_id, quote=True)}">\n'
                '  <header class="awb-updates__header">\n'
                f'    <span class="awb-eyebrow">{html.escape(eyebrow)}</span>\n'
                f'    <h2 class="awb-updates__title" id="{html.escape(heading_id, quote=True)}">{html.escape(heading)}</h2>'
                f"{subtitle_html}\n"
                "  </header>\n"
                '  <ul class="awb-updates__list" role="list">\n'
                + "\n".join(cards_html)
                + "\n  </ul>\n</section>"
            )

        return {"block_id": block_id, "html_i18n": html_i18n}

    @staticmethod
    def _merge_iterated_sync_blocks(
        existing_blocks: list[PageBlockSpec],
        *,
        section_id: str,
        raw_blocks: Any,
        supported_locales: list[LocaleCode],
        default_locale: LocaleCode,
    ) -> tuple[list[PageBlockSpec], int]:
        """Patch ONLY free_html blocks owned by `section_id`, strictly preserving hero, siblings, and special_slots."""
        if not isinstance(raw_blocks, list) or not raw_blocks:
            return existing_blocks, 0

        locales = [loc.value for loc in supported_locales] or ["es"]
        default_loc = default_locale.value
        existing_owned_by_id = {
            blk.block_id: blk
            for blk in existing_blocks
            if blk.kind == PageBlockKind.FREE_HTML and blk.source_section_id == section_id
        }
        protected_ids = {
            blk.block_id
            for blk in existing_blocks
            if blk.kind != PageBlockKind.FREE_HTML or blk.source_section_id != section_id
        }

        matched_by_id: dict[str, PageBlockSpec] = {}
        unmatched_entries: list[PageBlockSpec] = []
        used_ids = set(existing_owned_by_id.keys()) | protected_ids

        for idx, entry in enumerate(raw_blocks[:1]):
            if not isinstance(entry, dict):
                continue
            raw_id = str(entry.get("block_id") or f"sync-{section_id}-{idx + 1}")
            clean_id = (
                re.sub(r"[^a-zA-Z0-9_-]+", "-", raw_id).strip("-")
                or f"sync-{section_id}-{idx + 1}"
            )
            raw_i18n = entry.get("html_i18n") if isinstance(entry.get("html_i18n"), dict) else {}
            if not raw_i18n:
                flat_i18n = {
                    loc: str(entry.get(f"html_{loc}"))
                    for loc in locales
                    if entry.get(f"html_{loc}")
                }
                if flat_i18n:
                    raw_i18n = flat_i18n
            raw_fallback = str(entry.get("html") or raw_i18n.get(default_loc) or "")
            clean_i18n: dict[str, str] = {}
            first_clean = ""
            for loc in locales:
                candidate = sanitize_free_html(str(raw_i18n.get(loc) or raw_fallback))
                if candidate.strip():
                    clean_i18n[loc] = candidate
                    if not first_clean:
                        first_clean = candidate
            if not first_clean:
                continue
            for loc in locales:
                clean_i18n.setdefault(loc, first_clean)

            if clean_id in existing_owned_by_id:
                original = existing_owned_by_id[clean_id]
                safe_css = sanitize_scoped_css(str(entry.get("scoped_css") or ""), clean_id)
                matched_by_id[clean_id] = original.model_copy(
                    update={
                        "html_i18n": clean_i18n,
                        "scoped_css": safe_css or original.scoped_css,
                    }
                )
            else:
                new_id = clean_id
                if new_id in used_ids:
                    new_id = f"sync-{section_id}-{idx + 1}"
                while new_id in used_ids:
                    new_id = f"{new_id}-x"
                used_ids.add(new_id)
                safe_css = sanitize_scoped_css(str(entry.get("scoped_css") or ""), new_id)
                unmatched_entries.append(
                    PageBlockSpec(
                        block_id=new_id,
                        kind=PageBlockKind.FREE_HTML,
                        order=idx,
                        source_section_id=section_id,
                        html_i18n=clean_i18n,
                        scoped_css=safe_css,
                    )
                )

        if not matched_by_id and not unmatched_entries:
            return existing_blocks, 0

        rebuilt: list[PageBlockSpec] = []
        inserted_unmatched = False
        for blk in existing_blocks:
            if blk.kind != PageBlockKind.FREE_HTML or blk.source_section_id != section_id:
                rebuilt.append(blk)
            elif blk.block_id in matched_by_id:
                rebuilt.append(matched_by_id[blk.block_id])
            elif unmatched_entries:
                if not inserted_unmatched:
                    rebuilt.extend(unmatched_entries)
                    inserted_unmatched = True
                continue
            else:
                rebuilt.append(blk)
        if unmatched_entries and not inserted_unmatched:
            rebuilt.extend(unmatched_entries)

        normalized = [blk.model_copy(update={"order": idx}) for idx, blk in enumerate(rebuilt)]
        return normalized, len(matched_by_id) + len(unmatched_entries)

    async def sync_sync_sources_section(
        self,
        site_id: str,
        section_id: str,
        *,
        force: bool = False,
        notify_telegram: bool = True,
    ) -> dict[str, Any]:
        """Detect ETag/SHA-256 deltas on a sync_sources section and patch ONLY its single isolated HTML block."""
        if self.vault_service is not None:
            await self.vault_service.ensure_hydrated()
        if site_id not in self.registry.specs and site_id not in self.registry.blueprints:
            hydrated = await self._hydrate_site_from_firestore(site_id)
            if not hydrated:
                raise ResourceNotFoundError(f"Site '{site_id}' was not found.")

        spec = self.registry.specs.get(site_id)
        bp = self.registry.blueprints.get(site_id) or (
            self.registry.plans.get(spec.blueprint_id) if spec else None
        )
        if spec is None or bp is None or not spec.pages:
            return {
                "site_id": site_id,
                "section_id": section_id,
                "status": "failed",
                "reason": "site_not_published",
            }

        target_sec = next(
            (
                sec
                for sec in bp.special_sections
                if sec.section_id == section_id
                and sec.kind == SpecialSectionKind.SYNC_SOURCES
                and sec.sync_config is not None
            ),
            None,
        )
        if target_sec is None or target_sec.sync_config is None:
            raise ResourceNotFoundError(
                f"Sync sources section '{section_id}' not found in site '{site_id}'."
            )

        cfg = target_sec.sync_config
        now = datetime.now(UTC)
        today_utc = now.strftime("%Y-%m-%d")
        delta_interval = _sync_interval_delta(cfg.sync_interval)
        next_due = (now + delta_interval) if delta_interval is not None else None

        delta = await self._detect_sync_section_delta(
            site_id, section_id, cfg, force=force
        )
        changed_sources: list[tuple[ContextSource, ExtractedSourceResult]] = delta["changed_sources"]
        failed_count = int(delta.get("failed_count", 0))
        skipped_count = int(delta.get("skipped_count", 0))
        source_results: list[dict[str, Any]] = list(delta.get("source_results") or [])
        warnings: list[str] = []

        if not changed_sources:
            await self._persist_sync_section_config(
                bp,
                section_id,
                cfg.model_copy(update={"next_sync_at": next_due}),
            )
            if failed_count > 0 and skipped_count == 0:
                return {
                    "site_id": site_id,
                    "section_id": section_id,
                    "status": "failed",
                    "reason": "all_sources_failed",
                    "checked_sources": len(cfg.source_urls),
                    "updated_sources": 0,
                    "skipped_unchanged": 0,
                    "failed_sources": failed_count,
                    "patched_blocks": 0,
                    "embeddings_recomputed": 0,
                    "source_results": source_results,
                    "warnings": warnings,
                    "version": spec.version,
                }
            return {
                "site_id": site_id,
                "section_id": section_id,
                "status": "skipped_unchanged",
                "checked_sources": len(cfg.source_urls),
                "updated_sources": 0,
                "skipped_unchanged": skipped_count,
                "failed_sources": failed_count,
                "patched_blocks": 0,
                "embeddings_recomputed": 0,
                "llm_tokens_used": 0,
                "source_results": source_results,
                "warnings": warnings,
                "version": spec.version,
            }

        patches_today = cfg.patches_today if cfg.patches_day_utc == today_utc else 0
        if not force and patches_today >= cfg.max_patches_per_day:
            await self._persist_sync_section_config(
                bp,
                section_id,
                cfg.model_copy(
                    update={
                        "patches_today": patches_today,
                        "patches_day_utc": today_utc,
                        "next_sync_at": next_due,
                    }
                ),
            )
            return {
                "site_id": site_id,
                "section_id": section_id,
                "status": "skipped_rate_limited",
                "checked_sources": len(cfg.source_urls),
                "updated_sources": 0,
                "skipped_unchanged": skipped_count,
                "failed_sources": failed_count,
                "patched_blocks": 0,
                "embeddings_recomputed": 0,
                "patches_today": patches_today,
                "max_patches_per_day": cfg.max_patches_per_day,
                "source_results": source_results,
                "warnings": warnings,
                "version": spec.version,
            }

        page = spec.pages[0]
        tagged_sync_blocks = [
            blk
            for blk in page.blocks
            if blk.kind == PageBlockKind.FREE_HTML and blk.source_section_id == section_id
        ][:1]
        should_index_rag = any(
            sec.kind == SpecialSectionKind.RAG
            and sec.rag_config is not None
            and sec.rag_config.include_sync_sources
            for sec in bp.special_sections
        )

        per_source_budget = max(2400, min(5000, 24000 // max(1, len(changed_sources))))
        delta_text = "\n\n".join(
            f"[{src.title or src.source_id} | {src.uri_or_ref}]\n{res.cleaned_markdown[:per_source_budget]}"
            for src, res in changed_sources
        )
        changed_source_ids = {src.source_id for src, _ in changed_sources}
        unchanged_source_snippets: list[str] = []
        existing_sync_chunks: list[dict[str, Any]] = delta["existing_chunks"]
        for src in cfg.source_urls:
            if src.source_id in changed_source_ids:
                continue
            src_chunks = [
                str(c.get("text") or "").strip()
                for c in existing_sync_chunks
                if c.get("source_id") == src.source_id and str(c.get("text") or "").strip()
            ]
            if src_chunks:
                joined_cached = "\n".join(src_chunks)[:1200]
                unchanged_source_snippets.append(
                    f"[UNCHANGED CACHED | {src.title or src.source_id} | {src.uri_or_ref}]\n{joined_cached}"
                )
        unchanged_context_text = "\n\n".join(unchanged_source_snippets)[:8000]
        candidate_conn_ids: list[str | None] = []
        for cid in [
            bp.creation_connection_id,
            bp.web_connection_id,
            *(bp.web_connection_ids or []),
        ]:
            if cid and cid not in candidate_conn_ids:
                candidate_conn_ids.append(cid)
        if not candidate_conn_ids:
            candidate_conn_ids.append(None)

        # Update ONLY the single isolated HTML block owned by this sync_sources section.
        # Hero/cover, sibling blocks, special_slots, and catalogs are NEVER sent or modified.
        merged_blocks = page.blocks
        patched_count = 0
        existing_block_id = tagged_sync_blocks[0].block_id if tagged_sync_blocks else None
        locales_list = [loc.value for loc in spec.supported_locales] or ["es"]
        title_schema = {loc: "..." for loc in locales_list}
        structured_prompt = (
            "Curate and summarize the LATEST REAL synced updates for this sync_sources section as compact structured JSON.\n"
            f"Current UTC date: {today_utc}.\n"
            "CRITICAL FRESHNESS & CLEANUP RULES:\n"
            "1. REPLACE AND PRUNE OLD ITEMS: Keep ONLY the 8 to 12 MOST RECENT real items distributed across ALL available channels, "
            "sorted strictly NEWEST-FIRST by publication date. NEVER leave obsolete older entries ahead of newer ones.\n"
            "2. ACCURATE DATES & VERIFIED URLS: Extract the exact publication date as YYYY-MM-DD from each source (or empty string \"\" ONLY if genuinely absent) "
            "and use the exact canonical HTTPS URL from the source material.\n"
            "3. COMPACT BILINGUAL JSON ONLY (NO HTML): Return ONLY plain text fields translated for EVERY locale in `locales`. Do NOT include HTML tags.\n"
            "Return ONLY valid JSON matching this schema:\n"
            "{\n"
            f'  "eyebrow": {json.dumps(title_schema)},\n'
            f'  "heading": {json.dumps(title_schema)},\n'
            f'  "subtitle": {json.dumps(title_schema)},\n'
            '  "items": [\n'
            "    {\n"
            '      "date": "YYYY-MM-DD",\n'
            '      "source": "Channel Name",\n'
            '      "url": "https://...",\n'
            f'      "title": {json.dumps(title_schema)},\n'
            f'      "summary": {json.dumps(title_schema)}\n'
            "    }\n"
            "  ]\n"
            "}\n\n"
            f"sync_section_id={section_id} | current_utc_date={today_utc} | title={target_sec.title} | instructions={target_sec.instructions}\n"
            f"locales={locales_list}\n"
            "Updated external content (FRESH DELTA):\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('sync_delta', delta_text[:24000])}"
            + (
                "\n\nLatest cached context from unchanged channels (use to keep balanced multi-source coverage without stale duplicates):\n"
                f"{ControlPlaneStructuredHarness.wrap_untrusted_source('sync_cached', unchanged_context_text)}"
                if unchanged_context_text
                else ""
            )
        )
        for conn_id in candidate_conn_ids:
            llm_data = await self._try_creation_llm_json(
                site_id=site_id,
                widget_id="sync-patch",
                system_instruction=(
                    f"You extract and summarize the newest real updates from synced feeds (current UTC date: {today_utc}). "
                    "Output strictly valid, compact JSON with `items` sorted newest-first, exact YYYY-MM-DD dates, verified URLs, "
                    "and complete translations for every requested locale. Never output HTML or markdown fences."
                ),
                prompt=structured_prompt,
                max_output_tokens=8192,
                connection_id=conn_id,
            )
            raw_blocks: Any = None
            if isinstance(llm_data, dict):
                rendered_block = self._render_sync_items_to_block(
                    llm_data,
                    section_id=section_id,
                    section_title=target_sec.title,
                    existing_block_id=existing_block_id,
                    supported_locales=spec.supported_locales,
                    default_locale=spec.default_locale,
                )
                if rendered_block is not None:
                    raw_blocks = [rendered_block]
                else:
                    raw_blocks = llm_data.get("blocks")
                    if not raw_blocks and any(
                        k in llm_data for k in ("html_i18n", "html", "html_es", "html_en")
                    ):
                        raw_blocks = [llm_data]
            merged_blocks, patched_count = self._merge_iterated_sync_blocks(
                page.blocks,
                section_id=section_id,
                raw_blocks=raw_blocks,
                supported_locales=spec.supported_locales,
                default_locale=spec.default_locale,
            )
            if patched_count > 0:
                break
            logger.warning(
                "sync_sync_sources_section: connection '%s' produced 0 patched blocks for site='%s' section='%s'",
                conn_id,
                site_id,
                section_id,
            )

        # Opt-in RAG re-indexing (only if a RAG section explicitly sets include_sync_sources=True)
        embeddings_recomputed = 0
        delta_rag_chunks: list[dict[str, Any]] = delta["delta_rag_chunks"]
        if should_index_rag and delta_rag_chunks:
            web_conn_id = bp.web_connection_id or spec.web_connection_id
            new_indexed = await self._index_site_rag_chunks(
                site_id,
                delta_rag_chunks,
                connection_id=web_conn_id,
                section_id=section_id,
                rag_index_id=f"sync_{section_id}",
            )
            embeddings_recomputed = len(new_indexed)
            replaced_source_ids: set[str] = delta["replaced_source_ids"]
            retained_chunk_ids: dict[str, set[str]] = delta["retained_chunk_ids"]
            by_id: dict[str, dict[str, Any]] = {}
            for chunk in delta["existing_chunks"]:
                cid = str(chunk.get("chunk_id"))
                sid = str(chunk.get("source_id", ""))
                if (
                    str(chunk.get("section_id") or "") == section_id
                    and sid in replaced_source_ids
                    and cid not in retained_chunk_ids.get(sid, set())
                ):
                    continue
                by_id[cid] = chunk
            for item in new_indexed:
                by_id[str(item["chunk_id"])] = item
            self.registry.rag_chunks[site_id] = list(by_id.values())

        if patched_count == 0:
            # Rollback safety: never advance source fingerprints or patches_today when HTML patch fails,
            # even if RAG embeddings were recomputed.
            return {
                "site_id": site_id,
                "section_id": section_id,
                "status": "failed",
                "reason": "invalid_or_failed_llm_patch",
                "checked_sources": len(cfg.source_urls),
                "updated_sources": 0,
                "skipped_unchanged": skipped_count,
                "failed_sources": failed_count,
                "patched_blocks": 0,
                "embeddings_recomputed": embeddings_recomputed,
                "source_results": source_results,
                "warnings": warnings,
                "version": spec.version,
            }

        self.registry.source_fingerprints.setdefault(site_id, {}).update(
            delta["staged_fingerprints"]
        )
        self.registry.source_last_modified.setdefault(site_id, {}).update(
            delta["staged_last_mods"]
        )
        self.registry.source_spec_signatures.setdefault(site_id, {}).update(
            delta["staged_spec_sigs"]
        )

        active_version = spec.version
        if patched_count > 0:
            updated_page = page.model_copy(update={"blocks": merged_blocks})
            active_version = spec.version + 1
            updated_spec = self._with_computed_live_urls(
                spec.model_copy(
                    update={
                        "spec_id": f"spec-{site_id}-v{active_version}",
                        "version": active_version,
                        "pages": [updated_page, *spec.pages[1:]],
                        "published_at": now,
                    }
                )
            )
            self.registry.specs[site_id] = updated_spec
            await self.record_site_version(
                updated_spec,
                change_summary=f"Parche incremental sync_sources ({section_id})",
            )
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{site_id}/specs/{updated_spec.spec_id}",
                    updated_spec.model_dump(mode="json"),
                )

        self.registry.record_sync(site_id)
        updated_cfg = cfg.model_copy(
            update={
                "patches_today": patches_today + 1,
                "patches_day_utc": today_utc,
                "last_patched_at": now,
                "next_sync_at": next_due,
            }
        )
        await self._persist_sync_section_config(bp, section_id, updated_cfg)
        if self.firestore.is_remote_enabled():
            await self._persist_site_state(site_id)

        spec_to_purge = self.registry.specs.get(site_id) or spec
        if patched_count > 0:
            await self._purge_edge_mirror_cache(
                spec_to_purge,
                warm=not spec_to_purge.maintenance_mode,
            )

        if notify_telegram:
            await self.telegram.notify_site_synced(
                SyncSiteResponse(
                    site_id=site_id,
                    checked_sources=len(cfg.source_urls),
                    updated_sources=len(changed_sources),
                    skipped_unchanged=skipped_count,
                    failed_sources=failed_count,
                    patched_blocks=patched_count,
                    embeddings_recomputed=embeddings_recomputed,
                    synced_at=now,
                    source_results=[
                        SourceSyncDetail.model_validate(sr) for sr in source_results
                    ],
                    warnings=warnings,
                )
            )
        return {
            "site_id": site_id,
            "section_id": section_id,
            "status": "patched",
            "checked_sources": len(cfg.source_urls),
            "updated_sources": len(changed_sources),
            "skipped_unchanged": skipped_count,
            "failed_sources": failed_count,
            "patched_blocks": patched_count,
            "embeddings_recomputed": embeddings_recomputed,
            "source_results": source_results,
            "warnings": warnings,
            "version": active_version,
        }

    async def dispatch_due_syncs(self, *, force: bool = False) -> DispatchSyncResponse:
        """Scan published sites and execute surgical patches only for due sync_sources sections."""
        if self.firestore.is_remote_enabled() and not self.registry.specs:
            await self._hydrate_all_sites_from_firestore()

        now = datetime.now(UTC)
        checked_sites = 0
        due_sections = 0
        patched_sections = 0
        skipped_unchanged = 0
        skipped_rate_limited = 0
        failed_sections = 0
        details: list[dict[str, Any]] = []

        for site_id, spec in list(self.registry.specs.items()):
            if spec.status != SiteStatus.PUBLISHED:
                continue
            checked_sites += 1
            bp = self.registry.blueprints.get(site_id) or self.registry.plans.get(
                spec.blueprint_id
            )
            if bp is None:
                continue
            for sec in bp.special_sections:
                if sec.kind != SpecialSectionKind.SYNC_SOURCES or sec.sync_config is None:
                    continue
                if sec.sync_config.sync_interval == SyncInterval.MANUAL and not force:
                    continue
                is_due = (
                    force
                    or sec.sync_config.next_sync_at is None
                    or sec.sync_config.next_sync_at <= now
                )
                if not is_due:
                    continue
                due_sections += 1
                try:
                    result = await self.sync_sync_sources_section(
                        site_id,
                        sec.section_id,
                        force=force,
                        notify_telegram=True,
                    )
                except (DomainError, ProviderExecutionError, ValueError, RuntimeError) as exc:
                    result = {
                        "site_id": site_id,
                        "section_id": sec.section_id,
                        "status": "failed",
                        "reason": str(exc),
                    }
                status_val = str(result.get("status") or "failed")
                if status_val == "patched":
                    patched_sections += 1
                elif status_val == "skipped_unchanged":
                    skipped_unchanged += 1
                elif status_val == "skipped_rate_limited":
                    skipped_rate_limited += 1
                else:
                    failed_sections += 1
                details.append(result)

        return DispatchSyncResponse(
            checked_sites=checked_sites,
            due_sections=due_sections,
            patched_sections=patched_sections,
            skipped_unchanged=skipped_unchanged,
            skipped_rate_limited=skipped_rate_limited,
            failed_sections=failed_sections,
            details=details,
            dispatched_at=datetime.now(UTC),
        )

    def _build_static_site_files(
        self,
        spec: SiteSpec,
        collections_data: dict[str, list[dict[str, Any]]],
    ) -> dict[str, tuple[bytes, str]]:
        """Render portable HTML/CSS/JSON static assets for ZIP export & Cloudflare Pages."""
        tokens = spec.design_tokens
        design_tokens_css = (
            ":root {\n"
            f"  --awb-primary: {tokens.primary_color};\n"
            f"  --awb-accent: {tokens.accent_color};\n"
            f"  --awb-bg: {tokens.background_color};\n"
            f"  --awb-surface: {tokens.surface_color};\n"
            f"  --awb-text: {tokens.text_color};\n"
            f"  --awb-muted: {tokens.muted_color};\n"
            f"  --awb-border: {tokens.border_color};\n"
            f"  --awb-radius: {tokens.border_radius_px}px;\n"
            f"  --awb-font-heading: '{tokens.font_heading}', system-ui, sans-serif;\n"
            f"  --awb-font-body: '{tokens.font_body}', system-ui, sans-serif;\n"
            "}\n"
            "body { margin: 0; padding: 2rem; background: var(--awb-bg); color: var(--awb-text); font-family: var(--awb-font-body); line-height: 1.6; }\n"
            "main { max-width: 1080px; margin: 0 auto; }\n"
            ".grid, .awb-grid { display: grid; gap: 1rem; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); }\n"
            ".awb-hero { background: var(--awb-surface); border-radius: var(--awb-radius); padding: 2rem; border: 1px solid var(--awb-border); margin-bottom: 1.5rem; }\n"
            ".awb-card { background: var(--awb-surface); border-radius: var(--awb-radius); padding: 1.25rem; border: 1px solid var(--awb-border); }\n"
            ".awb-tag, .awb-badge { display: inline-block; padding: 0.15rem 0.5rem; margin-right: 0.35rem; font-size: 0.75rem; border-radius: 999px; background: rgba(37,99,235,0.18); color: var(--awb-accent); }\n"
            "img, video { max-width: 100%; border-radius: var(--awb-radius); margin-top: 0.5rem; }\n"
        )

        def _render_component_html(comp: ComponentSpec, locale_str: str) -> str:
            c_title = html.escape(
                str(
                    comp.props.get(f"title_{locale_str}")
                    or comp.props.get("title")
                    or comp.component_kind
                )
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
                        f'<span class="awb-tag">{html.escape(str(tag))}</span>'
                        for tag in raw_tags[:5]
                    )
                    cards.append(
                        f'<div class="awb-card"><h4>{i_title}</h4>'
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
                    media_cards.append(f'<div class="awb-card">{media_tag}</div>')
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
                    'style="width:100%;min-height:240px;border:0;border-radius:var(--awb-radius)"></iframe>'
                )
            return (
                f'<article class="awb-card"><h3>{c_title}</h3>'
                f"<p>Engine: <code>{html.escape(comp.engine_type.value)}</code></p>"
                f"{extra_items}</article>"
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
            if page and page.blocks:
                for blk in sorted(page.blocks, key=lambda b: b.order):
                    if blk.kind == PageBlockKind.FREE_HTML:
                        raw_h = blk.html_i18n.get(locale_str) or blk.html_i18n.get(spec.default_locale.value) or ""
                        style_tag = f"<style>{blk.scoped_css}</style>" if blk.scoped_css else ""
                        sec_blocks.append(f'<section data-awb-block="{html.escape(blk.block_id)}">{style_tag}{raw_h}</section>')
                    elif blk.kind == PageBlockKind.SPECIAL_SLOT and blk.component:
                        sec_blocks.append(_render_component_html(blk.component, locale_str))
                    elif blk.kind == PageBlockKind.SANDBOX_IFRAME and blk.sandbox_iframe and blk.sandbox_iframe.enabled:
                        safe_src = html.escape(blk.sandbox_iframe.html_content, quote=True)
                        sec_blocks.append(f'<iframe sandbox="allow-scripts" srcdoc="{safe_src}" style="width:100%;min-height:240px;border:0;border-radius:var(--awb-radius)"></iframe>')
            elif page:
                for sec in sorted(page.sections, key=lambda s: s.order):
                    sec_title = html.escape(sec.title_i18n.get(locale_str) or sec.section_id)
                    comp_html = [_render_component_html(comp, locale_str) for comp in sec.components]
                    sec_blocks.append(
                        f"<section><h2>{sec_title}</h2>"
                        f'<div class="grid">{"".join(comp_html)}</div></section>'
                    )
            fonts_url = build_google_fonts_stylesheet_url(tokens.font_heading, tokens.font_body)
            fonts_link = (
                f'  <link rel="stylesheet" href="{html.escape(fonts_url, quote=True)}" />\n'
                if fonts_url
                else ""
            )
            has_blocks = bool(page and page.blocks)
            heading_markup = "" if has_blocks else f"<h1>{html.escape(page_title)}</h1>"
            return (
                "<!doctype html>\n"
                f'<html lang="{html.escape(locale_str)}" data-awb-theme="{html.escape(tokens.theme.value)}">\n'
                "<head>\n"
                '  <meta charset="utf-8" />\n'
                '  <meta name="viewport" content="width=device-width, initial-scale=1" />\n'
                f"  <title>{html.escape(page_title)}</title>\n"
                f'  <meta name="description" content="{html.escape(page_desc)}" />\n'
                f"{fonts_link}"
                '  <link rel="stylesheet" href="/styles/design-tokens.css" />\n'
                "</head>\n"
                "<body>\n"
                f"  <main>{heading_markup}{''.join(sec_blocks)}</main>\n"
                "</body>\n"
                "</html>\n"
            )

        files: dict[str, tuple[bytes, str]] = {
            "styles/design-tokens.css": (design_tokens_css.encode("utf-8"), "text/css; charset=utf-8"),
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
        """Package a published SiteSpec, collections, and Design Tokens assets as a portable .zip."""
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
            f"- Design Tokens Theme: `{tokens.theme.value}`\n"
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


    async def save_draft(self, blueprint: SiteBlueprint) -> SiteBlueprint:
        """Persist an editable v3 project draft without calling any LLM."""
        clean_slug = re.sub(r"[^a-z0-9-]+", "-", blueprint.site_id.strip().lower()).strip("-")[:63].strip("-")
        if not clean_slug:
            raise DomainError(
                "site_id must contain lowercase alphanumeric characters or hyphens.",
                status_code=422,
                error_code="invalid_site_id",
            )
        existing_bp = self.registry.plans.get(blueprint.blueprint_id)
        if existing_bp is None and self.firestore.is_remote_enabled():
            doc = await self.firestore.get_document(
                f"{_ADMIN_PLANS_COLLECTION}/{blueprint.blueprint_id}"
            )
            if isinstance(doc, dict) and doc.get("blueprint_id"):
                with contextlib.suppress(ValidationError):
                    existing_bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(doc))

        locked = (existing_bp is not None and existing_bp.site_id_locked) or blueprint.site_id_locked
        if locked and existing_bp is not None and clean_slug != existing_bp.site_id:
            raise DomainError(
                f"El site_id '{existing_bp.site_id}' queda fijado tras la primera publicación. Duplica el proyecto para usar otro ID.",
                status_code=409,
                error_code="site_id_locked",
                details={"locked_site_id": existing_bp.site_id, "requested_site_id": clean_slug},
            )
        if not locked and clean_slug in self.registry.specs:
            locked = True

        normalized = blueprint.model_copy(
            update={
                "site_id": clean_slug,
                "subdomain": clean_slug,
                "site_id_locked": locked,
                "updated_at": datetime.now(UTC),
            }
        )
        return await self.save_blueprint(normalized)

    def _record_in_memory_site_version(
        self,
        spec: SiteSpec,
        *,
        change_summary: str = "",
    ) -> list[int]:
        site_versions = self.registry.versions.setdefault(spec.site_id, {})
        site_summaries = self.registry.version_summaries.setdefault(spec.site_id, {})
        site_versions[spec.version] = spec
        site_summaries[spec.version] = SiteVersionSummary(
            spec_id=spec.spec_id,
            version=spec.version,
            status=spec.status,
            published_at=spec.published_at,
            change_summary=change_summary[:500],
            is_active=True,
        )
        for ver_num, summ in list(site_summaries.items()):
            if ver_num != spec.version and summ.is_active:
                site_summaries[ver_num] = summ.model_copy(update={"is_active": False})

        ordered_versions = sorted(site_versions.keys(), reverse=True)
        stale_versions: list[int] = []
        for stale_ver in ordered_versions[_MAX_SITE_VERSION_SNAPSHOTS:]:
            site_versions.pop(stale_ver, None)
            site_summaries.pop(stale_ver, None)
            stale_versions.append(stale_ver)
        return stale_versions

    async def record_site_version(
        self,
        spec: SiteSpec,
        *,
        change_summary: str = "",
    ) -> None:
        """Store a SiteSpec snapshot keeping at most the latest 10 versions per site."""
        stale_versions = self._record_in_memory_site_version(spec, change_summary=change_summary)
        if not self.firestore.is_remote_enabled():
            return
        writes: list[dict[str, Any]] = [
            self.firestore.build_update_write(
                f"sites/{spec.site_id}/versions/v{spec.version}",
                {
                    "version": spec.version,
                    "change_summary": change_summary[:500],
                    "published_at": spec.published_at,
                    "site_spec": spec.model_dump(mode="json"),
                },
            )
        ]
        for stale_ver in stale_versions:
            writes.append(
                self.firestore.build_delete_write(
                    f"sites/{spec.site_id}/versions/v{stale_ver}"
                )
            )
        await self.firestore.commit_writes(writes)

    async def list_site_versions(self, site_id: str) -> ListSiteVersionsResponse:
        """List stored SiteSpec snapshots for rollback in Mis Sitios Web."""
        active_spec = await self.get_published_spec(site_id)
        if self.firestore.is_remote_enabled() and not self.registry.versions.get(site_id):
            docs = await self.firestore.list_documents(f"sites/{site_id}/versions")
            for doc in docs:
                raw_spec = doc.get("site_spec") if isinstance(doc, dict) else None
                if not isinstance(raw_spec, dict):
                    continue
                with contextlib.suppress(ValidationError):
                    parsed = SiteSpec.model_validate(_sanitize_legacy_site_spec_dict(raw_spec))
                    self.registry.versions.setdefault(site_id, {})[parsed.version] = parsed
                    self.registry.version_summaries.setdefault(site_id, {})[parsed.version] = (
                        SiteVersionSummary(
                            spec_id=parsed.spec_id,
                            version=parsed.version,
                            status=parsed.status,
                            published_at=parsed.published_at,
                            change_summary=str(doc.get("change_summary") or ""),
                            is_active=(parsed.version == active_spec.version),
                        )
                    )
        if active_spec.version not in self.registry.versions.get(site_id, {}):
            self.registry.versions.setdefault(site_id, {})[active_spec.version] = active_spec
            self.registry.version_summaries.setdefault(site_id, {})[active_spec.version] = (
                SiteVersionSummary(
                    spec_id=active_spec.spec_id,
                    version=active_spec.version,
                    status=active_spec.status,
                    published_at=active_spec.published_at,
                    change_summary="Versión activa",
                    is_active=True,
                )
            )

        summaries = sorted(
            (
                summ.model_copy(update={"is_active": summ.version == active_spec.version})
                for summ in self.registry.version_summaries.get(site_id, {}).values()
            ),
            key=lambda s: s.version,
            reverse=True,
        )
        return ListSiteVersionsResponse(
            site_id=site_id,
            active_version=active_spec.version,
            versions=summaries,
        )

    async def restore_site_version(self, site_id: str, version: int) -> RestoreVersionResponse:
        """Restore a historical SiteSpec snapshot as a new active published version."""
        await self.list_site_versions(site_id)
        current_spec = await self.get_published_spec(site_id)
        target_spec = self.registry.versions.get(site_id, {}).get(version)
        if target_spec is None:
            raise ResourceNotFoundError(f"Version v{version} not found for site '{site_id}'.")

        next_version = current_spec.version + 1
        restored = self._with_computed_live_urls(
            target_spec.model_copy(
                update={
                    "spec_id": f"spec-{site_id}-v{next_version}",
                    "version": next_version,
                    "status": SiteStatus.PUBLISHED,
                    "is_root_portfolio": current_spec.is_root_portfolio,
                    "maintenance_mode": current_spec.maintenance_mode,
                    "published_at": datetime.now(UTC),
                }
            )
        )
        self.registry.specs[site_id] = restored
        await self.publish_site_atomically(
            restored,
            change_summary=f"Restaurada desde v{version}",
        )
        return RestoreVersionResponse(
            site_id=site_id,
            restored_from_version=version,
            site_spec=restored,
        )

    async def apply_config_no_ai(self, body: ApplyConfigNoAiRequest) -> ApplyConfigNoAiResponse:
        """Apply non-generative updates directly to a published site at 0 tokens."""
        bp = body.blueprint
        spec = await self.get_published_spec(bp.site_id)
        prev_bp = self.registry.blueprints.get(bp.site_id) or self.registry.plans.get(
            bp.blueprint_id
        )

        reasons_requiring_ai: list[str] = []
        if prev_bp is not None:
            if bp.general_instructions.strip() != prev_bp.general_instructions.strip():
                reasons_requiring_ai.append("general_instructions")
            prev_secs = {s.section_id: s for s in prev_bp.special_sections}
            next_secs = {s.section_id: s for s in bp.special_sections}
            if set(prev_secs.keys()) != set(next_secs.keys()):
                reasons_requiring_ai.append("special_sections_membership")
            else:
                for sid, sec in next_secs.items():
                    old_sec = prev_secs[sid]
                    if sec.kind != old_sec.kind:
                        reasons_requiring_ai.append(f"{sid}:kind")
                    elif sec.kind in {
                        SpecialSectionKind.EVALUATOR,
                        SpecialSectionKind.RAG,
                        SpecialSectionKind.SYNC_SOURCES,
                    } and (
                        sec.instructions.strip() != old_sec.instructions.strip()
                        or [r.source_id for r in sec.reference_sources]
                        != [r.source_id for r in old_sec.reference_sources]
                    ):
                        reasons_requiring_ai.append(f"{sid}:instructions_or_sources")
                    elif (
                        sec.kind == SpecialSectionKind.EVALUATOR
                        and sec.evaluator_config
                        and old_sec.evaluator_config
                        and sec.evaluator_config.decisions_prompt.strip()
                        != old_sec.evaluator_config.decisions_prompt.strip()
                    ):
                        reasons_requiring_ai.append(f"{sid}:decisions_prompt")
                    elif (
                        sec.kind == SpecialSectionKind.CATALOG
                        and sec.catalog_config
                        and sec.catalog_config.mode == CatalogMode.AI_AUTO
                        and old_sec.catalog_config
                        and (
                            sec.instructions.strip() != old_sec.instructions.strip()
                            or [m.source_id for m in sec.catalog_config.media_sources]
                            != [m.source_id for m in old_sec.catalog_config.media_sources]
                        )
                    ):
                        reasons_requiring_ai.append(f"{sid}:ai_catalog_sources")

        added_locales = set(bp.supported_locales) - set(spec.supported_locales)
        if added_locales:
            reasons_requiring_ai.append("added_locales")

        if reasons_requiring_ai:
            raise DomainError(
                "Los cambios seleccionados requieren regenerar contenido con IA.",
                status_code=422,
                error_code="requires_ai_regeneration",
                details={"reasons": reasons_requiring_ai},
            )

        layout_theme_prefs = {
            "auto_system_theme": bp.design_tokens.auto_system_theme,
            "light_style_id": bp.design_tokens.light_style_id,
            "dark_style_id": bp.design_tokens.dark_style_id,
            "layout_width": bp.design_tokens.layout_width,
            "layout_density": bp.design_tokens.layout_density,
            "desktop_layout": bp.design_tokens.desktop_layout,
        }
        if self.style_service is not None and bp.style_id:
            resolved_style_tokens = await self.style_service.resolve_design_tokens(
                bp.recommended_theme, bp.style_id
            )
            next_tokens = resolved_style_tokens.model_copy(
                update={
                    "border_radius_px": bp.design_tokens.border_radius_px,
                    "font_heading": bp.design_tokens.font_heading or resolved_style_tokens.font_heading,
                    "font_body": bp.design_tokens.font_body or resolved_style_tokens.font_body,
                    **layout_theme_prefs,
                }
            )
        elif bp.design_tokens.custom_design_md or bp.custom_design_md:
            next_tokens = bp.design_tokens.model_copy(
                update={
                    "theme": bp.recommended_theme,
                    "custom_design_md": bp.design_tokens.custom_design_md or bp.custom_design_md,
                    **layout_theme_prefs,
                }
            )
        else:
            base_theme_tokens = design_tokens_for_theme(bp.recommended_theme)
            next_tokens = base_theme_tokens.model_copy(
                update={
                    "border_radius_px": bp.design_tokens.border_radius_px,
                    "font_heading": bp.design_tokens.font_heading or base_theme_tokens.font_heading,
                    "font_body": bp.design_tokens.font_body or base_theme_tokens.font_body,
                    **layout_theme_prefs,
                }
            )

        special_by_id = {s.section_id: s for s in bp.special_sections}
        collections_updated: list[str] = []
        updated_bindings = []
        for binding in spec.inference_bindings:
            sec = special_by_id.get(binding.section_id or "")
            if sec is None:
                updated_bindings.append(binding)
                continue
            if sec.kind == SpecialSectionKind.EVALUATOR and sec.evaluator_config:
                ev = sec.evaluator_config
                updated_qs = (
                    [c.question.model_copy(update={"weight": c.weight}) for c in ev.criteria]
                    if ev.criteria
                    else binding.decision_questions
                )
                updated_bindings.append(
                    binding.model_copy(
                        update={
                            "connection_id": bp.decision_connection_id or binding.connection_id,
                            "connection_name": bp.decision_connection_name or binding.connection_name,
                            "decision_questions": updated_qs,
                            "pass_images_at_runtime": ev.pass_images_at_runtime,
                        }
                    )
                )
            elif sec.kind == SpecialSectionKind.RAG and sec.rag_config:
                rg = sec.rag_config
                updated_bindings.append(
                    binding.model_copy(
                        update={
                            "connection_id": bp.web_connection_id or binding.connection_id,
                            "connection_name": bp.web_connection_name or binding.connection_name,
                            "connection_ids": (
                                list(bp.web_connection_ids)
                                if bp.web_connection_ids
                                else list(binding.connection_ids)
                            ),
                            "connection_names": (
                                list(bp.web_connection_names)
                                if bp.web_connection_names
                                else list(binding.connection_names)
                            ),
                            "rag_mode": rg.rag_mode,
                            "latex_pdf_mode": rg.latex_pdf_mode,
                            "latex_template": rg.latex_template,
                            "task_guardrail_instructions": rg.task_guardrail_instructions,
                            "guardrail_system1_enabled": rg.guardrail_system1_enabled,
                            "guardrail_connection_id": rg.guardrail_connection_id
                            or bp.decision_connection_id,
                            "guardrail_failure_policy": rg.guardrail_failure_policy,
                            "pass_images_at_runtime": rg.pass_images_at_runtime,
                            "include_sync_sources": rg.include_sync_sources,
                        }
                    )
                )
            else:
                updated_bindings.append(binding)

        # Sync catalog items at 0 tokens directly to Firestore
        site_cols = self.registry.collections.setdefault(bp.site_id, {})
        if bp.catalog_items:
            by_col: dict[str, list[dict[str, Any]]] = {}
            for cat_item in bp.catalog_items:
                rec = self._catalog_item_to_record(cat_item)
                by_col.setdefault(cat_item.collection_name, []).append(rec)
                if self.firestore.is_remote_enabled():
                    await self.firestore.upsert_document(
                        firestore_collection_item_doc_path(
                            bp.site_id, cat_item.collection_name, cat_item.item_id
                        ),
                        rec,
                    )
            for col_name, col_records in by_col.items():
                site_cols[col_name] = col_records
                collections_updated.append(col_name)
        for sec in bp.special_sections:
            if (
                sec.kind == SpecialSectionKind.CATALOG
                and sec.catalog_config
                and sec.catalog_config.mode == CatalogMode.MANUAL
                and sec.catalog_config.manual_items
            ):
                col_name = sec.catalog_config.collection_name or f"catalog_{sec.section_id}"
                col_items: list[dict[str, Any]] = []
                for idx, item in enumerate(sec.catalog_config.manual_items):
                    record: dict[str, Any] = {
                        "id": item.item_id or f"item-{idx + 1}",
                        "title": item.title,
                        "summary": item.description,
                        "description": item.description,
                        "tags": list(item.tags),
                    }
                    if item.link_url:
                        record["url"] = item.link_url
                    if item.media_ref is not None:
                        record["media_url"] = item.media_ref.uri_or_ref
                        record["media_mime_type"] = item.media_ref.metadata.get(
                            "mime_type", "image/webp"
                        )
                        record["media_alt"] = item.media_ref.title or item.title
                    col_items.append(record)
                    if self.firestore.is_remote_enabled():
                        await self.firestore.upsert_document(
                            firestore_collection_item_doc_path(
                                bp.site_id, col_name, str(record["id"])
                            ),
                            record,
                        )
                site_cols[col_name] = col_items
                if col_name not in collections_updated:
                    collections_updated.append(col_name)

        next_available_styles = list(spec.available_styles)
        active_style_id = next_tokens.style_id or bp.recommended_theme.value
        extra_req_styles = [next_tokens.light_style_id, next_tokens.dark_style_id]
        if self.style_service is not None:
            all_styles_resp = await self.style_service.list_styles()
            next_available_styles = self.style_service.filter_available_styles(
                list(all_styles_resp.styles),
                bp.selectable_style_ids,
                active_style_id,
                extra_required_ids=extra_req_styles,
            )
        elif bp.selectable_style_ids:
            allowed_ids = set(bp.selectable_style_ids)
            if active_style_id:
                allowed_ids.add(active_style_id)
            for extra_id in extra_req_styles:
                if extra_id:
                    allowed_ids.add(extra_id)
            filtered = [s for s in spec.available_styles if s.style_id in allowed_ids]
            if filtered:
                next_available_styles = filtered

        prev_secs_by_id = (
            {s.section_id: s for s in prev_bp.special_sections}
            if prev_bp is not None
            else {}
        )
        default_loc_val = bp.default_locale.value
        supported_loc_vals = [loc.value for loc in bp.supported_locales] or [default_loc_val]

        def _updated_component_titles(comp: ComponentSpec, sec_id: str) -> ComponentSpec:
            sec_obj = special_by_id.get(sec_id)
            if sec_obj is None:
                return comp
            new_title = sec_obj.title.strip()[:200]
            if not new_title:
                return comp
            old_sec = prev_secs_by_id.get(sec_id)
            old_title = old_sec.title.strip()[:200] if old_sec is not None else ""
            next_props = dict(comp.props)
            next_props["title"] = new_title
            next_props[f"title_{default_loc_val}"] = new_title
            for loc_key in supported_loc_vals:
                if loc_key == default_loc_val:
                    continue
                existing_loc_title = str(next_props.get(f"title_{loc_key}") or "").strip()
                if not existing_loc_title or (old_title and existing_loc_title == old_title):
                    next_props[f"title_{loc_key}"] = new_title
            return comp.model_copy(update={"props": next_props})

        updated_pages: list[PageSpec] = []
        for page in spec.pages:
            next_blocks: list[PageBlockSpec] = []
            for blk in page.blocks:
                if (
                    blk.kind == PageBlockKind.SPECIAL_SLOT
                    and blk.component is not None
                    and blk.slot_section_id
                ):
                    next_blocks.append(
                        blk.model_copy(
                            update={
                                "component": _updated_component_titles(
                                    blk.component, blk.slot_section_id
                                )
                            }
                        )
                    )
                else:
                    next_blocks.append(blk)

            next_sections: list[PageSectionSpec] = []
            for psec in page.sections:
                sec_obj = special_by_id.get(psec.section_id)
                if sec_obj is not None and sec_obj.title.strip():
                    new_title = sec_obj.title.strip()[:200]
                    old_sec = prev_secs_by_id.get(psec.section_id)
                    old_title = old_sec.title.strip()[:200] if old_sec is not None else ""
                    next_title_i18n = dict(psec.title_i18n)
                    next_title_i18n[default_loc_val] = new_title
                    for loc_key in supported_loc_vals:
                        if loc_key == default_loc_val:
                            continue
                        existing_loc_title = str(next_title_i18n.get(loc_key) or "").strip()
                        if not existing_loc_title or (
                            old_title and existing_loc_title == old_title
                        ):
                            next_title_i18n[loc_key] = new_title
                    next_comps = [
                        _updated_component_titles(c, psec.section_id)
                        for c in psec.components
                    ]
                    next_sections.append(
                        psec.model_copy(
                            update={
                                "title_i18n": next_title_i18n,
                                "components": next_comps,
                            }
                        )
                    )
                else:
                    next_sections.append(psec)

            updated_pages.append(
                page.model_copy(update={"blocks": next_blocks, "sections": next_sections})
            )

        next_version = spec.version + 1
        effective_target = (
            DeploymentTarget.HYBRID_LOAD_BALANCED
            if spec.is_root_portfolio
            else bp.deployment_target
        )
        updated_spec = self._with_computed_live_urls(
            spec.model_copy(
                update={
                    "spec_id": f"spec-{bp.site_id}-v{next_version}",
                    "version": next_version,
                    "custom_domain": body.custom_domain or spec.custom_domain,
                    "deployment_target": effective_target,
                    "supported_locales": bp.supported_locales,
                    "default_locale": bp.default_locale,
                    "design_tokens": next_tokens,
                    "show_theme_selector": bp.show_theme_selector,
                    "selectable_style_ids": list(bp.selectable_style_ids),
                    "available_styles": next_available_styles,
                    "pages": updated_pages,
                    "inference_bindings": updated_bindings,
                    "creation_connection_id": bp.creation_connection_id,
                    "creation_connection_name": bp.creation_connection_name,
                    "web_connection_id": bp.web_connection_id,
                    "web_connection_name": bp.web_connection_name,
                    "web_connection_ids": list(bp.web_connection_ids),
                    "web_connection_names": list(bp.web_connection_names),
                    "decision_connection_id": bp.decision_connection_id,
                    "decision_connection_name": bp.decision_connection_name,
                    "guardrail_connection_id": bp.guardrail_connection_id,
                    "guardrail_connection_name": bp.guardrail_connection_name,
                    "visitor_rate_limit_per_min": bp.visitor_rate_limit_per_min,
                    "export_config": spec.export_config.model_copy(
                        update={"deployment_target": effective_target}
                    ),
                    "published_at": datetime.now(UTC),
                }
            )
        )
        updated_bp = bp.model_copy(
            update={
                "status": updated_spec.status,
                "site_id_locked": True,
                "design_tokens": next_tokens,
                "inference_bindings": updated_bindings,
                "updated_at": datetime.now(UTC),
            }
        )
        self.registry.plans[updated_bp.blueprint_id] = updated_bp
        self.registry.blueprints[updated_bp.site_id] = updated_bp
        self.registry.specs[updated_bp.site_id] = updated_spec
        await self.publish_site_atomically(
            updated_spec,
            change_summary="Actualización de configuración sin IA (0 tokens)",
            blueprint=updated_bp,
        )

        return ApplyConfigNoAiResponse(
            blueprint=updated_bp,
            site_spec=updated_spec,
            collections_updated=collections_updated,
            version=next_version,
        )

    async def save_run_record(
        self,
        run: HarnessRunRecord,
        *,
        update_mask: list[str] | None = None,
    ) -> HarnessRunRecord:
        """Persist a HarnessRunRecord checkpoint in memory and Firestore with TTL & cancel guard."""
        if run.status != HarnessRunStatus.CANCELLED:
            existing_local = self.registry.runs.get(run.run_id)
            if existing_local is not None and existing_local.status == HarnessRunStatus.CANCELLED:
                return existing_local
            if self.firestore.is_remote_enabled():
                remote_doc = await self.firestore.get_document(
                    f"{_ADMIN_RUNS_COLLECTION}/{run.run_id}"
                )
                if (
                    isinstance(remote_doc, dict)
                    and remote_doc.get("status") == HarnessRunStatus.CANCELLED.value
                ):
                    try:
                        cancelled_run = HarnessRunRecord.model_validate(remote_doc)
                    except ValidationError:
                        cancelled_run = run.model_copy(
                            update={
                                "status": HarnessRunStatus.CANCELLED,
                                "error_message": str(
                                    remote_doc.get("error_message")
                                    or "Ejecución cancelada por el usuario."
                                ),
                            }
                        )
                    self.registry.runs[run.run_id] = cancelled_run
                    return cancelled_run

        self.registry.runs[run.run_id] = run
        if self.firestore.is_remote_enabled():
            doc_payload: dict[str, Any] = {
                **run.model_dump(mode="json"),
                "expire_at": datetime.now(UTC) + timedelta(days=30),
            }
            effective_mask: list[str] | None = None
            if update_mask:
                effective_mask = list(dict.fromkeys([*update_mask, "expire_at"]))
            await self.firestore.upsert_document(
                f"{_ADMIN_RUNS_COLLECTION}/{run.run_id}",
                doc_payload,
                update_mask=effective_mask,
            )
        return run

    async def get_run_record(self, run_id: str) -> HarnessRunRecord:
        """Fetch a persisted HarnessRunRecord by run_id."""
        run = self.registry.runs.get(run_id)
        if run is None and self.firestore.is_remote_enabled():
            doc = await self.firestore.get_document(f"{_ADMIN_RUNS_COLLECTION}/{run_id}")
            if isinstance(doc, dict) and doc.get("run_id"):
                with contextlib.suppress(ValidationError):
                    run = HarnessRunRecord.model_validate(doc)
                    self.registry.runs[run_id] = run
        if run is None:
            raise ResourceNotFoundError(f"Harness run '{run_id}' not found.")
        return run

    async def list_run_records(self, *, site_id: str | None = None) -> ListRunsResponse:
        """List persisted harness runs ordered by updated_at descending."""
        if self.firestore.is_remote_enabled():
            docs = await self.firestore.list_documents(_ADMIN_RUNS_COLLECTION)
            for doc in docs:
                if isinstance(doc, dict) and doc.get("run_id"):
                    with contextlib.suppress(ValidationError):
                        parsed = HarnessRunRecord.model_validate(doc)
                        self.registry.runs.setdefault(parsed.run_id, parsed)
        runs = [
            r
            for r in self.registry.runs.values()
            if site_id is None or r.site_id == site_id
        ]
        runs.sort(key=lambda r: r.updated_at, reverse=True)
        return ListRunsResponse(runs=runs, total=len(runs))

    async def get_latest_run_trace_for_site(self, site_id: str) -> dict[str, Any]:
        """Return latest HarnessRunRecord trace dictionary for FastMCP auditing."""
        listing = await self.list_run_records(site_id=site_id)
        if not listing.runs:
            raise ResourceNotFoundError(f"No harness runs found for site '{site_id}'.")
        return listing.runs[0].model_dump(mode="json")

    @staticmethod
    def _block_plain_excerpt(blk: PageBlockSpec, default_locale: str) -> str:
        if blk.kind == PageBlockKind.SPECIAL_SLOT:
            props = blk.component.props if blk.component is not None else {}
            title = (
                str(props.get(f"title_{default_locale}") or props.get("title") or "").strip()
            )
            title_en = str(props.get("title_en") or "").strip()
            slot_label = blk.slot_section_id or (
                blk.component.component_kind if blk.component else ""
            )
            if title or title_en:
                return f"special_slot ({slot_label}) · es='{title}' en='{title_en}'"[:180]
            return f"special_slot ({slot_label})"
        if blk.kind == PageBlockKind.SANDBOX_IFRAME:
            raw_sb = blk.sandbox_iframe.html_content if blk.sandbox_iframe else ""
            plain_sb = re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", raw_sb or "")).strip()
            return plain_sb[:180] if plain_sb else "sandbox_iframe"
        raw_html = blk.html_i18n.get(default_locale) or next(
            (v for v in blk.html_i18n.values() if str(v or "").strip()), ""
        )
        plain = re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", raw_html)).strip()
        return plain[:180]

    @staticmethod
    def _compute_block_diffs(
        original_blocks: list[PageBlockSpec],
        proposed_blocks: list[PageBlockSpec],
        default_locale: str,
    ) -> list[SiteEditProposalBlockDiff]:
        orig_by_id = {b.block_id: b for b in original_blocks}
        prop_by_id = {b.block_id: b for b in proposed_blocks}
        diffs: list[SiteEditProposalBlockDiff] = []

        for blk in proposed_blocks:
            orig = orig_by_id.get(blk.block_id)
            if orig is None:
                diffs.append(
                    SiteEditProposalBlockDiff(
                        block_id=blk.block_id,
                        action="added",
                        kind=blk.kind,
                        before_excerpt="",
                        after_excerpt=SiteService._block_plain_excerpt(blk, default_locale),
                        locales_changed=sorted(blk.html_i18n.keys()),
                    )
                )
                continue
            changed_locs = sorted(
                {
                    loc
                    for loc in (set(orig.html_i18n.keys()) | set(blk.html_i18n.keys()))
                    if orig.html_i18n.get(loc, "") != blk.html_i18n.get(loc, "")
                }
            )
            css_changed = (orig.scoped_css or "") != (blk.scoped_css or "")
            sb_changed = (
                (orig.sandbox_iframe.html_content if orig.sandbox_iframe else "")
                != (blk.sandbox_iframe.html_content if blk.sandbox_iframe else "")
            )
            slot_title_locs: list[str] = []
            if blk.kind == PageBlockKind.SPECIAL_SLOT:
                orig_props = orig.component.props if orig.component is not None else {}
                next_props = blk.component.props if blk.component is not None else {}
                for k in set(orig_props.keys()) | set(next_props.keys()):
                    if (k == "title" or k.startswith("title_")) and orig_props.get(k) != next_props.get(k):
                        slot_title_locs.append(k)
            if changed_locs or css_changed or sb_changed or slot_title_locs:
                diffs.append(
                    SiteEditProposalBlockDiff(
                        block_id=blk.block_id,
                        action="updated",
                        kind=blk.kind,
                        before_excerpt=SiteService._block_plain_excerpt(orig, default_locale),
                        after_excerpt=SiteService._block_plain_excerpt(blk, default_locale),
                        locales_changed=sorted(set(changed_locs) | set(slot_title_locs)),
                    )
                )

        for blk in original_blocks:
            if blk.block_id not in prop_by_id:
                diffs.append(
                    SiteEditProposalBlockDiff(
                        block_id=blk.block_id,
                        action="removed",
                        kind=blk.kind,
                        before_excerpt=SiteService._block_plain_excerpt(blk, default_locale),
                        after_excerpt="",
                        locales_changed=sorted(blk.html_i18n.keys()),
                    )
                )
        return diffs

    async def create_edit_proposal(
        self,
        site_id: str,
        body: CreateSiteEditProposalRequest,
    ) -> SiteEditProposal:
        """Stage a sanitized edit proposal for a published site without mutating live data."""
        await self._hydrate_site_from_firestore(site_id)
        spec = await self.get_published_spec(site_id)
        default_loc = spec.default_locale.value
        locales = [loc.value for loc in spec.supported_locales] or [default_loc]
        original_blocks = (
            sorted(spec.pages[0].blocks, key=lambda b: b.order) if spec.pages else []
        )
        site_title = (
            (spec.pages[0].title_i18n.get(default_loc) or "").strip()
            if spec.pages
            else ""
        ) or spec.subdomain

        warnings: list[str] = []
        proposed_blocks: list[PageBlockSpec] | None = None
        block_diffs: list[SiteEditProposalBlockDiff] = []

        if body.blocks is not None or body.block_patches:
            if not spec.pages:
                raise DomainError(
                    f"Site '{site_id}' has no editable pages.",
                    status_code=422,
                    error_code="missing_pages",
                )
            if body.blocks is not None:
                working = [blk.model_copy(deep=True) for blk in body.blocks]
            else:
                working = [blk.model_copy(deep=True) for blk in original_blocks]
                for patch in body.block_patches:
                    if patch.op == BlockPatchOp.DELETE:
                        idx = next(
                            (i for i, b in enumerate(working) if b.block_id == patch.block_id),
                            None,
                        )
                        if idx is None:
                            warnings.append(
                                f"Bloque '{patch.block_id}' no encontrado para eliminar."
                            )
                            continue
                        if working[idx].kind == PageBlockKind.SPECIAL_SLOT:
                            warnings.append(
                                f"Slot especial '{patch.block_id}' protegido frente a eliminación."
                            )
                            continue
                        working.pop(idx)
                        continue

                    if patch.op == BlockPatchOp.UPDATE:
                        idx = next(
                            (i for i, b in enumerate(working) if b.block_id == patch.block_id),
                            None,
                        )
                        if idx is None:
                            raise ResourceNotFoundError(
                                f"Block '{patch.block_id}' not found in site '{site_id}'."
                            )
                        existing = working[idx]
                        if existing.kind == PageBlockKind.SPECIAL_SLOT:
                            if patch.slot_titles and existing.component is not None:
                                allowed_title_keys = {
                                    "title",
                                    "title_es",
                                    "title_en",
                                    *(f"title_{loc}" for loc in locales),
                                }
                                next_props = dict(existing.component.props)
                                applied_any = False
                                for raw_k, raw_v in patch.slot_titles.items():
                                    norm_k = (
                                        raw_k
                                        if raw_k == "title" or raw_k.startswith("title_")
                                        else f"title_{raw_k}"
                                    )
                                    if norm_k in allowed_title_keys and isinstance(raw_v, str):
                                        next_props[norm_k] = raw_v.strip()[:200]
                                        applied_any = True
                                if applied_any:
                                    working[idx] = existing.model_copy(
                                        update={
                                            "component": existing.component.model_copy(
                                                update={"props": next_props}
                                            )
                                        }
                                    )
                                if patch.html_i18n or patch.scoped_css is not None:
                                    warnings.append(
                                        f"Slot especial '{patch.block_id}': solo se actualizaron los títulos; el HTML/bindings están protegidos."
                                    )
                                continue
                            warnings.append(
                                f"Slot especial '{patch.block_id}' protegido; no se puede sobrescribir por MCP."
                            )
                            continue
                        merged_html = dict(existing.html_i18n)
                        for loc, raw_html in patch.html_i18n.items():
                            merged_html[loc] = str(raw_html)
                        next_css = (
                            patch.scoped_css
                            if patch.scoped_css is not None
                            else existing.scoped_css
                        )
                        working[idx] = existing.model_copy(
                            update={"html_i18n": merged_html, "scoped_css": next_css}
                        )
                        continue

                    if patch.op == BlockPatchOp.INSERT:
                        if patch.kind == PageBlockKind.SPECIAL_SLOT:
                            warnings.append(
                                f"No se permite insertar special_slot '{patch.block_id}' vía MCP."
                            )
                            continue
                        clean_bid = (
                            re.sub(r"[^a-zA-Z0-9_-]+", "-", patch.block_id).strip("-")
                            or f"blk-{len(working) + 1}"
                        )
                        if any(b.block_id == clean_bid for b in working):
                            clean_bid = f"{clean_bid}-{len(working) + 1}"
                        first_html = next(
                            (str(v) for v in patch.html_i18n.values() if str(v).strip()),
                            "",
                        )
                        html_map = dict(patch.html_i18n)
                        for loc in locales:
                            if not str(html_map.get(loc) or "").strip() and first_html:
                                html_map[loc] = first_html
                        new_blk = PageBlockSpec(
                            block_id=clean_bid,
                            kind=PageBlockKind.FREE_HTML,
                            order=len(working),
                            source_section_id=patch.source_section_id,
                            html_i18n=html_map,
                            scoped_css=patch.scoped_css or "",
                        )
                        insert_at = len(working)
                        if patch.after_block_id == "_start_":
                            insert_at = 0
                        elif patch.after_block_id and patch.after_block_id != "_end_":
                            anchor_idx = next(
                                (
                                    i
                                    for i, b in enumerate(working)
                                    if b.block_id == patch.after_block_id
                                ),
                                None,
                            )
                            if anchor_idx is not None:
                                insert_at = anchor_idx + 1
                        working.insert(insert_at, new_blk)

            proposed_blocks, sanitize_warnings = self._sanitize_blocks_for_site(
                spec, original_blocks, working
            )
            warnings.extend(sanitize_warnings)
            block_diffs = self._compute_block_diffs(
                original_blocks, proposed_blocks, default_loc
            )

        proposal = SiteEditProposal(
            proposal_id=f"prop-{uuid.uuid4().hex[:12]}",
            site_id=site_id,
            site_title=site_title,
            status=EditProposalStatus.PENDING,
            source=body.source,
            summary=body.summary,
            base_version=spec.version,
            proposed_blocks=proposed_blocks,
            proposed_title_i18n=body.title_i18n,
            proposed_meta_description_i18n=body.meta_description_i18n,
            proposed_catalog_upserts=list(body.catalog_upserts),
            proposed_catalog_deletes=list(body.catalog_deletes),
            block_diffs=block_diffs,
            warnings=warnings,
            created_at=datetime.now(UTC),
        )
        self.registry.edit_proposals[proposal.proposal_id] = proposal
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_ADMIN_PROPOSALS_COLLECTION}/{proposal.proposal_id}",
                {
                    **proposal.model_dump(mode="json"),
                    "expire_at": datetime.now(UTC) + timedelta(days=30),
                },
            )
        return proposal

    async def get_edit_proposal(self, proposal_id: str) -> SiteEditProposal:
        """Retrieve a staged edit proposal by ID."""
        proposal = self.registry.edit_proposals.get(proposal_id)
        if proposal is None and self.firestore.is_remote_enabled():
            doc = await self.firestore.get_document(
                f"{_ADMIN_PROPOSALS_COLLECTION}/{proposal_id}"
            )
            if isinstance(doc, dict) and doc.get("proposal_id"):
                with contextlib.suppress(ValidationError):
                    proposal = SiteEditProposal.model_validate(doc)
                    self.registry.edit_proposals[proposal_id] = proposal
        if proposal is None:
            raise ResourceNotFoundError(f"Edit proposal '{proposal_id}' not found.")
        return proposal

    async def list_edit_proposals(
        self,
        *,
        site_id: str | None = None,
        status: EditProposalStatus | None = None,
    ) -> ListSiteEditProposalsResponse:
        """List staged edit proposals ordered by creation date descending."""
        if self.firestore.is_remote_enabled():
            docs = await self.firestore.list_documents(_ADMIN_PROPOSALS_COLLECTION)
            for doc in docs:
                if isinstance(doc, dict) and doc.get("proposal_id"):
                    with contextlib.suppress(ValidationError):
                        parsed = SiteEditProposal.model_validate(doc)
                        self.registry.edit_proposals[parsed.proposal_id] = parsed

        site_filtered = [
            p
            for p in self.registry.edit_proposals.values()
            if site_id is None or p.site_id == site_id
        ]
        pending_count = sum(
            1 for p in site_filtered if p.status == EditProposalStatus.PENDING
        )
        filtered = [
            p for p in site_filtered if status is None or p.status == status
        ]
        filtered.sort(key=lambda p: p.created_at, reverse=True)
        return ListSiteEditProposalsResponse(
            proposals=filtered,
            total=len(filtered),
            pending_count=pending_count,
        )

    async def approve_edit_proposal(
        self,
        proposal_id: str,
        *,
        reviewed_by: str | None = None,
    ) -> ApproveSiteEditProposalResponse:
        """Manually approve and publish a pending edit proposal from the Admin Panel."""
        proposal = await self.get_edit_proposal(proposal_id)
        if proposal.status != EditProposalStatus.PENDING:
            raise DomainError(
                f"Edit proposal '{proposal_id}' has already been {proposal.status.value}.",
                status_code=409,
                error_code="proposal_already_reviewed",
            )

        await self._hydrate_site_from_firestore(proposal.site_id)
        current_spec = await self.get_published_spec(proposal.site_id)
        latest_spec = current_spec
        warnings: list[str] = list(proposal.warnings)

        if (
            proposal.proposed_blocks is not None
            or proposal.proposed_title_i18n is not None
            or proposal.proposed_meta_description_i18n is not None
        ):
            base_blocks = (
                list(current_spec.pages[0].blocks) if current_spec.pages else []
            )
            content_resp = await self.update_site_content(
                proposal.site_id,
                UpdateSiteContentRequest(
                    blocks=(
                        list(proposal.proposed_blocks)
                        if proposal.proposed_blocks is not None
                        else base_blocks
                    ),
                    title_i18n=proposal.proposed_title_i18n,
                    meta_description_i18n=proposal.proposed_meta_description_i18n,
                    change_summary=(
                        f"Propuesta aprobada ({proposal.source}): {proposal.summary[:160]}"
                    ),
                ),
            )
            latest_spec = content_resp.site_spec
            warnings.extend(content_resp.warnings)

        upserts_applied = 0
        for upsert in proposal.proposed_catalog_upserts:
            req = upsert.to_upsert_request()
            updated_existing = False
            if upsert.item_id:
                existing = await self.list_catalog_items(
                    proposal.site_id, collection_name=upsert.collection_name
                )
                if any(it.item_id == upsert.item_id for it in existing.items):
                    await self.update_catalog_item(
                        proposal.site_id, upsert.item_id, req
                    )
                    updated_existing = True
            if not updated_existing:
                await self.create_catalog_item(proposal.site_id, req)
            upserts_applied += 1

        deletes_applied = 0
        for delete_ref in proposal.proposed_catalog_deletes:
            try:
                await self.delete_catalog_item(
                    proposal.site_id,
                    delete_ref.item_id,
                    collection_name=delete_ref.collection_name,
                )
                deletes_applied += 1
            except ResourceNotFoundError:
                warnings.append(
                    f"Ítem de catálogo '{delete_ref.item_id}' ya no existía en '{delete_ref.collection_name}'."
                )

        updated_proposal = proposal.model_copy(
            update={
                "status": EditProposalStatus.APPROVED,
                "reviewed_at": datetime.now(UTC),
                "reviewed_by": (reviewed_by or "").strip() or None,
                "applied_version": latest_spec.version,
            }
        )
        self.registry.edit_proposals[proposal_id] = updated_proposal
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_ADMIN_PROPOSALS_COLLECTION}/{proposal_id}",
                {
                    **updated_proposal.model_dump(mode="json"),
                    "expire_at": datetime.now(UTC) + timedelta(days=30),
                },
            )
        if upserts_applied > 0 or deletes_applied > 0:
            await self._purge_edge_mirror_cache(
                latest_spec,
                warm=not latest_spec.maintenance_mode,
            )
        return ApproveSiteEditProposalResponse(
            proposal=updated_proposal,
            site_spec=latest_spec,
            catalog_upserts_applied=upserts_applied,
            catalog_deletes_applied=deletes_applied,
            warnings=warnings,
        )

    async def reject_edit_proposal(
        self,
        proposal_id: str,
        *,
        reason: str | None = None,
        reviewed_by: str | None = None,
    ) -> RejectSiteEditProposalResponse:
        """Reject a pending edit proposal without modifying the published site."""
        proposal = await self.get_edit_proposal(proposal_id)
        if proposal.status != EditProposalStatus.PENDING:
            raise DomainError(
                f"Edit proposal '{proposal_id}' has already been {proposal.status.value}.",
                status_code=409,
                error_code="proposal_already_reviewed",
            )
        updated_proposal = proposal.model_copy(
            update={
                "status": EditProposalStatus.REJECTED,
                "reviewed_at": datetime.now(UTC),
                "reviewed_by": (reviewed_by or "").strip() or None,
                "rejection_reason": (reason or "").strip() or None,
            }
        )
        self.registry.edit_proposals[proposal_id] = updated_proposal
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_ADMIN_PROPOSALS_COLLECTION}/{proposal_id}",
                {
                    **updated_proposal.model_dump(mode="json"),
                    "expire_at": datetime.now(UTC) + timedelta(days=30),
                },
            )
        return RejectSiteEditProposalResponse(proposal=updated_proposal)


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
        connection_ids: list[str] | None = None,
        section_id: str | None = None,
        rag_index_id: str | None = None,
        include_sync_sources: bool = True,
        plane: InferencePlane = InferencePlane.CONTROL_PLANE,
        client_ip: str = "global",
    ) -> list[str]:
        """Run similarity search over indexed site context chunks."""
        return await self._site_service.query_site_rag(
            site_id,
            query,
            top_k=top_k,
            connection_id=connection_id,
            connection_ids=connection_ids,
            section_id=section_id,
            rag_index_id=rag_index_id,
            include_sync_sources=include_sync_sources,
            plane=plane,
            client_ip=client_ip,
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

    async def sync_sync_sources_section(
        self,
        site_id: str,
        section_id: str,
        *,
        force: bool = False,
        notify_telegram: bool = True,
    ) -> dict[str, Any]:
        """Synchronize one sync_sources special section and apply surgical LLM patch on delta."""
        return await self._site_service.sync_sync_sources_section(
            site_id,
            section_id,
            force=force,
            notify_telegram=notify_telegram,
        )

    async def dispatch_due_syncs(self, *, force: bool = False) -> DispatchSyncResponse:
        """Poll all due sync_sources sections across published sites."""
        return await self._site_service.dispatch_due_syncs(force=force)
