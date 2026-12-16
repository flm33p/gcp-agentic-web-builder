"""Global Custom Style Themes CRUD & AI-assisted WCAG AA generation service."""

from __future__ import annotations

import logging
import re
from datetime import UTC, datetime
from typing import TYPE_CHECKING, Any

from pydantic import ValidationError

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError, ResourceNotFoundError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import (
    CreateStyleRequest,
    DeleteResourceResponse,
    GenerateStyleRequest,
    GenerateStyleResponse,
    ListStylesResponse,
)
from app.schemas.common import (
    ColorSchemeMode,
    ConnectionRole,
    GenerativeProvider,
    InferencePlane,
    ModelTier,
    StyleTheme,
)
from app.schemas.inference import GenerativeSynthesisRequest, clamp_reasoning_effort
from app.schemas.site_spec import CustomStyleTheme, DesignTokens
from app.services.design_tokens_service import design_tokens_for_theme
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.harness_validator import (
    auto_fix_wcag_aa_colors,
    relative_luminance,
    validate_custom_style_wcag_aa,
)
from app.services.readiness import check_connection_ready, check_generative_provider_ready
from app.services.site_service import FirestoreRepository

if TYPE_CHECKING:
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )

logger = logging.getLogger(__name__)

_FIRESTORE_STYLES_COLLECTION = "_admin_styles"

_BUILTIN_STYLES: tuple[CustomStyleTheme, ...] = (
    CustomStyleTheme(
        style_id="minimal",
        name="Minimal Editorial",
        description="Clean high-contrast light editorial preset with crisp zinc typography.",
        is_builtin=True,
        base_preset=StyleTheme.MINIMAL,
        primary_color="#18181B",
        accent_color="#2563EB",
        background_color="#FFFFFF",
        surface_color="#F4F4F5",
        text_color="#09090B",
        muted_text_color="#52525B",
        active_bg_color="#18181B",
        active_text_color="#FFFFFF",
        font_heading="Plus Jakarta Sans",
        font_body="Inter",
        border_radius_px=8,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    CustomStyleTheme(
        style_id="terminal",
        name="Terminal Phosphor",
        description="Dark developer monospace-inspired preset with emerald accents and high-contrast pills.",
        is_builtin=True,
        base_preset=StyleTheme.TERMINAL,
        primary_color="#22C55E",
        accent_color="#10B981",
        background_color="#09090B",
        surface_color="#18181B",
        text_color="#E4E4E7",
        muted_text_color="#A1A1AA",
        active_bg_color="#22C55E",
        active_text_color="#09090B",
        font_heading="JetBrains Mono",
        font_body="JetBrains Mono",
        border_radius_px=4,
        color_scheme=ColorSchemeMode.DARK,
    ),
    CustomStyleTheme(
        style_id="bento",
        name="Bento Studio",
        description="Modern dark bento grid palette with indigo-blue focal points.",
        is_builtin=True,
        base_preset=StyleTheme.BENTO,
        primary_color="#2563EB",
        accent_color="#10B981",
        background_color="#0B0F19",
        surface_color="#111827",
        text_color="#F8FAFC",
        muted_text_color="#94A3B8",
        active_bg_color="#2563EB",
        active_text_color="#FFFFFF",
        font_heading="Space Grotesk",
        font_body="Inter",
        border_radius_px=16,
        color_scheme=ColorSchemeMode.DARK,
    ),
    CustomStyleTheme(
        style_id="brutalist",
        name="Brutalist Poster",
        description="Warm paper canvas with bold ink contrast and zero-radius geometric blocks.",
        is_builtin=True,
        base_preset=StyleTheme.BRUTALIST,
        primary_color="#B91C1C",
        accent_color="#CA8A04",
        background_color="#FFFBEB",
        surface_color="#FEF3C7",
        text_color="#111827",
        muted_text_color="#374151",
        active_bg_color="#111827",
        active_text_color="#FEF08A",
        font_heading="Space Grotesk",
        font_body="Inter",
        border_radius_px=0,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    CustomStyleTheme(
        style_id="obsidian",
        name="Obsidian Studio",
        description="Deep studio dark palette with indigo highlights.",
        is_builtin=True,
        base_preset=StyleTheme.OBSIDIAN,
        primary_color="#635BFF",
        accent_color="#10B981",
        background_color="#101319",
        surface_color="#171B23",
        text_color="#F3F4F6",
        muted_text_color="#9CA3AF",
        active_bg_color="#635BFF",
        active_text_color="#FFFFFF",
        font_heading="Space Grotesk",
        font_body="Inter",
        border_radius_px=12,
        color_scheme=ColorSchemeMode.DARK,
    ),
    CustomStyleTheme(
        style_id="editorial",
        name="Editorial Serif",
        description="Warm ivory literary layout with crimson and amber accents.",
        is_builtin=True,
        base_preset=StyleTheme.EDITORIAL,
        primary_color="#9F1239",
        accent_color="#D97706",
        background_color="#FAF7F2",
        surface_color="#FFFFFF",
        text_color="#1C1917",
        muted_text_color="#57534E",
        active_bg_color="#9F1239",
        active_text_color="#FFFFFF",
        font_heading="Playfair Display",
        font_body="Source Sans 3",
        border_radius_px=6,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    CustomStyleTheme(
        style_id="swiss",
        name="Swiss Grid",
        description="Asymmetric Swiss typographic grid with stark ink contrast.",
        is_builtin=True,
        base_preset=StyleTheme.SWISS,
        primary_color="#DC2626",
        accent_color="#111827",
        background_color="#F5F5F4",
        surface_color="#FFFFFF",
        text_color="#0A0A0A",
        muted_text_color="#525252",
        active_bg_color="#111827",
        active_text_color="#FFFFFF",
        font_heading="Inter",
        font_body="Inter",
        border_radius_px=2,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    CustomStyleTheme(
        style_id="nordic",
        name="Nordic Slate",
        description="Crisp Nordic slate light surface with sky-blue highlights.",
        is_builtin=True,
        base_preset=StyleTheme.NORDIC,
        primary_color="#0369A1",
        accent_color="#14B8A6",
        background_color="#F1F5F9",
        surface_color="#FFFFFF",
        text_color="#0F172A",
        muted_text_color="#475569",
        active_bg_color="#0369A1",
        active_text_color="#FFFFFF",
        font_heading="Plus Jakarta Sans",
        font_body="Inter",
        border_radius_px=14,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    CustomStyleTheme(
        style_id="showcase",
        name="Editorial Showcase",
        description="High-contrast studio editorial canvas inspired by modern product showcases.",
        is_builtin=True,
        base_preset=StyleTheme.SHOWCASE,
        primary_color="#111111",
        accent_color="#2563EB",
        background_color="#FFFFFF",
        surface_color="#F5F5F5",
        text_color="#111111",
        muted_text_color="#52525B",
        active_bg_color="#111111",
        active_text_color="#FFFFFF",
        font_heading="Plus Jakarta Sans",
        font_body="Inter",
        border_radius_px=20,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
)

_BUILTIN_STYLE_IDS: frozenset[str] = frozenset(s.style_id for s in _BUILTIN_STYLES)


def _slugify_style_id(raw: str) -> str:
    slug = re.sub(r"[^a-z0-9_-]+", "-", (raw or "").strip().lower()).strip("-_")
    if not slug or not slug[0].isalnum():
        slug = f"style-{slug}".strip("-") if slug else "custom-style"
    return slug[:64]


class StyleService:
    """Manages built-in and custom WCAG AA style presets in memory and Firestore."""

    def __init__(
        self,
        settings: Settings,
        *,
        firestore: FirestoreRepository | None = None,
        gateway: DualInferenceGateway | None = None,
        vault_service: SecretVaultService | None = None,
    ) -> None:
        self.settings = settings
        self.firestore = firestore or FirestoreRepository(settings)
        self.gateway = gateway
        self.vault_service = vault_service
        self._custom_styles: dict[str, CustomStyleTheme] = {}
        self._hydrated = False

    async def ensure_hydrated(self, *, force: bool = False) -> None:
        """Load custom styles from Firestore `_admin_styles` on cold start."""
        if not self.firestore.is_remote_enabled():
            return
        if self._hydrated and not force:
            return
        self._hydrated = True
        docs = await self.firestore.list_documents(_FIRESTORE_STYLES_COLLECTION)
        for doc in docs:
            if not isinstance(doc, dict) or not doc.get("style_id"):
                continue
            if doc.get("deleted"):
                self._custom_styles.pop(str(doc["style_id"]), None)
                continue
            try:
                cleaned = {k: v for k, v in doc.items() if k in CustomStyleTheme.model_fields}
                style = CustomStyleTheme.model_validate({**cleaned, "is_builtin": False})
                if style.style_id not in _BUILTIN_STYLE_IDS:
                    self._custom_styles[style.style_id] = style
            except ValidationError as exc:
                logger.warning("Skipping invalid custom style doc in Firestore: %s", exc)

    async def list_styles(self) -> ListStylesResponse:
        """Return built-in presets followed by persisted custom styles."""
        await self.ensure_hydrated()
        custom = sorted(self._custom_styles.values(), key=lambda s: s.name.lower())
        all_styles = [*_BUILTIN_STYLES, *custom]
        return ListStylesResponse(styles=all_styles, total=len(all_styles))

    async def get_style(self, style_id: str) -> CustomStyleTheme | None:
        """Look up a built-in or custom style by identifier."""
        await self.ensure_hydrated()
        for preset in _BUILTIN_STYLES:
            if preset.style_id == style_id:
                return preset
        return self._custom_styles.get(style_id)

    async def resolve_design_tokens(
        self,
        theme: StyleTheme,
        style_id: str | None = None,
    ) -> DesignTokens:
        """Resolve DesignTokens from an explicit style_id or fallback StyleTheme preset."""
        selected: CustomStyleTheme | None = None
        if style_id:
            selected = await self.get_style(style_id)
        matched_requested = selected is not None
        if selected is None:
            selected = next(
                (s for s in _BUILTIN_STYLES if s.base_preset == theme),
                _BUILTIN_STYLES[2],
            )
        custom_border = (selected.custom_css_vars or {}).get("--awb-border", "").strip()
        if custom_border:
            resolved_border = custom_border
        elif selected.is_builtin:
            resolved_border = design_tokens_for_theme(selected.base_preset).border_color
        else:
            resolved_border = (
                "rgba(15, 23, 42, 0.16)"
                if selected.color_scheme == ColorSchemeMode.LIGHT
                else "rgba(148, 163, 184, 0.26)"
            )
        return DesignTokens(
            theme=selected.base_preset,
            style_id=selected.style_id if matched_requested or not style_id else style_id,
            style_name=selected.name if matched_requested or not style_id else None,
            primary_color=selected.primary_color,
            accent_color=selected.accent_color,
            background_color=selected.background_color,
            surface_color=selected.surface_color,
            text_color=selected.text_color,
            muted_color=selected.muted_text_color,
            active_bg_color=selected.active_bg_color,
            active_text_color=selected.active_text_color,
            border_color=resolved_border,
            font_heading=selected.font_heading,
            font_body=selected.font_body,
            border_radius_px=selected.border_radius_px,
            color_scheme=selected.color_scheme,
            custom_design_md=selected.custom_design_md,
            custom_css_vars=dict(selected.custom_css_vars),
        )

    @staticmethod
    def filter_available_styles(
        all_styles: list[CustomStyleTheme],
        selectable_style_ids: list[str] | None,
        active_style_id: str | None = None,
        extra_required_ids: list[str | None] | None = None,
    ) -> list[CustomStyleTheme]:
        """Filter available styles by selectable_style_ids while preserving active & light/dark default styles."""
        clean_selected = [sid.strip() for sid in (selectable_style_ids or []) if sid and sid.strip()]
        if not clean_selected:
            return list(all_styles)
        allowed = set(clean_selected)
        if active_style_id and active_style_id.strip():
            allowed.add(active_style_id.strip())
        for extra_id in extra_required_ids or ():
            if extra_id and extra_id.strip():
                allowed.add(extra_id.strip())
        filtered = [style for style in all_styles if style.style_id in allowed]
        return filtered or list(all_styles)

    async def create_style(self, body: CreateStyleRequest) -> CustomStyleTheme:
        """Validate WCAG AA contrast and persist a named custom style theme."""
        await self.ensure_hydrated()
        now = datetime.now(UTC)
        style_id = (body.style_id or _slugify_style_id(body.name)).strip().lower()
        if style_id in _BUILTIN_STYLE_IDS:
            raise DomainError(
                f"Cannot overwrite built-in style preset '{style_id}'.",
                status_code=409,
                error_code="builtin_style_conflict",
            )
        lowered_name = body.name.strip().lower()
        for existing_id, existing in self._custom_styles.items():
            if existing_id != style_id and existing.name.strip().lower() == lowered_name:
                raise DomainError(
                    f"A custom style named '{body.name.strip()}' already exists.",
                    status_code=409,
                    error_code="duplicate_style_name",
                )

        existing_style = self._custom_styles.get(style_id)
        style = CustomStyleTheme(
            style_id=style_id,
            name=body.name.strip(),
            description=body.description.strip(),
            is_builtin=False,
            base_preset=body.base_preset,
            primary_color=body.primary_color.upper(),
            accent_color=body.accent_color.upper(),
            background_color=body.background_color.upper(),
            surface_color=body.surface_color.upper(),
            text_color=body.text_color.upper(),
            muted_text_color=body.muted_text_color.upper(),
            active_bg_color=body.active_bg_color.upper(),
            active_text_color=body.active_text_color.upper(),
            font_heading=body.font_heading.strip() or "Inter",
            font_body=body.font_body.strip() or "Inter",
            border_radius_px=body.border_radius_px,
            color_scheme=(
                ColorSchemeMode.LIGHT
                if relative_luminance(body.background_color) >= 0.5
                else ColorSchemeMode.DARK
            ),
            custom_design_md=body.custom_design_md,
            custom_css_vars=dict(body.custom_css_vars),
            created_at=existing_style.created_at if existing_style else now,
            updated_at=now,
        )
        ratios, violations = validate_custom_style_wcag_aa(style, target_label=style.style_id)
        if violations:
            raise DomainError(
                "Style colors violate WCAG AA minimum contrast requirements.",
                status_code=422,
                error_code="wcag_aa_contrast_violation",
                details={
                    "contrast_ratios": ratios,
                    "violations": [
                        {"rule": v.rule, "target": v.target, "message": v.message}
                        for v in violations
                    ],
                },
            )

        self._custom_styles[style.style_id] = style
        if self.firestore.is_remote_enabled():
            await self.firestore.upsert_document(
                f"{_FIRESTORE_STYLES_COLLECTION}/{style.style_id}",
                style.model_dump(mode="json"),
            )
        return style

    async def delete_style(self, style_id: str) -> DeleteResourceResponse:
        """Delete a custom style theme (built-in presets cannot be deleted)."""
        await self.ensure_hydrated()
        if style_id in _BUILTIN_STYLE_IDS:
            raise DomainError(
                f"Built-in style preset '{style_id}' cannot be deleted.",
                status_code=400,
                error_code="cannot_delete_builtin_style",
            )
        if style_id not in self._custom_styles:
            raise ResourceNotFoundError(f"Custom style '{style_id}' not found.")

        self._custom_styles.pop(style_id, None)
        if self.firestore.is_remote_enabled():
            await self.firestore.delete_document(f"{_FIRESTORE_STYLES_COLLECTION}/{style_id}")

        return DeleteResourceResponse(
            deleted=True,
            resource_id=style_id,
            resource_type="style",
            message=f"Custom style '{style_id}' deleted.",
        )

    def _resolve_creation_connection(
        self, connection_id: str | None
    ) -> tuple[
        GenerativeProvider,
        str,
        Any,
        ResolvedConnectionCredentials | None,
    ]:
        if self.vault_service is not None:
            conn: ResolvedConnectionCredentials | None = None
            if connection_id:
                conn = self.vault_service.resolve_connection(connection_id)
            if conn is None:
                for item in self.vault_service.list_connections(role=ConnectionRole.CREATION):
                    if item.configured:
                        conn = self.vault_service.resolve_connection(item.connection_id)
                        break
            if conn is not None:
                ready, _ = check_connection_ready(
                    conn.provider,
                    endpoint_url=conn.endpoint_url,
                    model_name=conn.model_name,
                    api_key=conn.api_key,
                    cloudflare_account_id=conn.cloudflare_account_id,
                    gcp_project_id=conn.gcp_project_id,
                    settings=self.settings,
                )
                if ready:
                    return (
                        GenerativeProvider(conn.provider),
                        conn.model_name,
                        conn.reasoning_effort,
                        conn,
                    )

        provider = self.settings.creation_default_provider
        model_name = self.settings.creation_default_model
        ready, missing = check_generative_provider_ready(
            self.settings, provider, vault_service=self.vault_service
        )
        if not ready or not model_name.strip():
            raise DomainError(
                f"Creation LLM ({provider.value}) not configured for style generation: {missing}.",
                status_code=422,
                error_code="missing_prerequisites",
                details={"missing": missing},
            )
        effort = clamp_reasoning_effort(
            model_name,
            self.settings.creation_default_effort,
            model_tier=ModelTier.LOW,
            provider=provider.value,
        )
        return provider, model_name, effort, None

    @staticmethod
    def _parse_style_candidate(
        raw: dict[str, Any],
        body: GenerateStyleRequest,
    ) -> CustomStyleTheme:
        now = datetime.now(UTC)
        preset = next(
            (s for s in _BUILTIN_STYLES if s.base_preset == body.base_preset),
            _BUILTIN_STYLES[2],
        )
        raw_radius = raw.get("border_radius_px", preset.border_radius_px)
        try:
            radius = max(0, min(32, int(raw_radius)))
        except (TypeError, ValueError):
            radius = preset.border_radius_px

        def _hex(key: str, default: str) -> str:
            val = str(raw.get(key) or default).strip().upper()
            return val if re.match(r"^#[0-9A-F]{6}$", val) else default

        return CustomStyleTheme(
            style_id=_slugify_style_id(body.name),
            name=body.name.strip(),
            description=str(raw.get("description") or body.prompt)[:500].strip(),
            is_builtin=False,
            base_preset=body.base_preset,
            primary_color=_hex("primary_color", preset.primary_color),
            accent_color=_hex("accent_color", preset.accent_color),
            background_color=_hex("background_color", preset.background_color),
            surface_color=_hex("surface_color", preset.surface_color),
            text_color=_hex("text_color", preset.text_color),
            muted_text_color=_hex("muted_text_color", preset.muted_text_color),
            active_bg_color=_hex("active_bg_color", preset.active_bg_color),
            active_text_color=_hex("active_text_color", preset.active_text_color),
            font_heading=str(raw.get("font_heading") or preset.font_heading)[:128].strip()
            or preset.font_heading,
            font_body=str(raw.get("font_body") or preset.font_body)[:128].strip()
            or preset.font_body,
            border_radius_px=radius,
            created_at=now,
            updated_at=now,
        )

    async def generate_style_with_ai(
        self, body: GenerateStyleRequest
    ) -> GenerateStyleResponse:
        """Generate a WCAG-AA-compliant custom style via Creation LLM with 1x deterministic repair."""
        if self.gateway is None:
            raise DomainError(
                "Inference gateway unavailable for AI style generation.",
                status_code=503,
                error_code="gateway_unavailable",
            )
        if self.vault_service is not None:
            await self.vault_service.ensure_hydrated()

        provider, model_name, effort, conn = self._resolve_creation_connection(
            body.connection_id
        )
        prompt = (
            "Design a cohesive, modern web color palette & typography preset in strict JSON. "
            "Every foreground/background pair MUST pass WCAG AA contrast (>= 4.5:1 for text_color on "
            "background_color, text_color on surface_color, and active_text_color on active_bg_color; "
            ">= 3.0:1 for muted_text_color on background_color and surface_color). "
            "Return ONLY valid JSON:\n"
            "{\n"
            '  "description": "concise aesthetic summary",\n'
            '  "primary_color": "#RRGGBB",\n'
            '  "accent_color": "#RRGGBB",\n'
            '  "background_color": "#RRGGBB",\n'
            '  "surface_color": "#RRGGBB",\n'
            '  "text_color": "#RRGGBB",\n'
            '  "muted_text_color": "#RRGGBB",\n'
            '  "active_bg_color": "#RRGGBB",\n'
            '  "active_text_color": "#RRGGBB",\n'
            '  "font_heading": "Inter",\n'
            '  "font_body": "Inter",\n'
            '  "border_radius_px": 12\n'
            "}\n\n"
            f"Style Name: {body.name}\n"
            f"Base Preset: {body.base_preset.value}\n"
            f"Design Direction: {body.prompt}"
        )
        req = GenerativeSynthesisRequest(
            site_id="global-styles",
            widget_id="style-generate-ai",
            plane=InferencePlane.CONTROL_PLANE,
            provider=provider,
            connection_id=conn.connection_id if conn else None,
            model_name=model_name,
            model_tier=ModelTier.LOW,
            reasoning_effort=effort,
            system_instruction=ControlPlaneStructuredHarness.hardened_json_system_instruction(
                "You are an expert UI design systems engineer specializing in WCAG AA color tokens."
            ),
            prompt=prompt,
            temperature=0.3,
            max_output_tokens=1024,
            fallback_providers=[],
            use_cache=False,
        )
        parsed, _ = await ControlPlaneStructuredHarness.invoke_json_with_repair(
            self.gateway, req
        )
        candidate = self._parse_style_candidate(parsed, body)
        ratios, violations = validate_custom_style_wcag_aa(candidate, target_label=candidate.style_id)
        repair_attempted = False

        if violations:
            repair_attempted = True
            violation_text = "\n".join(f"- {v.target}: {v.message}" for v in violations)
            repair_prompt = (
                f"{prompt}\n\n"
                "REPAIR REQUIRED — Your previous palette failed WCAG AA contrast checks:\n"
                f"{violation_text}\n"
                "Adjust text_color, muted_text_color, active_bg_color, and active_text_color "
                "so ALL pairs exceed 4.5:1 (3.0:1 for muted_text_color). Return ONLY repaired JSON."
            )
            try:
                repaired_parsed, _ = await ControlPlaneStructuredHarness.invoke_json_with_repair(
                    self.gateway,
                    req.model_copy(update={"prompt": repair_prompt, "temperature": 0.1}),
                )
                candidate = self._parse_style_candidate(repaired_parsed, body)
                ratios, violations = validate_custom_style_wcag_aa(
                    candidate, target_label=candidate.style_id
                )
            except (ProviderExecutionError, ValueError) as exc:
                logger.warning(
                    "AI style WCAG AA repair failed; applying deterministic fallback: %s",
                    exc,
                )

        if violations:
            candidate = auto_fix_wcag_aa_colors(candidate)
            ratios, violations = validate_custom_style_wcag_aa(
                candidate, target_label=candidate.style_id
            )

        saved = False
        if body.save_immediately:
            candidate = await self.create_style(
                CreateStyleRequest(
                    style_id=candidate.style_id,
                    name=candidate.name,
                    description=candidate.description,
                    base_preset=candidate.base_preset,
                    primary_color=candidate.primary_color,
                    accent_color=candidate.accent_color,
                    background_color=candidate.background_color,
                    surface_color=candidate.surface_color,
                    text_color=candidate.text_color,
                    muted_text_color=candidate.muted_text_color,
                    active_bg_color=candidate.active_bg_color,
                    active_text_color=candidate.active_text_color,
                    font_heading=candidate.font_heading,
                    font_body=candidate.font_body,
                    border_radius_px=candidate.border_radius_px,
                )
            )
            saved = True

        return GenerateStyleResponse(
            style=candidate,
            contrast_ratios=ratios,
            wcag_aa_passed=not violations,
            repair_attempted=repair_attempted,
            saved=saved,
        )
