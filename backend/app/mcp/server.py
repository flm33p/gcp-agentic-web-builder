"""FastMCP server over SSE at /mcp/sse with Bearer auth and Telegram auditing."""

from __future__ import annotations

import hmac
import json
import sys
from types import ModuleType
from typing import Any

from mcp.server.mcpserver import MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from mcp.server.transport_security import TransportSecuritySettings
from starlette.datastructures import Headers
from starlette.requests import Request
from starlette.responses import JSONResponse, Response
from starlette.types import ASGIApp, Receive, Scope, Send

from app.core.config import Settings
from app.core.exceptions import DomainError
from app.schemas.api import SyncSiteRequest
from app.services.site_service import RAGService, SiteService, SyncService
from app.services.telegram_service import TelegramNotifier

FastMCP = MCPServer

# Compatibility shim so `from mcp.server.fastmcp import FastMCP` works with mcp >= 2.0.
if "mcp.server.fastmcp" not in sys.modules:
    _fastmcp_shim = ModuleType("mcp.server.fastmcp")
    _fastmcp_shim.FastMCP = MCPServer  # type: ignore[attr-defined]
    sys.modules["mcp.server.fastmcp"] = _fastmcp_shim


def create_mcp_server(
    site_service: SiteService,
    telegram_notifier: TelegramNotifier,
    rag_service: RAGService | None = None,
    sync_service: SyncService | None = None,
) -> FastMCP:
    """Create and configure the FastMCP server with PRD-specified tools."""
    resolved_rag = rag_service or RAGService(site_service)
    resolved_sync = sync_service or SyncService(site_service)

    mcp = FastMCP(
        name="ai-web-portfolio-engine-mcp",
        instructions=(
            "MCP server exposing site status, SiteBlueprint inspection, "
            "Firestore RAG retrieval, and ETag/SHA-256 source synchronization."
        ),
    )

    @mcp.tool()
    async def list_sites_status() -> list[dict[str, Any]]:
        """List managed websites, subdomains, statuses, and last sync timestamps."""
        response = await site_service.list_sites()
        result = [site.model_dump(mode="json") for site in response.sites]
        await telegram_notifier.notify_mcp_action(
            "list_sites_status",
            {"total": response.total},
        )
        return result

    @mcp.tool()
    async def get_site_blueprint(site_id: str) -> dict[str, Any]:
        """Return the SiteBlueprint (sections, Firestore collections, and AI bindings)."""
        try:
            blueprint = await site_service.get_blueprint(site_id)
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "get_site_blueprint",
                {"site_id": site_id, "status": "not_found"},
            )
            raise ToolError(exc.message) from exc

        await telegram_notifier.notify_mcp_action(
            "get_site_blueprint",
            {
                "site_id": site_id,
                "blueprint_id": blueprint.blueprint_id,
                "status": "ok",
            },
        )
        return blueprint.model_dump(mode="json")

    @mcp.tool()
    async def query_site_rag(
        site_id: str,
        query: str,
        top_k: int = 4,
        section_id: str | None = None,
    ) -> list[str]:
        """Run semantic vector search over a site's indexed RAG context (optionally scoped by section_id)."""
        try:
            chunks = await resolved_rag.query(
                site_id,
                query,
                top_k=top_k,
                section_id=section_id,
            )
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "query_site_rag",
                {"site_id": site_id, "top_k": top_k, "section_id": section_id or "all", "status": "not_found"},
            )
            raise ToolError(exc.message) from exc

        await telegram_notifier.notify_mcp_action(
            "query_site_rag",
            {
                "site_id": site_id,
                "top_k": top_k,
                "section_id": section_id or "all",
                "matches": len(chunks),
            },
        )
        return chunks

    @mcp.tool()
    async def get_run_trace(site_id: str) -> dict[str, Any]:
        """Return the latest persisted agentic harness run trace and checkpoints for a site."""
        try:
            trace = await site_service.get_latest_run_trace_for_site(site_id)
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "get_run_trace",
                {"site_id": site_id, "status": "not_found"},
            )
            raise ToolError(exc.message) from exc

        await telegram_notifier.notify_mcp_action(
            "get_run_trace",
            {
                "site_id": site_id,
                "run_id": trace.get("run_id", ""),
                "run_status": trace.get("status", ""),
            },
        )
        return trace

    @mcp.tool()
    async def trigger_site_sync(site_id: str, force: bool = False) -> dict[str, Any]:
        """Run ETag/SHA-256 delta check on site sources and refresh RAG embeddings."""
        try:
            sync_result = await resolved_sync.sync_site(
                site_id,
                SyncSiteRequest(force=force),
                notify_telegram=True,
            )
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "trigger_site_sync",
                {"site_id": site_id, "force": force, "status": "not_found"},
            )
            raise ToolError(exc.message) from exc

        await telegram_notifier.notify_mcp_action(
            "trigger_site_sync",
            {
                "site_id": site_id,
                "force": force,
                "updated_sources": sync_result.updated_sources,
                "embeddings_recomputed": sync_result.embeddings_recomputed,
            },
        )
        return sync_result.model_dump(mode="json")

    return mcp


class _BearerProtectedMCPASGIApp:
    """ASGI wrapper enforcing Bearer auth and supporting SSE + direct JSON-RPC POST."""

    def __init__(
        self,
        mcp_server: FastMCP,
        sse_asgi_app: ASGIApp,
        settings: Settings,
    ) -> None:
        self._mcp_server = mcp_server
        self._sse_asgi_app = sse_asgi_app
        self._settings = settings

    def _is_authorized(self, scope: Scope) -> bool:
        headers = Headers(scope=scope)
        auth_header = headers.get("authorization")
        if not auth_header:
            return False
        parts = auth_header.split(None, 1)
        if len(parts) != 2 or parts[0].lower() != "bearer":
            return False
        expected = self._settings.mcp_admin_token
        if not expected:
            return False
        return hmac.compare_digest(parts[1], expected)

    async def _handle_jsonrpc_post(self, scope: Scope, receive: Receive, send: Send) -> None:
        request = Request(scope, receive)
        try:
            payload = await request.json()
        except (ValueError, json.JSONDecodeError):
            resp = JSONResponse(
                status_code=400,
                content={
                    "jsonrpc": "2.0",
                    "id": None,
                    "error": {"code": -32700, "message": "Parse error"},
                },
            )
            await resp(scope, receive, send)
            return

        if not isinstance(payload, dict):
            resp = JSONResponse(
                status_code=400,
                content={
                    "jsonrpc": "2.0",
                    "id": None,
                    "error": {"code": -32600, "message": "Invalid Request"},
                },
            )
            await resp(scope, receive, send)
            return

        req_id = payload.get("id")
        method = payload.get("method")
        params = payload.get("params") or {}
        if not isinstance(params, dict):
            resp = JSONResponse(
                status_code=400,
                content={
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "error": {"code": -32602, "message": "Invalid params"},
                },
            )
            await resp(scope, receive, send)
            return

        if method == "initialize":
            result: dict[str, Any] = {
                "protocolVersion": "2024-11-05",
                "capabilities": {"tools": {"listChanged": False}},
                "serverInfo": {
                    "name": self._mcp_server.name,
                    "version": "0.1.0",
                },
            }
            resp = JSONResponse(content={"jsonrpc": "2.0", "id": req_id, "result": result})
            await resp(scope, receive, send)
            return

        if method == "notifications/initialized":
            resp = Response(status_code=202)
            await resp(scope, receive, send)
            return

        if method == "ping":
            resp = JSONResponse(content={"jsonrpc": "2.0", "id": req_id, "result": {}})
            await resp(scope, receive, send)
            return

        if method == "tools/list":
            tools = await self._mcp_server.list_tools()
            resp = JSONResponse(
                content={
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": {
                        "tools": [
                            tool.model_dump(mode="json", by_alias=True, exclude_none=True)
                            for tool in tools
                        ]
                    },
                }
            )
            await resp(scope, receive, send)
            return

        if method == "tools/call":
            tool_name = params.get("name")
            arguments = params.get("arguments") or {}
            if not isinstance(tool_name, str) or not tool_name or not isinstance(arguments, dict):
                resp = JSONResponse(
                    status_code=400,
                    content={
                        "jsonrpc": "2.0",
                        "id": req_id,
                        "error": {"code": -32602, "message": "Invalid tool params"},
                    },
                )
                await resp(scope, receive, send)
                return

            try:
                call_result = await self._mcp_server.call_tool(tool_name, arguments)
                result_payload = call_result.model_dump(
                    mode="json", by_alias=True, exclude_none=True
                )
            except ToolError as exc:
                result_payload = {
                    "content": [{"type": "text", "text": str(exc)}],
                    "isError": True,
                }
            resp = JSONResponse(content={"jsonrpc": "2.0", "id": req_id, "result": result_payload})
            await resp(scope, receive, send)
            return

        resp = JSONResponse(
            content={
                "jsonrpc": "2.0",
                "id": req_id,
                "error": {
                    "code": -32601,
                    "message": f"Method not found: {method}",
                },
            }
        )
        await resp(scope, receive, send)

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self._sse_asgi_app(scope, receive, send)
            return

        if not self._is_authorized(scope):
            unauth = JSONResponse(
                status_code=401,
                content={
                    "error": "unauthorized_admin",
                    "message": "Invalid or missing Admin Bearer token.",
                    "details": {},
                },
                headers={"WWW-Authenticate": "Bearer"},
            )
            await unauth(scope, receive, send)
            return

        path = scope.get("path", "")
        method = scope.get("method", "GET").upper()
        normalized_path = path.rstrip("/")
        if method == "POST" and (
            normalized_path.endswith("/sse") or normalized_path in {"", "/mcp"}
        ):
            await self._handle_jsonrpc_post(scope, receive, send)
            return

        await self._sse_asgi_app(scope, receive, send)


def create_mcp_asgi_app(mcp_server: FastMCP, settings: Settings) -> ASGIApp:
    """Wrap FastMCP SSE app in mandatory Bearer authentication and JSON-RPC POST support."""
    sse_app = mcp_server.sse_app(
        sse_path="/sse",
        message_path="/messages/",
        transport_security=TransportSecuritySettings(enable_dns_rebinding_protection=False),
    )
    return _BearerProtectedMCPASGIApp(mcp_server, sse_app, settings)
