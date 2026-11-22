"""Shared Firestore persistence, SiteService, RAGService, and SyncService."""

from __future__ import annotations

import hashlib
import html
import io
import json
import logging
import math
import os
import zipfile
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Any

import httpx

from app.core.config import Settings
from app.core.exceptions import DomainError, ResourceNotFoundError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    BuildSiteRequest,
    BuildSiteResponse,
    CollectionQueryResponse,
    ListSitesResponse,
    SiteSummary,
    SyncSiteRequest,
    SyncSiteResponse,
)
from app.schemas.blueprint import ContextSource, SiteBlueprint
from app.schemas.common import (
    DeploymentTarget,
    InferencePlane,
    SiteStatus,
    SourceType,
    StyleTheme,
)
from app.schemas.inference import EmbeddingRequest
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
from app.services.cloudflare_pages_service import CloudflarePagesDeployer
from app.services.gcp_auth import GcpMetadataTokenProvider
from app.services.ingestion_service import ExtractedSourceResult, IngestionService
from app.services.telegram_service import TelegramNotifier

logger = logging.getLogger(__name__)

_THEME_PALETTES: dict[StyleTheme, tuple[str, str, str, str]] = {
    StyleTheme.MINIMAL: ("#18181B", "#3B82F6", "#FFFFFF", "#F4F4F5"),
    StyleTheme.TERMINAL: ("#22C55E", "#10B981", "#09090B", "#18181B"),
    StyleTheme.BENTO: ("#2563EB", "#10B981", "#0B0F19", "#111827"),
    StyleTheme.BRUTALIST: ("#EF4444", "#FACC15", "#FFFBEB", "#FEF3C7"),
}


@dataclass
class InMemorySiteRegistry:
    """In-process cache and offline store backed by Firestore persistence."""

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
        cloudflare_deployer: CloudflarePagesDeployer | None = None,
    ) -> None:
        self.settings = settings
        self.registry = registry
        self.gateway = gateway
        self.telegram = telegram
        self.firestore = firestore or FirestoreRepository(settings)
        self.ingestion_service = ingestion_service or IngestionService(settings)
        self.cloudflare_deployer = cloudflare_deployer or CloudflarePagesDeployer(settings)

    def _ingest_site_document(self, doc: dict[str, Any]) -> str | None:
        site_id = doc.get("site_id")
        if not isinstance(site_id, str) or not site_id:
            return None

        raw_bp = doc.get("blueprint")
        if isinstance(raw_bp, dict):
            bp = SiteBlueprint.model_validate(raw_bp)
            self.registry.blueprints[site_id] = bp
            self.registry.ensure_site_collections(
                site_id, [c.collection_name for c in bp.collections]
            )

        raw_spec = doc.get("site_spec")
        if isinstance(raw_spec, dict):
            spec = SiteSpec.model_validate(raw_spec)
            self.registry.specs[site_id] = spec
            self.registry.ensure_site_collections(
                site_id, [c.collection_name for c in spec.collections]
            )

        raw_synced = doc.get("last_synced_at")
        if isinstance(raw_synced, str) and raw_synced:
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

    async def _hydrate_site_from_firestore(self, site_id: str) -> bool:
        if not self.firestore.is_remote_enabled():
            return False
        doc = await self.firestore.get_document(f"sites/{site_id}")
        if not doc:
            return False
        return self._ingest_site_document(doc) is not None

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

    async def list_sites(self) -> ListSitesResponse:
        """List planned and published sites hydrated with Firestore state."""
        if self.firestore.is_remote_enabled():
            docs = await self.firestore.list_documents("sites")
            for doc in docs:
                self._ingest_site_document(doc)

        site_ids = sorted(set(self.registry.blueprints.keys()) | set(self.registry.specs.keys()))
        summaries: list[SiteSummary] = []
        for sid in site_ids:
            spec = self.registry.specs.get(sid)
            bp = self.registry.blueprints.get(sid)
            if spec is not None:
                summaries.append(
                    SiteSummary(
                        site_id=sid,
                        subdomain=spec.subdomain,
                        site_title=bp.site_title if bp else spec.subdomain,
                        status=spec.status,
                        theme=spec.design_tokens.theme,
                        deployment_target=spec.deployment_target,
                        last_synced_at=self.registry.last_synced.get(sid),
                        published_version=spec.version,
                        estimated_monthly_cost_usd=0.0,
                    )
                )
            elif bp is not None:
                summaries.append(
                    SiteSummary(
                        site_id=sid,
                        subdomain=bp.subdomain,
                        site_title=bp.site_title,
                        status=SiteStatus.PLANNED,
                        theme=bp.recommended_theme,
                        deployment_target=bp.deployment_target,
                        last_synced_at=self.registry.last_synced.get(sid),
                        published_version=None,
                        estimated_monthly_cost_usd=bp.estimated_monthly_cost_usd,
                    )
                )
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

        self.registry.blueprints[blueprint.site_id] = blueprint
        if self.firestore.is_remote_enabled():
            await self._persist_site_state(blueprint.site_id)
            await self.firestore.upsert_document(
                f"sites/{blueprint.site_id}/blueprints/{blueprint.blueprint_id}",
                blueprint.model_dump(mode="json"),
            )
        return blueprint

    async def get_published_spec(self, site_id: str) -> SiteSpec:
        """Return a site's published SiteSpec from cache or Firestore."""
        spec = self.registry.specs.get(site_id)
        if spec is None and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(site_id)
            spec = self.registry.specs.get(site_id)
        if spec is None:
            raise ResourceNotFoundError(f"Published SiteSpec not found for site '{site_id}'.")
        return spec

    async def _index_site_rag_chunks(
        self,
        site_id: str,
        chunks_meta: list[dict[str, Any]],
    ) -> list[dict[str, Any]]:
        if not chunks_meta:
            return []
        texts = [str(c["text"]) for c in chunks_meta]
        emb_resp = await self.gateway.generate_embeddings(
            EmbeddingRequest(
                site_id=site_id,
                plane=InferencePlane.CONTROL_PLANE,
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
        """Convert uploaded MEDIA_ASSET ContextSources into SiteSpec MediaAssetRefs."""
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
                    cdn_url=src.uri_or_ref,
                    mime_type=mime,
                    size_bytes=size_bytes,
                    alt_text_es=alt_es,
                    alt_text_en=alt_en,
                )
            )
        return assets

    async def build_site(self, body: BuildSiteRequest) -> BuildSiteResponse:
        """Validate blueprint, provision Firestore collections, index RAG, and publish SiteSpec."""
        bp = body.blueprint
        if bp.site_id not in self.registry.specs and self.firestore.is_remote_enabled():
            await self._hydrate_site_from_firestore(bp.site_id)

        active_sections = [sec for sec in bp.sections if sec.enabled]
        if not active_sections:
            active_sections = list(bp.sections)

        primary, accent, bg, surface = _THEME_PALETTES[bp.recommended_theme]
        pages = [
            PageSpec(
                page_id="page-home",
                slug="/",
                title_i18n={"es": bp.site_title, "en": bp.site_title},
                meta_description_i18n={
                    "es": bp.site_description[:160],
                    "en": bp.site_description[:160],
                },
                sections=[
                    PageSectionSpec(
                        section_id=sec.section_id,
                        order=idx,
                        title_i18n={"es": sec.title_es, "en": sec.title_en},
                        layout_variant=sec.layout_variant,
                        components=[
                            ComponentSpec(
                                component_id=f"comp-{w.widget_id}",
                                widget_id=w.widget_id,
                                component_kind=w.widget_type,
                                engine_type=w.engine_type,
                                binding_id=w.binding_id,
                                collection_name=w.collection_name,
                                props={
                                    "title_es": w.title_es,
                                    "title_en": w.title_en,
                                },
                                sandbox_iframe=(
                                    SandboxIframeConfig(
                                        enabled=True,
                                        html_content=(
                                            "<div style='padding:12px;font-family:sans-serif'>"
                                            f"<strong>{html.escape(w.title_es)}</strong></div>"
                                        ),
                                    )
                                    if sec.sandbox_html_allowed
                                    and w.widget_type == "SandboxIframeBlock"
                                    else None
                                ),
                            )
                            for w in sec.widgets
                        ],
                    )
                    for idx, sec in enumerate(active_sections)
                ],
            )
        ]

        media_catalogue = self._extract_media_catalogue(bp)
        existing_spec = self.registry.specs.get(bp.site_id)
        next_version = (existing_spec.version + 1) if existing_spec else 1
        spec = SiteSpec(
            spec_id=f"spec-{bp.site_id}-v{next_version}",
            site_id=bp.site_id,
            blueprint_id=bp.blueprint_id,
            version=next_version,
            status=(SiteStatus.PUBLISHED if body.publish_immediately else SiteStatus.DRAFT),
            subdomain=bp.subdomain,
            custom_domain=body.custom_domain,
            deployment_target=bp.deployment_target,
            supported_locales=bp.supported_locales,
            default_locale=bp.default_locale,
            design_tokens=DesignTokens(
                theme=bp.recommended_theme,
                primary_color=primary,
                accent_color=accent,
                background_color=bg,
                surface_color=surface,
            ),
            pages=pages,
            collections=bp.collections,
            rag_indexes=bp.rag_indexes,
            inference_bindings=bp.inference_bindings,
            media_catalogue=media_catalogue,
            i18n_dictionary={
                "es": {"site_title": bp.site_title, "cta_explore": "Explorar"},
                "en": {"site_title": bp.site_title, "cta_explore": "Explore"},
            },
            export_config=ExportConfig(deployment_target=bp.deployment_target),
            published_at=datetime.now(UTC),
        )

        self.registry.blueprints[bp.site_id] = bp
        self.registry.specs[bp.site_id] = spec
        collection_names = [c.collection_name for c in bp.collections]
        self.registry.ensure_site_collections(bp.site_id, collection_names)

        # Build RAG chunks and baseline source ETag + SHA-256 fingerprints via IngestionService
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
            await self._populate_extracted_collections(
                bp.site_id, collection_names, src, extracted
            )

        indexed_chunks = await self._index_site_rag_chunks(bp.site_id, chunks_to_index)
        self.registry.rag_chunks[bp.site_id] = indexed_chunks

        if self.firestore.is_remote_enabled():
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

        if (
            body.publish_immediately
            and spec.deployment_target
            in {DeploymentTarget.HYBRID_LOAD_BALANCED, DeploymentTarget.CLOUDFLARE_EDGE}
            and self.cloudflare_deployer.is_configured()
        ):
            site_cols = self.registry.collections.get(bp.site_id, {})
            collections_data = {
                col.collection_name: list(site_cols.get(col.collection_name, [])[:100])
                for col in spec.collections
            }
            static_files = self._build_static_site_files(spec, collections_data)
            try:
                await self.cloudflare_deployer.deploy_static_files(
                    project_name=self.settings.cloudflare_pages_project,
                    files=static_files,
                )
            except (DomainError, httpx.HTTPError) as exc:
                logger.warning(
                    "Cloudflare Pages deploy skipped/failed for '%s': %s",
                    bp.site_id,
                    exc,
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
        return CollectionQueryResponse(
            site_id=site_id,
            collection_name=name,
            items=sliced,
            total=len(items),
            tokens_consumed=0,
        )

    async def query_site_rag(self, site_id: str, query: str, top_k: int = 4) -> list[str]:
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

        emb_resp = await self.gateway.generate_embeddings(
            EmbeddingRequest(
                site_id=site_id,
                plane=InferencePlane.CONTROL_PLANE,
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

        for idx, new_item in enumerate(extracted.structured_items):
            item_id = str(new_item.get("id") or f"{source.source_id}-{idx}")
            by_key[item_id] = new_item
            if self.firestore.is_remote_enabled():
                await self.firestore.upsert_document(
                    f"sites/{site_id}/collections/{target_col}/{item_id}",
                    new_item,
                )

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

        bp = self.registry.blueprints.get(site_id)
        spec = self.registry.specs.get(site_id)
        collection_names = (
            [c.collection_name for c in bp.collections]
            if bp
            else ([c.collection_name for c in spec.collections] if spec else [])
        )
        sources = bp.sources if bp else []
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

            await self._populate_extracted_collections(
                site_id, collection_names, src, extracted
            )

        embeddings_recomputed = 0
        if changed_chunks:
            new_indexed = await self._index_site_rag_chunks(site_id, changed_chunks)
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

        synced_at = self.registry.record_sync(site_id)
        if self.firestore.is_remote_enabled():
            await self._persist_site_state(site_id)

        sync_result = SyncSiteResponse(
            site_id=site_id,
            checked_sources=len(target_sources),
            updated_sources=updated,
            skipped_unchanged=skipped,
            embeddings_recomputed=embeddings_recomputed,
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

    async def query(self, site_id: str, query: str, top_k: int = 4) -> list[str]:
        """Run similarity search over indexed site context chunks."""
        return await self._site_service.query_site_rag(site_id, query, top_k=top_k)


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
