"""Serverless RAG ingestion connectors (GitHub API, PDF/TXT/MD, markdown.new) with ETag + SHA-256 delta detection."""

from __future__ import annotations

import asyncio
import base64
import binascii
import hashlib
import html
import importlib
import ipaddress
import logging
import re
import zlib
from email.utils import parsedate_to_datetime
from pathlib import Path
from typing import TYPE_CHECKING, Any
from urllib.parse import urljoin, urlparse

import httpx
from pydantic import Field

from app.core.config import Settings
from app.core.retry import execute_with_retry
from app.schemas.blueprint import ContextSource
from app.schemas.common import SecretProviderKey, SourceType, StrictBaseModel

if TYPE_CHECKING:
    from app.services.media_service import MediaService
    from app.services.secret_vault_service import SecretVaultService

logger = logging.getLogger(__name__)

_SCRIPT_STYLE_RE = re.compile(
    r"<(script|style|noscript)\b[^>]*>.*?</\1>",
    re.IGNORECASE | re.DOTALL,
)
_HTML_COMMENT_RE = re.compile(r"<!--.*?-->", re.DOTALL)
_HTML_LINK_RE = re.compile(
    r"""<a\b[^>]*href=["']([^"']+)["'][^>]*>(.*?)</a>""",
    re.IGNORECASE | re.DOTALL,
)
_HTML_TIME_RE = re.compile(
    r"""<time\b[^>]*datetime=["']([^"']+)["'][^>]*>(.*?)</time>""",
    re.IGNORECASE | re.DOTALL,
)
_HTML_HEADING_RE = re.compile(r"<h([1-6])\b[^>]*>(.*?)</h\1>", re.IGNORECASE | re.DOTALL)
_HTML_LI_RE = re.compile(r"<li\b[^>]*>(.*?)</li>", re.IGNORECASE | re.DOTALL)
_HTML_BLOCK_BREAK_RE = re.compile(
    r"</?(?:p|div|section|article|header|footer|br|hr|tr|blockquote|pre)\b[^>]*>",
    re.IGNORECASE,
)
_HTML_TAG_RE = re.compile(r"<[^>]+>")

_DYNAMIC_NOISE_LINE_RES = [
    re.compile(
        r"^(?:generated(?:\s+at|\s+on)?|last\s+updated|updated(?:\s+on|\s+at)?|"
        r"fetched\s+at|scraped\s+at|build\s+time|request\s+id|session\s+id|"
        r"pageviews?|views?|visitors?)\s*[:\-].*$",
        re.IGNORECASE,
    ),
    re.compile(
        r"^(?:advertisement|sponsored(?:\s+content)?|cookie\s+(?:policy|settings|consent)|"
        r"accept\s+(?:all\s+)?cookies|manage\s+preferences)\b.*$",
        re.IGNORECASE,
    ),
]

_CV_SECTION_HEADING_RE = re.compile(
    r"^(summary|profile|about|experience|work\s+experience|experiencia|"
    r"education|educaci[oó]n|skills|habilidades|projects|proyectos|"
    r"certifications|certificaciones|languages|idiomas)\s*:?$",
    re.IGNORECASE,
)

_MARKDOWN_HEADING_RE = re.compile(r"^(#{1,3})\s+(.+?)\s*$")
_MARKDOWN_LINK_RE = re.compile(r"\[([^\]]+)\]\((https?://[^)\s]+)\)")
_PDF_STREAM_RE = re.compile(rb"stream\r?\n(.*?)\r?\n?endstream", re.DOTALL)
_PDF_TEXT_BLOCK_RE = re.compile(r"BT\b(.*?)\bET", re.DOTALL)
_PDF_STRING_OR_ARRAY_RE = re.compile(
    r"(\[(?:[^\[\]]|\((?:\\.|[^\\()])*\)|<[0-9A-Fa-f\s]*>)*\]\s*TJ|"
    r"\((?:\\.|[^\\()])*\)\s*(?:Tj|'|\"|)|"
    r"<[0-9A-Fa-f\s]+>\s*Tj|"
    r"-?\d+(?:\.\d+)?\s+-?\d+(?:\.\d+)?\s+T[dD]|"
    r"T\*)"
)
_PDF_TOKEN_RE = re.compile(
    r"\((?:\\.|[^\\()])*\)|<[0-9A-Fa-f\s]+>|-?\d+(?:\.\d+)?"
)


class IngestionChunk(StrictBaseModel):
    """Normalized Markdown chunk with deterministic SHA-256 fingerprint."""

    chunk_id: str
    source_id: str
    section_title: str = "Overview"
    text: str
    content_sha256: str
    metadata: dict[str, Any] = Field(default_factory=dict)


class ExtractedSourceResult(StrictBaseModel):
    """Result produced by an ingestion connector before RAG/collection persistence."""

    source_id: str
    source_type: SourceType
    not_modified: bool = False
    from_live_source: bool = False
    etag: str | None = None
    last_modified: str | None = None
    content_sha256: str = ""
    cleaned_markdown: str = ""
    chunks: list[IngestionChunk] = Field(default_factory=list)
    structured_items: list[dict[str, Any]] = Field(default_factory=list)
    metadata: dict[str, str] = Field(default_factory=dict)
    extractor_used: str = ""
    http_status: int | None = None
    fetch_error: str | None = None


def compute_sha256(text: str) -> str:
    """Compute hex SHA-256 digest of UTF-8 text."""
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _html_to_markdown(raw_html: str) -> str:
    """Convert raw HTML fragments to readable Markdown without heavy DOM dependencies."""
    cleaned = _SCRIPT_STYLE_RE.sub("", raw_html)
    cleaned = _HTML_COMMENT_RE.sub("", cleaned)

    def _replace_heading(match: re.Match[str]) -> str:
        level = min(3, int(match.group(1)))
        inner = _HTML_TAG_RE.sub("", match.group(2)).strip()
        return f"\n{'#' * level} {inner}\n" if inner else "\n"

    def _replace_link(match: re.Match[str]) -> str:
        href = match.group(1).strip()
        label = _HTML_TAG_RE.sub("", match.group(2)).strip()
        return f"[{label}]({href})" if label else href

    def _replace_time(match: re.Match[str]) -> str:
        dt_attr = match.group(1).strip()
        label = _HTML_TAG_RE.sub("", match.group(2)).strip()
        if not dt_attr:
            return label
        iso_date = dt_attr[:10] if re.match(r"^\d{4}-\d{2}-\d{2}", dt_attr) else dt_attr
        if not label or iso_date in label:
            return f" {iso_date} "
        return f" {label} ({iso_date}) "

    def _replace_li(match: re.Match[str]) -> str:
        inner = _HTML_TAG_RE.sub("", match.group(1)).strip()
        return f"\n- {inner}" if inner else ""

    cleaned = _HTML_TIME_RE.sub(_replace_time, cleaned)
    cleaned = _HTML_HEADING_RE.sub(_replace_heading, cleaned)
    cleaned = _HTML_LINK_RE.sub(_replace_link, cleaned)
    cleaned = _HTML_LI_RE.sub(_replace_li, cleaned)
    cleaned = _HTML_BLOCK_BREAK_RE.sub("\n", cleaned)
    cleaned = _HTML_TAG_RE.sub("", cleaned)
    return html.unescape(cleaned)


def clean_dynamic_noise(raw_text: str) -> str:
    """Strip HTML boilerplate, volatile timestamps, ad lines, and normalize whitespace."""
    if not raw_text:
        return ""

    working = raw_text.replace("\r\n", "\n").replace("\r", "\n")
    if re.search(r"<(?:html|body|main|article|div|p|h[1-6]|script|style)\b", working, re.IGNORECASE):
        working = _html_to_markdown(working)
    else:
        working = _HTML_COMMENT_RE.sub("", working)

    kept_lines: list[str] = []
    for line in working.split("\n"):
        stripped = line.strip()
        if not stripped:
            kept_lines.append("")
            continue
        if any(pattern.match(stripped) for pattern in _DYNAMIC_NOISE_LINE_RES):
            continue
        normalized_line = re.sub(r"[ \t]+", " ", stripped)
        kept_lines.append(normalized_line)

    collapsed = "\n".join(kept_lines)
    collapsed = re.sub(r"\n{3,}", "\n\n", collapsed)
    return collapsed.strip()


def _split_long_section(text: str, max_chars: int) -> list[str]:
    """Split a long section along paragraph or character boundaries."""
    if len(text) <= max_chars:
        return [text]

    parts: list[str] = []
    current = ""
    for paragraph in text.split("\n\n"):
        candidate = f"{current}\n\n{paragraph}".strip() if current else paragraph
        if len(candidate) <= max_chars:
            current = candidate
            continue
        if current:
            parts.append(current)
            current = ""
        if len(paragraph) <= max_chars:
            current = paragraph
        else:
            for idx in range(0, len(paragraph), max_chars):
                piece = paragraph[idx : idx + max_chars].strip()
                if piece:
                    parts.append(piece)
    if current:
        parts.append(current)
    return parts


def chunk_markdown_by_sections(
    source_id: str,
    markdown_text: str,
    *,
    max_chars: int = 1200,
) -> list[IngestionChunk]:
    """Split cleaned Markdown into section-aligned chunks with per-chunk SHA-256 hashes."""
    cleaned = markdown_text.strip()
    if not cleaned:
        return []

    sections: list[tuple[str, str]] = []
    current_title = "Overview"
    buffer: list[str] = []

    for line in cleaned.split("\n"):
        heading_match = _MARKDOWN_HEADING_RE.match(line)
        if heading_match:
            if buffer:
                body = "\n".join(buffer).strip()
                if body:
                    sections.append((current_title, body))
                buffer = []
            current_title = heading_match.group(2).strip()
            buffer.append(line)
        else:
            buffer.append(line)

    if buffer:
        body = "\n".join(buffer).strip()
        if body:
            sections.append((current_title, body))

    raw_chunks: list[tuple[str, str]] = []
    for title, body in sections:
        for piece in _split_long_section(body, max_chars):
            raw_chunks.append((title, piece))

    chunks: list[IngestionChunk] = []
    for index, (title, piece) in enumerate(raw_chunks):
        # Preserve src-{source_id} for the primary chunk for full Phase 1B compatibility.
        chunk_id = f"src-{source_id}" if index == 0 else f"src-{source_id}-sec-{index}"
        chunks.append(
            IngestionChunk(
                chunk_id=chunk_id,
                source_id=source_id,
                section_title=title,
                text=piece,
                content_sha256=compute_sha256(piece),
                metadata={"chunk_index": index, "section_title": title},
            )
        )
    return chunks


def _fallback_source_text(source: ContextSource) -> str:
    meta_str = ", ".join(f"{k}={v}" for k, v in sorted(source.metadata.items()))
    title_part = f" ({source.title})" if source.title else ""
    meta_part = f" | metadata: {meta_str}" if meta_str else ""
    return (
        f"[{source.source_type.value}] {source.source_id}{title_part}: "
        f"{source.uri_or_ref}{meta_part}"
    )


def _decode_pdf_literal(token: str) -> str:
    """Decode a PDF literal string `(...)` or hex string `<...>`."""
    if token.startswith("<") and token.endswith(">"):
        hex_data = re.sub(r"\s+", "", token[1:-1])
        if len(hex_data) % 2 == 1:
            hex_data += "0"
        try:
            raw = bytes.fromhex(hex_data)
        except ValueError:
            return ""
        if raw.startswith(b"\xfe\xff"):
            return raw[2:].decode("utf-16-be", errors="ignore")
        return raw.decode("latin-1", errors="ignore")

    if not (token.startswith("(") and token.endswith(")")):
        return ""

    inner = token[1:-1]
    out: list[str] = []
    idx = 0
    length = len(inner)
    while idx < length:
        ch = inner[idx]
        if ch != "\\":
            out.append(ch)
            idx += 1
            continue
        idx += 1
        if idx >= length:
            break
        esc = inner[idx]
        escape_map = {"n": "\n", "r": "\r", "t": "\t", "b": "\b", "f": "\f"}
        if esc in escape_map:
            out.append(escape_map[esc])
            idx += 1
        elif esc in {"(", ")", "\\"}:
            out.append(esc)
            idx += 1
        elif esc in {"\n", "\r"}:
            idx += 1
        elif "0" <= esc <= "7":
            oct_digits = esc
            idx += 1
            for _ in range(2):
                if idx < length and "0" <= inner[idx] <= "7":
                    oct_digits += inner[idx]
                    idx += 1
                else:
                    break
            out.append(chr(int(oct_digits, 8)))
        else:
            out.append(esc)
            idx += 1
    return "".join(out)


def _extract_pdf_text_pure_python(pdf_bytes: bytes) -> str:
    """Extract readable text from PDF streams (including /FlateDecode) using stdlib zlib."""
    extracted_parts: list[str] = []

    streams = _PDF_STREAM_RE.findall(pdf_bytes)
    candidate_buffers: list[bytes] = list(streams) if streams else [pdf_bytes]

    for stream in candidate_buffers:
        decoded_bytes = stream
        for wbits in (zlib.MAX_WBITS, -zlib.MAX_WBITS):
            try:
                decoded_bytes = zlib.decompress(stream, wbits)
                break
            except zlib.error:
                continue

        decoded_text = decoded_bytes.decode("latin-1", errors="ignore")
        blocks = _PDF_TEXT_BLOCK_RE.findall(decoded_text)
        targets = blocks if blocks else [decoded_text]
        for block in targets:
            line_parts: list[str] = []
            for op_match in _PDF_STRING_OR_ARRAY_RE.finditer(block):
                op = op_match.group(0).strip()
                if op in {"T*"} or op.endswith(("Td", "TD")):
                    if line_parts:
                        extracted_parts.append("".join(line_parts))
                        line_parts = []
                    continue
                if op.startswith("["):
                    for tok in _PDF_TOKEN_RE.findall(op):
                        if tok.startswith(("(", "<")):
                            line_parts.append(_decode_pdf_literal(tok))
                        else:
                            try:
                                if float(tok) < -120:
                                    line_parts.append(" ")
                            except ValueError:
                                continue
                else:
                    for tok in _PDF_TOKEN_RE.findall(op):
                        if tok.startswith(("(", "<")):
                            line_parts.append(_decode_pdf_literal(tok))
                    if op.endswith(("'", '"')):
                        extracted_parts.append("".join(line_parts))
                        line_parts = []
            if line_parts:
                extracted_parts.append("".join(line_parts))

    joined = "\n".join(part.strip() for part in extracted_parts if part.strip())
    if joined:
        return joined

    # Ultimate fallback for uncompressed text PDFs without standard BT/ET markers
    fallback_strings = [
        _decode_pdf_literal(tok)
        for tok in re.findall(r"\((?:\\.|[^\\()]){3,}\)", pdf_bytes.decode("latin-1", errors="ignore"))
    ]
    return "\n".join(s for s in fallback_strings if s.strip())


def extract_text_from_pdf_bytes(pdf_bytes: bytes) -> str:
    """Extract text from PDF binary bytes, using pypdf if present or pure-Python Flate parser."""
    try:
        pypdf_mod = importlib.import_module("pypdf")
        from io import BytesIO

        reader = pypdf_mod.PdfReader(BytesIO(pdf_bytes))
        pages = [page.extract_text() or "" for page in reader.pages]
        text = "\n\n".join(p.strip() for p in pages if p.strip())
        if text:
            return text
    except Exception as exc:
        logger.debug("Optional pypdf unavailable or skipped (%s); using pure-Python parser.", exc)
    return _extract_pdf_text_pure_python(pdf_bytes)


def _promote_cv_headings(text: str) -> str:
    """Promote common CV/LinkedIn section headers to Markdown H2 headings."""
    out: list[str] = []
    for line in text.split("\n"):
        stripped = line.strip()
        if stripped and not stripped.startswith("#") and _CV_SECTION_HEADING_RE.match(stripped):
            out.append(f"## {stripped.rstrip(':')}")
        else:
            out.append(line)
    return "\n".join(out)


class GitHubRepoExtractor:
    """Official GitHub REST API v3 connector with ETag conditional fetching."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
        vault_service: SecretVaultService | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._vault_service = vault_service

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    @staticmethod
    def parse_owner_repo(uri_or_ref: str) -> tuple[str, str] | None:
        """Parse `owner/repo` from a GitHub URL or shorthand reference."""
        raw = uri_or_ref.strip()
        if not raw:
            return None
        if raw.startswith(("http://", "https://")):
            parsed = urlparse(raw)
            if "github.com" not in parsed.netloc.lower():
                return None
            parts = [p for p in parsed.path.strip("/").split("/") if p]
        else:
            parts = [p for p in raw.strip("/").split("/") if p]

        if len(parts) < 2:
            return None
        owner = parts[0]
        repo = parts[1].removesuffix(".git")
        if not owner or not repo:
            return None
        return owner, repo

    async def _resolve_github_token(self) -> str | None:
        if self._vault_service is not None:
            if not self._vault_service.has_fresh_hydration():
                await self._vault_service.ensure_hydrated()
            return self._vault_service.get_secret_value(SecretProviderKey.GITHUB_TOKEN)
        return self._settings.github_token

    def _headers(
        self,
        etag: str | None = None,
        *,
        github_token: str | None = None,
    ) -> dict[str, str]:
        headers = {
            "Accept": "application/vnd.github+json",
            "User-Agent": "gcp-agentic-web-builder/0.1",
            "X-GitHub-Api-Version": "2022-11-28",
        }
        effective_token = github_token if github_token is not None else self._settings.github_token
        if effective_token:
            headers["Authorization"] = f"Bearer {effective_token}"
        if etag:
            headers["If-None-Match"] = etag
        return headers

    async def _get(
        self,
        client: httpx.AsyncClient,
        url: str,
        headers: dict[str, str],
    ) -> httpx.Response:
        return await execute_with_retry(lambda: client.get(url, headers=headers))

    async def extract(
        self,
        source: ContextSource,
        *,
        stored_etag: str | None = None,
        force: bool = False,
    ) -> ExtractedSourceResult:
        """Fetch GitHub repo metadata, README, file tree, and releases using ETag caching."""
        parsed = self.parse_owner_repo(source.uri_or_ref)
        if parsed is None:
            return self._offline_fallback(source)

        owner, repo = parsed
        api_base = self._settings.github_api_base_url.rstrip("/")
        repo_url = f"{api_base}/repos/{owner}/{repo}"
        effective_etag = None if force else (stored_etag or source.etag)
        github_token = await self._resolve_github_token()

        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                return await self._extract_with_client(
                    active_client,
                    source,
                    api_base,
                    owner,
                    repo,
                    repo_url,
                    effective_etag,
                    github_token=github_token,
                )
            async with httpx.AsyncClient(
                timeout=self._settings.request_timeout_seconds
            ) as client:
                return await self._extract_with_client(
                    client,
                    source,
                    api_base,
                    owner,
                    repo,
                    repo_url,
                    effective_etag,
                    github_token=github_token,
                )
        except (httpx.HTTPError, httpx.InvalidURL) as exc:
            logger.warning("GitHub API extraction failed for '%s/%s': %s", owner, repo, exc)
            return self._offline_fallback(source)

    async def _extract_with_client(
        self,
        client: httpx.AsyncClient,
        source: ContextSource,
        api_base: str,
        owner: str,
        repo: str,
        repo_url: str,
        effective_etag: str | None,
        *,
        github_token: str | None = None,
    ) -> ExtractedSourceResult:
        repo_resp = await self._get(
            client,
            repo_url,
            self._headers(effective_etag, github_token=github_token),
        )
        if repo_resp.status_code == 304:
            return ExtractedSourceResult(
                source_id=source.source_id,
                source_type=source.source_type,
                not_modified=True,
                from_live_source=True,
                etag=repo_resp.headers.get("ETag") or effective_etag,
                last_modified=repo_resp.headers.get("Last-Modified"),
                content_sha256=source.content_sha256 or "",
                metadata=dict(source.metadata),
            )
        if repo_resp.status_code >= 400:
            logger.warning(
                "GitHub repo endpoint %s returned %s", repo_url, repo_resp.status_code
            )
            return self._offline_fallback(source)

        repo_data = repo_resp.json()
        etag = repo_resp.headers.get("ETag") or effective_etag or source.etag
        last_modified = repo_resp.headers.get("Last-Modified")
        default_branch = str(repo_data.get("default_branch") or "main")
        full_name = str(repo_data.get("full_name") or f"{owner}/{repo}")
        description = str(repo_data.get("description") or "")
        stars = int(repo_data.get("stargazers_count") or 0)
        language = str(repo_data.get("language") or "")
        topics = [str(t) for t in (repo_data.get("topics") or []) if t]
        html_url = str(repo_data.get("html_url") or f"https://github.com/{owner}/{repo}")

        # Fetch README
        readme_text = ""
        readme_resp = await self._get(
            client,
            f"{api_base}/repos/{owner}/{repo}/readme",
            self._headers(github_token=github_token),
        )
        if readme_resp.status_code == 200:
            readme_payload = readme_resp.json()
            raw_content = str(readme_payload.get("content") or "")
            if readme_payload.get("encoding") == "base64" and raw_content:
                try:
                    readme_text = base64.b64decode(raw_content.encode("utf-8")).decode(
                        "utf-8", errors="replace"
                    )
                except (ValueError, binascii.Error):
                    readme_text = ""
            else:
                readme_text = raw_content

        # Fetch repository file tree
        tree_paths: list[str] = []
        tree_resp = await self._get(
            client,
            f"{api_base}/repos/{owner}/{repo}/git/trees/{default_branch}?recursive=1",
            self._headers(github_token=github_token),
        )
        if tree_resp.status_code == 200:
            tree_items = tree_resp.json().get("tree", [])
            tree_paths = [
                str(entry.get("path"))
                for entry in tree_items[:40]
                if isinstance(entry, dict) and entry.get("path")
            ]

        # Fetch recent releases
        releases: list[dict[str, str]] = []
        rel_resp = await self._get(
            client,
            f"{api_base}/repos/{owner}/{repo}/releases?per_page=5",
            self._headers(github_token=github_token),
        )
        if rel_resp.status_code == 200 and isinstance(rel_resp.json(), list):
            for rel in rel_resp.json()[:5]:
                if isinstance(rel, dict):
                    releases.append(
                        {
                            "tag": str(rel.get("tag_name") or ""),
                            "name": str(rel.get("name") or rel.get("tag_name") or ""),
                            "published_at": str(rel.get("published_at") or ""),
                            "body": str(rel.get("body") or "")[:400],
                        }
                    )

        md_sections = [
            f"# {full_name}",
            description or (source.title or ""),
            (
                f"- Repository: {html_url}\n"
                f"- Language: {language or 'Multi-language'}\n"
                f"- Stars: {stars}\n"
                f"- Default Branch: {default_branch}\n"
                f"- Topics: {', '.join(topics) if topics else 'none'}"
            ),
        ]
        if tree_paths:
            tree_lines = "\n".join(f"- `{p}`" for p in tree_paths)
            md_sections.append(f"## File Structure\n{tree_lines}")
        if releases:
            rel_lines = "\n".join(
                f"- **{r['tag']}** ({r['published_at']}): {r['name']} — {r['body']}".strip()
                for r in releases
            )
            md_sections.append(f"## Releases\n{rel_lines}")
        if readme_text:
            md_sections.append(f"## README\n{readme_text}")

        cleaned = clean_dynamic_noise("\n\n".join(s for s in md_sections if s.strip()))
        chunks = chunk_markdown_by_sections(source.source_id, cleaned)
        content_sha = compute_sha256(cleaned)

        tags = list(dict.fromkeys([t.lower() for t in ([language] + topics) if t]))
        structured_item = {
            "id": f"proj-{source.source_id}",
            "source_id": source.source_id,
            "title": str(repo_data.get("name") or source.title or repo),
            "summary": description or f"GitHub repository {full_name}",
            "tags": tags or ["github"],
            "url": html_url,
            "stars": stars,
            "latest_release": releases[0]["tag"] if releases else None,
            "content_sha256": content_sha,
        }

        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=True,
            etag=etag,
            last_modified=last_modified,
            content_sha256=content_sha,
            cleaned_markdown=cleaned,
            chunks=chunks,
            structured_items=[structured_item],
            metadata={
                **source.metadata,
                "github_full_name": full_name,
                "stars": str(stars),
                "language": language,
            },
        )

    @staticmethod
    def _offline_fallback(
        source: ContextSource,
        *,
        fetch_error: str | None = None,
        http_status: int | None = None,
    ) -> ExtractedSourceResult:
        text = _fallback_source_text(source)
        sha = source.content_sha256 or compute_sha256(text)
        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=False,
            etag=source.etag,
            content_sha256=sha,
            cleaned_markdown=text,
            chunks=[
                IngestionChunk(
                    chunk_id=f"src-{source.source_id}",
                    source_id=source.source_id,
                    section_title=source.title or "Overview",
                    text=text,
                    content_sha256=sha,
                )
            ],
            metadata=dict(source.metadata),
            extractor_used="offline_fallback",
            http_status=http_status,
            fetch_error=fetch_error,
        )


class DocumentParser:
    """Parser for PDF documents (CV/LinkedIn), Markdown, and plain text sources."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
        media_service: MediaService | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self.media_service = media_service

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    def set_media_service(self, media_service: MediaService | None) -> None:
        """Attach or detach MediaService for authenticated GCS downloads."""
        self.media_service = media_service

    async def extract(
        self,
        source: ContextSource,
        *,
        stored_etag: str | None = None,
        force: bool = False,
    ) -> ExtractedSourceResult:
        """Parse PDF bytes/base64/files or TXT/MD content into clean SHA-256 chunks."""
        raw_markdown = ""
        etag = source.etag
        last_modified: str | None = None
        from_live = False

        b64_payload = (
            source.metadata.get("pdf_base64")
            or source.metadata.get("content_base64")
            or ""
        )
        inline_content = source.metadata.get("content") or ""
        uri = source.uri_or_ref.strip()
        mime_hint = (source.metadata.get("mime_type") or "").lower()
        name_hint = (
            source.metadata.get("filename") or source.title or ""
        ).lower()
        is_explicit_text_format = (
            any(tok in mime_hint for tok in ("text/", "json", "csv", "markdown"))
            or name_hint.endswith((".csv", ".json", ".txt", ".md", ".markdown"))
        )
        parsed_as_pdf = False
        need_http_fallback = False
        gcs_ref = str(source.metadata.get("gcs_object_path") or "").strip() or (
            uri if uri.startswith("gs://") else ""
        )
        http_etag = None if force else (stored_etag or source.etag)

        if b64_payload:
            raw_bytes = self._decode_base64(b64_payload)
            if (
                raw_bytes.startswith(b"%PDF")
                or "pdf" in mime_hint
                or name_hint.endswith(".pdf")
                or (
                    source.source_type == SourceType.PDF_DOCUMENT
                    and not is_explicit_text_format
                )
            ):
                raw_markdown = extract_text_from_pdf_bytes(raw_bytes)
                parsed_as_pdf = True
            else:
                raw_markdown = raw_bytes.decode("utf-8", errors="replace")
            from_live = True
        elif uri.startswith("data:") and ";base64," in uri:
            header_part, b64_part = uri.split(";base64,", 1)
            raw_bytes = self._decode_base64(b64_part)
            if "application/pdf" in header_part.lower() or raw_bytes.startswith(b"%PDF"):
                raw_markdown = extract_text_from_pdf_bytes(raw_bytes)
                parsed_as_pdf = True
            else:
                raw_markdown = raw_bytes.decode("utf-8", errors="replace")
            from_live = True
        elif uri.startswith("base64:"):
            raw_bytes = self._decode_base64(uri[len("base64:") :])
            if (
                raw_bytes.startswith(b"%PDF")
                or "pdf" in mime_hint
                or name_hint.endswith(".pdf")
                or (
                    source.source_type == SourceType.PDF_DOCUMENT
                    and not is_explicit_text_format
                )
            ):
                raw_markdown = extract_text_from_pdf_bytes(raw_bytes)
                parsed_as_pdf = True
            else:
                raw_markdown = raw_bytes.decode("utf-8", errors="replace")
            from_live = True
        elif inline_content:
            raw_markdown = inline_content
            from_live = True
        elif gcs_ref and self.media_service is not None:
            downloaded = await self.media_service.download_object_async(
                gcs_ref,
                if_none_match=http_etag,
            )
            if downloaded is not None and downloaded.not_modified:
                return ExtractedSourceResult(
                    source_id=source.source_id,
                    source_type=source.source_type,
                    not_modified=True,
                    from_live_source=True,
                    etag=downloaded.etag,
                    content_sha256=source.content_sha256 or "",
                    metadata=dict(source.metadata),
                )
            if downloaded is not None and downloaded.content:
                raw_bytes = downloaded.content
                if (
                    raw_bytes.startswith(b"%PDF")
                    or "pdf" in mime_hint
                    or "pdf" in downloaded.content_type
                    or name_hint.endswith(".pdf")
                    or (
                        source.source_type == SourceType.PDF_DOCUMENT
                        and not is_explicit_text_format
                    )
                ):
                    raw_markdown = await asyncio.to_thread(
                        extract_text_from_pdf_bytes, raw_bytes
                    )
                    parsed_as_pdf = True
                else:
                    raw_markdown = raw_bytes.decode("utf-8", errors="replace")
                etag = downloaded.etag or etag
                from_live = True
            elif uri.startswith(("http://", "https://")):
                need_http_fallback = True
        elif uri.startswith(("http://", "https://")):
            need_http_fallback = True
        elif await asyncio.to_thread(self._is_readable_local_doc, uri):
            raw_markdown = await asyncio.to_thread(self._read_local_doc, uri)
            parsed_as_pdf = uri.lower().endswith(".pdf")
            from_live = True
        elif source.source_type == SourceType.RAW_TEXT:
            raw_markdown = uri
            from_live = True

        if need_http_fallback:
            fetched = await self._fetch_remote_document(
                source, uri, stored_etag=http_etag
            )
            if fetched is not None:
                if fetched.not_modified:
                    return fetched
                raw_markdown = fetched.cleaned_markdown
                etag = fetched.etag
                last_modified = fetched.last_modified
                from_live = True

        if not raw_markdown.strip():
            if parsed_as_pdf:
                logger.warning(
                    "PDF '%s' produced no extractable text (scanned/image-only?)",
                    source.source_id,
                )
            text = _fallback_source_text(source)
            sha = source.content_sha256 or compute_sha256(text)
            return ExtractedSourceResult(
                source_id=source.source_id,
                source_type=source.source_type,
                etag=etag,
                content_sha256=sha,
                cleaned_markdown=text,
                chunks=[
                    IngestionChunk(
                        chunk_id=f"src-{source.source_id}",
                        source_id=source.source_id,
                        section_title=source.title or "Document",
                        text=text,
                        content_sha256=sha,
                    )
                ],
                metadata=dict(source.metadata),
            )

        if source.source_type == SourceType.PDF_DOCUMENT and (
            parsed_as_pdf or not is_explicit_text_format
        ):
            raw_markdown = _promote_cv_headings(raw_markdown)

        if source.title and not raw_markdown.lstrip().startswith("#"):
            raw_markdown = f"# {source.title}\n\n{raw_markdown}"

        cleaned = clean_dynamic_noise(raw_markdown)
        chunks = chunk_markdown_by_sections(source.source_id, cleaned)
        content_sha = source.content_sha256 or compute_sha256(cleaned)

        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=from_live,
            etag=etag,
            last_modified=last_modified,
            content_sha256=content_sha,
            cleaned_markdown=cleaned,
            chunks=chunks,
            metadata=dict(source.metadata),
        )

    @staticmethod
    def _decode_base64(payload: str) -> bytes:
        try:
            return base64.b64decode(payload.strip().encode("utf-8"))
        except (ValueError, binascii.Error):
            return b""

    @staticmethod
    def _is_readable_local_doc(uri: str) -> bool:
        if "\n" in uri or len(uri) > 512:
            return False
        candidate = Path(uri)
        return (
            candidate.suffix.lower()
            in {".pdf", ".txt", ".md", ".markdown", ".csv", ".json"}
            and candidate.is_file()
        )

    @staticmethod
    def _read_local_doc(uri: str) -> str:
        path = Path(uri)
        if path.suffix.lower() == ".pdf":
            return extract_text_from_pdf_bytes(path.read_bytes())
        return path.read_text(encoding="utf-8", errors="replace")

    async def _fetch_remote_document(
        self,
        source: ContextSource,
        url: str,
        *,
        stored_etag: str | None,
    ) -> ExtractedSourceResult | None:
        headers: dict[str, str] = {"User-Agent": "gcp-agentic-web-builder/0.1"}
        if stored_etag:
            headers["If-None-Match"] = stored_etag
        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.get(url, headers=headers)
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds
                ) as client:
                    resp = await execute_with_retry(
                        lambda: client.get(url, headers=headers)
                    )
        except (httpx.HTTPError, httpx.InvalidURL) as exc:
            logger.warning("Remote document fetch failed for '%s': %s", url, exc)
            return None

        if resp.status_code == 304:
            return ExtractedSourceResult(
                source_id=source.source_id,
                source_type=source.source_type,
                not_modified=True,
                from_live_source=True,
                etag=resp.headers.get("ETag") or stored_etag,
                last_modified=resp.headers.get("Last-Modified"),
                content_sha256=source.content_sha256 or "",
                metadata=dict(source.metadata),
            )
        if resp.status_code >= 400:
            return None

        content_type = resp.headers.get("Content-Type", "").lower()
        if "pdf" in content_type or url.lower().endswith(".pdf") or resp.content.startswith(b"%PDF"):
            extracted = extract_text_from_pdf_bytes(resp.content)
        else:
            extracted = resp.text

        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=True,
            etag=resp.headers.get("ETag") or stored_etag,
            last_modified=resp.headers.get("Last-Modified"),
            cleaned_markdown=extracted,
            content_sha256=compute_sha256(extracted),
            metadata=dict(source.metadata),
        )


_RSS_ITEM_RE = re.compile(r"<(item|entry)\b[^>]*>(.*?)</\1>", re.IGNORECASE | re.DOTALL)
_XML_CDATA_RE = re.compile(r"<!\[CDATA\[(.*?)\]\]>", re.DOTALL)
_RSS_LINK_TAG_RE = re.compile(
    r"""<link\b([^>]*)/?>(?:(.*?)</link>)?""",
    re.IGNORECASE | re.DOTALL,
)
_RSS_ALTERNATE_LINK_RE = re.compile(
    r"""<link\b[^>]*rel=["'][^"']*alternate[^"']*["'][^>]*>""",
    re.IGNORECASE,
)
_HREF_ATTR_RE = re.compile(r"""href=["']([^"']+)["']""", re.IGNORECASE)
_TYPE_ATTR_RE = re.compile(r"""type=["']([^"']+)["']""", re.IGNORECASE)
_NAV_LINK_ONLY_RE = re.compile(r"^(?:[-*•]\s*)?\[[^\]]{1,80}\]\([^)]+\)(?:\s*[|·/]\s*\[[^\]]{1,80}\]\([^)]+\))*$")
_FEED_URL_HINT_RE = re.compile(r"(?:/(?:rss|feed|atom)(?:/|$|\?)|\.xml(?:\?|$)|\.rss(?:\?|$))", re.IGNORECASE)
_DATE_SIGNAL_RE = re.compile(
    r"(?:\b20\d{2}-\d{2}-\d{2}\b"
    r"|\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2},?\s+20\d{2}\b"
    r"|\b\d{1,2}\s+(?:de\s+)?(?:ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)[a-z]*\.?\s+(?:de\s+)?20\d{2}\b)",
    re.IGNORECASE,
)


def _normalize_feed_date(raw: str) -> str:
    """Normalize RFC 2822 or ISO-8601 feed timestamps to YYYY-MM-DD when possible."""
    clean = (raw or "").strip()
    if not clean:
        return ""
    iso_match = re.match(r"^(\d{4}-\d{2}-\d{2})", clean)
    if iso_match:
        return iso_match.group(1)
    try:
        dt = parsedate_to_datetime(clean)
        return dt.strftime("%Y-%m-%d")
    except (TypeError, ValueError, IndexError):
        return clean[:64]


def _extract_xml_tag(block: str, *tag_names: str) -> str:
    """Extract first matching XML tag text (CDATA-aware) without unsafe XML parsers."""
    for tag in tag_names:
        match = re.search(
            rf"<{tag}\b[^>]*>(.*?)</{tag}>",
            block,
            re.IGNORECASE | re.DOTALL,
        )
        if not match:
            continue
        raw = match.group(1).strip()
        cdata = _XML_CDATA_RE.search(raw)
        if cdata:
            raw = cdata.group(1)
        cleaned = _HTML_TAG_RE.sub(" ", html.unescape(raw))
        cleaned = re.sub(r"\s+", " ", cleaned).strip()
        if cleaned:
            return cleaned
    return ""


def _extract_xml_tags_all(block: str, tag: str) -> list[str]:
    """Extract all values for a repeated XML tag (e.g. <category>)."""
    values: list[str] = []
    for match in re.finditer(rf"<{tag}\b([^>]*)>(.*?)</{tag}>", block, re.IGNORECASE | re.DOTALL):
        attrs, inner = match.group(1), match.group(2).strip()
        cdata = _XML_CDATA_RE.search(inner)
        raw = cdata.group(1) if cdata else inner
        val = re.sub(r"\s+", " ", _HTML_TAG_RE.sub(" ", html.unescape(raw))).strip()
        if not val:
            term = re.search(r"""term=["']([^"']+)["']""", attrs, re.IGNORECASE)
            if term:
                val = html.unescape(term.group(1)).strip()
        if val and val not in values:
            values.append(val[:48])
    return values[:6]


def _extract_feed_item_link(block: str) -> str:
    """Extract canonical HTTP(S) link from an RSS <item> or Atom <entry>."""
    fallback_link = ""
    for match in _RSS_LINK_TAG_RE.finditer(block):
        attrs, inner = match.group(1) or "", (match.group(2) or "").strip()
        href_match = _HREF_ATTR_RE.search(attrs)
        if href_match:
            href = html.unescape(href_match.group(1)).strip()
            if href.startswith(("https://", "http://")):
                if 'rel="alternate"' in attrs.lower() or "rel='alternate'" in attrs.lower() or "rel=" not in attrs.lower():
                    return href
                if not fallback_link:
                    fallback_link = href
        if inner:
            cdata = _XML_CDATA_RE.search(inner)
            candidate = html.unescape(cdata.group(1) if cdata else inner).strip()
            if candidate.startswith(("https://", "http://")):
                return candidate
    guid = _extract_xml_tag(block, "guid", "id")
    if guid.startswith(("https://", "http://")):
        return guid
    return fallback_link


def is_rss_or_atom_document(raw_text: str) -> bool:
    """Return True when response body looks like an RSS 2.0 or Atom XML feed."""
    head = raw_text.lstrip()[:600].lower()
    return (
        "<rss" in head
        or "<feed" in head
        or "<rdf:rdf" in head
        or ("<?xml" in head and ("<channel" in raw_text[:2000].lower() or "<entry" in raw_text[:2000].lower()))
    )


def parse_rss_or_atom_feed(
    raw_xml: str,
    source: ContextSource,
    *,
    max_items: int = 15,
) -> tuple[str, list[dict[str, Any]]] | None:
    """Parse RSS 2.0 or Atom XML into clean Markdown and structured news items."""
    if not is_rss_or_atom_document(raw_xml):
        return None

    entries = _RSS_ITEM_RE.findall(raw_xml)
    if not entries:
        return None

    host = urlparse(source.uri_or_ref).netloc.replace("www.", "") or source.source_id
    feed_title = source.title or host
    items: list[dict[str, Any]] = []
    md_sections: list[str] = [f"# {feed_title}"]

    for _tag, block in entries[:max_items]:
        title = _extract_xml_tag(block, "title")
        if not title:
            continue
        link = _extract_feed_item_link(block) or source.uri_or_ref
        published_raw = _extract_xml_tag(block, "pubDate", "published", "updated", "dc:date")
        published = _normalize_feed_date(published_raw)
        summary_raw = _extract_xml_tag(block, "description", "summary", "content:encoded", "content")
        summary = summary_raw[:420].strip() if summary_raw else title
        description = summary_raw[:1500].strip() if summary_raw else summary
        tags = _extract_xml_tags_all(block, "category")

        slug_hash = hashlib.sha256(f"{title.lower()}|{link.lower()}".encode()).hexdigest()[:12]
        item: dict[str, Any] = {
            "id": f"sync-{slug_hash}",
            "source_id": source.source_id,
            "title": title[:200],
            "category": host,
            "summary": summary,
            "description": description,
            "url": link[:2048],
            "tags": tags or ["ai", "news"],
            "published_at": published[:64] if published else "",
            "content_sha256": compute_sha256(f"{title}\n{published}\n{summary}"),
        }
        items.append(item)

        meta_line = f"{published} · [{link}]({link})" if published else f"[{link}]({link})"
        md_sections.append(f"## {title}\n{meta_line}\n\n{summary}")

    if not items:
        return None
    return "\n\n".join(md_sections), items


def discover_rss_feed_url(raw_html: str, base_url: str) -> str | None:
    """Detect <link rel='alternate' type='application/rss+xml|atom+xml'> in HTML."""
    for match in _RSS_ALTERNATE_LINK_RE.finditer(raw_html[:30000]):
        tag = match.group(0)
        type_match = _TYPE_ATTR_RE.search(tag)
        if not type_match:
            continue
        mime = type_match.group(1).lower()
        if "rss" not in mime and "atom" not in mime and "xml" not in mime:
            continue
        href_match = _HREF_ATTR_RE.search(tag)
        if not href_match:
            continue
        href = html.unescape(href_match.group(1)).strip()
        if not href:
            continue
        resolved = urljoin(base_url, href)
        if resolved.startswith("https://"):
            return resolved
    return None


_SSRF_CGNAT_NET = ipaddress.ip_network("100.64.0.0/10")
_SSRF_BLOCKED_HOSTS = frozenset(
    {
        "localhost",
        "localhost.localdomain",
        "metadata",
        "metadata.google.internal",
        "metadata.goog",
        "instance-data",
    }
)
_SSRF_BLOCKED_SUFFIXES = (".local", ".internal", ".localhost", ".arpa", ".lan", ".home")


def _validate_safe_https_url(raw_url: str) -> str:
    """Enforce public HTTPS-only URLs and block loopback/private/metadata SSRF targets."""
    cleaned = raw_url.strip()
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() != "https" or not parsed.hostname:
        raise httpx.InvalidURL(f"Only HTTPS URLs are permitted: {cleaned!r}")
    host = parsed.hostname.lower().rstrip(".")
    if host in _SSRF_BLOCKED_HOSTS or host.endswith(_SSRF_BLOCKED_SUFFIXES):
        raise httpx.InvalidURL(f"Blocked internal/metadata host: {host!r}")
    try:
        ip_obj = ipaddress.ip_address(host)
    except ValueError:
        return cleaned
    if (
        isinstance(ip_obj, ipaddress.IPv6Address)
        and ip_obj.ipv4_mapped is not None
    ):
        ip_obj = ip_obj.ipv4_mapped
    if (
        ip_obj.is_private
        or ip_obj.is_loopback
        or ip_obj.is_link_local
        or ip_obj.is_multicast
        or ip_obj.is_reserved
        or ip_obj.is_unspecified
        or (isinstance(ip_obj, ipaddress.IPv4Address) and ip_obj in _SSRF_CGNAT_NET)
    ):
        raise httpx.InvalidURL(f"Blocked non-public IP target: {host!r}")
    return cleaned


def strip_leading_nav_boilerplate(cleaned_markdown: str) -> str:
    """Trim leading navigation link walls before the first real heading or paragraph."""
    lines = cleaned_markdown.split("\n")
    first_substantive_idx = 0
    for idx, line in enumerate(lines[:120]):
        stripped = line.strip()
        if not stripped:
            continue
        if _MARKDOWN_HEADING_RE.match(stripped):
            first_substantive_idx = idx
            break
        if _NAV_LINK_ONLY_RE.match(stripped):
            continue
        if len(stripped) >= 60 and not stripped.startswith(("[", "![", "Skip to", "Menu")):
            first_substantive_idx = idx
            break
    if first_substantive_idx > 0:
        trimmed = "\n".join(lines[first_substantive_idx:]).strip()
        if len(trimmed) >= 120:
            return trimmed
    return cleaned_markdown


class MarkdownUrlExtractor:
    """Resilient web/feed extractor (RSS/Atom native + markdown.new + direct HTTP fallback)."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
        media_service: MediaService | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self.media_service = media_service

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    def set_media_service(self, media_service: MediaService | None) -> None:
        """Attach or detach MediaService for authenticated GCS downloads."""
        self.media_service = media_service

    def build_markdown_new_url(self, target_url: str) -> str:
        """Resolve URL through configured markdown.new proxy unless already normalized."""
        cleaned = target_url.strip()
        base = self._settings.markdown_new_base_url.rstrip("/")
        if cleaned.startswith(base):
            return cleaned
        return f"{base}/{cleaned.lstrip('/')}"

    async def _http_get(
        self,
        url: str,
        *,
        headers: dict[str, str],
        max_redirects: int = 3,
    ) -> httpx.Response:
        current_url = _validate_safe_https_url(url)
        active_client = self._http_client or self._shared_http_client

        async def _single_get(target: str) -> httpx.Response:
            if active_client is not None:
                return await execute_with_retry(
                    lambda: active_client.get(target, headers=headers, follow_redirects=False)
                )
            async with httpx.AsyncClient(
                timeout=self._settings.request_timeout_seconds,
                follow_redirects=False,
            ) as client:
                return await execute_with_retry(
                    lambda: client.get(target, headers=headers)
                )

        resp = await _single_get(current_url)
        for _ in range(max_redirects):
            if resp.status_code not in {301, 302, 303, 307, 308}:
                break
            location = resp.headers.get("Location") or resp.headers.get("location")
            if not location:
                break
            current_url = _validate_safe_https_url(urljoin(current_url, location))
            resp = await _single_get(current_url)
        return resp

    def _build_live_result(
        self,
        source: ContextSource,
        *,
        cleaned: str,
        structured_items: list[dict[str, Any]],
        etag: str | None,
        last_modified: str | None,
        extractor_used: str,
        http_status: int,
        extra_metadata: dict[str, str] | None = None,
    ) -> ExtractedSourceResult:
        chunks = chunk_markdown_by_sections(source.source_id, cleaned)
        content_sha = compute_sha256(cleaned)
        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=True,
            etag=etag,
            last_modified=last_modified,
            content_sha256=content_sha,
            cleaned_markdown=cleaned,
            chunks=chunks,
            structured_items=structured_items,
            metadata={
                **source.metadata,
                **(extra_metadata or {}),
            },
            extractor_used=extractor_used,
            http_status=http_status,
            fetch_error=None,
        )

    async def _try_direct_fetch(
        self,
        source: ContextSource,
        *,
        effective_etag: str | None,
        stored_last_modified: str | None,
        force: bool,
    ) -> tuple[ExtractedSourceResult | None, int | None, str | None]:
        """Attempt direct HTTP GET with native RSS/Atom parsing and feed auto-discovery."""
        target_url = source.uri_or_ref.strip()
        if not target_url.startswith("https://"):
            return None, None, "non_https_url"

        headers: dict[str, str] = {
            "Accept": "application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9, text/html;q=0.8, */*;q=0.5",
            "User-Agent": (
                "Mozilla/5.0 (compatible; AWB-SyncBot/1.0; +https://github.com/flm33p/gcp-agentic-web-builder)"
            ),
        }
        if effective_etag:
            headers["If-None-Match"] = effective_etag
        if not force and stored_last_modified:
            headers["If-Modified-Since"] = stored_last_modified

        try:
            resp = await self._http_get(target_url, headers=headers)
        except (httpx.HTTPError, httpx.InvalidURL) as exc:
            return None, None, f"direct_http_error: {exc}"

        if resp.status_code == 304:
            return (
                ExtractedSourceResult(
                    source_id=source.source_id,
                    source_type=source.source_type,
                    not_modified=True,
                    from_live_source=True,
                    etag=resp.headers.get("ETag") or effective_etag,
                    last_modified=resp.headers.get("Last-Modified") or stored_last_modified,
                    content_sha256=source.content_sha256 or "",
                    metadata=dict(source.metadata),
                    extractor_used="direct_http",
                    http_status=304,
                ),
                304,
                None,
            )

        if resp.status_code >= 400:
            return None, resp.status_code, f"direct_http_{resp.status_code}"

        body = resp.text or ""
        new_etag = resp.headers.get("ETag") or effective_etag
        new_last_mod = resp.headers.get("Last-Modified") or stored_last_modified

        # 1) Direct RSS / Atom XML
        parsed_feed = parse_rss_or_atom_feed(body, source)
        if parsed_feed is not None:
            feed_md, feed_items = parsed_feed
            return (
                self._build_live_result(
                    source,
                    cleaned=feed_md,
                    structured_items=feed_items,
                    etag=new_etag,
                    last_modified=new_last_mod,
                    extractor_used="rss_atom",
                    http_status=resp.status_code,
                    extra_metadata={"feed_url": target_url},
                ),
                resp.status_code,
                None,
            )

        # 2) Auto-discover RSS / Atom link advertised by HTML page, or probe sibling feed URLs
        discovered_candidates: list[str] = []
        discovered_feed = discover_rss_feed_url(body, target_url)
        if discovered_feed and discovered_feed != target_url:
            discovered_candidates.append(discovered_feed)
        base_with_slash = target_url if target_url.endswith("/") else f"{target_url}/"
        for suffix in ("rss/", "feed/", "rss.xml"):
            candidate = urljoin(base_with_slash, suffix)
            if candidate != target_url and candidate not in discovered_candidates:
                discovered_candidates.append(candidate)

        for candidate_feed in discovered_candidates:
            try:
                feed_resp = await self._http_get(
                    candidate_feed,
                    headers={
                        "Accept": "application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9",
                        "User-Agent": headers["User-Agent"],
                    },
                )
                if feed_resp.status_code == 200:
                    parsed_discovered = parse_rss_or_atom_feed(feed_resp.text or "", source)
                    if parsed_discovered is not None:
                        feed_md, feed_items = parsed_discovered
                        return (
                            self._build_live_result(
                                source,
                                cleaned=feed_md,
                                structured_items=feed_items,
                                etag=feed_resp.headers.get("ETag") or new_etag,
                                last_modified=feed_resp.headers.get("Last-Modified") or new_last_mod,
                                extractor_used="rss_atom",
                                http_status=feed_resp.status_code,
                                extra_metadata={"feed_url": candidate_feed},
                            ),
                            feed_resp.status_code,
                            None,
                        )
            except (httpx.HTTPError, httpx.InvalidURL) as exc:
                logger.debug("Auto-discovered feed fetch failed for '%s': %s", candidate_feed, exc)

        # 3) Clean HTML -> Markdown fallback
        cleaned = strip_leading_nav_boilerplate(clean_dynamic_noise(body))
        if not cleaned or len(cleaned) < 40:
            return None, resp.status_code, "direct_html_empty"

        content_sha = compute_sha256(cleaned)
        news_items = self._extract_news_items(source, cleaned, content_sha)
        return (
            self._build_live_result(
                source,
                cleaned=cleaned,
                structured_items=news_items,
                etag=new_etag,
                last_modified=new_last_mod,
                extractor_used="direct_html",
                http_status=resp.status_code,
                extra_metadata={"direct_url": target_url},
            ),
            resp.status_code,
            None,
        )

    async def extract(
        self,
        source: ContextSource,
        *,
        stored_etag: str | None = None,
        stored_last_modified: str | None = None,
        force: bool = False,
    ) -> ExtractedSourceResult:
        """Run two-stage ETag + SHA-256 extraction (RSS/Atom native, markdown.new, or direct HTML)."""
        target_url = source.uri_or_ref.strip()
        effective_etag = None if force else (stored_etag or source.etag)

        # Prefer direct RSS/Atom fetch when URL explicitly looks like a feed
        if _FEED_URL_HINT_RE.search(target_url):
            direct_res, direct_status, direct_err = await self._try_direct_fetch(
                source,
                effective_etag=effective_etag,
                stored_last_modified=stored_last_modified,
                force=force,
            )
            if direct_res is not None:
                return direct_res
            logger.warning(
                "Direct feed fetch failed for '%s' (status=%s, err=%s); trying markdown.new",
                target_url,
                direct_status,
                direct_err,
            )

        fetch_url = self.build_markdown_new_url(target_url)
        headers: dict[str, str] = {
            "Accept": "text/markdown, text/plain;q=0.9, text/html;q=0.8",
            "User-Agent": "gcp-agentic-web-builder/0.1",
        }
        if effective_etag:
            headers["If-None-Match"] = effective_etag
        if not force and stored_last_modified:
            headers["If-Modified-Since"] = stored_last_modified

        md_error: str | None = None
        md_status: int | None = None
        resp: httpx.Response | None = None
        try:
            resp = await self._http_get(fetch_url, headers=headers)
            md_status = resp.status_code
        except (httpx.HTTPError, httpx.InvalidURL) as exc:
            md_error = f"markdown_new_error: {exc}"
            logger.warning("markdown.new fetch failed for '%s': %s", fetch_url, exc)

        if resp is not None and resp.status_code == 304:
            return ExtractedSourceResult(
                source_id=source.source_id,
                source_type=source.source_type,
                not_modified=True,
                from_live_source=True,
                etag=resp.headers.get("ETag") or effective_etag,
                last_modified=resp.headers.get("Last-Modified") or stored_last_modified,
                content_sha256=source.content_sha256 or "",
                metadata=dict(source.metadata),
                extractor_used="markdown_new",
                http_status=304,
            )

        if resp is not None and resp.status_code < 400:
            raw_body = resp.text or ""
            parsed_feed = parse_rss_or_atom_feed(raw_body, source)
            if parsed_feed is not None:
                feed_md, feed_items = parsed_feed
                return self._build_live_result(
                    source,
                    cleaned=feed_md,
                    structured_items=feed_items,
                    etag=resp.headers.get("ETag") or effective_etag,
                    last_modified=resp.headers.get("Last-Modified") or stored_last_modified,
                    extractor_used="rss_atom",
                    http_status=resp.status_code,
                    extra_metadata={"markdown_new_url": fetch_url},
                )

            cleaned = strip_leading_nav_boilerplate(clean_dynamic_noise(raw_body))
            if cleaned:
                md_has_dates = bool(_DATE_SIGNAL_RE.search(cleaned[:4000]))
                # When markdown.new returns sparse or dateless HTML indexes, prefer direct RSS/Atom auto-discovery
                if (
                    (not md_has_dates or len(cleaned) < 2000)
                    and not _FEED_URL_HINT_RE.search(target_url)
                    and target_url != fetch_url
                ):
                    direct_res, _direct_status, _direct_err = await self._try_direct_fetch(
                        source,
                        effective_etag=effective_etag,
                        stored_last_modified=stored_last_modified,
                        force=force,
                    )
                    if direct_res is not None and (
                        direct_res.not_modified or direct_res.extractor_used == "rss_atom"
                    ):
                        return direct_res

                content_sha = compute_sha256(cleaned)
                news_items = self._extract_news_items(source, cleaned, content_sha)
                return self._build_live_result(
                    source,
                    cleaned=cleaned,
                    structured_items=news_items,
                    etag=resp.headers.get("ETag") or effective_etag,
                    last_modified=resp.headers.get("Last-Modified") or stored_last_modified,
                    extractor_used="markdown_new",
                    http_status=resp.status_code,
                    extra_metadata={"markdown_new_url": fetch_url},
                )
            md_error = "markdown_new_empty"
        elif resp is not None:
            md_error = f"markdown_new_http_{resp.status_code}"
            logger.warning(
                "markdown.new endpoint %s returned %s", fetch_url, resp.status_code
            )

        # Fallback to direct HTTP GET + RSS auto-discovery when markdown.new failed
        if not _FEED_URL_HINT_RE.search(target_url) and target_url != fetch_url:
            direct_res, direct_status, direct_err = await self._try_direct_fetch(
                source,
                effective_etag=effective_etag,
                stored_last_modified=stored_last_modified,
                force=force,
            )
            if direct_res is not None:
                return direct_res
            combined_error = "; ".join(part for part in (md_error, direct_err) if part)
            return self._offline_fallback(
                source,
                fetch_error=combined_error or "fetch_failed",
                http_status=direct_status or md_status,
            )

        return self._offline_fallback(
            source,
            fetch_error=md_error or "fetch_failed",
            http_status=md_status,
        )

    @staticmethod
    def _extract_news_items(
        source: ContextSource,
        cleaned_markdown: str,
        page_sha256: str,
    ) -> list[dict[str, Any]]:
        """Derive structured `news` collection cards from Markdown headings/links."""
        items: list[dict[str, Any]] = []
        current_title: str | None = None
        current_body: list[str] = []

        def _flush() -> None:
            if not current_title:
                return
            summary = " ".join(
                line.lstrip("-* ").strip()
                for line in current_body
                if line.strip()
            )[:280]
            link_match = _MARKDOWN_LINK_RE.search(
                f"{current_title}\n" + "\n".join(current_body)
            )
            item_url = link_match.group(2) if link_match else source.uri_or_ref
            clean_title = _MARKDOWN_LINK_RE.sub(r"\1", current_title).strip()
            items.append(
                {
                    "id": f"news-{source.source_id}-{len(items) + 1}",
                    "source_id": source.source_id,
                    "title": clean_title,
                    "summary": summary or clean_title,
                    "tags": ["ai", "news"],
                    "url": item_url,
                    "content_sha256": compute_sha256(f"{clean_title}\n{summary}"),
                }
            )

        for line in cleaned_markdown.split("\n"):
            heading = _MARKDOWN_HEADING_RE.match(line)
            if heading and len(heading.group(1)) >= 2:
                _flush()
                current_title = heading.group(2).strip()
                current_body = []
            elif current_title is not None:
                current_body.append(line)

        _flush()
        if not items:
            first_line = next(
                (ln.lstrip("# ").strip() for ln in cleaned_markdown.split("\n") if ln.strip()),
                source.title or source.source_id,
            )
            items.append(
                {
                    "id": f"news-{source.source_id}-1",
                    "source_id": source.source_id,
                    "title": source.title or first_line[:120],
                    "summary": cleaned_markdown[:280],
                    "tags": ["ai", "news"],
                    "url": source.uri_or_ref,
                    "content_sha256": page_sha256,
                }
            )
        return items[:20]

    @staticmethod
    def _offline_fallback(
        source: ContextSource,
        *,
        fetch_error: str | None = None,
        http_status: int | None = None,
    ) -> ExtractedSourceResult:
        text = _fallback_source_text(source)
        sha = source.content_sha256 or compute_sha256(text)
        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=False,
            etag=source.etag,
            content_sha256=sha,
            cleaned_markdown=text,
            chunks=[
                IngestionChunk(
                    chunk_id=f"src-{source.source_id}",
                    source_id=source.source_id,
                    section_title=source.title or "Overview",
                    text=text,
                    content_sha256=sha,
                )
            ],
            metadata=dict(source.metadata),
            extractor_used="offline_fallback",
            http_status=http_status,
            fetch_error=fetch_error,
        )


class IngestionService:
    """Unified ingestion orchestrator routing sources to GitHub, PDF/MD, or markdown.new connectors."""

    def __init__(
        self,
        settings: Settings,
        *,
        github_http_client: httpx.AsyncClient | None = None,
        web_http_client: httpx.AsyncClient | None = None,
        doc_http_client: httpx.AsyncClient | None = None,
        vault_service: SecretVaultService | None = None,
        media_service: MediaService | None = None,
    ) -> None:
        self.settings = settings
        self.github_extractor = GitHubRepoExtractor(
            settings,
            http_client=github_http_client,
            vault_service=vault_service,
        )
        self.document_parser = DocumentParser(
            settings,
            http_client=doc_http_client,
            media_service=media_service,
        )
        self.markdown_extractor = MarkdownUrlExtractor(
            settings, http_client=web_http_client
        )

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self.github_extractor.set_shared_http_client(client)
        self.document_parser.set_shared_http_client(client)
        self.markdown_extractor.set_shared_http_client(client)

    async def extract_source(
        self,
        source: ContextSource,
        *,
        stored_etag: str | None = None,
        stored_last_modified: str | None = None,
        force: bool = False,
    ) -> ExtractedSourceResult:
        """Dispatch a ContextSource to the matching extractor with conditional ETag support."""
        if source.source_type == SourceType.GITHUB_REPO:
            return await self.github_extractor.extract(
                source, stored_etag=stored_etag, force=force
            )
        if source.source_type in {SourceType.PDF_DOCUMENT, SourceType.RAW_TEXT}:
            return await self.document_parser.extract(
                source, stored_etag=stored_etag, force=force
            )
        if source.source_type == SourceType.MARKDOWN_URL:
            return await self.markdown_extractor.extract(
                source,
                stored_etag=stored_etag,
                stored_last_modified=stored_last_modified,
                force=force,
            )

        # MEDIA_ASSET or unknown types: lightweight deterministic metadata chunk
        text = _fallback_source_text(source)
        sha = source.content_sha256 or compute_sha256(text)
        return ExtractedSourceResult(
            source_id=source.source_id,
            source_type=source.source_type,
            not_modified=False,
            from_live_source=False,
            etag=source.etag,
            content_sha256=sha,
            cleaned_markdown=text,
            chunks=[
                IngestionChunk(
                    chunk_id=f"src-{source.source_id}",
                    source_id=source.source_id,
                    section_title=source.title or "Media Asset",
                    text=text,
                    content_sha256=sha,
                )
            ],
            metadata=dict(source.metadata),
        )
