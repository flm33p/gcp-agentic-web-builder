"""Local Stdio-to-HTTP JSON-RPC bridge for awb-backend's OIDC-protected /mcp/ endpoint.

Reads newline-delimited JSON-RPC 2.0 messages from stdin, attaches a fresh
Google OIDC ID token via gcloud (or AWB_MCP_ID_TOKEN), forwards requests to
AWB_MCP_URL, and writes compact single-line JSON-RPC responses to stdout.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

DEFAULT_MCP_URL = "http://localhost:8080/mcp/"
TOKEN_TTL_SECONDS = 50 * 60


def _derive_audience(mcp_url: str) -> str:
    parsed = urllib.parse.urlparse(mcp_url)
    if parsed.scheme and parsed.netloc:
        return f"{parsed.scheme}://{parsed.netloc}"
    return mcp_url.rstrip("/")


def _find_gcloud() -> str | None:
    for candidate_name in ("gcloud", "gcloud.cmd"):
        found = shutil.which(candidate_name)
        if found:
            return found

    env_candidates = [
        Path(os.environ.get("LOCALAPPDATA", ""))
        / "Google"
        / "Cloud SDK"
        / "google-cloud-sdk"
        / "bin"
        / "gcloud.cmd",
        Path(os.environ.get("ProgramFiles", ""))
        / "Google"
        / "Cloud SDK"
        / "google-cloud-sdk"
        / "bin"
        / "gcloud.cmd",
        Path(os.environ.get("ProgramFiles(x86)", ""))
        / "Google"
        / "Cloud SDK"
        / "google-cloud-sdk"
        / "bin"
        / "gcloud.cmd",
    ]
    for path in env_candidates:
        if path.is_file():
            return str(path)
    return None


class TokenProvider:
    """Resolves and caches Google OIDC ID tokens for Cloud Run."""

    def __init__(self, audience: str, impersonate_sa: str | None = None) -> None:
        self._audience = audience
        self._impersonate_sa = (impersonate_sa or "").strip()
        self._cached_token: str | None = None
        self._cached_at: float = 0.0

    def get_token(self, *, force_refresh: bool = False) -> str:
        static_token = os.environ.get("AWB_MCP_ID_TOKEN", "").strip()
        if static_token:
            return static_token

        now = time.monotonic()
        if (
            not force_refresh
            and self._cached_token
            and (now - self._cached_at) < TOKEN_TTL_SECONDS
        ):
            return self._cached_token

        gcloud = _find_gcloud()
        if not gcloud:
            raise RuntimeError(
                "gcloud CLI not found. Install Google Cloud SDK or set AWB_MCP_ID_TOKEN."
            )

        commands: list[list[str]] = []
        if self._impersonate_sa:
            commands.append(
                [
                    gcloud,
                    "auth",
                    "print-identity-token",
                    f"--impersonate-service-account={self._impersonate_sa}",
                    f"--audiences={self._audience}",
                    "--include-email",
                ]
            )
        else:
            commands.append(
                [
                    gcloud,
                    "auth",
                    "print-identity-token",
                    f"--audiences={self._audience}",
                ]
            )
            commands.append([gcloud, "auth", "print-identity-token"])

        last_err = ""
        for cmd in commands:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                check=False,
                timeout=30,
            )
            token = proc.stdout.strip()
            if proc.returncode == 0 and token.count(".") == 2:
                self._cached_token = token
                self._cached_at = now
                return token
            last_err = proc.stderr.strip() or proc.stdout.strip() or f"exit {proc.returncode}"

        raise RuntimeError(f"Failed to obtain Google OIDC ID token via gcloud: {last_err}")


def _write_json_line(payload: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, separators=(",", ":"), ensure_ascii=False) + "\n")
    sys.stdout.flush()


def _jsonrpc_error(req_id: Any, code: int, message: str) -> dict[str, Any]:
    return {
        "jsonrpc": "2.0",
        "id": req_id,
        "error": {"code": code, "message": message},
    }


def _post_jsonrpc(
    mcp_url: str,
    body_bytes: bytes,
    token_provider: TokenProvider,
) -> tuple[int, str]:
    for attempt in range(2):
        token = token_provider.get_token(force_refresh=(attempt == 1))
        req = urllib.request.Request(
            mcp_url,
            data=body_bytes,
            method="POST",
            headers={
                "Content-Type": "application/json",
                "Accept": "application/json",
                "Authorization": f"Bearer {token}",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                return resp.status, resp.read().decode("utf-8", errors="replace")
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", errors="replace")
            if exc.code == 401 and attempt == 0 and not os.environ.get("AWB_MCP_ID_TOKEN", "").strip():
                continue
            raise RuntimeError(f"HTTP {exc.code} from {mcp_url}: {detail}") from exc
    raise RuntimeError(f"Unauthorized (401) from {mcp_url} after token refresh.")


def _configure_stdio_utf8() -> None:
    """Ensure stdin/stdout/stderr use UTF-8 on Windows to avoid charmap errors."""
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(encoding="utf-8", errors="replace")
            except (OSError, ValueError):
                pass


def main() -> int:
    _configure_stdio_utf8()
    mcp_url = os.environ.get("AWB_MCP_URL", DEFAULT_MCP_URL).strip() or DEFAULT_MCP_URL
    audience = os.environ.get("AWB_MCP_AUDIENCE", "").strip() or _derive_audience(mcp_url)
    impersonate_sa = os.environ.get("AWB_MCP_IMPERSONATE_SA", "").strip() or None
    token_provider = TokenProvider(audience=audience, impersonate_sa=impersonate_sa)

    for raw_line in sys.stdin:
        line = raw_line.strip()
        if not line:
            continue

        try:
            msg = json.loads(line)
        except json.JSONDecodeError as exc:
            _write_json_line(_jsonrpc_error(None, -32700, f"Parse error: {exc}"))
            continue

        has_id = isinstance(msg, dict) and "id" in msg and msg["id"] is not None
        req_id = msg.get("id") if isinstance(msg, dict) else None

        try:
            status, response_text = _post_jsonrpc(
                mcp_url,
                line.encode("utf-8"),
                token_provider,
            )
            if status == 202 or not has_id or not response_text.strip():
                continue
            parsed_resp = json.loads(response_text)
            _write_json_line(parsed_resp)
        except Exception as exc:
            if has_id:
                _write_json_line(_jsonrpc_error(req_id, -32000, str(exc)))
            else:
                sys.stderr.write(f"[mcp-bridge] {exc}\n")
                sys.stderr.flush()

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
