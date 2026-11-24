"""SiteSpec contracts representing a validated, published website ready for Astro + React."""

from datetime import datetime
from typing import Any

from pydantic import Field

from app.schemas.blueprint import FirestoreCollectionSchema, RagIndexConfig
from app.schemas.common import (
    DeploymentTarget,
    DesignTokens,
    InferenceEngineType,
    LocaleCode,
    PageBlockKind,
    SiteStatus,
    StrictBaseModel,
)
from app.schemas.inference import InferenceBinding


class MediaAssetRef(StrictBaseModel):
    """Reference to an image or video uploaded directly to GCS via Signed URL."""

    asset_id: str = Field(..., min_length=1, max_length=128)
    gcs_object_path: str = Field(..., min_length=1, max_length=512)
    cdn_url: str = Field(..., min_length=1, max_length=2048)
    mime_type: str = Field(..., min_length=3, max_length=128)
    size_bytes: int = Field(..., ge=0)
    alt_text_es: str = Field(default="", max_length=512)
    alt_text_en: str = Field(default="", max_length=512)


class SandboxIframeConfig(StrictBaseModel):
    """Isolated sandboxed iframe settings for arbitrary user-approved HTML blocks."""

    enabled: bool = Field(default=False)
    html_content: str = Field(default="")
    sandbox_attributes: list[str] = Field(default_factory=lambda: ["allow-scripts"])


class ComponentSpec(StrictBaseModel):
    """Validated React island or static Astro component specification."""

    component_id: str = Field(..., min_length=1, max_length=128)
    widget_id: str = Field(..., min_length=1, max_length=128)
    component_kind: str = Field(..., min_length=1, max_length=64)
    engine_type: InferenceEngineType
    binding_id: str = Field(..., min_length=1, max_length=128)
    collection_name: str | None = Field(default=None, max_length=64)
    props: dict[str, Any] = Field(default_factory=dict)
    sandbox_iframe: SandboxIframeConfig | None = None


class PageSectionSpec(StrictBaseModel):
    """Rendered page section with localized titles and validated components."""

    section_id: str = Field(..., min_length=1, max_length=128)
    order: int = Field(..., ge=0)
    title_i18n: dict[str, str]
    layout_variant: str = Field(default="grid", max_length=64)
    components: list[ComponentSpec] = Field(default_factory=list)


class PageBlockSpec(StrictBaseModel):
    """Hybrid rendered block: sanitized free HTML/CSS, special React slot, or CSP sandbox iframe."""

    block_id: str = Field(..., min_length=1, max_length=128)
    kind: PageBlockKind
    order: int = Field(..., ge=0)
    source_section_id: str | None = Field(default=None, max_length=128)
    html_i18n: dict[str, str] = Field(default_factory=dict)
    scoped_css: str = Field(default="", max_length=32000)
    slot_section_id: str | None = Field(default=None, max_length=128)
    component: ComponentSpec | None = Field(default=None)
    sandbox_iframe: SandboxIframeConfig | None = Field(default=None)


class PageSpec(StrictBaseModel):
    """Routeable page within a published site."""

    page_id: str = Field(..., min_length=1, max_length=128)
    slug: str = Field(..., min_length=1, max_length=256)
    title_i18n: dict[str, str]
    meta_description_i18n: dict[str, str]
    sections: list[PageSectionSpec] = Field(default_factory=list)
    blocks: list[PageBlockSpec] = Field(default_factory=list)


class SiteVersionSummary(StrictBaseModel):
    """Compact snapshot descriptor for published SiteSpec version history & rollback."""

    spec_id: str
    version: int = Field(..., ge=1)
    status: SiteStatus
    published_at: datetime
    change_summary: str = Field(default="", max_length=500)
    is_active: bool = Field(default=False)


class ExportConfig(StrictBaseModel):
    """Static export and deployment target flags."""

    zip_export_enabled: bool = Field(default=True)
    cloudflare_pages_ready: bool = Field(default=True)
    github_pages_ready: bool = Field(default=True)
    deployment_target: DeploymentTarget = Field(default=DeploymentTarget.GCP_PRIMARY)


class SiteSpec(StrictBaseModel):
    """Published, immutable site specification consumed by Astro + React and ZIP exporter."""

    spec_id: str = Field(..., min_length=1, max_length=128)
    site_id: str = Field(..., min_length=1, max_length=128)
    blueprint_id: str = Field(..., min_length=1, max_length=128)
    version: int = Field(default=1, ge=1)
    status: SiteStatus = Field(default=SiteStatus.PUBLISHED)
    subdomain: str = Field(
        ...,
        min_length=1,
        max_length=63,
        pattern=r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$",
    )
    custom_domain: str | None = Field(default=None, max_length=255)
    deployment_target: DeploymentTarget = Field(default=DeploymentTarget.GCP_PRIMARY)
    is_root_portfolio: bool = Field(
        default=False,
        description="Single active root portfolio served at apex domain.",
    )
    maintenance_mode: bool = Field(
        default=False,
        description="When true, public visitors receive HTTP 503 maintenance page.",
    )
    live_urls: list[str] = Field(
        default_factory=list,
        description="Computed public clickable URLs based on topology and configured domain.",
    )
    supported_locales: list[LocaleCode] = Field(
        default_factory=lambda: [LocaleCode.ES, LocaleCode.EN],
        min_length=1,
    )
    default_locale: LocaleCode = Field(default=LocaleCode.ES)
    design_tokens: DesignTokens = Field(default_factory=DesignTokens)
    pages: list[PageSpec] = Field(default_factory=list)
    collections: list[FirestoreCollectionSchema] = Field(default_factory=list)
    rag_indexes: list[RagIndexConfig] = Field(default_factory=list)
    inference_bindings: list[InferenceBinding] = Field(default_factory=list)
    creation_connection_id: str | None = Field(default=None, max_length=128)
    creation_connection_name: str | None = Field(default=None, max_length=128)
    web_connection_id: str | None = Field(default=None, max_length=128)
    web_connection_name: str | None = Field(default=None, max_length=128)
    decision_connection_id: str | None = Field(default=None, max_length=128)
    decision_connection_name: str | None = Field(default=None, max_length=128)
    guardrail_connection_id: str | None = Field(default=None, max_length=128)
    guardrail_connection_name: str | None = Field(default=None, max_length=128)
    visitor_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    media_catalogue: list[MediaAssetRef] = Field(default_factory=list)
    i18n_dictionary: dict[str, dict[str, str]] = Field(default_factory=dict)
    export_config: ExportConfig = Field(default_factory=ExportConfig)
    published_at: datetime


__all__ = [
    "ComponentSpec",
    "DesignTokens",
    "ExportConfig",
    "MediaAssetRef",
    "PageBlockSpec",
    "PageSectionSpec",
    "PageSpec",
    "SandboxIframeConfig",
    "SiteSpec",
    "SiteVersionSummary",
]

