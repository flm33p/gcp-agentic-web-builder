"""Deterministic parser for delimited HTML/CSS layout blocks and surgical patch operations."""

from __future__ import annotations

import contextlib
import json
import re
from dataclasses import dataclass, field
from typing import Any

from app.schemas.common import PageBlockKind
from app.services.json_utils import extract_json_object

_CODE_FENCE_RE = re.compile(r"^\s*```(?:html|xml|markdown|json)?\s*|\s*```\s*$", re.IGNORECASE)
_META_RE = re.compile(r"<!--\s*AWB_META\s*(.*?)\s*-->", re.IGNORECASE | re.DOTALL)
_MARKER_RE = re.compile(
    r"<!--\s*(AWB_BLOCK|AWB_SLOT|AWB_SANDBOX|/AWB_BLOCK|/AWB_SANDBOX|/AWB_SLOT)\b(.*?)-->",
    re.IGNORECASE | re.DOTALL,
)
_PATCH_MARKER_RE = re.compile(
    r"<!--\s*(AWB_PATCH|/AWB_PATCH|AWB_REORDER)\b(.*?)-->",
    re.IGNORECASE | re.DOTALL,
)
_ATTR_RE = re.compile(r"""([a-zA-Z0-9_-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))""")
_STYLE_TAG_RE = re.compile(r"<style\b[^>]*>(.*?)</style>", re.IGNORECASE | re.DOTALL)


def _strip_outer_fences(raw_text: str) -> str:
    text = (raw_text or "").strip()
    if text.startswith("```"):
        lines = text.splitlines()
        if len(lines) >= 2 and lines[0].strip().startswith("```"):
            lines = lines[1:]
        if lines and lines[-1].strip() == "```":
            lines = lines[:-1]
        return "\n".join(lines).strip()
    return text


def _parse_attrs(attr_str: str) -> dict[str, str]:
    attrs: dict[str, str] = {}
    for match in _ATTR_RE.finditer(attr_str or ""):
        key = match.group(1).strip().lower()
        val = (
            match.group(2)
            if match.group(2) is not None
            else (match.group(3) if match.group(3) is not None else match.group(4))
        )
        attrs[key] = (val or "").strip()
    return attrs


def _split_style_and_html(inner: str) -> tuple[str, str]:
    css_parts: list[str] = []

    def _collect(match: re.Match[str]) -> str:
        css = (match.group(1) or "").strip()
        if css:
            css_parts.append(css)
        return ""

    html_only = _STYLE_TAG_RE.sub(_collect, inner or "").strip()
    # Strip stray markdown fences inside a block if any
    html_only = _CODE_FENCE_RE.sub("", html_only).strip()
    return html_only, "\n".join(css_parts).strip()


def _parse_meta_json(raw_text: str) -> dict[str, Any]:
    meta_match = _META_RE.search(raw_text)
    if not meta_match:
        return {}
    raw_meta = meta_match.group(1).strip()
    if not raw_meta:
        return {}
    try:
        parsed = json.loads(raw_meta)
        return parsed if isinstance(parsed, dict) else {}
    except json.JSONDecodeError:
        try:
            return extract_json_object(raw_meta)
        except ValueError:
            return {}


def _bool_attr(val: str | None, default: bool = True) -> bool:
    if val is None or val == "":
        return default
    return val.strip().lower() not in {"false", "0", "no"}


def parse_delimited_layout_response(
    raw_text: str,
    *,
    default_locale: str,
) -> dict[str, Any]:
    """Parse 1-shot delimited HTML/CSS/slot output into normalized layout payload.

    Falls back to JSON extraction if no AWB_BLOCK / AWB_SLOT / AWB_SANDBOX markers exist.
    """
    text = _strip_outer_fences(raw_text)
    meta = _parse_meta_json(text)

    blocks: list[dict[str, Any]] = []
    matches = list(_MARKER_RE.finditer(text))
    has_block_markers = any(
        m.group(1).upper() in {"AWB_BLOCK", "AWB_SLOT", "AWB_SANDBOX"} for m in matches
    )

    if not has_block_markers:
        # Backwards-compatible fallback when a provider/mock returns JSON.
        try:
            parsed_json = extract_json_object(text)
            if isinstance(parsed_json.get("blocks"), list):
                return parsed_json
        except ValueError:
            pass
        return {
            "i18n": meta.get("i18n") if isinstance(meta.get("i18n"), dict) else {},
            "section_titles": (
                meta.get("section_titles")
                if isinstance(meta.get("section_titles"), dict)
                else {}
            ),
            "site_description": str(meta.get("site_description") or "").strip(),
            "blocks": [],
        }

    idx = 0
    auto_counter = 0
    while idx < len(matches):
        m = matches[idx]
        tag = m.group(1).upper()
        attrs = _parse_attrs(m.group(2))

        if tag == "AWB_SLOT":
            section_id = attrs.get("section_id") or attrs.get("slot_section_id") or ""
            if section_id:
                auto_counter += 1
                blocks.append(
                    {
                        "block_id": attrs.get("id") or f"slot-{section_id}",
                        "kind": PageBlockKind.SPECIAL_SLOT.value,
                        "slot_section_id": section_id,
                    }
                )
            idx += 1
            continue

        if tag in {"AWB_BLOCK", "AWB_SANDBOX"}:
            close_tag = "/AWB_BLOCK" if tag == "AWB_BLOCK" else "/AWB_SANDBOX"
            start_pos = m.end()
            end_pos = len(text)
            next_idx = len(matches)
            for j in range(idx + 1, len(matches)):
                cand_tag = matches[j].group(1).upper()
                if cand_tag == close_tag:
                    end_pos = matches[j].start()
                    next_idx = j + 1
                    break
                if cand_tag in {"AWB_BLOCK", "AWB_SLOT", "AWB_SANDBOX"}:
                    # Unclosed block terminated by next block start
                    end_pos = matches[j].start()
                    next_idx = j
                    break

            inner = text[start_pos:end_pos].strip()
            auto_counter += 1
            block_id = attrs.get("id") or attrs.get("block_id") or f"blk-{auto_counter}"
            kind_raw = (attrs.get("kind") or "").lower()

            if tag == "AWB_SANDBOX" or kind_raw == PageBlockKind.SANDBOX_IFRAME.value:
                clean_sandbox = _CODE_FENCE_RE.sub("", inner).strip()
                if clean_sandbox:
                    title_val = attrs.get("title") or attrs.get(f"title_{default_locale}") or ""
                    entry: dict[str, Any] = {
                        "block_id": block_id,
                        "kind": PageBlockKind.SANDBOX_IFRAME.value,
                        "html_content": clean_sandbox,
                        "frameless": _bool_attr(attrs.get("frameless"), default=True),
                    }
                    if title_val:
                        entry[f"title_{default_locale}"] = title_val[:200]
                    if attrs.get("height_px"):
                        with contextlib.suppress(ValueError):
                            entry["height_px"] = int(attrs["height_px"])
                    blocks.append(entry)
            else:
                html_body, scoped_css = _split_style_and_html(inner)
                if html_body:
                    src_sec = attrs.get("source_section_id") or None
                    blocks.append(
                        {
                            "block_id": block_id,
                            "kind": PageBlockKind.FREE_HTML.value,
                            "source_section_id": src_sec,
                            "html_i18n": {default_locale: html_body},
                            "scoped_css": scoped_css,
                        }
                    )
            idx = next_idx
            continue

        idx += 1

    return {
        "i18n": meta.get("i18n") if isinstance(meta.get("i18n"), dict) else {},
        "section_titles": (
            meta.get("section_titles")
            if isinstance(meta.get("section_titles"), dict)
            else {}
        ),
        "site_description": str(meta.get("site_description") or "").strip(),
        "blocks": blocks,
    }


def format_blocks_as_delimited(
    blocks: list[Any],
    *,
    default_locale: str,
) -> str:
    """Serialize PageBlockSpec or dict blocks into compact delimited HTML/CSS markup."""
    parts: list[str] = []
    for raw in blocks:
        if hasattr(raw, "model_dump"):
            b = raw.model_dump(mode="python")
        elif isinstance(raw, dict):
            b = raw
        else:
            continue

        kind = str(b.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
        bid = str(b.get("block_id") or "blk").strip()

        if kind == PageBlockKind.SPECIAL_SLOT.value:
            sid = str(b.get("slot_section_id") or "").strip()
            if sid:
                parts.append(f'<!-- AWB_SLOT id="{bid}" section_id="{sid}" -->')
            continue

        if kind == PageBlockKind.SANDBOX_IFRAME.value:
            sb = b.get("sandbox_iframe") if isinstance(b.get("sandbox_iframe"), dict) else {}
            html_content = str(sb.get("html_content") or b.get("html_content") or "").strip()
            frameless = sb.get("frameless", b.get("frameless", True))
            title_val = str(
                sb.get(f"title_{default_locale}")
                or b.get(f"title_{default_locale}")
                or sb.get("title_es")
                or sb.get("title_en")
                or ""
            ).strip()
            title_attr = f' title="{title_val}"' if title_val else ""
            parts.append(
                f'<!-- AWB_SANDBOX id="{bid}" frameless="{str(bool(frameless)).lower()}"{title_attr} -->\n'
                f"{html_content}\n"
                "<!-- /AWB_SANDBOX -->"
            )
            continue

        hi18n = b.get("html_i18n") if isinstance(b.get("html_i18n"), dict) else {}
        html_body = str(
            hi18n.get(default_locale)
            or b.get("html")
            or next((v for v in hi18n.values() if str(v or "").strip()), "")
        ).strip()
        scoped_css = str(b.get("scoped_css") or "").strip()
        src_sec = str(b.get("source_section_id") or "").strip()
        src_attr = f' source_section_id="{src_sec}"' if src_sec else ""
        style_block = f"<style>\n{scoped_css}\n</style>\n" if scoped_css else ""
        parts.append(
            f'<!-- AWB_BLOCK id="{bid}" kind="free_html"{src_attr} -->\n'
            f"{style_block}{html_body}\n"
            "<!-- /AWB_BLOCK -->"
        )
    return "\n\n".join(parts)


@dataclass
class PatchOperation:
    """Single surgical block mutation returned by iterate_site_patch."""

    op: str  # "update" | "insert" | "delete"
    block_id: str
    kind: str = PageBlockKind.FREE_HTML.value
    after: str | None = None
    html: str = ""
    scoped_css: str = ""
    title: str = ""
    frameless: bool = True
    source_section_id: str | None = None


@dataclass
class ParsedPatchResult:
    """Parsed surgical iteration operations plus optional reorder & metadata updates."""

    operations: list[PatchOperation] = field(default_factory=list)
    reorder_ids: list[str] | None = None
    meta: dict[str, Any] = field(default_factory=dict)


def parse_delimited_patch_response(raw_text: str) -> ParsedPatchResult:
    """Parse surgical <!-- AWB_PATCH ... --> output (with JSON fallback)."""
    text = _strip_outer_fences(raw_text)
    meta = _parse_meta_json(text)
    matches = list(_PATCH_MARKER_RE.finditer(text))
    has_patch_markers = any(
        m.group(1).upper() in {"AWB_PATCH", "AWB_REORDER"} for m in matches
    )

    if not has_patch_markers:
        try:
            parsed = extract_json_object(text)
            ops: list[PatchOperation] = []
            raw_ops = parsed.get("operations") if isinstance(parsed.get("operations"), list) else []
            for item in raw_ops:
                if not isinstance(item, dict):
                    continue
                op = str(item.get("op") or "update").strip().lower()
                bid = str(item.get("id") or item.get("block_id") or "").strip()
                if not bid or op not in {"update", "insert", "delete"}:
                    continue
                ops.append(
                    PatchOperation(
                        op=op,
                        block_id=bid,
                        kind=str(item.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower(),
                        after=(str(item.get("after")).strip() if item.get("after") else None),
                        html=str(item.get("html") or item.get("html_content") or "").strip(),
                        scoped_css=str(item.get("scoped_css") or "").strip(),
                        title=str(item.get("title") or "").strip(),
                        frameless=bool(item.get("frameless", True)),
                        source_section_id=(
                            str(item.get("source_section_id")).strip()
                            if item.get("source_section_id")
                            else None
                        ),
                    )
                )
            reorder = (
                [str(x).strip() for x in parsed["reorder_ids"] if str(x).strip()]
                if isinstance(parsed.get("reorder_ids"), list)
                else None
            )
            meta_json = parsed.get("meta") if isinstance(parsed.get("meta"), dict) else meta
            return ParsedPatchResult(operations=ops, reorder_ids=reorder, meta=meta_json)
        except ValueError:
            return ParsedPatchResult(meta=meta)

    operations: list[PatchOperation] = []
    reorder_ids: list[str] | None = None
    idx = 0
    while idx < len(matches):
        m = matches[idx]
        tag = m.group(1).upper()
        attrs = _parse_attrs(m.group(2))

        if tag == "AWB_REORDER":
            ids_raw = attrs.get("ids") or ""
            parsed_ids = [s.strip() for s in ids_raw.split(",") if s.strip()]
            if parsed_ids:
                reorder_ids = parsed_ids
            idx += 1
            continue

        if tag == "AWB_PATCH":
            op = (attrs.get("op") or "update").strip().lower()
            bid = (attrs.get("id") or attrs.get("block_id") or "").strip()
            if op == "delete":
                if bid:
                    operations.append(PatchOperation(op="delete", block_id=bid))
                idx += 1
                continue

            start_pos = m.end()
            end_pos = len(text)
            next_idx = len(matches)
            for j in range(idx + 1, len(matches)):
                cand_tag = matches[j].group(1).upper()
                if cand_tag == "/AWB_PATCH":
                    end_pos = matches[j].start()
                    next_idx = j + 1
                    break
                if cand_tag in {"AWB_PATCH", "AWB_REORDER"}:
                    end_pos = matches[j].start()
                    next_idx = j
                    break

            inner = text[start_pos:end_pos].strip()
            kind = (attrs.get("kind") or PageBlockKind.FREE_HTML.value).strip().lower()
            if bid and op in {"update", "insert"}:
                if kind == PageBlockKind.SANDBOX_IFRAME.value:
                    clean_sb = _CODE_FENCE_RE.sub("", inner).strip()
                    if clean_sb:
                        operations.append(
                            PatchOperation(
                                op=op,
                                block_id=bid,
                                kind=PageBlockKind.SANDBOX_IFRAME.value,
                                after=attrs.get("after") or None,
                                html=clean_sb,
                                title=attrs.get("title") or "",
                                frameless=_bool_attr(attrs.get("frameless"), default=True),
                            )
                        )
                else:
                    html_body, scoped_css = _split_style_and_html(inner)
                    if html_body:
                        operations.append(
                            PatchOperation(
                                op=op,
                                block_id=bid,
                                kind=PageBlockKind.FREE_HTML.value,
                                after=attrs.get("after") or None,
                                html=html_body,
                                scoped_css=scoped_css,
                                source_section_id=attrs.get("source_section_id") or None,
                            )
                        )
            idx = next_idx
            continue

        idx += 1

    return ParsedPatchResult(operations=operations, reorder_ids=reorder_ids, meta=meta)
