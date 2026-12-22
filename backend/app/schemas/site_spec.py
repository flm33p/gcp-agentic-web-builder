"""SiteSpec contracts representing a validated, published website ready for Astro + React."""

from datetime import datetime
from typing import Any, Literal

from pydantic import Field, model_validator

from app.schemas.blueprint import ContextSource, FirestoreCollectionSchema, RagIndexConfig
from app.schemas.common import (
    ColorSchemeMode,
    DeploymentTarget,
    DesignTokens,
    InferenceEngineType,
    LocaleCode,
    PageBlockKind,
    RagMode,
    SiteStatus,
    StrictBaseModel,
    StyleTheme,
    sync_connection_pool,
    sync_rag_mode_fields,
)
from app.schemas.inference import EvaluatorInputSchema, InferenceBinding


class CustomStyleTheme(StrictBaseModel):
    """Named reusable visual style theme stored globally and validated against WCAG AA."""

    style_id: str = Field(..., min_length=1, max_length=128, pattern=r"^[a-z0-9][a-z0-9_-]*$")
    name: str = Field(..., min_length=1, max_length=120)
    description: str = Field(default="", max_length=500)
    is_builtin: bool = Field(default=False)
    base_preset: StyleTheme = Field(default=StyleTheme.BENTO)
    primary_color: str = Field(default="#2563EB", pattern=r"^#[0-9A-Fa-f]{6}$")
    accent_color: str = Field(default="#10B981", pattern=r"^#[0-9A-Fa-f]{6}$")
    background_color: str = Field(default="#0B0F19", pattern=r"^#[0-9A-Fa-f]{6}$")
    surface_color: str = Field(default="#111827", pattern=r"^#[0-9A-Fa-f]{6}$")
    text_color: str = Field(default="#F8FAFC", pattern=r"^#[0-9A-Fa-f]{6}$")
    muted_text_color: str = Field(default="#94A3B8", pattern=r"^#[0-9A-Fa-f]{6}$")
    active_bg_color: str = Field(default="#2563EB", pattern=r"^#[0-9A-Fa-f]{6}$")
    active_text_color: str = Field(default="#FFFFFF", pattern=r"^#[0-9A-Fa-f]{6}$")
    font_heading: str = Field(default="Inter", max_length=128)
    font_body: str = Field(default="Inter", max_length=128)
    border_radius_px: int = Field(default=12, ge=0, le=32)
    color_scheme: ColorSchemeMode = Field(default=ColorSchemeMode.DARK)
    custom_design_md: str | None = Field(default=None, max_length=32000)
    custom_css_vars: dict[str, str] = Field(default_factory=dict)
    created_at: datetime | None = None
    updated_at: datetime | None = None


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
    title_es: str | None = Field(default=None, max_length=200)
    title_en: str | None = Field(default=None, max_length=200)
    frameless: bool = Field(default=False)
    height_px: int = Field(default=320, ge=160, le=900)


class ComponentSpec(StrictBaseModel):
    """Validated React island or static Astro component specification."""

    component_id: str = Field(..., min_length=1, max_length=128)
    widget_id: str = Field(..., min_length=1, max_length=128)
    component_kind: str = Field(..., min_length=1, max_length=64)
    engine_type: InferenceEngineType
    binding_id: str = Field(..., min_length=1, max_length=128)
    collection_name: str | None = Field(default=None, max_length=64)
    props: dict[str, Any] = Field(default_factory=dict)
    evaluator_input_schema: EvaluatorInputSchema | None = Field(default=None)
    rag_mode: RagMode = Field(default=RagMode.MARKDOWN_ASSISTANT)
    latex_pdf_mode: bool = Field(default=False)
    sandbox_iframe: SandboxIframeConfig | None = None

    @model_validator(mode="after")
    def sync_rag_mode(self) -> "ComponentSpec":
        """Keep rag_mode and latex_pdf_mode consistent across components."""
        return sync_rag_mode_fields(self)


class PageSectionSpec(StrictBaseModel):
    """Rendered page section with localized titles and validated components."""

    section_id: str = Field(..., min_length=1, max_length=128)
    order: int = Field(..., ge=0)
    title_i18n: dict[str, str]
    layout_variant: str = Field(default="grid", max_length=64)
    html_template_es: str | None = Field(default=None, max_length=32000)
    html_template_en: str | None = Field(default=None, max_length=32000)
    slot_ids: list[str] = Field(default_factory=list)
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


class FooterLinkSpec(StrictBaseModel):
    """Single custom link rendered in the public site footer."""

    label_es: str = Field(default="", max_length=120)
    label_en: str = Field(default="", max_length=120)
    url: str = Field(..., min_length=1, max_length=512)


class FooterConfig(StrictBaseModel):
    """Optional manual footer configuration edited at 0 tokens from Admin Studio."""

    brand_i18n: dict[str, str] = Field(default_factory=dict)
    tagline_i18n: dict[str, str] = Field(default_factory=dict)
    copyright_i18n: dict[str, str] = Field(default_factory=dict)
    show_powered_by: bool = Field(default=True)
    show_sections: bool = Field(default=True)
    custom_links: list[FooterLinkSpec] = Field(default_factory=list, max_length=12)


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
    show_theme_selector: bool = Field(
        default=True,
        description="Controls whether the public theme selector toolbar is shown to visitors.",
    )
    visual_effects_speed: Literal["slow", "normal", "fast"] = Field(
        default="normal",
        description="Global animation speed multiplier for React Bits visual effects ('slow' 0.6x, 'normal' 1x, 'fast' 1.5x).",
    )
    disabled_visual_effects: list[str] = Field(
        default_factory=list,
        description="React Bits effect IDs suppressed at runtime at 0 tokens without modifying block HTML.",
    )
    selectable_style_ids: list[str] = Field(
        default_factory=list,
        description="Optional subset of style_ids shown in the public theme selector (empty means all).",
    )
    available_styles: list[CustomStyleTheme] = Field(
        default_factory=list,
        description="Selectable built-in and custom styles bundled for this site.",
    )
    sources: list[ContextSource] = Field(
        default_factory=list,
        description="Global unified ContextSources attached to the site.",
    )
    pages: list[PageSpec] = Field(default_factory=list)
    collections: list[FirestoreCollectionSchema] = Field(default_factory=list)
    rag_indexes: list[RagIndexConfig] = Field(default_factory=list)
    inference_bindings: list[InferenceBinding] = Field(default_factory=list)
    creation_connection_id: str | None = Field(default=None, max_length=128)
    creation_connection_name: str | None = Field(default=None, max_length=128)
    web_connection_id: str | None = Field(default=None, max_length=128)
    web_connection_name: str | None = Field(default=None, max_length=128)
    web_connection_ids: list[str] = Field(default_factory=list, max_length=3)
    web_connection_names: list[str] = Field(default_factory=list, max_length=3)
    decision_connection_id: str | None = Field(default=None, max_length=128)
    decision_connection_name: str | None = Field(default=None, max_length=128)
    guardrail_connection_id: str | None = Field(default=None, max_length=128)
    guardrail_connection_name: str | None = Field(default=None, max_length=128)
    visitor_rate_limit_per_min: int = Field(default=30, ge=1, le=600)
    media_catalogue: list[MediaAssetRef] = Field(default_factory=list)
    i18n_dictionary: dict[str, dict[str, str]] = Field(default_factory=dict)
    footer_config: FooterConfig | None = Field(
        default=None,
        description="Optional manual footer text, visibility toggles, and custom links.",
    )
    export_config: ExportConfig = Field(default_factory=ExportConfig)
    published_at: datetime

    @model_validator(mode="after")
    def _sync_web_connection_pool(self) -> "SiteSpec":
        cid, cname, cids, cnames = sync_connection_pool(
            self.web_connection_id,
            self.web_connection_name,
            self.web_connection_ids,
            self.web_connection_names,
        )
        object.__setattr__(self, "web_connection_id", cid)
        object.__setattr__(self, "web_connection_name", cname)
        object.__setattr__(self, "web_connection_ids", cids)
        object.__setattr__(self, "web_connection_names", cnames)
        return self


__all__ = [
    "ComponentSpec",
    "CustomStyleTheme",
    "DesignTokens",
    "ExportConfig",
    "FooterConfig",
    "FooterLinkSpec",
    "MediaAssetRef",
    "PageBlockSpec",
    "PageSectionSpec",
    "PageSpec",
    "SandboxIframeConfig",
    "SiteSpec",
    "SiteVersionSummary",
]

