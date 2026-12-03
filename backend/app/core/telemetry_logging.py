"""Structured JSON logging for GCP Cloud Logging and X-Cloud-Trace-Context correlation."""

from __future__ import annotations

import json
import logging
import sys
from contextvars import ContextVar
from datetime import UTC, datetime
from typing import Any

trace_context_var: ContextVar[str | None] = ContextVar("awb_trace_id", default=None)

_LEVEL_TO_CLOUD_SEVERITY: dict[str, str] = {
    "DEBUG": "DEBUG",
    "INFO": "INFO",
    "WARNING": "WARNING",
    "ERROR": "ERROR",
    "CRITICAL": "CRITICAL",
}


def extract_trace_id(header_value: str | None) -> str | None:
    """Extract the 32-char trace ID from GCP X-Cloud-Trace-Context header."""
    if not header_value:
        return None
    raw = header_value.strip().split("/", 1)[0].split(";", 1)[0].strip()
    if not raw or len(raw) > 64:
        return None
    return raw


class CloudLoggingJsonFormatter(logging.Formatter):
    """Emit single-line JSON payloads compatible with Cloud Run / Cloud Logging."""

    def __init__(self, *, gcp_project_id: str = "") -> None:
        super().__init__()
        self._gcp_project_id = gcp_project_id.strip()

    def format(self, record: logging.LogRecord) -> str:
        payload: dict[str, Any] = {
            "severity": _LEVEL_TO_CLOUD_SEVERITY.get(record.levelname, "INFO"),
            "message": record.getMessage(),
            "logger": record.name,
            "timestamp": datetime.fromtimestamp(record.created, tz=UTC).isoformat(),
        }
        trace_id = trace_context_var.get()
        if trace_id and self._gcp_project_id and self._gcp_project_id != "local-dev-project":
            payload["logging.googleapis.com/trace"] = (
                f"projects/{self._gcp_project_id}/traces/{trace_id}"
            )
        elif trace_id:
            payload["trace_id"] = trace_id

        awb_event = getattr(record, "awb_event", None)
        if isinstance(awb_event, dict):
            for key, value in awb_event.items():
                if key not in payload and value is not None:
                    payload[key] = value

        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)

        return json.dumps(payload, ensure_ascii=False, default=str)


def configure_structured_logging(
    *,
    gcp_project_id: str = "",
    log_level: str = "INFO",
    enabled: bool = True,
) -> None:
    """Attach CloudLoggingJsonFormatter to the root logger when enabled."""
    if not enabled:
        return
    root_logger = logging.getLogger()
    level = getattr(logging, log_level.strip().upper(), logging.INFO)
    root_logger.setLevel(level)

    for handler in root_logger.handlers:
        if isinstance(getattr(handler, "formatter", None), CloudLoggingJsonFormatter):
            return

    stream_handler = logging.StreamHandler(sys.stdout)
    stream_handler.setLevel(level)
    stream_handler.setFormatter(CloudLoggingJsonFormatter(gcp_project_id=gcp_project_id))
    root_logger.handlers = [stream_handler]
