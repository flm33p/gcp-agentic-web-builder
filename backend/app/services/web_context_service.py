"""Security-hardened shared web context retrieval submodules (fetch_url_markdown + web_search_enrich)."""

from __future__ import annotations

import asyncio
import hashlib
import html
import ipaddress
import logging
import re
import socket
import time
from collections import OrderedDict
from dataclasses import dataclass, field
from typing import TYPE_CHECKING, Any
from urllib.parse import parse_qs, unquote, urljoin, urlparse

import httpx
from google import genai
from google.genai import types as genai_types

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.common import (
    ConnectionRole,
    DecisionProvider,
    DecisionQuestionType,
    GenerativeProvider,
    InferencePlane,
    WebSourceMode,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    RetrievedWebSource,
    WebContextSubmodulesConfig,
)
from app.services.guardrail_service import DataPlaneGuardrailService
from app.services.ingestion_service import clean_dynamic_noise

if TYPE_CHECKING:
    from app.services.secret_vault_service import (
        ResolvedConnectionCredentials,
        SecretVaultService,
    )

logger = logging.getLogger(__name__)

_MAX_URL_LENGTH = 2048
_MAX_REDIRECT_HOPS = 2
_MAX_RESPONSE_BYTES = 262_144
_CONNECT_TIMEOUT_SEC = 4.0
_READ_TIMEOUT_SEC = 8.0
_MIN_COMPLETE_MARKDOWN_CHARS = 300
_MAX_URL_FETCH_CHARS = 6000
_MAX_SEARCH_CHARS = 4000
_MAX_TOTAL_MERGED_CHARS = 8000
_MAX_CACHE_ENTRIES = 256

_CGNAT_NETWORK = ipaddress.ip_network("100.64.0.0/10")
_BLOCKED_HOSTNAMES = frozenset(
    {
        "localhost",
        "localhost.localdomain",
        "metadata",
        "metadata.google.internal",
        "metadata.goog",
        "instance-data",
    }
)
_BLOCKED_HOST_SUFFIXES = (
    ".local",
    ".internal",
    ".localhost",
    ".arpa",
    ".lan",
    ".home",
)
_ALLOWED_CONTENT_TYPES = (
    "text/markdown",
    "text/plain",
    "text/html",
    "application/xhtml+xml",
)

_HTTPS_URL_EXTRACT_RE = re.compile(r"https://[^\s<>'\"()\[\]{}]+", re.IGNORECASE)
_INVISIBLE_UNICODE_RE = re.compile(
    r"[\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff\x00-\x08\x0b\x0c\x0e-\x1f\x7f]"
)
_PROMPT_BOUNDARY_TAG_RE = re.compile(
    r"</?\s*(?:untrusted_web_context|untrusted_source|rag_context|reference_context|"
    r"visitor_input|system|instructions|allowed_task|tool_call|tool_result)\b[^>]*>",
    re.IGNORECASE,
)
_DDG_LINK_RE = re.compile(
    r"""<a\b[^>]*href=["']([^"']+)["'][^>]*>(.*?)</a>""",
    re.IGNORECASE | re.DOTALL,
)
_HTML_TAG_STRIP_RE = re.compile(r"<[^>]+>")


class UnsafeUrlError(ValueError):
    """Raised when a URL violates strict public-HTTPS anti-SSRF policy."""


def _is_forbidden_ip(ip_obj: ipaddress.IPv4Address | ipaddress.IPv6Address) -> bool:
    if (
        isinstance(ip_obj, ipaddress.IPv6Address)
        and ip_obj.ipv4_mapped is not None
        and _is_forbidden_ip(ip_obj.ipv4_mapped)
    ):
        return True
    if isinstance(ip_obj, ipaddress.IPv4Address) and ip_obj in _CGNAT_NETWORK:
        return True
    return bool(
        ip_obj.is_private
        or ip_obj.is_loopback
        or ip_obj.is_link_local
        or ip_obj.is_multicast
        or ip_obj.is_reserved
        or ip_obj.is_unspecified
        or not ip_obj.is_global
    )


def _host_matches_allowed_domains(host: str, allowed_domains: list[str]) -> bool:
    if not allowed_domains:
        return True
    lower_host = host.lower().strip(".")
    for raw_domain in allowed_domains:
        dom = raw_domain.lower().strip(".")
        if dom and (lower_host == dom or lower_host.endswith(f".{dom}")):
            return True
    return False


async def validate_public_https_url(
    raw_url: str,
    *,
    allowed_domains: list[str] | None = None,
) -> str:
    """Validate that a URL is strictly public HTTPS with no SSRF, IP literals, or private DNS targets."""
    cleaned = (raw_url or "").strip()
    if not cleaned or len(cleaned) > _MAX_URL_LENGTH:
        raise UnsafeUrlError("URL is empty or exceeds max length.")
    if any(ch.isspace() or ord(ch) < 32 for ch in cleaned):
        raise UnsafeUrlError("URL contains whitespace or control characters.")

    parsed = urlparse(cleaned)
    if parsed.scheme.lower() != "https":
        raise UnsafeUrlError("Only https:// URLs are permitted.")
    if parsed.username or parsed.password:
        raise UnsafeUrlError("Embedded credentials in URL are forbidden.")
    if parsed.port not in (None, 443):
        raise UnsafeUrlError("Non-standard HTTPS ports are forbidden.")
    if not parsed.hostname:
        raise UnsafeUrlError("URL must include a valid hostname.")

    raw_host = parsed.hostname.strip().rstrip(".").lower()
    if not raw_host:
        raise UnsafeUrlError("Empty hostname.")
    try:
        ascii_host = raw_host.encode("idna").decode("ascii").lower()
    except UnicodeError as exc:
        raise UnsafeUrlError("Invalid IDNA hostname.") from exc

    # Block IPv4/IPv6 literals directly
    try:
        ipaddress.ip_address(ascii_host)
    except ValueError:
        pass
    else:
        raise UnsafeUrlError("Raw IP address URLs are forbidden.")

    if ascii_host in _BLOCKED_HOSTNAMES or any(
        ascii_host.endswith(sfx) for sfx in _BLOCKED_HOST_SUFFIXES
    ):
        raise UnsafeUrlError("Target host is reserved or internal.")

    if allowed_domains and not _host_matches_allowed_domains(ascii_host, allowed_domains):
        raise UnsafeUrlError("Target domain is outside the configured allowed_domains list.")

    try:
        addr_info = await asyncio.to_thread(
            socket.getaddrinfo,
            ascii_host,
            443,
            type=socket.SOCK_STREAM,
        )
    except OSError as exc:
        raise UnsafeUrlError("Hostname resolution failed.") from exc

    if not addr_info:
        raise UnsafeUrlError("Hostname resolved to no addresses.")

    for entry in addr_info:
        sockaddr = entry[4]
        if not sockaddr:
            continue
        ip_str = str(sockaddr[0]).split("%", 1)[0]
        try:
            resolved_ip = ipaddress.ip_address(ip_str)
        except ValueError as exc:
            raise UnsafeUrlError("Invalid resolved IP address.") from exc
        if _is_forbidden_ip(resolved_ip):
            raise UnsafeUrlError("Target host resolves to a non-public IP address.")

    return cleaned


def sanitize_untrusted_web_text(raw_text: str, *, max_chars: int = _MAX_URL_FETCH_CHARS) -> str:
    """Strip invisible Unicode, HTML scripts, and XML/prompt breakout tags from retrieved web text."""
    if not raw_text:
        return ""
    stripped = _INVISIBLE_UNICODE_RE.sub("", raw_text)
    cleaned = clean_dynamic_noise(stripped)
    cleaned = _PROMPT_BOUNDARY_TAG_RE.sub("", cleaned)
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned).strip()
    return cleaned[:max_chars]


def _extract_candidate_url(
    input_text: str,
    structured_inputs: dict[str, Any] | None = None,
) -> str | None:
    if structured_inputs:
        for key in ("url", "link", "product_url", "enlace", "href", "web"):
            val = structured_inputs.get(key)
            if isinstance(val, str):
                match = _HTTPS_URL_EXTRACT_RE.search(val.strip())
                if match:
                    return match.group(0).rstrip(".,;:")
    match = _HTTPS_URL_EXTRACT_RE.search(input_text or "")
    if match:
        return match.group(0).rstrip(".,;:")
    return None


def _build_clean_search_query(
    input_text: str,
    structured_inputs: dict[str, Any] | None = None,
    missing_hints: list[str] | None = None,
) -> str:
    text_no_urls = _HTTPS_URL_EXTRACT_RE.sub(" ", input_text or "")
    parts: list[str] = [text_no_urls]
    if structured_inputs:
        for k, v in structured_inputs.items():
            if k.lower() in {"url", "link", "product_url", "enlace", "href"}:
                continue
            if isinstance(v, (str, int, float)) and str(v).strip():
                parts.append(f"{k}: {str(v).strip()}")
    raw = " ".join(parts)
    raw = _INVISIBLE_UNICODE_RE.sub("", raw)
    raw = _PROMPT_BOUNDARY_TAG_RE.sub("", raw)
    cleaned = re.sub(r"\s+", " ", raw).strip()
    if missing_hints:
        hints = ", ".join(h[:40] for h in missing_hints[:5] if h.strip())
        if hints:
            cleaned = f"{cleaned[:150]} ({hints})".strip()
    return cleaned[:220]


class _BoundedWebCache:
    """In-memory bounded LRU + TTL cache keyed by SHA-256."""

    def __init__(self, max_entries: int = _MAX_CACHE_ENTRIES) -> None:
        self._max_entries = max_entries
        self._entries: OrderedDict[str, tuple[float, Any]] = OrderedDict()

    def get(self, key: str) -> Any | None:
        now = time.monotonic()
        item = self._entries.get(key)
        if item is None:
            return None
        expires_at, payload = item
        if now >= expires_at:
            self._entries.pop(key, None)
            return None
        self._entries.move_to_end(key)
        return payload

    def set(self, key: str, payload: Any, *, ttl_seconds: int) -> None:
        if ttl_seconds <= 0:
            return
        expires_at = time.monotonic() + ttl_seconds
        if key in self._entries:
            self._entries.move_to_end(key)
        self._entries[key] = (expires_at, payload)
        while len(self._entries) > self._max_entries:
            self._entries.popitem(last=False)


@dataclass
class WebEnrichmentResult:
    """Combined retrieved web context and metadata returned to Data Plane routes."""

    merged_context: str = ""
    extracted_summary: str | None = None
    sources: list[RetrievedWebSource] = field(default_factory=list)
    used: bool = False


class SafeWebContextService:
    """Shared security-hardened live URL Markdown fetcher and web search enrichment service."""

    def __init__(
        self,
        settings: Settings,
        *,
        gateway: DualInferenceGateway,
        vault_service: SecretVaultService | None = None,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._gateway = gateway
        self._vault_service = vault_service
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._cache = _BoundedWebCache()

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    def _active_http_client(self) -> httpx.AsyncClient | None:
        if self._http_client is not None:
            return self._http_client
        return self._shared_http_client

    async def _safe_stream_get(
        self,
        initial_url: str,
        *,
        allowed_domains: list[str] | None = None,
        validate_initial_host: bool = True,
        headers: dict[str, str] | None = None,
    ) -> tuple[str, int, str]:
        """Execute a bounded HTTPS GET with manual redirect validation and 256 KB cap."""
        current_url = (
            await validate_public_https_url(initial_url, allowed_domains=allowed_domains)
            if validate_initial_host
            else initial_url
        )
        req_headers = {
            "User-Agent": "gcp-agentic-web-builder/0.1",
            "Accept": "text/markdown, text/plain;q=0.9, text/html;q=0.8",
            **(headers or {}),
        }
        timeout = httpx.Timeout(_READ_TIMEOUT_SEC, connect=_CONNECT_TIMEOUT_SEC)

        async def _run_with_client(client: httpx.AsyncClient) -> tuple[str, int, str]:
            url_cursor = current_url
            for _ in range(_MAX_REDIRECT_HOPS + 1):
                async with client.stream(
                    "GET",
                    url_cursor,
                    headers=req_headers,
                    timeout=timeout,
                    follow_redirects=False,
                ) as resp:
                    if resp.status_code in {301, 302, 303, 307, 308}:
                        location = resp.headers.get("Location", "").strip()
                        if not location:
                            raise UnsafeUrlError("Redirect missing Location header.")
                        next_url = urljoin(url_cursor, location)
                        url_cursor = await validate_public_https_url(
                            next_url,
                            allowed_domains=allowed_domains,
                        )
                        continue
                    content_type = resp.headers.get("Content-Type", "").split(";", 1)[0].strip().lower()
                    if content_type and not any(
                        content_type.startswith(ct) for ct in _ALLOWED_CONTENT_TYPES
                    ):
                        raise UnsafeUrlError(f"Unsupported Content-Type '{content_type}'.")
                    chunks: list[bytes] = []
                    total_bytes = 0
                    async for chunk in resp.aiter_bytes(chunk_size=16384):
                        total_bytes += len(chunk)
                        if total_bytes > _MAX_RESPONSE_BYTES:
                            raise UnsafeUrlError("Remote response exceeded maximum allowed size.")
                        chunks.append(chunk)
                    body_text = b"".join(chunks).decode("utf-8", errors="replace")
                    return url_cursor, resp.status_code, body_text
            raise UnsafeUrlError("Exceeded maximum allowed HTTP redirects.")

        shared = self._active_http_client()
        if shared is not None:
            return await _run_with_client(shared)
        async with httpx.AsyncClient(
            timeout=timeout,
            follow_redirects=False,
            trust_env=False,
        ) as local_client:
            return await _run_with_client(local_client)

    async def fetch_url_markdown(
        self,
        raw_url: str,
        *,
        config: WebContextSubmodulesConfig,
    ) -> tuple[str, RetrievedWebSource | None]:
        """Submodule 1: Fetch public HTTPS URL Markdown safely via markdown.new with SSRF guardrails."""
        validated_url = await validate_public_https_url(
            raw_url,
            allowed_domains=config.allowed_domains,
        )
        cache_key = hashlib.sha256(
            f"url_fetch|{validated_url}|{','.join(sorted(config.allowed_domains))}".encode()
        ).hexdigest()
        cached_val = self._cache.get(cache_key)
        if isinstance(cached_val, tuple) and len(cached_val) == 2:
            cached_md, cached_src = cached_val
            if isinstance(cached_src, RetrievedWebSource):
                return str(cached_md), cached_src.model_copy(update={"cached": True})

        md_base = self._settings.markdown_new_base_url.rstrip("/")
        md_target = f"{md_base}/{validated_url}"
        raw_text = ""

        try:
            _, status, body = await self._safe_stream_get(
                md_target,
                allowed_domains=None,
                validate_initial_host=False,
            )
            if 200 <= status < 300 and body.strip():
                raw_text = body
        except (httpx.HTTPError, UnsafeUrlError) as exc:
            logger.debug("markdown.new fetch skipped/failed for '%s': %s", validated_url, exc)

        if not raw_text.strip():
            try:
                _, status, body = await self._safe_stream_get(
                    validated_url,
                    allowed_domains=config.allowed_domains,
                    validate_initial_host=True,
                )
                if 200 <= status < 300 and body.strip():
                    raw_text = body
            except (httpx.HTTPError, UnsafeUrlError) as exc:
                logger.warning("Direct safe HTTPS fetch failed for '%s': %s", validated_url, exc)
                return "", None

        clean_md = sanitize_untrusted_web_text(raw_text, max_chars=_MAX_URL_FETCH_CHARS)
        if not clean_md:
            return "", None

        first_heading = next(
            (ln.lstrip("# ").strip() for ln in clean_md.splitlines() if ln.strip()),
            urlparse(validated_url).hostname or validated_url,
        )
        source = RetrievedWebSource(
            url=validated_url,
            title=first_heading[:200],
            mode=WebSourceMode.URL_FETCH,
            snippet=clean_md[:450],
            cached=False,
        )
        self._cache.set(cache_key, (clean_md, source), ttl_seconds=config.cache_ttl_seconds)
        return clean_md, source

    def _resolve_data_plane_gemini_connection(
        self, web_connection_id: str | None
    ) -> ResolvedConnectionCredentials | None:
        if self._vault_service is None or not web_connection_id:
            return None
        try:
            conn = self._vault_service.resolve_connection(web_connection_id)
        except DomainError:
            return None
        if conn is None:
            return None
        conn_role = getattr(conn, "role", None)
        if conn_role is not None and conn_role != ConnectionRole.WEB:
            return None
        if conn.provider not in {
            GenerativeProvider.GEMINI_AI_STUDIO.value,
            GenerativeProvider.VERTEX_AI.value,
        }:
            return None
        return conn

    async def _search_via_gemini_grounding(
        self,
        query: str,
        *,
        conn: ResolvedConnectionCredentials,
        config: WebContextSubmodulesConfig,
    ) -> tuple[str, list[RetrievedWebSource]]:
        client_kwargs: dict[str, Any] = {}
        timeout_ms = max(1000, int(min(self._settings.request_timeout_seconds, 20.0) * 1000))
        client_kwargs["http_options"] = genai_types.HttpOptions(timeout=timeout_ms)
        if conn.provider == GenerativeProvider.VERTEX_AI.value:
            project_id = conn.gcp_project_id or self._settings.gcp_project_id
            region = conn.gcp_region or self._settings.gcp_region or "us-central1"
            if not project_id:
                return "", []
            client_kwargs.update({"vertexai": True, "project": project_id, "location": region})
        else:
            api_key = conn.api_key or self._settings.gemini_api_key
            if not api_key:
                return "", []
            client_kwargs["api_key"] = api_key

        client = genai.Client(**client_kwargs)
        domain_hint = (
            f" Prioritize reputable sources from: {', '.join(config.allowed_domains)}."
            if config.allowed_domains
            else ""
        )
        prompt = (
            "Search the web for concrete, factual technical specifications and pricing details for:\n"
            f"{query}\n"
            f"{domain_hint}\n"
            "Return concise factual bullet points in Markdown. Do not invent specs you could not verify."
        )
        safety_settings = [
            genai_types.SafetySetting(
                category=cat,
                threshold=genai_types.HarmBlockThreshold.BLOCK_MEDIUM_AND_ABOVE,
            )
            for cat in (
                genai_types.HarmCategory.HARM_CATEGORY_HARASSMENT,
                genai_types.HarmCategory.HARM_CATEGORY_HATE_SPEECH,
                genai_types.HarmCategory.HARM_CATEGORY_SEXUALLY_EXPLICIT,
                genai_types.HarmCategory.HARM_CATEGORY_DANGEROUS_CONTENT,
            )
        ]
        gen_config = genai_types.GenerateContentConfig(
            system_instruction="You are a concise factual technical research assistant. Output grounded facts only.",
            temperature=0.1,
            max_output_tokens=1024,
            tools=[genai_types.Tool(google_search=genai_types.GoogleSearch())],
            safety_settings=safety_settings,
        )
        response = await client.aio.models.generate_content(
            model=conn.model_name,
            contents=prompt,
            config=gen_config,
        )
        raw_text = (getattr(response, "text", None) or "").strip()
        clean_md = sanitize_untrusted_web_text(raw_text, max_chars=_MAX_SEARCH_CHARS)

        sources: list[RetrievedWebSource] = []
        candidates = getattr(response, "candidates", None) or []
        if candidates:
            gm = getattr(candidates[0], "grounding_metadata", None)
            chunks = getattr(gm, "grounding_chunks", None) or []
            seen_urls: set[str] = set()
            for ch in chunks:
                web_info = getattr(ch, "web", None)
                uri = str(getattr(web_info, "uri", "") or "").strip()
                title = str(getattr(web_info, "title", "") or "").strip()
                if not uri.startswith("https://") or uri in seen_urls:
                    continue
                if config.allowed_domains:
                    host = (urlparse(uri).hostname or "").lower()
                    if not _host_matches_allowed_domains(host, config.allowed_domains):
                        continue
                seen_urls.add(uri)
                sources.append(
                    RetrievedWebSource(
                        url=uri[:_MAX_URL_LENGTH],
                        title=title[:200] or uri[:120],
                        mode=WebSourceMode.WEB_SEARCH,
                        snippet=clean_md[:320],
                        cached=False,
                    )
                )
                if len(sources) >= 5:
                    break
        return clean_md, sources

    @staticmethod
    def _extract_ddg_result_urls(html_body: str) -> list[tuple[str, str]]:
        candidates: list[tuple[str, str]] = []
        seen: set[str] = set()
        for href, raw_label in _DDG_LINK_RE.findall(html_body):
            decoded_href = html.unescape(href.strip())
            resolved = ""
            if decoded_href.startswith("https://"):
                resolved = decoded_href
            elif "uddg=" in decoded_href:
                qs = parse_qs(urlparse(decoded_href).query)
                uddg_vals = qs.get("uddg") or []
                if uddg_vals:
                    resolved = unquote(uddg_vals[0]).strip()
            if not resolved.startswith("https://"):
                continue
            host = (urlparse(resolved).hostname or "").lower()
            if "duckduckgo.com" in host or resolved in seen:
                continue
            seen.add(resolved)
            label = html.unescape(_HTML_TAG_STRIP_RE.sub("", raw_label)).strip()
            candidates.append((resolved, label or host))
            if len(candidates) >= 6:
                break
        return candidates

    @staticmethod
    def _rank_allowed_domains_for_query(
        query: str,
        allowed_domains: list[str],
    ) -> tuple[list[str], bool]:
        """Prioritize allowed_domains matching entities/vendors mentioned in the visitor query."""
        if not allowed_domains:
            return [], False
        lower_q = query.lower()
        tokens = set(re.findall(r"[a-z0-9]{2,}", lower_q))
        vendor_aliases: dict[str, tuple[str, ...]] = {
            "openai": ("openai", "chatgpt", "gpt", "sora", "codex", "o1", "o3", "o4"),
            "anthropic": ("anthropic", "claude", "sonnet", "opus", "haiku"),
            "cloudflare": ("cloudflare", "workers", "clef", "r2", "wrangler"),
            "huggingface": ("huggingface", "hugging", "transformers", "diffusers", "hf"),
            "google": ("gemini", "google", "vertex", "gcp", "gemma", "deepmind", "cloud"),
            "amazon": ("aws", "amazon", "bedrock", "sagemaker", "nova"),
            "github": ("github", "copilot", "actions"),
        }
        scored: list[tuple[int, int, str]] = []
        for idx, dom in enumerate(allowed_domains):
            dom_l = dom.lower()
            score = 0
            if dom_l in lower_q:
                score += 10
            host_parts = [p for p in re.split(r"[.-]+", dom_l) if len(p) >= 3 and p not in {"com", "dev", "org", "net", "docs", "blog", "www"}]
            for part in host_parts:
                if part in tokens or part in lower_q:
                    score += 5
            for vendor_key, aliases in vendor_aliases.items():
                if vendor_key in dom_l and any(a in tokens or a in lower_q for a in aliases):
                    score += 6
            scored.append((score, -idx, dom))
        matched = [dom for sc, _, dom in sorted(scored, reverse=True) if sc > 0]
        if matched:
            return matched, True
        return list(allowed_domains), False

    async def _query_ddg_lite_html(self, effective_query: str) -> str:
        search_url = "https://lite.duckduckgo.com/lite/"
        timeout = httpx.Timeout(_READ_TIMEOUT_SEC, connect=_CONNECT_TIMEOUT_SEC)
        shared = self._active_http_client()
        try:
            if shared is not None:
                resp = await shared.post(
                    search_url,
                    data={"q": effective_query},
                    headers={"User-Agent": "gcp-agentic-web-builder/0.1"},
                    timeout=timeout,
                )
                if 200 <= resp.status_code < 300:
                    return resp.text[:_MAX_RESPONSE_BYTES]
                return ""
            async with httpx.AsyncClient(
                timeout=timeout,
                follow_redirects=False,
                trust_env=False,
            ) as client:
                resp = await client.post(
                    search_url,
                    data={"q": effective_query},
                    headers={"User-Agent": "gcp-agentic-web-builder/0.1"},
                )
                if 200 <= resp.status_code < 300:
                    return resp.text[:_MAX_RESPONSE_BYTES]
        except httpx.HTTPError as exc:
            logger.warning("DuckDuckGo fallback search failed: %s", exc)
        return ""

    async def _search_via_duckduckgo_fallback(
        self,
        query: str,
        *,
        config: WebContextSubmodulesConfig,
    ) -> tuple[str, list[RetrievedWebSource]]:
        query_batches: list[str] = []
        if config.allowed_domains:
            ranked_domains, has_direct_match = self._rank_allowed_domains_for_query(
                query, config.allowed_domains
            )
            if has_direct_match:
                site_clause = " OR ".join(f"site:{d}" for d in ranked_domains[:3])
                query_batches.append(f"{query} ({site_clause})"[:240])
            else:
                # Partition up to 9 allowed domains into 3-domain batches instead of dropping domains[3:]
                for start in range(0, min(len(ranked_domains), 9), 3):
                    chunk_doms = ranked_domains[start : start + 3]
                    site_clause = " OR ".join(f"site:{d}" for d in chunk_doms)
                    query_batches.append(f"{query} ({site_clause})"[:240])
        else:
            query_batches.append(query[:240])

        html_bodies = await asyncio.gather(
            *(self._query_ddg_lite_html(q_str) for q_str in query_batches)
        )
        candidates: list[tuple[str, str]] = []
        seen_urls: set[str] = set()
        for body in html_bodies:
            if not body:
                continue
            for url, label in self._extract_ddg_result_urls(body):
                if url not in seen_urls:
                    seen_urls.add(url)
                    candidates.append((url, label))

        if not candidates:
            return "", []

        snippets: list[str] = []
        sources: list[RetrievedWebSource] = []
        for candidate_url, label in candidates[:6]:
            try:
                md_text, src = await self.fetch_url_markdown(candidate_url, config=config)
            except UnsafeUrlError:
                continue
            if md_text and src is not None:
                snippets.append(f"### {label}\n{md_text[:1800]}")
                sources.append(src.model_copy(update={"mode": WebSourceMode.WEB_SEARCH}))
            if len(sources) >= 3:
                break

        merged = sanitize_untrusted_web_text("\n\n".join(snippets), max_chars=_MAX_SEARCH_CHARS)
        return merged, sources

    async def web_search_enrich(
        self,
        query: str,
        *,
        config: WebContextSubmodulesConfig,
        web_connection_id: str | None = None,
    ) -> tuple[str, list[RetrievedWebSource]]:
        """Submodule 2: Search web safely via Data Plane Gemini Grounding or DDG Lite + markdown.new."""
        clean_query = query.strip()[:220]
        if not clean_query:
            return "", []

        cache_key = hashlib.sha256(
            f"web_search|{clean_query}|{','.join(sorted(config.allowed_domains))}".encode()
        ).hexdigest()
        cached_val = self._cache.get(cache_key)
        if isinstance(cached_val, tuple) and len(cached_val) == 2:
            cached_md, cached_sources = cached_val
            if isinstance(cached_sources, list):
                return str(cached_md), [
                    s.model_copy(update={"cached": True})
                    for s in cached_sources
                    if isinstance(s, RetrievedWebSource)
                ]

        md_text = ""
        sources: list[RetrievedWebSource] = []
        gemini_conn = self._resolve_data_plane_gemini_connection(web_connection_id)
        if gemini_conn is not None:
            try:
                md_text, sources = await self._search_via_gemini_grounding(
                    clean_query,
                    conn=gemini_conn,
                    config=config,
                )
            except Exception as exc:
                logger.warning(
                    "Gemini Google Search grounding failed; using lightweight fallback: %s",
                    exc,
                )
                md_text, sources = "", []

        if not md_text:
            md_text, sources = await self._search_via_duckduckgo_fallback(
                clean_query,
                config=config,
            )

        if md_text:
            self._cache.set(cache_key, (md_text, sources), ttl_seconds=config.cache_ttl_seconds)
        return md_text, sources

    async def _is_fetched_markdown_complete(
        self,
        *,
        site_id: str,
        widget_id: str,
        fetched_markdown: str,
        visitor_input: str,
        criteria_labels: list[str],
        decision_connection_id: str | None,
        client_ip: str | None,
        rate_limit_per_min: int | None,
    ) -> bool:
        """Fast 0-output-token System 1 noul check deciding whether web search enrichment is needed."""
        if len(fetched_markdown.strip()) < _MIN_COMPLETE_MARKDOWN_CHARS:
            return False

        crit_summary = ", ".join(c[:60] for c in criteria_labels[:12] if c.strip()) or "requested information"
        q = DecisionQuestionSpec(
            question_id="context_completeness",
            type=DecisionQuestionType.NOUL,
            instructions=(
                f"Does the fetched page content provide enough concrete factual details to evaluate "
                f"or answer all of these aspects: {crit_summary}?"
            ),
            noul_true_description="The fetched page contains sufficient concrete specs/facts for almost all listed aspects.",
            noul_false_description="Key specifications, pricing, or details needed for evaluation are missing or vague.",
        )
        check_input = (
            f"Visitor query: {visitor_input[:400]}\n\n"
            f"Fetched page excerpt:\n{fetched_markdown[:3500]}"
        )
        provider = (
            None
            if decision_connection_id
            else DecisionProvider.CALIBRATED_FALLBACK
        )
        try:
            resp = await self._gateway.evaluate_decision(
                DecisionEvaluationRequest(
                    site_id=site_id,
                    widget_id=f"{widget_id}-completeness",
                    plane=InferencePlane.DATA_PLANE,
                    connection_id=decision_connection_id,
                    provider=provider,
                    input_text=check_input,
                    questions=[q],
                    use_cache=True,
                    client_ip=client_ip,
                    rate_limit_per_min_override=rate_limit_per_min,
                )
            )
            ans = resp.answers.get("context_completeness")
            if ans is None:
                return True
            return ans.winning_option.lower() == "true"
        except ProviderExecutionError:
            return True

    async def enrich_visitor_context(
        self,
        *,
        site_id: str,
        widget_id: str,
        config: WebContextSubmodulesConfig,
        visitor_text: str,
        structured_inputs: dict[str, Any] | None = None,
        criteria_labels: list[str] | None = None,
        web_connection_id: str | None = None,
        decision_connection_id: str | None = None,
        client_ip: str | None = None,
        rate_limit_per_min: int | None = None,
    ) -> WebEnrichmentResult:
        """Orchestrate Submodule 1 (safe URL fetch) -> System 1 completeness check -> Submodule 2 (search)."""
        if not config.enable_url_fetch and not config.enable_web_search:
            return WebEnrichmentResult()

        sections: list[str] = []
        sources: list[RetrievedWebSource] = []
        fetched_md = ""
        candidate_url = _extract_candidate_url(visitor_text, structured_inputs)

        if config.enable_url_fetch and candidate_url:
            try:
                fetched_md, url_src = await self.fetch_url_markdown(
                    candidate_url,
                    config=config,
                )
                if fetched_md and url_src is not None:
                    sections.append(f"[Fetched URL: {url_src.url}]\n{fetched_md}")
                    sources.append(url_src)
            except UnsafeUrlError as exc:
                logger.info("Rejected unsafe visitor URL on site='%s': %s", site_id, exc)

        should_search = False
        if config.enable_web_search:
            if (
                not candidate_url
                or not fetched_md
                or len(fetched_md.strip()) < _MIN_COMPLETE_MARKDOWN_CHARS
            ):
                should_search = True
            elif config.completeness_check_enabled:
                is_complete = await self._is_fetched_markdown_complete(
                    site_id=site_id,
                    widget_id=widget_id,
                    fetched_markdown=fetched_md,
                    visitor_input=visitor_text,
                    criteria_labels=criteria_labels or [],
                    decision_connection_id=decision_connection_id,
                    client_ip=client_ip,
                    rate_limit_per_min=rate_limit_per_min,
                )
                should_search = not is_complete

        if should_search:
            query = _build_clean_search_query(
                visitor_text,
                structured_inputs,
                missing_hints=criteria_labels,
            )
            if not query and candidate_url:
                query = urlparse(candidate_url).path.replace("/", " ").replace("-", " ").strip()[:180]
            if query:
                search_md, search_sources = await self.web_search_enrich(
                    query,
                    config=config,
                    web_connection_id=web_connection_id,
                )
                if search_md:
                    sections.append(f"[Web Search Enrichment]\n{search_md}")
                existing_urls = {s.url for s in sources}
                for src in search_sources:
                    if src.url not in existing_urls:
                        sources.append(src)
                        existing_urls.add(src.url)

        if not sections and not sources:
            return WebEnrichmentResult()

        merged = DataPlaneGuardrailService.scrub_output(
            sanitize_untrusted_web_text(
                "\n\n".join(sections),
                max_chars=_MAX_TOTAL_MERGED_CHARS,
            )
        )
        summary = DataPlaneGuardrailService.scrub_output(merged[:1400]).strip() if merged else None
        return WebEnrichmentResult(
            merged_context=merged,
            extracted_summary=summary,
            sources=sources,
            used=True,
        )
