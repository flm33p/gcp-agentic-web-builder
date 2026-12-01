"""Strict nh3 HTML allowlist sanitizer and scoped CSS sanitizer for LLM free-form blocks."""

from __future__ import annotations

import re

import nh3

_ALLOWED_TAGS: set[str] = {
    "a",
    "abbr",
    "article",
    "aside",
    "b",
    "blockquote",
    "br",
    "button",
    "caption",
    "circle",
    "clipPath",
    "clippath",
    "code",
    "col",
    "colgroup",
    "dd",
    "defs",
    "details",
    "div",
    "dl",
    "dt",
    "ellipse",
    "em",
    "figcaption",
    "figure",
    "footer",
    "g",
    "h1",
    "h2",
    "h3",
    "h4",
    "h5",
    "h6",
    "header",
    "hr",
    "i",
    "img",
    "li",
    "line",
    "linearGradient",
    "lineargradient",
    "main",
    "mark",
    "mask",
    "nav",
    "ol",
    "p",
    "path",
    "picture",
    "polygon",
    "polyline",
    "pre",
    "radialGradient",
    "radialgradient",
    "rect",
    "section",
    "small",
    "source",
    "span",
    "stop",
    "strong",
    "sub",
    "summary",
    "sup",
    "svg",
    "table",
    "tbody",
    "td",
    "text",
    "th",
    "thead",
    "time",
    "tr",
    "tspan",
    "u",
    "ul",
    "video",
}

_COMMON_ATTRS: set[str] = {"class", "id", "title", "role", "tabindex"}
_SVG_GEOMETRY_ATTRS: set[str] = {
    "viewbox",
    "viewBox",
    "xmlns",
    "fill",
    "fill-opacity",
    "stroke",
    "stroke-width",
    "stroke-linecap",
    "stroke-linejoin",
    "stroke-opacity",
    "stroke-dasharray",
    "opacity",
    "width",
    "height",
    "x",
    "y",
    "cx",
    "cy",
    "r",
    "rx",
    "ry",
    "x1",
    "y1",
    "x2",
    "y2",
    "d",
    "points",
    "transform",
    "offset",
    "stop-color",
    "stop-opacity",
    "gradientunits",
    "gradientUnits",
    "text-anchor",
    "font-size",
    "font-weight",
    "clip-path",
}

_ALLOWED_ATTRIBUTES: dict[str, set[str]] = {
    tag: set(_COMMON_ATTRS) for tag in _ALLOWED_TAGS
}
_ALLOWED_ATTRIBUTES["a"].update({"href", "target", "download"})
_ALLOWED_ATTRIBUTES["img"].update({"src", "alt", "loading", "width", "height"})
_ALLOWED_ATTRIBUTES["video"].update(
    {"src", "controls", "preload", "playsinline", "muted", "loop", "poster", "width", "height"}
)
_ALLOWED_ATTRIBUTES["source"].update({"src", "type", "media", "srcset"})
_ALLOWED_ATTRIBUTES["button"].update({"type", "disabled"})
_ALLOWED_ATTRIBUTES["time"].add("datetime")
_ALLOWED_ATTRIBUTES["details"].add("open")
for _svg_tag in (
    "svg",
    "g",
    "path",
    "circle",
    "rect",
    "line",
    "polyline",
    "polygon",
    "ellipse",
    "text",
    "tspan",
    "defs",
    "linearGradient",
    "lineargradient",
    "radialGradient",
    "radialgradient",
    "stop",
    "clipPath",
    "clippath",
    "mask",
):
    _ALLOWED_ATTRIBUTES[_svg_tag].update(_SVG_GEOMETRY_ATTRS)

_CLEAN_CONTENT_TAGS: set[str] = {
    "script",
    "style",
    "iframe",
    "object",
    "embed",
    "noscript",
    "template",
}

_URL_SCHEMES: set[str] = {"https", "http", "mailto", "tel"}

_UNSAFE_CSS_DIRECTIVES_RE = re.compile(
    r"@import\b[^;]*;|@charset\b[^;]*;|</?style\b[^>]*>",
    re.IGNORECASE,
)
_UNSAFE_CSS_EXPR_RE = re.compile(
    r"(?:expression\s*\(|behavior\s*:|-moz-binding\s*:|javascript\s*:|data\s*:)",
    re.IGNORECASE,
)
_CSS_URL_RE = re.compile(r"url\(\s*(['\"]?)([^)\"']+)\1\s*\)", re.IGNORECASE)
_CSS_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)


def sanitize_free_html(raw_html: str) -> str:
    """Sanitize LLM-generated free HTML blocks via nh3 strict allowlist."""
    if not raw_html or not raw_html.strip():
        return ""
    cleaned = nh3.clean(
        raw_html,
        tags=_ALLOWED_TAGS,
        clean_content_tags=_CLEAN_CONTENT_TAGS,
        attributes=_ALLOWED_ATTRIBUTES,
        strip_comments=True,
        link_rel="noopener noreferrer",
        generic_attribute_prefixes={"aria-", "data-awb-"},
        url_schemes=_URL_SCHEMES,
    )
    return cleaned.strip()


def _scope_selector_list(selector_text: str, scope_prefix: str) -> str:
    parts = [part.strip() for part in selector_text.split(",") if part.strip()]
    scoped: list[str] = []
    for part in parts:
        lower = part.lower()
        if lower in {":root", "html", "body", "*"}:
            scoped.append(scope_prefix)
        elif part.startswith(scope_prefix):
            scoped.append(part)
        else:
            scoped.append(f"{scope_prefix} {part}")
    return ", ".join(scoped)


def _strip_unsafe_urls_in_css(css_text: str) -> str:
    def _replace_url(match: re.Match[str]) -> str:
        target = match.group(2).strip()
        lowered = target.lower()
        if (
            lowered.startswith("https://")
            or target.startswith("/api/sites/")
            or target.startswith("/api/v1/sites/")
        ):
            return f'url("{target}")'
        return "none"

    return _CSS_URL_RE.sub(_replace_url, css_text)


def _scope_css_rules(css_body: str, scope_prefix: str) -> str:
    out: list[str] = []
    idx = 0
    length = len(css_body)
    while idx < length:
        brace_open = css_body.find("{", idx)
        if brace_open == -1:
            break
        prelude = css_body[idx:brace_open].strip()
        depth = 1
        cursor = brace_open + 1
        while cursor < length and depth > 0:
            ch = css_body[cursor]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
            cursor += 1
        if depth != 0:
            break
        block_inner = css_body[brace_open + 1 : cursor - 1].strip()
        idx = cursor
        if not prelude or not block_inner:
            continue
        prelude_lower = prelude.lower()
        if (
            prelude_lower.startswith("@media")
            or prelude_lower.startswith("@supports")
            or prelude_lower.startswith("@container")
        ):
            inner_scoped = _scope_css_rules(block_inner, scope_prefix)
            if inner_scoped:
                out.append(f"{prelude} {{\n{inner_scoped}\n}}")
        elif prelude_lower.startswith("@keyframes"):
            out.append(f"{prelude} {{\n{block_inner}\n}}")
        elif prelude.startswith("@"):
            continue
        else:
            scoped_sel = _scope_selector_list(prelude, scope_prefix)
            if scoped_sel:
                out.append(f"{scoped_sel} {{ {block_inner} }}")
    return "\n".join(out)


def sanitize_scoped_css(raw_css: str, block_id: str) -> str:
    """Sanitize CSS and scope every selector strictly inside `[data-awb-block='<safe_id>']`."""
    if not raw_css or not raw_css.strip():
        return ""
    safe_block_id = re.sub(r"[^a-zA-Z0-9_-]", "-", block_id).strip("-") or "block"
    scope_prefix = f'[data-awb-block="{safe_block_id}"]'

    cleaned = _CSS_COMMENT_RE.sub("", raw_css)
    cleaned = _UNSAFE_CSS_DIRECTIVES_RE.sub("", cleaned)
    cleaned = _UNSAFE_CSS_EXPR_RE.sub("", cleaned)
    cleaned = _strip_unsafe_urls_in_css(cleaned)
    return _scope_css_rules(cleaned, scope_prefix).strip()
