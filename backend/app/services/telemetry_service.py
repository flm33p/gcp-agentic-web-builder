"""Cookieless telemetry, structured Cloud Logging emission, Firestore TTL dual-write, and Telegram alerts."""

from __future__ import annotations

import hashlib
import hmac
import logging
import re
import time
import uuid
from collections import deque
from datetime import UTC, datetime, timedelta
from typing import TYPE_CHECKING, Any

from fastapi import Request

from app.core.config import Settings
from app.core.exceptions import RateLimitExceededError
from app.core.security import extract_client_ip
from app.schemas.api import (
    AdminSettingsPayload,
    TelemetryEventItem,
    TelemetryEventsResponse,
    TelemetrySiteCounters,
    TelemetrySummaryResponse,
)
from app.schemas.common import TelemetryEventType, parse_utc_iso
from app.services.guardrail_service import DataPlaneGuardrailService

if TYPE_CHECKING:
    from app.services.secret_vault_service import SecretVaultService
    from app.services.site_service import FirestoreRepository
    from app.services.telegram_service import TelegramNotifier

logger = logging.getLogger("awb.telemetry")

_TELEMETRY_EVENTS_COLLECTION = "_telemetry_events"
_TELEMETRY_DAILY_COLLECTION = "_telemetry_daily"
_MAX_TEXT_CHARS = 1500
_MAX_MEMORY_EVENTS = 500
_TTL_DAYS = 30
_COUNTRY_RE = re.compile(r"^[A-Z]{2}$")
_BOT_UA_RE = re.compile(
    r"(bot|crawler|spider|slurp|curl|wget|python-requests|httpx|aiohttp|urllib"
    r"|go-http-client|java/|okhttp|axios|node-fetch|undici|scrapy|httpclient"
    r"|libwww|lwp-|postman|insomnia|lighthouse|pagespeed|headless"
    r"|facebookexternalhit|linkedinbot|slackbot|whatsapp|twitterbot|discordbot"
    r"|telegrambot|applebot|bingpreview|safelinks|uptime|monitoring|check_http"
    r"|anthropic|chatgpt-user|perplexity|ccbot|bytespider|petalbot|ahrefs|semrush"
    r"|mj12|dotbot|yandex|baiduspider|duckduckgo|playwright|puppeteer|selenium"
    r"|phantomjs|zgrab|censys|shodan|masscan|nuclei|nikto|sqlmap|wpscan)",
    re.IGNORECASE,
)
_BARE_RUNTIME_UA_RE = re.compile(r"^(?:node|undici)(?:/[\d.]+)?$", re.IGNORECASE)
_MODERN_SEC_FETCH_UA_RE = re.compile(
    r"\b(?:(?:Chrome|Edg)/(?:8\d|9\d|[1-9]\d{2,})|Firefox/(?:9\d|[1-9]\d{2,}))\b",
    re.IGNORECASE,
)
_PREFETCH_PURPOSES = frozenset({"prefetch", "prerender", "preview"})
_AUTOMATED_FETCH_DESTS = frozenset({"script", "style", "font", "worker"})
_DOWNLOAD_DEDUP_WINDOW_SECONDS = 300.0
_DOWNLOAD_ALERT_PER_ASSET_COOLDOWN_SECONDS = 900.0
_MAX_RECENT_DOWNLOAD_KEYS = 2048
_MOBILE_UA_RE = re.compile(
    r"(mobile|android|iphone|ipad|ipod|blackberry|windows phone)",
    re.IGNORECASE,
)


def _truncate_and_scrub(raw: str | None) -> str | None:
    if raw is None:
        return None
    cleaned = raw.strip()
    if not cleaned:
        return None
    scrubbed = DataPlaneGuardrailService.scrub_output(cleaned)
    if len(scrubbed) > _MAX_TEXT_CHARS:
        return f"{scrubbed[: _MAX_TEXT_CHARS - 3]}..."
    return scrubbed


def _extract_country(request: Request | None) -> str:
    if request is None:
        return ""
    raw = (request.headers.get("cf-ipcountry") or "").strip().upper()
    if not raw or raw in {"XX", "T1"} or not _COUNTRY_RE.match(raw):
        return ""
    return raw


def _is_prefetch_request(request: Request | None) -> bool:
    if request is None:
        return False
    for header_name in ("sec-purpose", "purpose", "x-purpose", "x-moz"):
        raw = (request.headers.get(header_name) or "").strip().lower()
        if raw and any(tok in raw for tok in _PREFETCH_PURPOSES):
            return True
    return False


def _is_suspected_automated_media_request(request: Request | None) -> bool:
    if request is None:
        return False
    fetch_dest = (request.headers.get("sec-fetch-dest") or "").strip().lower()
    if fetch_dest in _AUTOMATED_FETCH_DESTS:
        return True
    fetch_site = (request.headers.get("sec-fetch-site") or "").strip().lower()
    fetch_mode = (request.headers.get("sec-fetch-mode") or "").strip().lower()
    if fetch_site == "cross-site" and fetch_mode == "no-cors":
        return True
    ua = (request.headers.get("user-agent") or "").strip()
    if not ua or not _MODERN_SEC_FETCH_UA_RE.search(ua):
        return False
    referer = (request.headers.get("referer") or "").strip().lower()
    forwarded_proto = (request.headers.get("x-forwarded-proto") or "").strip().lower()
    has_https_or_cf = (
        referer.startswith("https://")
        or forwarded_proto.startswith("https")
        or bool((request.headers.get("cf-connecting-ip") or "").strip())
        or bool((request.headers.get("cf-ipcountry") or "").strip())
        or bool((request.headers.get("x-awb-origin-verify") or "").strip())
    )
    return has_https_or_cf and not fetch_site and not fetch_mode


def _classify_device(request: Request | None) -> str:
    if request is None:
        return "unknown"
    ua = (request.headers.get("user-agent") or "").strip()
    if not ua:
        return "unknown"
    if _BOT_UA_RE.search(ua) or _BARE_RUNTIME_UA_RE.match(ua):
        return "bot"
    if _MOBILE_UA_RE.search(ua):
        return "mobile"
    return "desktop"


class TelemetryService:
    """Cookieless observability service with Cloud Logging JSON + Firestore 30d TTL + Telegram."""

    def __init__(
        self,
        settings: Settings,
        *,
        firestore: FirestoreRepository,
        vault_service: SecretVaultService,
        telegram: TelegramNotifier,
    ) -> None:
        self._settings = settings
        self._firestore = firestore
        self._vault_service = vault_service
        self._telegram = telegram
        self._events: deque[TelemetryEventItem] = deque(maxlen=_MAX_MEMORY_EVENTS)
        self._daily_counters: dict[tuple[str, str], dict[str, int]] = {}
        self._daily_visitors: dict[tuple[str, str], set[str]] = {}
        self._last_alert_monotonic: dict[tuple[str, str], float] = {}
        self._last_download_asset_alert_monotonic: dict[tuple[str, str, str], float] = {}
        self._beacon_rate_windows: dict[str, deque[float]] = {}
        self._media_rate_windows: dict[str, deque[float]] = {}
        self._recent_downloads: dict[tuple[str, str, str], float] = {}

    def should_record_media_download(
        self,
        *,
        site_id: str,
        visitor_hash: str,
        asset_id: str,
        request: Request | None = None,
        window_seconds: float = _DOWNLOAD_DEDUP_WINDOW_SECONDS,
    ) -> bool:
        """Filter out non-GET, prefetch/prerender, bot, and duplicate download hits."""
        if request is not None:
            method = getattr(request, "method", "GET")
            if isinstance(method, str) and method.upper() != "GET":
                return False
            if _is_prefetch_request(request):
                return False
            if _classify_device(request) == "bot":
                return False
            if _is_suspected_automated_media_request(request):
                return False
        return not self.is_recent_download(
            site_id=site_id,
            visitor_hash=visitor_hash,
            asset_id=asset_id,
            window_seconds=window_seconds,
        )

    def is_recent_download(
        self,
        *,
        site_id: str,
        visitor_hash: str,
        asset_id: str,
        window_seconds: float = _DOWNLOAD_DEDUP_WINDOW_SECONDS,
    ) -> bool:
        """Return True if the same visitor already logged a download for this asset recently."""
        clean_asset = (asset_id or "").strip().lower()
        if not clean_asset:
            return False
        now_mono = time.monotonic()
        last = self._recent_downloads.get((site_id, visitor_hash, clean_asset))
        return last is not None and (now_mono - last) < window_seconds

    def mark_download_recorded(
        self,
        *,
        site_id: str,
        visitor_hash: str,
        asset_id: str,
    ) -> None:
        """Record a visitor+asset download timestamp for short-window deduplication."""
        clean_asset = (asset_id or "").strip().lower()
        if not clean_asset:
            return
        now_mono = time.monotonic()
        self._recent_downloads[(site_id, visitor_hash, clean_asset)] = now_mono
        if len(self._recent_downloads) > _MAX_RECENT_DOWNLOAD_KEYS:
            cutoff = now_mono - _DOWNLOAD_DEDUP_WINDOW_SECONDS
            stale_keys = [k for k, ts in self._recent_downloads.items() if ts < cutoff]
            for k in stale_keys:
                self._recent_downloads.pop(k, None)
            while len(self._recent_downloads) > _MAX_RECENT_DOWNLOAD_KEYS:
                oldest = next(iter(self._recent_downloads))
                self._recent_downloads.pop(oldest, None)

    def anonymize_visitor_ip(
        self, client_ip: str, *, now: datetime | None = None
    ) -> str:
        """Compute a daily rotating HMAC-SHA256 visitor hash without storing plaintext IPs."""
        ts = now or datetime.now(UTC)
        day_salt = ts.astimezone(UTC).strftime("%Y-%m-%d")
        secret_material = f"{self._settings.secret_vault_key}:{day_salt}".encode()
        digest = hmac.new(
            secret_material,
            (client_ip or "anonymous").strip().encode(),
            hashlib.sha256,
        ).hexdigest()
        return digest[:16]

    def check_beacon_rate_limit(
        self, visitor_hash: str, *, limit_per_min: int = 60
    ) -> None:
        """Protect public /events beacon endpoint against floods."""
        now_mono = time.monotonic()
        cutoff = now_mono - 60.0
        bucket = self._beacon_rate_windows.setdefault(visitor_hash, deque())
        while bucket and bucket[0] < cutoff:
            bucket.popleft()
        if len(bucket) >= limit_per_min:
            raise RateLimitExceededError(
                "Visitor telemetry beacon rate limit exceeded.",
                details={"limit_per_min": limit_per_min},
            )
        bucket.append(now_mono)
        if len(self._beacon_rate_windows) > 2048:
            # Trim oldest keys when memory cache grows
            stale_keys = [
                key
                for key, dq in list(self._beacon_rate_windows.items())
                if not dq or dq[-1] < cutoff
            ]
            for key in stale_keys[:512]:
                self._beacon_rate_windows.pop(key, None)

    def check_media_rate_limit(
        self,
        visitor_hash: str,
        *,
        is_download: bool = False,
        limit_per_min: int | None = None,
    ) -> None:
        """Protect public /media/{asset_id} endpoints against automated scraping floods."""
        effective_limit = (
            limit_per_min
            if limit_per_min is not None
            else (20 if is_download else 90)
        )
        bucket_key = f"{'dl' if is_download else 'media'}:{visitor_hash}"
        now_mono = time.monotonic()
        cutoff = now_mono - 60.0
        bucket = self._media_rate_windows.setdefault(bucket_key, deque())
        while bucket and bucket[0] < cutoff:
            bucket.popleft()
        if len(bucket) >= effective_limit:
            raise RateLimitExceededError(
                "Media download rate limit exceeded. Please try again shortly.",
                details={
                    "limit_per_min": effective_limit,
                    "scope": "download" if is_download else "media",
                },
            )
        bucket.append(now_mono)
        if len(self._media_rate_windows) > 2048:
            stale_keys = [
                key
                for key, dq in list(self._media_rate_windows.items())
                if not dq or dq[-1] < cutoff
            ]
            for key in stale_keys[:512]:
                self._media_rate_windows.pop(key, None)

    def _emit_structured_log(self, event: TelemetryEventItem) -> None:
        log_payload: dict[str, Any] = {
            "event_type": event.event_type.value,
            "event_id": event.event_id,
            "site_id": event.site_id,
            "visitor_hash": event.visitor_hash,
            "country": event.country or None,
            "device_type": event.device_type,
            "path": event.path or None,
            "widget_id": event.widget_id,
            "asset_id": event.asset_id,
            "asset_kind": event.asset_kind,
            "engine_used": event.engine_used,
            "provider": event.provider_used,
            "model": event.model_used,
            "cached": event.cached,
            "latency_ms": event.latency_ms,
            "input_tokens": event.input_tokens,
            "output_tokens": event.output_tokens,
            "status_code": event.status_code,
            "detail": event.detail,
        }
        if event.prompt_text is not None:
            log_payload["prompt"] = event.prompt_text
        if event.response_text is not None:
            log_payload["response"] = event.response_text

        summary_msg = (
            f"telemetry.{event.event_type.value} site={event.site_id} "
            f"visitor={event.visitor_hash}"
        )
        if event.asset_kind or event.asset_id:
            summary_msg += f" asset={event.asset_kind or ''}:{event.asset_id or ''}"
        if event.widget_id:
            summary_msg += f" widget={event.widget_id}"
        if event.latency_ms is not None:
            summary_msg += f" latency_ms={event.latency_ms}"

        logger.info(summary_msg, extra={"awb_event": log_payload})

    def _update_in_memory_aggregates(
        self, event: TelemetryEventItem
    ) -> dict[str, int]:
        day_str = event.timestamp.astimezone(UTC).strftime("%Y-%m-%d")
        key = (event.site_id, day_str)
        counters = self._daily_counters.setdefault(
            key,
            {
                "pageviews": 0,
                "downloads": 0,
                "ai_actions": 0,
                "guardrail_blocks": 0,
                "rate_limited": 0,
                "provider_errors": 0,
                "input_tokens": 0,
                "output_tokens": 0,
                "cache_hits": 0,
            },
        )
        if event.event_type == TelemetryEventType.PAGEVIEW:
            counters["pageviews"] += 1
        elif event.event_type == TelemetryEventType.DOWNLOAD:
            counters["downloads"] += 1
        elif event.event_type == TelemetryEventType.AI_ACTION:
            counters["ai_actions"] += 1
            counters["input_tokens"] += max(0, event.input_tokens)
            counters["output_tokens"] += max(0, event.output_tokens)
            if event.cached:
                counters["cache_hits"] += 1
        elif event.event_type == TelemetryEventType.GUARDRAIL_BLOCKED:
            counters["guardrail_blocks"] += 1
        elif event.event_type == TelemetryEventType.RATE_LIMITED:
            counters["rate_limited"] += 1
        elif event.event_type == TelemetryEventType.PROVIDER_ERROR:
            counters["provider_errors"] += 1

        visitors = self._daily_visitors.setdefault(key, set())
        if len(visitors) < 10000:
            visitors.add(event.visitor_hash)
        counters["unique_visitors"] = len(visitors)
        return dict(counters)

    async def _persist_to_firestore(
        self,
        event: TelemetryEventItem,
        day_counters: dict[str, int],
    ) -> None:
        if not self._firestore.is_remote_enabled():
            return
        if (
            event.event_type in {TelemetryEventType.PAGEVIEW, TelemetryEventType.DOWNLOAD}
            and event.device_type == "bot"
        ):
            return
        expire_at = event.timestamp + timedelta(days=_TTL_DAYS)
        day_str = event.timestamp.astimezone(UTC).strftime("%Y-%m-%d")
        try:
            # Always update the compact daily counters document (low write volume)
            daily_doc_id = f"{event.site_id}_{day_str}"
            await self._firestore.upsert_document(
                f"{_TELEMETRY_DAILY_COLLECTION}/{daily_doc_id}",
                {
                    "site_id": event.site_id,
                    "day": day_str,
                    "updated_at": event.timestamp,
                    "expire_at": expire_at,
                    **day_counters,
                },
            )
            # Persist individual high-value events (downloads, AI prompts/responses, security)
            if event.event_type != TelemetryEventType.PAGEVIEW:
                doc_payload = event.model_dump(mode="json")
                doc_payload["timestamp"] = event.timestamp
                doc_payload["expire_at"] = expire_at
                await self._firestore.upsert_document(
                    f"{_TELEMETRY_EVENTS_COLLECTION}/{event.event_id}",
                    doc_payload,
                )
        except Exception as exc:
            logger.warning(
                "Non-fatal telemetry Firestore write failure for event '%s': %s",
                event.event_id,
                exc,
            )

    async def _maybe_send_telegram_alert(self, event: TelemetryEventItem) -> None:
        if event.device_type == "bot" and event.event_type == TelemetryEventType.DOWNLOAD:
            return
        settings_payload: AdminSettingsPayload = self._vault_service.get_settings_payload()
        should_notify = False
        header = ""
        if event.event_type == TelemetryEventType.DOWNLOAD and settings_payload.notify_telegram_on_download:
            should_notify = True
            header = f"*Descarga registrada* `{event.site_id}`"
        elif (
            event.event_type == TelemetryEventType.GUARDRAIL_BLOCKED
            and settings_payload.notify_telegram_on_guardrail
        ):
            should_notify = True
            header = f"*Guardrail activado* `{event.site_id}`"
        elif (
            event.event_type == TelemetryEventType.AI_ACTION
            and settings_payload.notify_telegram_on_ai_action
        ):
            should_notify = True
            header = f"*Uso de IA en web pública* `{event.site_id}`"

        if not should_notify:
            return

        cooldown_seconds = max(10, settings_payload.telegram_alert_cooldown_seconds)
        cooldown_key = (event.site_id, event.event_type.value)
        now_mono = time.monotonic()
        last_sent = self._last_alert_monotonic.get(cooldown_key)
        if last_sent is not None and (now_mono - last_sent) < cooldown_seconds:
            return
        if event.event_type == TelemetryEventType.DOWNLOAD and event.asset_id:
            asset_cooldown = max(
                float(cooldown_seconds), _DOWNLOAD_ALERT_PER_ASSET_COOLDOWN_SECONDS
            )
            asset_key = (
                event.site_id,
                event.visitor_hash,
                event.asset_id.strip().lower(),
            )
            last_asset_sent = self._last_download_asset_alert_monotonic.get(asset_key)
            if last_asset_sent is not None and (now_mono - last_asset_sent) < asset_cooldown:
                return
            self._last_download_asset_alert_monotonic[asset_key] = now_mono
            if len(self._last_download_asset_alert_monotonic) > _MAX_RECENT_DOWNLOAD_KEYS:
                cutoff = now_mono - asset_cooldown
                stale_asset_keys = [
                    k
                    for k, ts in self._last_download_asset_alert_monotonic.items()
                    if ts < cutoff
                ]
                for k in stale_asset_keys:
                    self._last_download_asset_alert_monotonic.pop(k, None)
                while len(self._last_download_asset_alert_monotonic) > _MAX_RECENT_DOWNLOAD_KEYS:
                    oldest = next(iter(self._last_download_asset_alert_monotonic))
                    self._last_download_asset_alert_monotonic.pop(oldest, None)
        self._last_alert_monotonic[cooldown_key] = now_mono

        lines = [header]
        if event.country:
            lines.append(
                f"- País: `{event.country}` | Dispositivo: `{event.device_type}` | Visitante: `{event.visitor_hash[:8]}`"
            )
        else:
            lines.append(f"- Dispositivo: `{event.device_type}` | Visitante: `{event.visitor_hash[:8]}`")
        if event.asset_kind or event.asset_id:
            lines.append(f"- Archivo: `{event.asset_kind or 'asset'}` (`{event.asset_id or event.path}`)")
        if event.widget_id:
            lines.append(f"- Widget: `{event.widget_id}` ({event.provider_used or ''} / {event.model_used or ''})")
        if event.prompt_text:
            preview = event.prompt_text[:180].replace("`", "'")
            lines.append(f"- Prompt: `{preview}`")
        if event.detail:
            lines.append(f"- Detalle: `{event.detail[:180]}`")

        try:
            await self._telegram.send_alert(
                "\n".join(lines),
                event_type=f"telemetry_{event.event_type.value}",
                metadata={"site_id": event.site_id, "event_id": event.event_id},
            )
        except Exception as exc:
            logger.warning("Non-fatal telemetry Telegram alert failure: %s", exc)

    async def record_event(
        self,
        *,
        event_type: TelemetryEventType,
        site_id: str,
        request: Request | None = None,
        client_ip: str | None = None,
        path: str = "/",
        widget_id: str | None = None,
        asset_id: str | None = None,
        asset_kind: str | None = None,
        engine_used: str | None = None,
        provider_used: str | None = None,
        model_used: str | None = None,
        cached: bool = False,
        latency_ms: float | None = None,
        input_tokens: int = 0,
        output_tokens: int = 0,
        prompt_text: str | None = None,
        response_text: str | None = None,
        status_code: int | None = None,
        detail: str | None = None,
    ) -> TelemetryEventItem:
        """Record an anonymized telemetry event across Cloud Logging, Firestore TTL, and Telegram."""
        now = datetime.now(UTC)
        resolved_ip = client_ip or (extract_client_ip(request) if request is not None else "unknown")
        visitor_hash = self.anonymize_visitor_ip(resolved_ip, now=now)
        event = TelemetryEventItem(
            event_id=f"evt_{now.strftime('%Y%m%d%H%M%S')}_{uuid.uuid4().hex[:10]}",
            event_type=event_type,
            site_id=site_id,
            timestamp=now,
            visitor_hash=visitor_hash,
            country=_extract_country(request),
            device_type=_classify_device(request),
            path=(path or "/")[:300],
            widget_id=widget_id,
            asset_id=asset_id,
            asset_kind=asset_kind,
            engine_used=engine_used,
            provider_used=provider_used,
            model_used=model_used,
            cached=cached,
            latency_ms=round(latency_ms, 3) if latency_ms is not None else None,
            input_tokens=max(0, input_tokens),
            output_tokens=max(0, output_tokens),
            prompt_text=_truncate_and_scrub(prompt_text),
            response_text=_truncate_and_scrub(response_text),
            status_code=status_code,
            detail=detail[:500] if detail else None,
        )

        self._events.appendleft(event)
        if event.event_type == TelemetryEventType.DOWNLOAD and event.asset_id:
            self.mark_download_recorded(
                site_id=event.site_id,
                visitor_hash=event.visitor_hash,
                asset_id=event.asset_id,
            )
        day_counters = self._update_in_memory_aggregates(event)
        self._emit_structured_log(event)
        await self._persist_to_firestore(event, day_counters)
        await self._maybe_send_telegram_alert(event)
        return event

    async def get_summary(
        self,
        *,
        site_id: str | None = None,
        days: int = 7,
    ) -> TelemetrySummaryResponse:
        """Aggregate persistent KPIs over the requested window (1..30 days)."""
        clamped_days = max(1, min(days, 30))
        cutoff_day = (datetime.now(UTC) - timedelta(days=clamped_days - 1)).strftime("%Y-%m-%d")
        site_filter = site_id.strip() if site_id and site_id.strip() else None

        aggregated: dict[str, dict[str, int]] = {}
        unique_sum = 0

        if self._firestore.is_remote_enabled():
            try:
                docs = await self._firestore.list_documents(_TELEMETRY_DAILY_COLLECTION, page_size=200)
                for doc in docs:
                    if not isinstance(doc, dict):
                        continue
                    doc_site = str(doc.get("site_id") or "").strip()
                    doc_day = str(doc.get("day") or "").strip()
                    if not doc_site or not doc_day or doc_day < cutoff_day:
                        continue
                    if site_filter and doc_site != site_filter:
                        continue
                    bucket = aggregated.setdefault(
                        doc_site,
                        {
                            "pageviews": 0,
                            "downloads": 0,
                            "ai_actions": 0,
                            "guardrail_blocks": 0,
                            "rate_limited": 0,
                            "provider_errors": 0,
                            "input_tokens": 0,
                            "output_tokens": 0,
                            "cache_hits": 0,
                        },
                    )
                    for field in bucket:
                        bucket[field] += int(doc.get(field) or 0)
                    unique_sum += int(doc.get("unique_visitors") or 0)
            except Exception as exc:
                logger.warning("Failed to read telemetry daily summary from Firestore: %s", exc)

        if not aggregated:
            for (mem_site, mem_day), counters in self._daily_counters.items():
                if mem_day < cutoff_day:
                    continue
                if site_filter and mem_site != site_filter:
                    continue
                bucket = aggregated.setdefault(
                    mem_site,
                    {
                        "pageviews": 0,
                        "downloads": 0,
                        "ai_actions": 0,
                        "guardrail_blocks": 0,
                        "rate_limited": 0,
                        "provider_errors": 0,
                        "input_tokens": 0,
                        "output_tokens": 0,
                        "cache_hits": 0,
                    },
                )
                for field in bucket:
                    bucket[field] += int(counters.get(field) or 0)
                unique_sum += int(counters.get("unique_visitors") or 0)

        by_site = [
            TelemetrySiteCounters(site_id=s_id, **vals)
            for s_id, vals in sorted(aggregated.items(), key=lambda kv: kv[0])
        ]
        total_ai = sum(c.ai_actions for c in by_site)
        total_cache_hits = sum(c.cache_hits for c in by_site)
        cache_ratio = round(total_cache_hits / total_ai, 4) if total_ai > 0 else 0.0
        admin_settings = self._vault_service.get_settings_payload()

        return TelemetrySummaryResponse(
            window_days=clamped_days,
            total_pageviews=sum(c.pageviews for c in by_site),
            total_downloads=sum(c.downloads for c in by_site),
            total_ai_actions=total_ai,
            total_guardrail_blocks=sum(c.guardrail_blocks for c in by_site),
            total_rate_limited=sum(c.rate_limited for c in by_site),
            total_provider_errors=sum(c.provider_errors for c in by_site),
            total_input_tokens=sum(c.input_tokens for c in by_site),
            total_output_tokens=sum(c.output_tokens for c in by_site),
            cache_hit_ratio=cache_ratio,
            unique_visitors_estimate=unique_sum,
            by_site=by_site,
            grafana_dashboard_url=admin_settings.grafana_dashboard_url,
            gcp_logs_explorer_url=admin_settings.gcp_logs_explorer_url,
        )

    async def list_events(
        self,
        *,
        site_id: str | None = None,
        event_type: TelemetryEventType | None = None,
        limit: int = 50,
    ) -> TelemetryEventsResponse:
        """Return most recent telemetry events filtered by site and event_type."""
        clamped_limit = max(1, min(limit, 200))
        site_filter = site_id.strip() if site_id and site_id.strip() else None

        collected: dict[str, TelemetryEventItem] = {}
        for item in self._events:
            if site_filter and item.site_id != site_filter:
                continue
            if event_type is not None and item.event_type != event_type:
                continue
            collected[item.event_id] = item

        if self._firestore.is_remote_enabled():
            try:
                docs = await self._firestore.list_documents(_TELEMETRY_EVENTS_COLLECTION, page_size=200)
                for doc in docs:
                    if not isinstance(doc, dict):
                        continue
                    try:
                        parsed_ts = parse_utc_iso(doc.get("timestamp"))
                        if parsed_ts is None:
                            continue
                        clean_doc = {
                            k: v
                            for k, v in doc.items()
                            if k != "expire_at"
                        }
                        clean_doc["timestamp"] = parsed_ts
                        item = TelemetryEventItem.model_validate(clean_doc)
                    except Exception as exc:
                        logger.debug("Skipping malformed telemetry event doc: %s", exc)
                        continue
                    if site_filter and item.site_id != site_filter:
                        continue
                    if event_type is not None and item.event_type != event_type:
                        continue
                    collected.setdefault(item.event_id, item)
            except Exception as exc:
                logger.warning("Failed to list telemetry events from Firestore: %s", exc)

        sorted_items = sorted(
            collected.values(),
            key=lambda e: e.timestamp,
            reverse=True,
        )
        sliced = sorted_items[:clamped_limit]
        return TelemetryEventsResponse(events=sliced, total=len(sorted_items))
