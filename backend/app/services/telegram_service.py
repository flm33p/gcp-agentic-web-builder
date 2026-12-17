"""Telegram Bot operational and audit notification service."""

from __future__ import annotations

import base64
import binascii
import json
import logging
from datetime import UTC, datetime
from typing import TYPE_CHECKING, Any

import httpx

from app.core.config import Settings
from app.core.retry import execute_with_retry
from app.schemas.api import SyncSiteResponse
from app.schemas.common import SecretProviderKey
from app.schemas.site_spec import SiteSpec

if TYPE_CHECKING:
    from app.services.secret_vault_service import SecretVaultService

logger = logging.getLogger(__name__)


class TelegramNotifier:
    """Unidirectional Telegram Bot notifier with in-memory audit log."""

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
        self._max_audit_events = 500
        self.audit_log: list[dict[str, Any]] = []

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client

    def _resolve_credentials_sync(self) -> tuple[str | None, str | None]:
        if self._vault_service is not None:
            token = self._vault_service.get_secret_value(
                SecretProviderKey.TELEGRAM_BOT_TOKEN
            )
            chat_id = self._vault_service.get_secret_value(
                SecretProviderKey.TELEGRAM_CHAT_ID
            )
            return (token, chat_id)
        return (self._settings.telegram_bot_token, self._settings.telegram_chat_id)

    async def _resolve_credentials(self) -> tuple[str | None, str | None]:
        if (
            self._vault_service is not None
            and not self._vault_service.has_fresh_hydration()
        ):
            await self._vault_service.ensure_hydrated()
        return self._resolve_credentials_sync()

    def is_configured(self) -> bool:
        """Return True when both TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID are set."""
        token, chat_id = self._resolve_credentials_sync()
        return bool((token or "").strip() and (chat_id or "").strip())

    def _append_audit(
        self,
        event_type: str,
        message: str,
        delivered: bool,
        metadata: dict[str, Any] | None = None,
    ) -> None:
        self.audit_log.append(
            {
                "event_type": event_type,
                "message": message,
                "delivered": delivered,
                "timestamp": datetime.now(UTC).isoformat(),
                "metadata": metadata or {},
            }
        )
        if len(self.audit_log) > self._max_audit_events:
            self.audit_log = self.audit_log[-self._max_audit_events :]

    async def send_alert(
        self,
        message: str,
        *,
        event_type: str = "operational",
        metadata: dict[str, Any] | None = None,
    ) -> bool:
        """Send an operational alert to Telegram without interrupting caller flows."""
        token, chat_id = await self._resolve_credentials()
        if not ((token or "").strip() and (chat_id or "").strip()):
            self._append_audit(event_type, message, False, metadata)
            return False
        url = f"https://api.telegram.org/bot{token}/sendMessage"
        payload = {
            "chat_id": chat_id,
            "text": message,
            "parse_mode": "Markdown",
            "disable_web_page_preview": True,
        }

        delivered = False
        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await execute_with_retry(
                    lambda: active_client.post(url, json=payload)
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds
                ) as client:
                    resp = await execute_with_retry(
                        lambda: client.post(url, json=payload)
                    )
            delivered = resp.status_code < 400
            if not delivered:
                logger.warning(
                    "Telegram API returned status %s for event '%s'.",
                    resp.status_code,
                    event_type,
                )
        except httpx.HTTPError as exc:
            logger.warning(
                "Telegram alert delivery failed for event '%s': %s",
                event_type,
                exc,
            )

        self._append_audit(event_type, message, delivered, metadata)
        return delivered

    async def notify_site_built(self, site_spec: SiteSpec) -> bool:
        """Notify admin that a website SiteSpec has been built/published."""
        message = (
            f"*Site Built* `{site_spec.site_id}`\n"
            f"- Subdomain: `{site_spec.subdomain}`\n"
            f"- Version: `v{site_spec.version}` ({site_spec.status.value})\n"
            f"- Collections: `{len(site_spec.collections)}` | RAG Indexes: `{len(site_spec.rag_indexes)}`"
        )
        return await self.send_alert(
            message,
            event_type="site_built",
            metadata={
                "site_id": site_spec.site_id,
                "version": site_spec.version,
                "status": site_spec.status.value,
            },
        )

    async def notify_site_synced(self, sync_result: SyncSiteResponse) -> bool:
        """Notify admin after an ETag/SHA-256 synchronization run with per-source feedback."""
        has_failures = sync_result.failed_sources > 0 or bool(sync_result.failed_sections)
        header = (
            f"*Site Sync Warning* `{sync_result.site_id}`"
            if has_failures
            else f"*Site Synced* `{sync_result.site_id}`"
        )
        lines = [
            header,
            (
                f"- Checked: `{sync_result.checked_sources}` | Updated: `{sync_result.updated_sources}` "
                f"| Unchanged: `{sync_result.skipped_unchanged}` | Failed: `{sync_result.failed_sources}`"
            ),
            (
                f"- Catalog items: `{sync_result.catalog_items_upserted}` | HTML blocks: `{sync_result.patched_blocks}` "
                f"| Embeddings: `{sync_result.embeddings_recomputed}`"
            ),
        ]
        failed_details = [
            sr for sr in sync_result.source_results if sr.status == "failed"
        ]
        for sr in failed_details[:5]:
            err_label = sr.error or (f"HTTP {sr.http_status}" if sr.http_status else "error")
            lines.append(f"- Source failed: `{sr.url or sr.source_id}` ({err_label})")
        for sec in sync_result.failed_sections[:3]:
            lines.append(
                f"- Section failed: `{sec.get('section_id', '?')}` ({sec.get('reason', 'unknown')})"
            )
        message = "\n".join(lines)
        return await self.send_alert(
            message,
            event_type="site_synced",
            metadata={
                "site_id": sync_result.site_id,
                "checked_sources": sync_result.checked_sources,
                "updated_sources": sync_result.updated_sources,
                "failed_sources": sync_result.failed_sources,
                "catalog_items_upserted": sync_result.catalog_items_upserted,
                "patched_blocks": sync_result.patched_blocks,
                "embeddings_recomputed": sync_result.embeddings_recomputed,
            },
        )

    async def notify_mcp_action(self, tool_name: str, details: dict[str, Any]) -> bool:
        """Audit an external FastMCP tool execution in Telegram."""
        formatted_details = ", ".join(f"{k}={v}" for k, v in sorted(details.items()))
        message = f"*MCP Tool Executed*: `{tool_name}`\n- Details: `{formatted_details or 'none'}`"
        return await self.send_alert(
            message,
            event_type="mcp_audit",
            metadata={"tool_name": tool_name, **details},
        )

    async def notify_chaos_fault(self, reason: str) -> bool:
        """Emit an immediate fault alert during chaos engineering tests."""
        message = f"*Chaos 500 Fault Injected*\n- Reason: `{reason}`"
        return await self.send_alert(
            message,
            event_type="chaos_fault_500",
            metadata={"reason": reason},
        )

    async def notify_harness_failed(
        self,
        *,
        site_id: str,
        run_id: str,
        step_name: str,
        error_message: str,
    ) -> bool:
        """Notify admin via Telegram when a multi-step harness run fails or stops."""
        clean_err = (error_message or "unknown error").replace("`", "'")[:400]
        message = (
            f"*Harness Run Failed* `{site_id}`\n"
            f"- Run ID: `{run_id}`\n"
            f"- Step: `{step_name}`\n"
            f"- Error: `{clean_err}`"
        )
        return await self.send_alert(
            message,
            event_type="harness_failed",
            metadata={
                "site_id": site_id,
                "run_id": run_id,
                "step_name": step_name,
                "error_message": clean_err,
            },
        )

    async def notify_pubsub_ops_alert(
        self,
        *,
        raw_data_b64: str,
        attributes: dict[str, str] | None = None,
        subscription: str | None = None,
    ) -> tuple[str, bool, str]:
        """Decode a Cloud Monitoring or Billing Budget Pub/Sub push message and notify Telegram."""
        decoded_text = ""
        cleaned_b64 = (raw_data_b64 or "").strip()
        if cleaned_b64:
            padded = cleaned_b64 + "=" * (-len(cleaned_b64) % 4)
            try:
                decoded_text = base64.b64decode(padded, validate=True).decode(
                    "utf-8", errors="replace"
                )
            except (binascii.Error, ValueError):
                decoded_text = cleaned_b64

        parsed: dict[str, Any] | None = None
        if decoded_text.strip().startswith("{"):
            try:
                candidate = json.loads(decoded_text)
                if isinstance(candidate, dict):
                    parsed = candidate
            except ValueError:
                parsed = None

        def _clean(val: Any, max_len: int = 240) -> str:
            return str(val or "").replace("`", "'").strip()[:max_len]

        if parsed and isinstance(parsed.get("incident"), dict):
            inc = parsed["incident"]
            alert_kind = "monitoring_incident"
            policy = _clean(inc.get("policy_name") or "Cloud Monitoring Alert", 120)
            state = _clean(inc.get("state") or "open", 32)
            condition = _clean(inc.get("condition_name") or "", 120)
            resource = _clean(
                (inc.get("resource") or {}).get("labels", {}).get("service_name")
                or inc.get("resource_name")
                or "cloud-run",
                120,
            )
            summary = _clean(inc.get("summary") or f"{policy} ({state})", 320)
            url = _clean(inc.get("url") or "", 240)
            lines = [
                f"*GCP Monitoring Incident* (`{state}`)",
                f"- Policy: `{policy}`",
                f"- Resource: `{resource}`",
            ]
            if condition:
                lines.append(f"- Condition: `{condition}`")
            lines.append(f"- Summary: `{summary}`")
            if url:
                lines.append(f"- Console: {url}")
            message = "\n".join(lines)
        elif parsed and (
            "budgetDisplayName" in parsed
            or "costAmount" in parsed
            or "budgetAmount" in parsed
        ):
            alert_kind = "billing_budget"
            budget_name = _clean(parsed.get("budgetDisplayName") or "GCP Budget", 120)
            cost = _clean(parsed.get("costAmount", 0), 32)
            budget = _clean(parsed.get("budgetAmount", 0), 32)
            currency = _clean(parsed.get("currencyCode") or "USD", 12)
            threshold = parsed.get("alertThresholdExceeded")
            threshold_pct = (
                f"{float(threshold) * 100:.0f}%"
                if isinstance(threshold, (int, float))
                else "n/a"
            )
            summary = f"{budget_name}: {cost}/{budget} {currency} (threshold {threshold_pct})"
            message = (
                f"*GCP Billing Budget Alert*\n"
                f"- Budget: `{budget_name}`\n"
                f"- Spend: `{cost} / {budget} {currency}`\n"
                f"- Threshold Exceeded: `{threshold_pct}`"
            )
        else:
            alert_kind = "pubsub_ops_alert"
            summary = _clean(decoded_text or json.dumps(attributes or {}), 320) or "empty_alert"
            sub_label = _clean(subscription or "pubsub", 120)
            message = (
                f"*GCP Ops Pub/Sub Alert*\n"
                f"- Subscription: `{sub_label}`\n"
                f"- Payload: `{summary}`"
            )

        delivered = await self.send_alert(
            message,
            event_type=alert_kind,
            metadata={"subscription": subscription or "", "summary": summary},
        )
        return alert_kind, delivered, summary
