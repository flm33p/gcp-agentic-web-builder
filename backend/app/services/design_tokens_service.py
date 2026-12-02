"""Curated AWB design presets and generic DESIGN.md / CSS token parser."""

from __future__ import annotations

import re
from urllib.parse import quote_plus

from app.schemas.common import ColorSchemeMode, DesignTokens, StyleTheme

THEME_PRESETS: dict[StyleTheme, DesignTokens] = {
    StyleTheme.MINIMAL: DesignTokens(
        theme=StyleTheme.MINIMAL,
        style_id="minimal",
        style_name="Minimal Editorial",
        primary_color="#18181B",
        accent_color="#3B82F6",
        background_color="#FFFFFF",
        surface_color="#F4F4F5",
        text_color="#09090B",
        muted_color="#52525B",
        active_bg_color="#18181B",
        active_text_color="#FFFFFF",
        border_color="rgba(24, 24, 27, 0.14)",
        font_heading="Plus Jakarta Sans",
        font_body="Inter",
        border_radius_px=8,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    StyleTheme.TERMINAL: DesignTokens(
        theme=StyleTheme.TERMINAL,
        style_id="terminal",
        style_name="Terminal Phosphor",
        primary_color="#22C55E",
        accent_color="#10B981",
        background_color="#09090B",
        surface_color="#18181B",
        text_color="#E4E4E7",
        muted_color="#A1A1AA",
        active_bg_color="#22C55E",
        active_text_color="#09090B",
        border_color="rgba(34, 197, 94, 0.30)",
        font_heading="JetBrains Mono",
        font_body="JetBrains Mono",
        border_radius_px=4,
        color_scheme=ColorSchemeMode.DARK,
    ),
    StyleTheme.BENTO: DesignTokens(
        theme=StyleTheme.BENTO,
        style_id="bento",
        style_name="Bento Studio",
        primary_color="#2563EB",
        accent_color="#10B981",
        background_color="#0B0F19",
        surface_color="#111827",
        text_color="#F8FAFC",
        muted_color="#94A3B8",
        active_bg_color="#2563EB",
        active_text_color="#FFFFFF",
        border_color="rgba(148, 163, 184, 0.22)",
        font_heading="Space Grotesk",
        font_body="Inter",
        border_radius_px=16,
        color_scheme=ColorSchemeMode.DARK,
    ),
    StyleTheme.BRUTALIST: DesignTokens(
        theme=StyleTheme.BRUTALIST,
        style_id="brutalist",
        style_name="Brutalist Poster",
        primary_color="#EF4444",
        accent_color="#FACC15",
        background_color="#FFFBEB",
        surface_color="#FEF3C7",
        text_color="#111827",
        muted_color="#374151",
        active_bg_color="#111827",
        active_text_color="#FEF08A",
        border_color="#111827",
        font_heading="Space Grotesk",
        font_body="Inter",
        border_radius_px=0,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    StyleTheme.OBSIDIAN: DesignTokens(
        theme=StyleTheme.OBSIDIAN,
        style_id="obsidian",
        style_name="Obsidian Studio",
        primary_color="#635BFF",
        accent_color="#10B981",
        background_color="#101319",
        surface_color="#171B23",
        text_color="#F3F4F6",
        muted_color="#9CA3AF",
        active_bg_color="#635BFF",
        active_text_color="#FFFFFF",
        border_color="rgba(99, 91, 255, 0.28)",
        font_heading="Space Grotesk",
        font_body="Inter",
        border_radius_px=12,
        color_scheme=ColorSchemeMode.DARK,
    ),
    StyleTheme.EDITORIAL: DesignTokens(
        theme=StyleTheme.EDITORIAL,
        style_id="editorial",
        style_name="Editorial Serif",
        primary_color="#9F1239",
        accent_color="#D97706",
        background_color="#FAF7F2",
        surface_color="#FFFFFF",
        text_color="#1C1917",
        muted_color="#57534E",
        active_bg_color="#9F1239",
        active_text_color="#FFFFFF",
        border_color="rgba(28, 25, 23, 0.14)",
        font_heading="Playfair Display",
        font_body="Source Sans 3",
        border_radius_px=6,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    StyleTheme.SWISS: DesignTokens(
        theme=StyleTheme.SWISS,
        style_id="swiss",
        style_name="Swiss Grid",
        primary_color="#DC2626",
        accent_color="#111827",
        background_color="#F5F5F4",
        surface_color="#FFFFFF",
        text_color="#0A0A0A",
        muted_color="#525252",
        active_bg_color="#111827",
        active_text_color="#FFFFFF",
        border_color="#171717",
        font_heading="Inter",
        font_body="Inter",
        border_radius_px=2,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    StyleTheme.NORDIC: DesignTokens(
        theme=StyleTheme.NORDIC,
        style_id="nordic",
        style_name="Nordic Slate",
        primary_color="#0369A1",
        accent_color="#14B8A6",
        background_color="#F1F5F9",
        surface_color="#FFFFFF",
        text_color="#0F172A",
        muted_color="#475569",
        active_bg_color="#0369A1",
        active_text_color="#FFFFFF",
        border_color="rgba(15, 23, 42, 0.12)",
        font_heading="Plus Jakarta Sans",
        font_body="Inter",
        border_radius_px=14,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
    StyleTheme.SHOWCASE: DesignTokens(
        theme=StyleTheme.SHOWCASE,
        style_id="showcase",
        style_name="Editorial Showcase",
        primary_color="#111111",
        accent_color="#2563EB",
        background_color="#FFFFFF",
        surface_color="#F5F5F5",
        text_color="#111111",
        muted_color="#52525B",
        active_bg_color="#111111",
        active_text_color="#FFFFFF",
        border_color="rgba(17, 17, 17, 0.10)",
        font_heading="Plus Jakarta Sans",
        font_body="Inter",
        border_radius_px=20,
        color_scheme=ColorSchemeMode.LIGHT,
    ),
}

_CSS_VAR_RE = re.compile(r"(--[a-zA-Z0-9_-]{2,64})\s*:\s*([^;\n}]+)")
_HEX_COLOR_RE = re.compile(r"#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b")
_RADIUS_PX_RE = re.compile(r"(\d{1,2})\s*px\b", re.IGNORECASE)
_RADIUS_REM_RE = re.compile(r"(\d+(?:\.\d+)?)\s*rem\b", re.IGNORECASE)
_UNSAFE_CSS_VALUE_RE = re.compile(
    r"(?:javascript:|expression\(|</?script|</?style|@import)",
    re.IGNORECASE,
)

_HEX_ROLE_KEYWORDS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("background_color", ("background", "bg", "canvas", "page-bg", "fondo")),
    ("surface_color", ("surface", "card", "panel", "elevated", "superficie")),
    ("primary_color", ("primary", "brand", "cta", "action", "primario")),
    ("accent_color", ("accent", "highlight", "secondary", "acento")),
    ("text_color", ("text", "foreground", "ink", "on-surface", "texto")),
    ("muted_color", ("muted", "subtle", "secondary-text", "placeholder")),
)

_FONT_ROLE_KEYWORDS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("font_heading", ("font-heading", "heading", "display", "title-font", "títulos")),
    ("font_body", ("font-body", "font-sans", "body", "sans", "text-font")),
)


def design_tokens_for_theme(theme: StyleTheme) -> DesignTokens:
    """Return a fresh copy of the curated DesignTokens preset for [theme]."""
    return THEME_PRESETS.get(theme, THEME_PRESETS[StyleTheme.BENTO]).model_copy(deep=True)


def _expand_hex(raw_hex: str) -> str:
    cleaned = raw_hex.strip().upper()
    if len(cleaned) == 4:
        return "#" + "".join(ch * 2 for ch in cleaned[1:])
    return cleaned


def _relative_luminance(hex_color: str) -> float:
    clean = _expand_hex(hex_color).lstrip("#")
    r, g, b = (int(clean[i : i + 2], 16) / 255.0 for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def _clean_font_name(raw_value: str) -> str | None:
    cleaned = re.sub(r"^(?:font[-_\s]*(?:heading|body|sans|display)|typography)\s*[:=-]\s*", "", raw_value.strip(), flags=re.IGNORECASE)
    first_family = cleaned.split(",")[0].strip().strip("`'\"")
    if not first_family or len(first_family) > 120 or _UNSAFE_CSS_VALUE_RE.search(first_family):
        return None
    if re.search(r"[{}<>]", first_family):
        return None
    return first_family


def parse_design_md_tokens(
    raw_markdown: str,
    base_theme: StyleTheme = StyleTheme.BENTO,
) -> tuple[DesignTokens, int, list[str]]:
    """Extract DesignTokens and safe CSS variables from any DESIGN.md or CSS tokens snippet."""
    base = design_tokens_for_theme(base_theme)
    updates: dict[str, object] = {}
    custom_vars: dict[str, str] = {}
    warnings: list[str] = []

    for match in _CSS_VAR_RE.finditer(raw_markdown):
        var_name = match.group(1).strip().lower()
        var_val = match.group(2).strip()
        if not var_val or len(var_val) > 200 or _UNSAFE_CSS_VALUE_RE.search(var_val):
            continue
        custom_vars[var_name] = var_val

        hex_m = _HEX_COLOR_RE.search(var_val)
        if hex_m:
            expanded = _expand_hex(hex_m.group(0))
            for field_name, keywords in _HEX_ROLE_KEYWORDS:
                if any(kw in var_name for kw in keywords) and field_name not in updates:
                    updates[field_name] = expanded
                    break
        if (
            "border" in var_name
            and "radius" not in var_name
            and "border_color" not in updates
            and len(var_val) <= 64
            and ("#" in var_val or "rgb" in var_val.lower())
        ):
            updates["border_color"] = var_val[:64]
        if "radius" in var_name and "border_radius_px" not in updates:
            px_m = _RADIUS_PX_RE.search(var_val)
            rem_m = _RADIUS_REM_RE.search(var_val)
            if px_m:
                updates["border_radius_px"] = max(0, min(32, int(px_m.group(1))))
            elif rem_m:
                updates["border_radius_px"] = max(0, min(32, round(float(rem_m.group(1)) * 16)))
        for font_field, keywords in _FONT_ROLE_KEYWORDS:
            if any(kw in var_name for kw in keywords) and font_field not in updates:
                font = _clean_font_name(var_val)
                if font:
                    updates[font_field] = font

    for line in raw_markdown.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("```"):
            continue
        lower = stripped.lower()
        hex_m = _HEX_COLOR_RE.search(stripped)
        if hex_m:
            expanded = _expand_hex(hex_m.group(0))
            for field_name, keywords in _HEX_ROLE_KEYWORDS:
                if field_name not in updates and any(kw in lower for kw in keywords):
                    updates[field_name] = expanded
                    break
        if "border_radius_px" not in updates and "radius" in lower:
            px_m = _RADIUS_PX_RE.search(stripped)
            if px_m:
                updates["border_radius_px"] = max(0, min(32, int(px_m.group(1))))
        if "font_heading" not in updates and ("heading" in lower or "display" in lower) and ":" in stripped:
            font = _clean_font_name(stripped.split(":", 1)[1])
            if font:
                updates["font_heading"] = font
        if "font_body" not in updates and ("body" in lower or "sans" in lower) and ":" in stripped and "http" not in lower:
            font = _clean_font_name(stripped.split(":", 1)[1])
            if font:
                updates["font_body"] = font

    if "background_color" in updates:
        lum = _relative_luminance(str(updates["background_color"]))
        updates["color_scheme"] = ColorSchemeMode.LIGHT if lum >= 0.5 else ColorSchemeMode.DARK
        if "text_color" not in updates:
            updates["text_color"] = "#0F172A" if lum >= 0.5 else "#F8FAFC"
        if "muted_color" not in updates:
            updates["muted_color"] = "#475569" if lum >= 0.5 else "#94A3B8"

    if not updates and not custom_vars:
        all_hexes = [_expand_hex(h) for h in _HEX_COLOR_RE.findall(raw_markdown)]
        if all_hexes:
            updates["primary_color"] = all_hexes[0]
            if len(all_hexes) > 1:
                updates["accent_color"] = all_hexes[1]
            warnings.append("No se detectaron etiquetas explícitas; se usaron los primeros colores hex encontrados.")
        else:
            warnings.append("No se detectaron tokens hex/CSS explícitos; se mantiene el preset base junto al DESIGN.md completo para el LLM.")

    tokens = base.model_copy(
        update={
            **updates,
            "custom_design_md": raw_markdown.strip()[:32000],
            "custom_css_vars": custom_vars,
        }
    )
    return tokens, len(custom_vars) + len(updates), warnings


_SYSTEM_FONT_FAMILIES: frozenset[str] = frozenset(
    {
        "system-ui",
        "-apple-system",
        "blinkmacsystemfont",
        "segoe ui",
        "sans-serif",
        "serif",
        "monospace",
        "ui-sans-serif",
        "ui-serif",
        "ui-monospace",
        "arial",
        "helvetica",
        "georgia",
        "times new roman",
        "courier new",
        "verdana",
        "inherit",
        "initial",
        "unset",
    }
)


def build_google_fonts_stylesheet_url(
    font_heading: str | None, font_body: str | None
) -> str | None:
    """Build a Google Fonts CSS2 stylesheet URL for non-system heading/body families."""
    families: list[str] = []
    seen: set[str] = set()
    for raw in (font_heading, font_body):
        if not raw or not raw.strip():
            continue
        primary = raw.split(",", 1)[0].strip().strip("\"'")
        lowered = primary.lower()
        if not primary or lowered in _SYSTEM_FONT_FAMILIES or lowered in seen:
            continue
        seen.add(lowered)
        families.append(primary)
    if not families:
        return None
    params = "&".join(
        f"family={quote_plus(family)}:wght@400;500;600;700;800" for family in families
    )
    return f"https://fonts.googleapis.com/css2?{params}&display=swap"
