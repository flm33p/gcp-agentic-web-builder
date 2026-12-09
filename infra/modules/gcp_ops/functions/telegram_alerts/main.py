"""Standalone Cloud Function v2 translating GCP Pub/Sub alerts to Telegram."""

from __future__ import annotations

import base64
import binascii
import json
import os
import urllib.error
import urllib.request
from typing import Any

try:
    import functions_framework
except ImportError:  # pragma: no cover - allows unit testing without functions-framework
    functions_framework = None


def _clean(val: Any, max_len: int = 240) -> str:
    return str(val or "").replace("`", "'").strip()[:max_len]


def _decode_pubsub_data(raw_data_b64: str) -> str:
    cleaned_b64 = (raw_data_b64 or "").strip()
    if not cleaned_b64:
        return ""
    padded = cleaned_b64 + "=" * (-len(cleaned_b64) % 4)
    try:
        return base64.b64decode(padded, validate=True).decode("utf-8", errors="replace")
    except (binascii.Error, ValueError):
        return cleaned_b64


def format_pubsub_alert(
    raw_data_b64: str,
    attributes: dict[str, str] | None = None,
) -> tuple[str, str]:
    """Decode a Cloud Monitoring or Billing Budget Pub/Sub payload for Telegram."""
    decoded_text = _decode_pubsub_data(raw_data_b64)
    parsed: dict[str, Any] | None = None
    if decoded_text.strip().startswith("{"):
        try:
            candidate = json.loads(decoded_text)
            if isinstance(candidate, dict):
                parsed = candidate
        except ValueError:
            parsed = None

    if parsed and isinstance(parsed.get("incident"), dict):
        inc = parsed["incident"]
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
        return "monitoring_incident", "\n".join(lines)

    if parsed and (
        "budgetDisplayName" in parsed
        or "costAmount" in parsed
        or "budgetAmount" in parsed
    ):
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
        message = (
            "*GCP Billing Budget Alert*\n"
            f"- Budget: `{budget_name}`\n"
            f"- Spend: `{cost} / {budget} {currency}`\n"
            f"- Threshold Exceeded: `{threshold_pct}`"
        )
        return "billing_budget", message

    payload = _clean(decoded_text or json.dumps(attributes or {}), 320) or "empty_alert"
    message = f"*GCP Ops Pub/Sub Alert*\n- Payload: `{payload}`"
    return "pubsub_ops_alert", message


def send_telegram_message(text: str, bot_token: str, chat_id: str) -> bool:
    """Send a Markdown message to Telegram using Python stdlib HTTP client."""
    token = (bot_token or "").strip()
    target_chat = (chat_id or "").strip()
    if not token or not target_chat:
        return False

    endpoint = f"https://api.telegram.org/bot{token}/sendMessage"
    body = json.dumps(
        {
            "chat_id": target_chat,
            "text": text,
            "parse_mode": "Markdown",
            "disable_web_page_preview": True,
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        endpoint,
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=10) as resp:  # nosec B310
        return 200 <= getattr(resp, "status", 200) < 300


def _cloud_event_decorator(fn):
    if functions_framework is not None:
        return functions_framework.cloud_event(fn)
    return fn


@_cloud_event_decorator
def handle_pubsub_alert(cloud_event: Any) -> None:
    """Eventarc CloudEvent entrypoint for Pub/Sub alert notifications."""
    data = getattr(cloud_event, "data", None) or {}
    message = data.get("message") if isinstance(data, dict) else {}
    if not isinstance(message, dict):
        message = {}

    raw_data_b64 = str(message.get("data") or "")
    attrs = message.get("attributes")
    attributes = attrs if isinstance(attrs, dict) else None
    _, formatted = format_pubsub_alert(raw_data_b64, attributes=attributes)

    bot_token = os.environ.get("TELEGRAM_BOT_TOKEN", "")
    chat_id = os.environ.get("TELEGRAM_CHAT_ID", "")
    if not bot_token.strip() or not chat_id.strip():
        return

    try:
        send_telegram_message(formatted, bot_token=bot_token, chat_id=chat_id)
    except urllib.error.URLError as exc:
        raise RuntimeError(f"Telegram delivery failed: {type(exc).__name__}") from exc
