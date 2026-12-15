"""FastMCP server over SSE at /mcp/sse with Cloud Run IAM / Google OIDC auth and Telegram auditing."""

from __future__ import annotations

import json
import sys
from types import ModuleType
from typing import TYPE_CHECKING, Any
from urllib.parse import urlparse

from mcp.server.mcpserver import MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from mcp.server.transport_security import (
    TransportSecurityMiddleware,
    TransportSecuritySettings,
)
from pydantic import ValidationError
from starlette.datastructures import Headers
from starlette.requests import Request
from starlette.responses import JSONResponse, Response
from starlette.types import ASGIApp, Receive, Scope, Send

from app.core.config import Settings
from app.core.exceptions import DomainError, UnauthorizedAdminError
from app.core.security import verify_control_plane_oidc_token
from app.schemas.api import (
    BuildSiteRequest,
    CatalogDeleteRef,
    CreateSiteEditProposalRequest,
    PlanSiteRequest,
    ProposedBlockPatch,
    ProposedCatalogUpsert,
    SyncSiteRequest,
)
from app.schemas.blueprint import ContextSource
from app.schemas.common import (
    DeploymentTarget,
    EditProposalStatus,
    PlannedSectionType,
    StyleTheme,
)
from app.services.gcp_auth import GoogleOidcTokenVerifier
from app.services.planner_service import PlannerService
from app.services.site_service import RAGService, SiteService, SyncService
from app.services.telegram_service import TelegramNotifier

if TYPE_CHECKING:
    from app.services.secret_vault_service import SecretVaultService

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
    planner_service: PlannerService | None = None,
    vault_service: SecretVaultService | None = None,
) -> FastMCP:
    """Create and configure the FastMCP server with read/sync, run trace, and additive creation tools."""
    resolved_rag = rag_service or RAGService(site_service)
    resolved_sync = sync_service or SyncService(site_service)
    resolved_vault = vault_service or site_service.vault_service
    resolved_planner = planner_service or PlannerService(
        settings=site_service.settings,
        gateway=site_service.gateway,
        site_service=site_service,
        vault_service=resolved_vault,
    )

    mcp = FastMCP(
        name="ai-web-portfolio-engine-mcp",
        instructions=(
            "MCP server exposing site status, SiteBlueprint/SiteSpec inspection, "
            "catalog listing, Firestore RAG retrieval, harness run traces, ETag/SHA-256 sync, "
            "strictly additive plan_site / create_site creation tools, and "
            "propose_site_edit / list_edit_proposals (requiring manual approval in studio.)."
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

    @mcp.tool()
    async def plan_site(
        site_id: str,
        site_title: str,
        goal_prompt: str,
        subdomain: str | None = None,
        preferred_theme: str = "bento",
        deployment_target: str = "gcp_primary",
        sources: list[dict[str, Any]] | None = None,
        requested_sections: list[str] | None = None,
        show_theme_selector: bool = True,
        style_id: str | None = None,
        creation_connection_id: str | None = None,
        web_connection_id: str | None = None,
        decision_connection_id: str | None = None,
    ) -> dict[str, Any]:
        """Generate a new SiteBlueprint additively (never edits or overwrites existing sites or plans)."""
        clean_site_id = site_id.strip()
        plans_listing = await site_service.list_plans()
        has_existing_plan = (
            clean_site_id in site_service.registry.blueprints
            or any(p.site_id == clean_site_id for p in plans_listing.plans)
        )
        sites_listing = await site_service.list_sites()
        has_existing_site = (
            clean_site_id in site_service.registry.specs
            or any(s.site_id == clean_site_id for s in sites_listing.sites)
        )
        if has_existing_plan or has_existing_site:
            await telegram_notifier.notify_mcp_action(
                "plan_site",
                {"site_id": clean_site_id, "status": "rejected_existing"},
            )
            raise ToolError(
                f"Site '{clean_site_id}' already exists; MCP plan_site is strictly additive "
                "and cannot edit or overwrite existing plans."
            )

        try:
            parsed_sources = [
                ContextSource.model_validate(item) for item in (sources or [])
            ]
            parsed_sections = [
                PlannedSectionType(sec) for sec in (requested_sections or [])
            ]
            request = PlanSiteRequest(
                site_id=clean_site_id,
                subdomain=subdomain,
                site_title=site_title,
                goal_prompt=goal_prompt,
                preferred_theme=StyleTheme(preferred_theme),
                style_id=style_id,
                show_theme_selector=show_theme_selector,
                deployment_target=DeploymentTarget(deployment_target),
                sources=parsed_sources,
                requested_sections=parsed_sections,
                creation_connection_id=creation_connection_id,
                web_connection_id=web_connection_id,
                decision_connection_id=decision_connection_id,
            )
            if resolved_vault is not None:
                await resolved_vault.purge_expired_secrets()
            plan_response = await resolved_planner.plan_site(request)
        except (ValidationError, ValueError, DomainError) as exc:
            await telegram_notifier.notify_mcp_action(
                "plan_site",
                {"site_id": clean_site_id, "status": "error", "detail": str(exc)},
            )
            raise ToolError(str(exc)) from exc

        await telegram_notifier.notify_mcp_action(
            "plan_site",
            {
                "site_id": plan_response.blueprint.site_id,
                "blueprint_id": plan_response.blueprint.blueprint_id,
                "status": "ok",
            },
        )
        return plan_response.model_dump(mode="json")

    @mcp.tool()
    async def create_site(
        site_id: str,
        blueprint_id: str | None = None,
        custom_domain: str | None = None,
        publish_immediately: bool = True,
    ) -> dict[str, Any]:
        """Build and publish a new SiteSpec from an existing planned SiteBlueprint (strictly additive)."""
        clean_site_id = site_id.strip()
        try:
            if blueprint_id and blueprint_id.strip():
                blueprint = await site_service.get_plan(blueprint_id.strip())
                if blueprint.site_id != clean_site_id:
                    raise ToolError(
                        f"Blueprint '{blueprint_id}' belongs to '{blueprint.site_id}', not '{clean_site_id}'."
                    )
            else:
                blueprint = await site_service.get_blueprint(clean_site_id)
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "create_site",
                {"site_id": clean_site_id, "blueprint_id": blueprint_id, "status": "not_found"},
            )
            raise ToolError(exc.message) from exc

        if clean_site_id not in site_service.registry.specs and site_service.firestore.is_remote_enabled():
            await site_service._hydrate_site_from_firestore(clean_site_id)
        if clean_site_id in site_service.registry.specs:
            await telegram_notifier.notify_mcp_action(
                "create_site",
                {"site_id": clean_site_id, "status": "rejected_already_published"},
            )
            raise ToolError(
                f"Site '{clean_site_id}' is already published; MCP create_site is strictly additive "
                "and cannot overwrite or edit published sites."
            )

        try:
            if resolved_vault is not None:
                await resolved_vault.purge_expired_secrets()
            build_response = await site_service.build_site(
                BuildSiteRequest(
                    blueprint=blueprint,
                    custom_domain=custom_domain,
                    publish_immediately=publish_immediately,
                )
            )
        except (ValidationError, DomainError) as exc:
            await telegram_notifier.notify_mcp_action(
                "create_site",
                {"site_id": clean_site_id, "status": "error", "detail": str(exc)},
            )
            raise ToolError(str(exc)) from exc

        await telegram_notifier.notify_mcp_action(
            "create_site",
            {
                "site_id": build_response.site_spec.site_id,
                "spec_id": build_response.site_spec.spec_id,
                "status": "ok",
            },
        )
        return build_response.model_dump(mode="json")

    @mcp.tool()
    async def get_site_spec(site_id: str) -> dict[str, Any]:
        """Return the published SiteSpec (pages, block_id/html_i18n/scoped_css, collections, and version)."""
        clean_site_id = site_id.strip()
        try:
            await site_service._hydrate_site_from_firestore(clean_site_id)
            spec = await site_service.get_published_spec(clean_site_id)
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "get_site_spec",
                {"site_id": clean_site_id, "status": "not_found"},
            )
            raise ToolError(exc.message) from exc

        await telegram_notifier.notify_mcp_action(
            "get_site_spec",
            {
                "site_id": clean_site_id,
                "spec_id": spec.spec_id,
                "version": spec.version,
            },
        )
        return spec.model_dump(mode="json")

    @mcp.tool()
    async def list_site_catalog(
        site_id: str,
        collection_name: str | None = None,
    ) -> dict[str, Any]:
        """List individual catalog items for a published or planned website."""
        clean_site_id = site_id.strip()
        try:
            listing = await site_service.list_catalog_items(
                clean_site_id,
                collection_name=collection_name,
            )
        except DomainError as exc:
            await telegram_notifier.notify_mcp_action(
                "list_site_catalog",
                {
                    "site_id": clean_site_id,
                    "collection": collection_name or "default",
                    "status": "not_found",
                },
            )
            raise ToolError(exc.message) from exc

        await telegram_notifier.notify_mcp_action(
            "list_site_catalog",
            {
                "site_id": clean_site_id,
                "collection": listing.collection_name,
                "total": listing.total,
            },
        )
        return listing.model_dump(mode="json")

    @mcp.tool()
    async def propose_site_edit(
        site_id: str,
        summary: str,
        block_patches: list[dict[str, Any]] | None = None,
        title_i18n: dict[str, str] | None = None,
        meta_description_i18n: dict[str, str] | None = None,
        catalog_upserts: list[dict[str, Any]] | None = None,
        catalog_deletes: list[dict[str, str]] | None = None,
    ) -> dict[str, Any]:
        """Stage a sanitized edit proposal for a published site (requires manual approval in studio.)."""
        clean_site_id = site_id.strip()
        try:
            parsed_patches = [
                ProposedBlockPatch.model_validate(item) for item in (block_patches or [])
            ]
            parsed_upserts = [
                ProposedCatalogUpsert.model_validate(item)
                for item in (catalog_upserts or [])
            ]
            parsed_deletes = [
                CatalogDeleteRef.model_validate(item) for item in (catalog_deletes or [])
            ]
            request = CreateSiteEditProposalRequest(
                summary=summary,
                source="mcp",
                block_patches=parsed_patches,
                title_i18n=title_i18n,
                meta_description_i18n=meta_description_i18n,
                catalog_upserts=parsed_upserts,
                catalog_deletes=parsed_deletes,
            )
            proposal = await site_service.create_edit_proposal(clean_site_id, request)
        except (ValidationError, ValueError, DomainError) as exc:
            await telegram_notifier.notify_mcp_action(
                "propose_site_edit",
                {"site_id": clean_site_id, "status": "error", "detail": str(exc)},
            )
            raise ToolError(str(exc)) from exc

        await telegram_notifier.notify_mcp_action(
            "propose_site_edit",
            {
                "proposal_id": proposal.proposal_id,
                "site_id": proposal.site_id,
                "summary": proposal.summary[:100],
                "status": "pending_approval",
            },
        )
        return proposal.model_dump(mode="json")

    @mcp.tool()
    async def list_edit_proposals(
        site_id: str | None = None,
        status: str | None = None,
    ) -> dict[str, Any]:
        """List staged site edit proposals filtered optionally by site_id and status."""
        clean_site = site_id.strip() if isinstance(site_id, str) and site_id.strip() else None
        try:
            parsed_status = (
                EditProposalStatus(status.strip())
                if isinstance(status, str) and status.strip()
                else None
            )
        except ValueError as exc:
            raise ToolError(str(exc)) from exc

        listing = await site_service.list_edit_proposals(
            site_id=clean_site,
            status=parsed_status,
        )
        await telegram_notifier.notify_mcp_action(
            "list_edit_proposals",
            {
                "site_id": clean_site or "all",
                "status": parsed_status.value if parsed_status else "all",
                "total": listing.total,
                "pending_count": listing.pending_count,
            },
        )
        return listing.model_dump(mode="json")

    return mcp


class _OidcProtectedMCPASGIApp:
    """ASGI wrapper enforcing Cloud Run IAM / Google OIDC auth and supporting SSE + JSON-RPC POST."""

    def __init__(
        self,
        mcp_server: FastMCP,
        sse_asgi_app: ASGIApp,
        settings: Settings,
        oidc_verifier: GoogleOidcTokenVerifier | None = None,
        transport_security: TransportSecuritySettings | None = None,
    ) -> None:
        self._mcp_server = mcp_server
        self._sse_asgi_app = sse_asgi_app
        self._settings = settings
        self._oidc_verifier = oidc_verifier
        self._transport_security = TransportSecurityMiddleware(transport_security)

    async def _authorize(self, scope: Scope) -> None:
        headers = Headers(scope=scope)
        auth_header = headers.get("authorization")
        proto = headers.get("x-forwarded-proto") or scope.get("scheme") or "https"
        host = headers.get("host") or ""
        path = str(scope.get("path") or "/mcp/sse")
        app_obj = scope.get("app")
        app_state = getattr(app_obj, "state", None)
        verifier = getattr(app_state, "oidc_verifier", None) or self._oidc_verifier
        await verify_control_plane_oidc_token(
            self._settings,
            auth_header,
            proto=proto,
            host=host,
            path=path,
            verifier=verifier,
            allow_scheduler=False,
            allow_mcp_client=True,
        )

    async def _handle_jsonrpc_post(self, scope: Scope, receive: Receive, send: Send) -> None:
        request = Request(scope, receive)
        security_resp = await self._transport_security.validate_request(request, is_post=True)
        if security_resp is not None:
            await security_resp(scope, receive, send)
            return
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

        try:
            await self._authorize(scope)
        except UnauthorizedAdminError as exc:
            unauth = JSONResponse(
                status_code=401,
                content={
                    "error": "unauthorized_admin",
                    "message": exc.message,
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


def _build_mcp_transport_security(settings: Settings) -> TransportSecuritySettings:
    """Derive DNS-rebinding Host/Origin allowlists from configured backend audiences."""
    allowed_hosts: list[str] = []
    allowed_origins: list[str] = []
    seen_hosts: set[str] = set()
    seen_origins: set[str] = set()

    def _add_host(value: str) -> None:
        clean = value.strip()
        if clean and clean not in seen_hosts:
            seen_hosts.add(clean)
            allowed_hosts.append(clean)

    def _add_origin(value: str) -> None:
        clean = value.strip().rstrip("/")
        if clean and clean not in seen_origins:
            seen_origins.add(clean)
            allowed_origins.append(clean)

    urls = list(settings.backend_oidc_audiences_set)
    if settings.scheduler_oidc_audience and settings.scheduler_oidc_audience.strip():
        urls.append(settings.scheduler_oidc_audience.strip())

    for raw_url in urls:
        parsed = urlparse(raw_url)
        netloc = (parsed.netloc or "").strip()
        hostname = (parsed.hostname or "").strip()
        scheme = (parsed.scheme or "https").strip()
        if netloc:
            _add_host(netloc)
            if ":" not in netloc:
                _add_host(f"{netloc}:*")
            _add_origin(f"{scheme}://{netloc}")
            if ":" not in netloc:
                _add_origin(f"{scheme}://{netloc}:*")
        if hostname and hostname != netloc:
            _add_host(hostname)
            _add_host(f"{hostname}:*")
            _add_origin(f"{scheme}://{hostname}")
            _add_origin(f"{scheme}://{hostname}:*")

    if not settings.is_production_runtime:
        for dev_host in (
            "localhost",
            "localhost:*",
            "127.0.0.1",
            "127.0.0.1:*",
            "testserver",
            "testserver:*",
        ):
            _add_host(dev_host)
        for dev_origin in (
            "http://localhost",
            "http://localhost:*",
            "http://127.0.0.1",
            "http://127.0.0.1:*",
            "http://testserver",
            "http://testserver:*",
        ):
            _add_origin(dev_origin)

    return TransportSecuritySettings(
        enable_dns_rebinding_protection=True,
        allowed_hosts=allowed_hosts,
        allowed_origins=allowed_origins,
    )


def create_mcp_asgi_app(
    mcp_server: FastMCP,
    settings: Settings,
    *,
    oidc_verifier: GoogleOidcTokenVerifier | None = None,
) -> ASGIApp:
    """Wrap FastMCP SSE app in Google OIDC / Cloud Run IAM auth and JSON-RPC POST support."""
    transport_security = _build_mcp_transport_security(settings)
    sse_app = mcp_server.sse_app(
        sse_path="/sse",
        message_path="/messages/",
        transport_security=transport_security,
    )
    return _OidcProtectedMCPASGIApp(
        mcp_server,
        sse_app,
        settings,
        oidc_verifier=oidc_verifier,
        transport_security=transport_security,
    )
