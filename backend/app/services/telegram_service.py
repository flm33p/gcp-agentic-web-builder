"""Telegram Bot operational and audit notification service."""

from __future__ import annotations

import logging
from datetime import UTC, datetime
from typing import TYPE_CHECKING, Any

import httpx

from app.core.config import Settings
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
        self._vault_service = vault_service
        self._max_audit_events = 500
        self.audit_log: list[dict[str, Any]] = []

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
            if self._http_client is not None:
                resp = await self._http_client.post(url, json=payload)
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds
                ) as client:
                    resp = await client.post(url, json=payload)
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
        """Notify admin after an ETag/SHA-256 synchronization run."""
        message = (
            f"*Site Synced* `{sync_result.site_id}`\n"
            f"- Checked: `{sync_result.checked_sources}` | Updated: `{sync_result.updated_sources}`\n"
            f"- Skipped unchanged: `{sync_result.skipped_unchanged}` | Recomputed embeddings: `{sync_result.embeddings_recomputed}`"
        )
        return await self.send_alert(
            message,
            event_type="site_synced",
            metadata={
                "site_id": sync_result.site_id,
                "checked_sources": sync_result.checked_sources,
                "updated_sources": sync_result.updated_sources,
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
