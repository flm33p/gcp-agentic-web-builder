"""Layer 4 Deterministic Pre-Publication Validator (0 AI Tokens) + WCAG AA Math."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from html.parser import HTMLParser
from typing import Any

from pydantic import ValidationError

from app.schemas.blueprint import CatalogItem, ContextSource
from app.schemas.common import PageBlockKind
from app.schemas.site_spec import CustomStyleTheme, DesignTokens, PageBlockSpec, SiteSpec
from app.services.html_sanitizer import strip_allowed_youtube_embeds

WCAG_AA_NORMAL_TEXT_RATIO = 4.5
WCAG_AA_LARGE_OR_MUTED_RATIO = 3.0

_HEX_COLOR_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")

_FORBIDDEN_HTML_TAG_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("forbidden_script_tag", re.compile(r"<\s*script\b", re.IGNORECASE)),
    ("forbidden_iframe_tag", re.compile(r"<\s*iframe\b", re.IGNORECASE)),
    ("forbidden_object_tag", re.compile(r"<\s*object\b", re.IGNORECASE)),
    ("forbidden_embed_tag", re.compile(r"<\s*embed\b", re.IGNORECASE)),
    ("forbidden_base_tag", re.compile(r"<\s*base\b", re.IGNORECASE)),
    ("forbidden_meta_http_equiv", re.compile(r"<\s*meta\b[^>]*\bhttp-equiv\b", re.IGNORECASE)),
    ("forbidden_javascript_uri", re.compile(r"javascript\s*:", re.IGNORECASE)),
    ("forbidden_inline_event_handler", re.compile(r"\bon[a-z]{2,20}\s*=", re.IGNORECASE)),
    (
        "forbidden_dom_escape",
        re.compile(
            r"\b(?:document\s*\.\s*cookie|window\s*\.\s*top|window\s*\.\s*parent|"
            r"parent\s*\.\s*postMessage|top\s*\.\s*location)\b",
            re.IGNORECASE,
        ),
    ),
)

_INTERNAL_TECHNICAL_NOISE_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("noise_zero_tokens_badge", re.compile(r"\bzero_tokens_badge\b", re.IGNORECASE)),
    ("noise_zero_tokens_label", re.compile(r"\b0\s+tokens\b", re.IGNORECASE)),
    ("noise_sandbox_iframe_label", re.compile(r"\bsandbox\s+iframe\b", re.IGNORECASE)),
    ("noise_isolated_data_plane", re.compile(r"\bplano\s+de\s+datos\s+aislado\b", re.IGNORECASE)),
    ("noise_internal_provider", re.compile(r"\bfirestore_native\b", re.IGNORECASE)),
    ("noise_internal_model", re.compile(r"\bgemini-4-(?:hydrogen|argon|carbon)\b", re.IGNORECASE)),
    ("noise_internal_decision_model", re.compile(r"\bgemini-decision-1\b", re.IGNORECASE)),
    ("noise_calibrated_fallback", re.compile(r"\bcalibrated_fallback\b", re.IGNORECASE)),
    ("noise_sha256_prefix", re.compile(r"\bsha256:[0-9a-f]{6,}\b", re.IGNORECASE)),
    (
        "noise_raw_theme_badge",
        re.compile(
            r"""class\s*=\s*["'][^"']*\bawb-badge\b[^"']*["'][^>]*>\s*(?:BRUTALIST|BENTO|MINIMAL|TERMINAL|OBSIDIAN|EDITORIAL|SWISS|NORDIC|SHOWCASE)\s*<""",
            re.IGNORECASE,
        ),
    ),
)

_FORBIDDEN_LATEX_PRIMITIVES: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("latex_write18", re.compile(r"\\write18\b", re.IGNORECASE)),
    ("latex_shell_escape", re.compile(r"\\ShellEscape\b", re.IGNORECASE)),
    ("latex_openout", re.compile(r"\\openout\b", re.IGNORECASE)),
    ("latex_openin", re.compile(r"\\openin\b", re.IGNORECASE)),
    ("latex_newwrite", re.compile(r"\\newwrite\b", re.IGNORECASE)),
    ("latex_immediate_write", re.compile(r"\\immediate\s*\\(?:write|openout)", re.IGNORECASE)),
    ("latex_catcode", re.compile(r"\\catcode\b", re.IGNORECASE)),
    ("latex_directlua", re.compile(r"\\directlua\b", re.IGNORECASE)),
    ("latex_readline", re.compile(r"\\readline\b", re.IGNORECASE)),
    ("latex_system_input", re.compile(r"\\(?:input|include)\s*\{\s*/", re.IGNORECASE)),
    ("latex_parent_traversal", re.compile(r"\\(?:input|include)\s*\{[^}]*\.\./", re.IGNORECASE)),
)

_RAW_PRIVATE_GCS_URL_RE = re.compile(
    r"(?:gs://|https?://storage\.googleapis\.com/)",
    re.IGNORECASE,
)


@dataclass(frozen=True)
class ValidationViolation:
    """Single deterministic check failure with actionable repair context."""

    rule: str
    message: str
    target: str = ""


@dataclass(frozen=True)
class ValidationReport:
    """Aggregate result of running deterministic checks on a generated artifact."""

    passed: bool
    violations: list[ValidationViolation] = field(default_factory=list)

    def error_summary(self) -> str:
        """Render a concise bullet list of violations for bounded AI self-repair."""
        return "\n".join(
            f"- [{v.rule}] ({v.target or 'global'}): {v.message}"
            for v in self.violations
        )


def hex_to_rgb(hex_color: str) -> tuple[int, int, int]:
    """Parse a `#RRGGBB` string into RGB 0..255 integers."""
    cleaned = hex_color.strip()
    if not _HEX_COLOR_RE.match(cleaned):
        raise ValueError(f"Invalid hex color: '{hex_color}'")
    return int(cleaned[1:3], 16), int(cleaned[3:5], 16), int(cleaned[5:7], 16)


def _linearize_channel(channel_8bit: int) -> float:
    srgb = channel_8bit / 255.0
    if srgb <= 0.04045:
        return srgb / 12.92
    return ((srgb + 0.055) / 1.055) ** 2.4


def relative_luminance(hex_color: str) -> float:
    """Compute WCAG 2.1 relative luminance in range [0.0, 1.0]."""
    r, g, b = hex_to_rgb(hex_color)
    return (
        0.2126 * _linearize_channel(r)
        + 0.7152 * _linearize_channel(g)
        + 0.0722 * _linearize_channel(b)
    )


def contrast_ratio(color_a: str, color_b: str) -> float:
    """Compute WCAG 2.1 contrast ratio between two `#RRGGBB` colors in [1.0, 21.0]."""
    lum_a = relative_luminance(color_a)
    lum_b = relative_luminance(color_b)
    lighter = max(lum_a, lum_b)
    darker = min(lum_a, lum_b)
    return round((lighter + 0.05) / (darker + 0.05), 2)


def pick_accessible_text_color(bg_hex: str) -> str:
    """Return high-contrast `#FFFFFF` or `#0F172A` depending on background luminance."""
    ratio_white = contrast_ratio("#FFFFFF", bg_hex)
    ratio_dark = contrast_ratio("#0F172A", bg_hex)
    return "#FFFFFF" if ratio_white >= ratio_dark else "#0F172A"


def validate_wcag_aa_palette(
    *,
    background_color: str,
    surface_color: str,
    text_color: str,
    muted_text_color: str,
    active_bg_color: str,
    active_text_color: str,
    target_label: str = "palette",
) -> tuple[dict[str, float], list[ValidationViolation]]:
    """Evaluate WCAG AA contrast ratios across critical UI color pairs."""
    pairs = {
        "text_on_background": (text_color, background_color, WCAG_AA_NORMAL_TEXT_RATIO),
        "text_on_surface": (text_color, surface_color, WCAG_AA_NORMAL_TEXT_RATIO),
        "active_text_on_active_bg": (
            active_text_color,
            active_bg_color,
            WCAG_AA_NORMAL_TEXT_RATIO,
        ),
        "muted_on_background": (
            muted_text_color,
            background_color,
            WCAG_AA_LARGE_OR_MUTED_RATIO,
        ),
        "muted_on_surface": (
            muted_text_color,
            surface_color,
            WCAG_AA_LARGE_OR_MUTED_RATIO,
        ),
    }
    ratios: dict[str, float] = {}
    violations: list[ValidationViolation] = []
    for pair_name, (fg, bg, threshold) in pairs.items():
        try:
            ratio = contrast_ratio(fg, bg)
        except ValueError as exc:
            violations.append(
                ValidationViolation(
                    rule="wcag_aa_invalid_hex",
                    target=f"{target_label}.{pair_name}",
                    message=str(exc),
                )
            )
            continue
        ratios[pair_name] = ratio
        if ratio < threshold:
            violations.append(
                ValidationViolation(
                    rule="wcag_aa_contrast",
                    target=f"{target_label}.{pair_name}",
                    message=(
                        f"Contrast ratio {ratio:.2f}:1 between {fg} and {bg} "
                        f"is below WCAG AA minimum {threshold:.1f}:1."
                    ),
                )
            )
    return ratios, violations


def validate_custom_style_wcag_aa(
    style: CustomStyleTheme | DesignTokens,
    *,
    target_label: str = "style",
) -> tuple[dict[str, float], list[ValidationViolation]]:
    """Validate WCAG AA contrast for a CustomStyleTheme or DesignTokens instance."""
    muted = getattr(style, "muted_text_color", None) or getattr(style, "muted_color", "#94A3B8")
    return validate_wcag_aa_palette(
        background_color=style.background_color,
        surface_color=style.surface_color,
        text_color=style.text_color,
        muted_text_color=muted,
        active_bg_color=style.active_bg_color,
        active_text_color=style.active_text_color,
        target_label=target_label,
    )


def auto_fix_wcag_aa_colors(style: CustomStyleTheme) -> CustomStyleTheme:
    """Deterministically adjust failing foreground/muted/active text colors to meet WCAG AA."""
    bg = style.background_color
    surface = style.surface_color
    text_color = style.text_color
    if (
        contrast_ratio(text_color, bg) < WCAG_AA_NORMAL_TEXT_RATIO
        or contrast_ratio(text_color, surface) < WCAG_AA_NORMAL_TEXT_RATIO
    ):
        cand_white = min(contrast_ratio("#FFFFFF", bg), contrast_ratio("#FFFFFF", surface))
        cand_dark = min(contrast_ratio("#0F172A", bg), contrast_ratio("#0F172A", surface))
        text_color = "#FFFFFF" if cand_white >= cand_dark else "#0F172A"

    active_bg = style.active_bg_color
    active_text = style.active_text_color
    if contrast_ratio(active_text, active_bg) < WCAG_AA_NORMAL_TEXT_RATIO:
        active_text = pick_accessible_text_color(active_bg)

    muted = style.muted_text_color
    if (
        contrast_ratio(muted, bg) < WCAG_AA_LARGE_OR_MUTED_RATIO
        or contrast_ratio(muted, surface) < WCAG_AA_LARGE_OR_MUTED_RATIO
    ):
        cand_light = min(contrast_ratio("#CBD5E1", bg), contrast_ratio("#CBD5E1", surface))
        cand_dark = min(contrast_ratio("#334155", bg), contrast_ratio("#334155", surface))
        muted = "#CBD5E1" if cand_light >= cand_dark else "#334155"

    return style.model_copy(
        update={
            "text_color": text_color,
            "active_text_color": active_text,
            "muted_text_color": muted,
        }
    )


def extract_clean_latex(raw_text: str) -> str:
    """Extract clean LaTeX source from raw or prose-wrapped LLM output."""
    cleaned = (raw_text or "").strip()
    if not cleaned:
        return ""

    candidate = ""
    tagged_fence = re.search(
        r"```(?:latex|tex)\s*\n(.*?)```",
        cleaned,
        re.DOTALL | re.IGNORECASE,
    )
    if tagged_fence:
        candidate = tagged_fence.group(1).strip()
    else:
        for block_match in re.finditer(r"```[^\n]*\n(.*?)```", cleaned, re.DOTALL):
            body = block_match.group(1).strip()
            if "\\documentclass" in body or "\\begin{document}" in body:
                candidate = body
                break

    if not candidate:
        unclosed_fence = re.search(
            r"```(?:latex|tex)?\s*\n(.*)",
            cleaned,
            re.DOTALL | re.IGNORECASE,
        )
        if unclosed_fence:
            body = unclosed_fence.group(1).strip()
            if "\\documentclass" in body or "\\begin{document}" in body:
                candidate = body

    if not candidate:
        candidate = cleaned

    doc_idx = candidate.find("\\documentclass")
    begin_idx = candidate.find("\\begin{document}")
    start_idx = doc_idx if doc_idx != -1 else begin_idx
    if start_idx != -1:
        end_idx = candidate.rfind("\\end{document}")
        if end_idx > start_idx:
            candidate = candidate[start_idx : end_idx + len("\\end{document}")].strip()
        else:
            candidate = candidate[start_idx:].strip()

    if "\\end{document}" not in candidate:
        candidate = re.sub(r"\n?```\s*$", "", candidate).strip()

    return candidate


def _has_balanced_latex_braces(latex_source: str) -> bool:
    """Check whether curly braces `{}` are balanced outside escaped chars and `%` comments."""
    depth = 0
    i = 0
    n = len(latex_source)
    while i < n:
        ch = latex_source[i]
        if ch == "\\":
            i += 2
            continue
        if ch == "%":
            nl = latex_source.find("\n", i)
            if nl == -1:
                break
            i = nl + 1
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth < 0:
                return False
        i += 1
    return depth == 0


_DOCUMENTCLASS_RE = re.compile(r"\\documentclass(?:\[[^\]]*\])?\{([^}]*)\}")


def preserve_template_preamble(generated_tex: str, template_tex: str) -> str:
    """Restore the template's exact preamble if the LLM dropped or altered documentclass/metadata."""
    tmpl = extract_clean_latex(template_tex)
    gen = extract_clean_latex(generated_tex)
    if not tmpl or "\\begin{document}" not in tmpl:
        return gen
    gen_begin_idx = gen.find("\\begin{document}")
    if gen_begin_idx == -1:
        return gen
    tmpl_begin_idx = tmpl.find("\\begin{document}")
    tmpl_preamble = tmpl[: tmpl_begin_idx + len("\\begin{document}")]
    gen_preamble = gen[: gen_begin_idx + len("\\begin{document}")]

    tmpl_cls_match = _DOCUMENTCLASS_RE.search(tmpl_preamble)
    gen_cls_match = _DOCUMENTCLASS_RE.search(gen_preamble)
    tmpl_cls = tmpl_cls_match.group(1).strip() if tmpl_cls_match else ""
    gen_cls = gen_cls_match.group(1).strip() if gen_cls_match else ""

    needs_restore = (
        not gen_cls
        or (bool(tmpl_cls) and gen_cls != tmpl_cls)
        or ("\\moderncvstyle" in tmpl_preamble and "\\moderncvstyle" not in gen_preamble)
        or ("\\name" in tmpl_preamble and "\\name" not in gen_preamble)
    )

    if needs_restore:
        gen_body = gen[gen_begin_idx + len("\\begin{document}") :]
        return f"{tmpl_preamble}{gen_body}"
    return gen


def validate_latex_document(latex_source: str) -> ValidationReport:
    """Verify required LaTeX structure, balanced braces, and block dangerous system primitives."""
    cleaned = extract_clean_latex(latex_source)
    violations: list[ValidationViolation] = []
    if "\\documentclass" not in cleaned:
        violations.append(
            ValidationViolation(
                rule="latex_structure",
                target="latex_source",
                message="Missing \\documentclass declaration.",
            )
        )
    if "\\begin{document}" not in cleaned or "\\end{document}" not in cleaned:
        violations.append(
            ValidationViolation(
                rule="latex_structure",
                target="latex_source",
                message="Missing \\begin{document} ... \\end{document} envelope.",
            )
        )
    if not _has_balanced_latex_braces(cleaned):
        violations.append(
            ValidationViolation(
                rule="latex_balanced_braces",
                target="latex_source",
                message="Unbalanced curly braces `{}` detected in LaTeX source.",
            )
        )
    for rule_name, pattern in _FORBIDDEN_LATEX_PRIMITIVES:
        if pattern.search(cleaned):
            violations.append(
                ValidationViolation(
                    rule=rule_name,
                    target="latex_source",
                    message=f"Forbidden unsafe LaTeX primitive matched ({rule_name}).",
                )
            )
    return ValidationReport(passed=not violations, violations=violations)


class _HybridHtmlInspector(HTMLParser):
    """Zero-dependency HTML5 inspector extracting slot mount points, IDs, hash links, and media src URLs."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.slots: list[str] = []
        self.media_srcs: list[str] = []
        self.ids: set[str] = set()
        self.hash_hrefs: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        attr_map = {k.lower(): (v or "") for k, v in attrs}
        el_id = attr_map.get("id", "").strip()
        if el_id:
            self.ids.add(el_id)
        slot_val = attr_map.get("data-awb-slot", "").strip()
        if slot_val:
            self.slots.append(slot_val)
        if tag.lower() == "a":
            href_val = attr_map.get("href", "").strip()
            if href_val.startswith("#") and len(href_val) > 1:
                target_id = href_val[1:].strip()
                if target_id and target_id.lower() != "top":
                    self.hash_hrefs.append(target_id)
        if tag.lower() in {"img", "video", "source"}:
            src_val = attr_map.get("src", "").strip()
            if src_val:
                self.media_srcs.append(src_val)


_CSS_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)
_CSS_HEX_COLOR_RE = re.compile(r"^#[0-9a-f]{3,8}(?:\s*!important)?$", re.IGNORECASE)
_CSS_THEME_BG_TOKEN_RE = re.compile(
    r"var\(\s*--awb-(?:accent|primary|surface|bg)\s*\)", re.IGNORECASE
)


def _iter_css_rule_blocks(css_text: str) -> list[tuple[str, str]]:
    """Extract (selector, declaration_block) pairs from scoped CSS, unwrapping @media/@supports."""
    cleaned = _CSS_COMMENT_RE.sub("", css_text or "")
    rules: list[tuple[str, str]] = []

    def _walk(segment: str) -> None:
        idx = 0
        n = len(segment)
        while idx < n:
            brace_open = segment.find("{", idx)
            if brace_open < 0:
                break
            selector = segment[idx:brace_open].strip()
            depth = 1
            pos = brace_open + 1
            while pos < n and depth > 0:
                if segment[pos] == "{":
                    depth += 1
                elif segment[pos] == "}":
                    depth -= 1
                pos += 1
            body = segment[brace_open + 1 : pos - 1] if depth == 0 else segment[brace_open + 1 :]
            idx = pos
            if not selector:
                continue
            sel_lower = selector.lower()
            if sel_lower.startswith(("@media", "@supports", "@layer")):
                _walk(body)
            elif sel_lower.startswith("@"):
                continue
            else:
                rules.append((selector, body))

    _walk(cleaned)
    return rules


def _parse_css_declarations(decls_str: str) -> dict[str, str]:
    decls: dict[str, str] = {}
    for stmt in decls_str.split(";"):
        if ":" not in stmt:
            continue
        prop, val = stmt.split(":", 1)
        prop_clean = prop.strip().lower()
        val_clean = val.strip()
        if prop_clean and val_clean:
            decls[prop_clean] = val_clean
    return decls


def _validate_scoped_css_contrast(scoped_css: str, *, target: str) -> list[ValidationViolation]:
    """Detect theme-breaking CSS contrast antipatterns in AI-generated scoped_css."""
    if not scoped_css or not scoped_css.strip():
        return []
    violations: list[ValidationViolation] = []
    rules = _iter_css_rule_blocks(scoped_css)
    details_open_has_active_text = any(
        "details[open]" in sel.lower()
        and "var(--awb-active-text)" in (_parse_css_declarations(body).get("color", "").lower())
        for sel, body in rules
    )

    for selector, body in rules:
        decls = _parse_css_declarations(body)
        bg = (decls.get("background") or decls.get("background-color") or "").lower()
        fg = (decls.get("color") or "").lower()
        if not bg:
            continue

        if "var(--awb-active-bg)" in bg:
            is_gradient = "linear-gradient(" in bg or "radial-gradient(" in bg
            is_tinted_mix = "color-mix(" in bg and not is_gradient
            if not is_tinted_mix and "transparent" not in bg:
                if "var(--awb-primary)" in fg:
                    violations.append(
                        ValidationViolation(
                            rule="css_primary_on_active_bg",
                            target=target,
                            message=(
                                f"Selector '{selector}' sets color: var(--awb-primary) on "
                                "var(--awb-active-bg), which renders invisible when primary == active-bg. "
                                "Use color: var(--awb-active-text)."
                            ),
                        )
                    )
                elif "var(--awb-active-text)" not in fg and not (
                    "details[open]" in selector.lower() and details_open_has_active_text
                ):
                    violations.append(
                        ValidationViolation(
                            rule="css_active_bg_without_active_text",
                            target=target,
                            message=(
                                f"Selector '{selector}' sets background with var(--awb-active-bg) "
                                "without pairing color: var(--awb-active-text)."
                            ),
                        )
                    )

        if _CSS_THEME_BG_TOKEN_RE.search(bg) and fg and _CSS_HEX_COLOR_RE.match(fg):
            violations.append(
                ValidationViolation(
                    rule="css_hardcoded_text_on_theme_token",
                    target=target,
                    message=(
                        f"Selector '{selector}' sets hardcoded hex color '{fg}' on dynamic theme "
                        "background. Use var(--awb-active-text) or var(--awb-text)."
                    ),
                )
            )
    return violations


def _validate_internal_anchors(
    blocks: list[PageBlockSpec] | list[dict[str, Any]],
) -> list[ValidationViolation]:
    """Verify internal #anchor hrefs in free_html blocks target an existing block/slot/element ID."""
    valid_ids: set[str] = set()
    block_hrefs: list[tuple[str, str]] = []

    for blk in blocks:
        blk_dict = blk.model_dump(mode="python") if isinstance(blk, PageBlockSpec) else blk
        kind = str(blk_dict.get("kind") or "")
        block_id = str(blk_dict.get("block_id") or "")
        if kind == PageBlockKind.SPECIAL_SLOT.value:
            slot_id = str(blk_dict.get("slot_section_id") or block_id).strip()
            if slot_id:
                valid_ids.add(f"slot-{slot_id}")
        elif (
            kind in {PageBlockKind.FREE_HTML.value, PageBlockKind.SANDBOX_IFRAME.value}
            and block_id
        ):
            valid_ids.add(f"blk-{block_id}")
        if kind == PageBlockKind.FREE_HTML.value:
            html_i18n = blk_dict.get("html_i18n") or {}
            if isinstance(html_i18n, dict):
                for loc_key, html_body in html_i18n.items():
                    if not isinstance(html_body, str) or not html_body.strip():
                        continue
                    inspector = _HybridHtmlInspector()
                    inspector.feed(html_body)
                    inspector.close()
                    valid_ids.update(inspector.ids)
                    for target_id in inspector.hash_hrefs:
                        block_hrefs.append((f"{block_id}.html_i18n.{loc_key}", target_id))

    violations: list[ValidationViolation] = []
    for target, anchor_id in block_hrefs:
        if anchor_id not in valid_ids:
            violations.append(
                ValidationViolation(
                    rule="broken_internal_anchor",
                    target=target,
                    message=(
                        f"Internal link '#{anchor_id}' does not match any block or slot ID "
                        f"(valid targets: {sorted(valid_ids)})."
                    ),
                )
            )
    return violations


def _check_text_for_internal_noise(text: str, *, target: str) -> list[ValidationViolation]:
    violations: list[ValidationViolation] = []
    for rule_name, pattern in _INTERNAL_TECHNICAL_NOISE_PATTERNS:
        if pattern.search(text):
            violations.append(
                ValidationViolation(
                    rule=rule_name,
                    target=target,
                    message=f"Internal technical label/noise detected ({rule_name}).",
                )
            )
    return violations


def _is_valid_media_src(
    src_url: str,
    *,
    site_id: str,
    valid_asset_ids: set[str],
    verified_external_urls: set[str],
) -> bool:
    if _RAW_PRIVATE_GCS_URL_RE.match(src_url):
        return False
    proxy_prefixes = (
        f"/api/sites/{site_id}/media/",
        f"/api/v1/sites/{site_id}/media/",
    )
    for prefix in proxy_prefixes:
        if src_url.startswith(prefix):
            asset_id = src_url[len(prefix) :].split("?", 1)[0].strip("/")
            return bool(asset_id) and (not valid_asset_ids or asset_id in valid_asset_ids)
    if src_url.startswith("https://") and src_url in verified_external_urls:
        return True
    return bool(src_url.startswith("data:image/"))


def validate_hybrid_section_html(
    *,
    site_id: str,
    section_id: str,
    html_es: str | None,
    html_en: str | None,
    expected_slot_ids: list[str],
    valid_asset_ids: set[str],
    verified_external_urls: set[str] | None = None,
) -> ValidationReport:
    """Validate Rules 1, 2, 4, and 5 for a single hybrid HTML section."""
    violations: list[ValidationViolation] = []
    ext_urls = verified_external_urls or set()

    for locale_label, html_body in (("es", html_es), ("en", html_en)):
        if html_body is None:
            continue
        target = f"{section_id}.html_template_{locale_label}"
        scan_body = strip_allowed_youtube_embeds(html_body)
        for rule_name, pattern in _FORBIDDEN_HTML_TAG_PATTERNS:
            if pattern.search(scan_body):
                violations.append(
                    ValidationViolation(
                        rule=rule_name,
                        target=target,
                        message=f"Unsafe HTML construct detected ({rule_name}).",
                    )
                )

        violations.extend(_check_text_for_internal_noise(html_body, target=target))

        inspector = _HybridHtmlInspector()
        inspector.feed(html_body)
        inspector.close()

        for slot_id in expected_slot_ids:
            count = inspector.slots.count(slot_id)
            if count != 1:
                violations.append(
                    ValidationViolation(
                        rule="slot_integrity",
                        target=target,
                        message=(
                            f"Expected exactly 1 [data-awb-slot=\"{slot_id}\"] "
                            f"container, found {count}."
                        ),
                    )
                )

        for src_url in inspector.media_srcs:
            if not _is_valid_media_src(
                src_url,
                site_id=site_id,
                valid_asset_ids=valid_asset_ids,
                verified_external_urls=ext_urls,
            ):
                violations.append(
                    ValidationViolation(
                        rule="media_resolution",
                        target=target,
                        message=(
                            f"Unverified or raw private media src '{src_url}'. "
                            f"Use /api/sites/{site_id}/media/<asset_id>."
                        ),
                    )
                )

    return ValidationReport(passed=not violations, violations=violations)


def _verified_external_urls_from_sources(sources: list[ContextSource]) -> set[str]:
    urls: set[str] = set()
    for src in sources:
        ref = (src.uri_or_ref or "").strip()
        if ref.startswith("https://"):
            urls.add(ref)
    return urls


def validate_site_spec_deterministic(
    spec: SiteSpec,
    *,
    catalog_items: list[CatalogItem] | None = None,
) -> ValidationReport:
    """Execute all 6 pre-publication deterministic Harness v3 checks at 0 tokens."""
    violations: list[ValidationViolation] = []

    # Check 6a: Strict Pydantic v2 validation of SiteSpec & nested Evaluator schemas
    try:
        SiteSpec.model_validate(spec.model_dump(mode="python"))
    except ValidationError as exc:
        violations.append(
            ValidationViolation(
                rule="pydantic_schema",
                target="site_spec",
                message=str(exc),
            )
        )

    # Check 3: WCAG AA contrast on active DesignTokens and available_styles
    _, token_violations = validate_custom_style_wcag_aa(
        spec.design_tokens, target_label="design_tokens"
    )
    violations.extend(token_violations)
    for style in spec.available_styles:
        _, style_violations = validate_custom_style_wcag_aa(
            style, target_label=f"available_styles.{style.style_id}"
        )
        violations.extend(style_violations)

    valid_asset_ids = {asset.asset_id for asset in spec.media_catalogue}
    verified_ext_urls = _verified_external_urls_from_sources(spec.sources)

    # Check 2b: CatalogItem media_asset_ids reference valid assets when media_catalogue exists
    for item in catalog_items or []:
        for asset_id in item.media_asset_ids:
            if valid_asset_ids and asset_id not in valid_asset_ids:
                violations.append(
                    ValidationViolation(
                        rule="media_resolution",
                        target=f"catalog_item.{item.item_id}",
                        message=f"CatalogItem references unknown media asset '{asset_id}'.",
                    )
                )

    # Check 5a: Internal technical noise in i18n dictionary
    for loc_key, entries in spec.i18n_dictionary.items():
        for entry_key, entry_val in entries.items():
            violations.extend(
                _check_text_for_internal_noise(
                    entry_val, target=f"i18n_dictionary.{loc_key}.{entry_key}"
                )
            )

    # Checks 1, 2, 4, 5, 6b across pages & sections & PageBlockSpec blocks
    for page in spec.pages:
        seen_slot_sections: set[str] = set()
        for blk in page.blocks:
            if blk.kind == PageBlockKind.FREE_HTML:
                violations.extend(
                    _validate_scoped_css_contrast(
                        blk.scoped_css, target=f"{blk.block_id}.scoped_css"
                    )
                )
                for loc_key, html_body in blk.html_i18n.items():
                    blk_target = f"{blk.block_id}.html_i18n.{loc_key}"
                    scan_body = strip_allowed_youtube_embeds(html_body)
                    for rule_name, pattern in _FORBIDDEN_HTML_TAG_PATTERNS:
                        if pattern.search(scan_body):
                            violations.append(
                                ValidationViolation(
                                    rule=rule_name,
                                    target=blk_target,
                                    message=f"Unsafe HTML construct detected ({rule_name}).",
                                )
                            )
                    violations.extend(_check_text_for_internal_noise(html_body, target=blk_target))
                    inspector = _HybridHtmlInspector()
                    inspector.feed(html_body)
                    inspector.close()
                    for src_url in inspector.media_srcs:
                        if not _is_valid_media_src(
                            src_url,
                            site_id=spec.site_id,
                            valid_asset_ids=valid_asset_ids,
                            verified_external_urls=verified_ext_urls,
                        ):
                            violations.append(
                                ValidationViolation(
                                    rule="media_resolution",
                                    target=blk_target,
                                    message=(
                                        f"Unverified or raw private media src '{src_url}'. "
                                        f"Use /api/sites/{spec.site_id}/media/<asset_id>."
                                    ),
                                )
                            )
            elif blk.kind == PageBlockKind.SPECIAL_SLOT:
                slot_key = blk.slot_section_id or blk.block_id
                if slot_key in seen_slot_sections:
                    violations.append(
                        ValidationViolation(
                            rule="slot_integrity",
                            target=blk.block_id,
                            message=f"Duplicate special_slot '{slot_key}' detected.",
                        )
                    )
                seen_slot_sections.add(slot_key)
                if blk.component and blk.component.latex_pdf_mode:
                    sample_tex = str(blk.component.props.get("sample_latex") or "").strip()
                    if sample_tex:
                        violations.extend(validate_latex_document(sample_tex).violations)
            elif blk.kind == PageBlockKind.SANDBOX_IFRAME and blk.sandbox_iframe and blk.sandbox_iframe.enabled:
                sandbox_html = blk.sandbox_iframe.html_content or ""
                for rule_name, pattern in _FORBIDDEN_HTML_TAG_PATTERNS:
                    if rule_name in {"forbidden_script_tag", "forbidden_inline_event_handler"}:
                        continue
                    if pattern.search(sandbox_html):
                        violations.append(
                            ValidationViolation(
                                rule=rule_name,
                                target=f"{blk.block_id}.sandbox_iframe",
                                message=f"Unsafe construct in sandbox HTML ({rule_name}).",
                            )
                        )

        violations.extend(_validate_internal_anchors(page.blocks))

        for sec in page.sections:
            for loc_key, title_val in sec.title_i18n.items():
                violations.extend(
                    _check_text_for_internal_noise(
                        title_val, target=f"{sec.section_id}.title_i18n.{loc_key}"
                    )
                )

            expected_slots = list(sec.slot_ids)
            if sec.html_template_es is not None or sec.html_template_en is not None:
                sec_report = validate_hybrid_section_html(
                    site_id=spec.site_id,
                    section_id=sec.section_id,
                    html_es=sec.html_template_es,
                    html_en=sec.html_template_en,
                    expected_slot_ids=expected_slots,
                    valid_asset_ids=valid_asset_ids,
                    verified_external_urls=verified_ext_urls,
                )
                violations.extend(sec_report.violations)

            for comp in sec.components:
                if comp.sandbox_iframe and comp.sandbox_iframe.enabled:
                    sandbox_html = comp.sandbox_iframe.html_content or ""
                    for rule_name, pattern in _FORBIDDEN_HTML_TAG_PATTERNS:
                        if rule_name in {"forbidden_script_tag", "forbidden_inline_event_handler"}:
                            continue
                        if pattern.search(sandbox_html):
                            violations.append(
                                ValidationViolation(
                                    rule=rule_name,
                                    target=f"{sec.section_id}.{comp.component_id}.sandbox_iframe",
                                    message=f"Unsafe construct in sandbox HTML ({rule_name}).",
                                )
                            )
                if comp.latex_pdf_mode:
                    sample_tex = str(comp.props.get("sample_latex") or "").strip()
                    if sample_tex:
                        tex_report = validate_latex_document(sample_tex)
                        violations.extend(tex_report.violations)

    return ValidationReport(passed=not violations, violations=violations)


def validate_free_blocks_deterministic(
    *,
    site_id: str,
    blocks: list[PageBlockSpec] | list[dict[str, Any]],
    valid_asset_ids: set[str],
    verified_external_urls: set[str] | None = None,
) -> ValidationReport:
    """Validate generated FREE_HTML blocks for XSS, media proxy resolution, and zero internal noise."""
    violations: list[ValidationViolation] = []
    ext_urls = verified_external_urls or set()
    for blk in blocks:
        blk_dict = blk.model_dump(mode="python") if isinstance(blk, PageBlockSpec) else blk
        if str(blk_dict.get("kind", "")) != PageBlockKind.FREE_HTML.value:
            continue
        block_id = str(blk_dict.get("block_id") or "free-block")
        violations.extend(
            _validate_scoped_css_contrast(
                str(blk_dict.get("scoped_css") or ""), target=f"{block_id}.scoped_css"
            )
        )
        html_i18n = blk_dict.get("html_i18n") or {}
        if not isinstance(html_i18n, dict):
            continue
        for loc_key, html_body in html_i18n.items():
            if not isinstance(html_body, str) or not html_body.strip():
                continue
            target = f"{block_id}.html_i18n.{loc_key}"
            scan_body = strip_allowed_youtube_embeds(html_body)
            for rule_name, pattern in _FORBIDDEN_HTML_TAG_PATTERNS:
                if pattern.search(scan_body):
                    violations.append(
                        ValidationViolation(
                            rule=rule_name,
                            target=target,
                            message=f"Unsafe HTML construct detected ({rule_name}).",
                        )
                    )
            violations.extend(_check_text_for_internal_noise(html_body, target=target))
            inspector = _HybridHtmlInspector()
            inspector.feed(html_body)
            inspector.close()
            for src_url in inspector.media_srcs:
                if not _is_valid_media_src(
                    src_url,
                    site_id=site_id,
                    valid_asset_ids=valid_asset_ids,
                    verified_external_urls=ext_urls,
                ):
                    violations.append(
                        ValidationViolation(
                            rule="media_resolution",
                            target=target,
                            message=(
                                f"Unverified or raw private media src '{src_url}'. "
                                f"Use /api/sites/{site_id}/media/<asset_id>."
                            ),
                        )
                    )
    violations.extend(_validate_internal_anchors(blocks))
    return ValidationReport(passed=not violations, violations=violations)


def sanitize_public_copy(text: str) -> str:
    """Strip internal technical badge suffixes from public section/site copy."""
    cleaned = (text or "").strip()
    cleaned = re.sub(r"\s*\(\s*0\s+Tokens?\s*\)", "", cleaned, flags=re.IGNORECASE)
    cleaned = re.sub(r"\bzero_tokens_badge\b", "", cleaned, flags=re.IGNORECASE)
    return re.sub(r"\s{2,}", " ", cleaned).strip()
