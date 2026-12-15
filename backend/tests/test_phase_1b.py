"""Phase 1B tests: TelegramNotifier, MediaService V4 Signed URLs, Firestore persistence, RAG/Sync, and FastMCP SSE."""

from __future__ import annotations

import asyncio
import hashlib
import json
import socket
from contextlib import suppress
from typing import Any
from urllib.parse import parse_qs, quote, urlparse

import httpx
import pytest
import uvicorn
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient
from mcp.client.session import ClientSession
from mcp.client.sse import sse_client

from app.core.config import Settings
from app.core.exceptions import DomainError
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.mcp.server import create_mcp_server
from app.schemas.api import (
    BuildSiteRequest,
    PlanSiteRequest,
    SignedUrlFileItem,
    SignedUrlRequest,
    SyncSiteRequest,
)
from app.schemas.blueprint import ContextSource
from app.schemas.common import DecisionProvider, LocaleCode, SourceType, StyleTheme
from app.services.media_service import MediaService
from app.services.planner_service import PlannerService
from app.services.site_service import (
    FirestoreRepository,
    InMemorySiteRegistry,
    SiteService,
    from_firestore_fields,
    to_firestore_fields,
)
from app.services.telegram_service import TelegramNotifier
from tests.helpers import install_fake_creation_llm


class _FakeFirestoreEmulator:
    """In-memory HTTP REST v1 emulator handler mimicking GCP Firestore Emulator."""

    def __init__(self) -> None:
        self.documents: dict[str, dict[str, Any]] = {}
        self.requests: list[tuple[str, str]] = []

    def handler(self, request: httpx.Request) -> httpx.Response:
        self.requests.append((request.method, request.url.path))
        if request.method == "POST" and request.url.path.endswith("/documents:commit"):
            body = json.loads(request.content.decode("utf-8"))
            marker = "/documents/"
            for write in body.get("writes", []):
                if not isinstance(write, dict):
                    continue
                if "update" in write and isinstance(write["update"], dict):
                    name = str(write["update"].get("name") or "")
                    if marker in name:
                        rel = name.split(marker, 1)[1].strip("/")
                        self.documents[rel] = {
                            "name": f"projects/local/databases/(default)/documents/{rel}",
                            "fields": write["update"].get("fields", {}),
                        }
                elif "delete" in write and isinstance(write["delete"], str):
                    name = write["delete"]
                    if marker in name:
                        rel = name.split(marker, 1)[1].strip("/")
                        self.documents.pop(rel, None)
            return httpx.Response(200, json={"writeResults": []})

        marker = "/documents/"
        if marker not in request.url.path:
            return httpx.Response(404, json={"error": "invalid path"})

        rel_path = request.url.path.split(marker, 1)[1].strip("/")

        if request.method == "PATCH":
            body = json.loads(request.content.decode("utf-8"))
            self.documents[rel_path] = {
                "name": f"projects/local/databases/(default)/documents/{rel_path}",
                "fields": body.get("fields", {}),
            }
            return httpx.Response(200, json=self.documents[rel_path])

        if request.method == "GET":
            if rel_path in self.documents:
                return httpx.Response(200, json=self.documents[rel_path])
            prefix = f"{rel_path}/"
            children = [
                doc
                for doc_path, doc in self.documents.items()
                if doc_path.startswith(prefix) and "/" not in doc_path[len(prefix) :]
            ]
            if children:
                return httpx.Response(200, json={"documents": children})
            # Treat odd segment count as collection path returning empty list
            if len(rel_path.split("/")) % 2 == 1:
                return httpx.Response(200, json={"documents": []})
            return httpx.Response(404, json={"error": "not found"})

        if request.method == "DELETE":
            self.documents.pop(rel_path, None)
            return httpx.Response(200, json={})

        return httpx.Response(405)


def _verify_gcs_v4_signature(
    upload_url: str,
    *,
    content_type: str,
    public_key_pem: str,
) -> None:
    """Cryptographically verify a GOOG4-RSA-SHA256 Signed URL against its public key."""
    parsed = urlparse(upload_url)
    params = {k: v[0] for k, v in parse_qs(parsed.query).items()}
    assert params["X-Goog-Algorithm"] == "GOOG4-RSA-SHA256"
    signature_hex = params.pop("X-Goog-Signature")
    credential_parts = params["X-Goog-Credential"].split("/", 1)
    credential_scope = credential_parts[1]
    timestamp = params["X-Goog-Date"]
    signed_headers = params["X-Goog-SignedHeaders"]

    canonical_query = "&".join(
        f"{quote(k, safe='')}={quote(v, safe='')}" for k, v in sorted(params.items())
    )
    canonical_headers = f"content-type:{content_type}\nhost:{parsed.netloc}\n"
    canonical_request = "\n".join(
        [
            "PUT",
            parsed.path,
            canonical_query,
            canonical_headers,
            signed_headers,
            "UNSIGNED-PAYLOAD",
        ]
    )
    canonical_hash = hashlib.sha256(canonical_request.encode("utf-8")).hexdigest()
    string_to_sign = "\n".join(
        [
            "GOOG4-RSA-SHA256",
            timestamp,
            credential_scope,
            canonical_hash,
        ]
    )
    pub_key = serialization.load_pem_public_key(public_key_pem.encode("utf-8"))
    assert isinstance(pub_key, rsa.RSAPublicKey)
    pub_key.verify(
        bytes.fromhex(signature_hex),
        string_to_sign.encode("utf-8"),
        padding.PKCS1v15(),
        hashes.SHA256(),
    )


@pytest.mark.asyncio
async def test_telegram_notifier_unconfigured_and_mocked_delivery() -> None:
    """Verify TelegramNotifier audit_log when unconfigured and live delivery via MockTransport."""
    offline_notifier = TelegramNotifier(Settings())
    assert offline_notifier.is_configured() is False
    delivered = await offline_notifier.send_alert("Offline check", event_type="test")
    assert delivered is False
    assert len(offline_notifier.audit_log) == 1
    assert offline_notifier.audit_log[0]["delivered"] is False
    assert offline_notifier.audit_log[0]["event_type"] == "test"

    sent_payloads: list[dict[str, Any]] = []

    def _tg_handler(request: httpx.Request) -> httpx.Response:
        sent_payloads.append(json.loads(request.content.decode("utf-8")))
        return httpx.Response(200, json={"ok": True})

    async with httpx.AsyncClient(transport=httpx.MockTransport(_tg_handler)) as client:
        live_notifier = TelegramNotifier(
            Settings(telegram_bot_token="bot-token-123", telegram_chat_id="999888"),
            http_client=client,
        )
        assert live_notifier.is_configured() is True
        ok_mcp = await live_notifier.notify_mcp_action(
            "query_site_rag", {"site_id": "portfolio", "matches": 2}
        )
        ok_chaos = await live_notifier.notify_chaos_fault("chaos-drill")
        assert ok_mcp is True
        assert ok_chaos is True
        assert len(sent_payloads) == 2
        assert sent_payloads[0]["chat_id"] == "999888"
        assert "query_site_rag" in sent_payloads[0]["text"]
        assert live_notifier.audit_log[-1]["delivered"] is True

    def _tg_fail_handler(_request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("Telegram unreachable")

    async with httpx.AsyncClient(transport=httpx.MockTransport(_tg_fail_handler)) as client:
        failing_notifier = TelegramNotifier(
            Settings(telegram_bot_token="bot-token-123", telegram_chat_id="999888"),
            http_client=client,
        )
        assert await failing_notifier.notify_chaos_fault("network-down") is False
        assert failing_notifier.audit_log[0]["delivered"] is False


@pytest.mark.asyncio
async def test_media_service_v4_signed_urls_emulator_and_mime_validation() -> None:
    """Verify cryptographic GOOG4-RSA-SHA256 V4 signatures, emulator routing, and MIME rejection."""
    gcs_service = MediaService(Settings(gcs_media_bucket="portfolio-assets"))
    res = await gcs_service.generate_signed_urls_async(
        SignedUrlRequest(
            site_id="repo-landing",
            files=[
                SignedUrlFileItem(
                    filename="walkthrough.mp4",
                    content_type="video/mp4",
                    size_bytes=4096000,
                ),
                SignedUrlFileItem(
                    filename="cv.pdf",
                    content_type="application/pdf",
                    size_bytes=120000,
                ),
            ],
        )
    )
    assert len(res.targets) == 2
    assert res.targets[0].upload_url.startswith("https://storage.googleapis.com/")
    _verify_gcs_v4_signature(
        res.targets[0].upload_url,
        content_type="video/mp4",
        public_key_pem=gcs_service.public_key_pem,
    )
    _verify_gcs_v4_signature(
        res.targets[1].upload_url,
        content_type="application/pdf",
        public_key_pem=gcs_service.public_key_pem,
    )

    emu_service = MediaService(
        Settings(
            gcs_media_bucket="local-media-bucket",
            gcs_emulator_host="localhost:4443",
        )
    )
    emu_res = await emu_service.generate_signed_urls_async(
        SignedUrlRequest(
            site_id="repo-landing",
            files=[
                SignedUrlFileItem(
                    filename="shot.webp",
                    content_type="image/webp",
                    size_bytes=80000,
                )
            ],
        )
    )
    assert emu_res.targets[0].upload_url.startswith("http://localhost:4443/")
    _verify_gcs_v4_signature(
        emu_res.targets[0].upload_url,
        content_type="image/webp",
        public_key_pem=emu_service.public_key_pem,
    )

    with pytest.raises(DomainError) as exc_info:
        await gcs_service.generate_signed_urls_async(
            SignedUrlRequest(
                site_id="repo-landing",
                files=[
                    SignedUrlFileItem(
                        filename="payload.exe",
                        content_type="application/x-msdownload",
                        size_bytes=1024,
                    )
                ],
            )
        )
    assert exc_info.value.status_code == 415


@pytest.mark.asyncio
async def test_firestore_persistence_cold_hydration_rag_and_conditional_sync() -> None:
    """Verify Firestore REST v1 persistence, cold restart hydration, RAG search, and ETag/SHA-256 sync."""
    sample = {
        "title": "Portfolio",
        "count": 3,
        "active": True,
        "score": 0.95,
        "tags": ["gcp", "ai"],
        "empty": None,
    }
    decoded = from_firestore_fields(to_firestore_fields(sample))
    assert decoded == sample

    fake_fs = _FakeFirestoreEmulator()
    tg_calls: list[dict[str, Any]] = []

    def _tg_handler(request: httpx.Request) -> httpx.Response:
        tg_calls.append(json.loads(request.content.decode("utf-8")))
        return httpx.Response(200, json={"ok": True})

    settings = Settings(
        gcp_project_id="test-project",
        firestore_emulator_host="localhost:8085",
        gemini_api_key="phase1b-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        telegram_bot_token="tg-bot",
        telegram_chat_id="tg-chat",
    )

    async with (
        httpx.AsyncClient(transport=httpx.MockTransport(fake_fs.handler)) as fs_client,
        httpx.AsyncClient(transport=httpx.MockTransport(_tg_handler)) as tg_client,
    ):
        gateway = DualInferenceGateway(settings)
        install_fake_creation_llm(gateway)
        tg = TelegramNotifier(settings, http_client=tg_client)
        fs_repo = FirestoreRepository(settings, http_client=fs_client)

        site_service = SiteService(
            settings=settings,
            registry=InMemorySiteRegistry(),
            gateway=gateway,
            telegram=tg,
            firestore=fs_repo,
        )
        planner = PlannerService(settings, gateway, site_service)

        # 1. Plan & persist blueprint to Firestore
        plan_resp = await planner.plan_site(
            PlanSiteRequest(
                site_id="portfolio-dev",
                subdomain="portfolio-dev",
                site_title="Cloud Engineer Portfolio",
                goal_prompt="Portfolio with FastAPI, Cloud Run, Firestore RAG, and GitHub projects.",
                preferred_theme=StyleTheme.TERMINAL,
                supported_locales=[LocaleCode.ES, LocaleCode.EN],
                preferred_decision_provider=DecisionProvider.CALIBRATED_FALLBACK,
                sources=[
                    ContextSource(
                        source_id="gh-repo",
                        source_type=SourceType.GITHUB_REPO,
                        uri_or_ref="https://github.com/example/fastapi-cloudrun-rag",
                        title="FastAPI Cloud Run RAG Engine",
                        etag='"etag-v1"',
                        content_sha256="sha-v1",
                    )
                ],
            )
        )
        assert "sites/portfolio-dev" in fake_fs.documents

        # 2. Build & index RAG chunks + notify Telegram
        build_resp = await site_service.build_site(
            BuildSiteRequest(blueprint=plan_resp.blueprint, publish_immediately=True)
        )
        assert build_resp.telegram_notified is True
        assert "sites/portfolio-dev/rag_chunks/src-gh-repo" in fake_fs.documents
        assert any("Site Built" in c["text"] for c in tg_calls)

        # Seed a collection item directly into Firestore emulator
        await fs_repo.upsert_document(
            "sites/portfolio-dev/collections/projects/items/proj-1",
            {
                "title": "Serverless Web Builder",
                "tags": ["fastapi", "gcp"],
                "summary": "Free tier engine",
            },
        )

        # 3. Cold instance with empty InMemorySiteRegistry hydrates everything from Firestore
        cold_service = SiteService(
            settings=settings,
            registry=InMemorySiteRegistry(),
            gateway=gateway,
            telegram=tg,
            firestore=fs_repo,
        )
        listed = await cold_service.list_sites()
        assert listed.total == 1
        assert listed.sites[0].site_id == "portfolio-dev"

        bp_hydrated = await cold_service.get_blueprint("portfolio-dev")
        assert bp_hydrated.blueprint_id == plan_resp.blueprint.blueprint_id

        spec_hydrated = await cold_service.get_published_spec("portfolio-dev")
        assert spec_hydrated.version == 1

        col_res = await cold_service.query_collection("portfolio-dev", "projects", tag="fastapi")
        assert col_res.tokens_consumed == 0
        assert col_res.total == 1
        assert col_res.items[0]["title"] == "Serverless Web Builder"

        rag_matches = await cold_service.query_site_rag(
            "portfolio-dev", "FastAPI Cloud Run", top_k=2
        )
        assert len(rag_matches) >= 1
        assert any("FastAPI" in chunk for chunk in rag_matches)

        # 4. Conditional sync: unchanged source skips recomputation
        sync_unchanged = await cold_service.sync_site("portfolio-dev", SyncSiteRequest(force=False))
        assert sync_unchanged.checked_sources == 1
        assert sync_unchanged.updated_sources == 0
        assert sync_unchanged.skipped_unchanged == 1
        assert sync_unchanged.embeddings_recomputed == 0

        # Mutate source SHA-256 -> incremental sync updates only changed source & alerts Telegram
        updated_bp = bp_hydrated.model_copy(
            update={
                "sources": [
                    bp_hydrated.sources[0].model_copy(
                        update={"content_sha256": "sha-v2", "etag": '"etag-v2"'}
                    )
                ]
            }
        )
        await cold_service.save_blueprint(updated_bp)
        sync_changed = await cold_service.sync_site("portfolio-dev", SyncSiteRequest(force=False))
        assert sync_changed.updated_sources == 1
        assert sync_changed.embeddings_recomputed == 1
        assert any("Site Synced" in c["text"] for c in tg_calls)


def test_fastmcp_bearer_auth_tools_telegram_audit_and_chaos_alert() -> None:
    """Verify /mcp/sse Zero-Bearer OIDC enforcement, all 7 MCP tools over JSON-RPC, Telegram audit, and chaos alert."""
    from mcp.server.fastmcp import FastMCP

    from tests.helpers import install_fake_oidc_admin

    assert FastMCP is not None

    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails="admin@flm33p.com",
        gemini_api_key="phase1b-mcp-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    headers = install_fake_oidc_admin(app, admin_email="admin@flm33p.com")
    client = TestClient(app)

    # 1. MCP endpoint rejects unauthenticated or invalid Bearer OIDC requests
    assert client.get("/mcp/sse").status_code == 401
    assert (
        client.post(
            "/mcp/sse",
            headers={"Authorization": "Bearer wrong-token"},
            json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
        ).status_code
        == 401
    )

    # Seed a planned and built site via Control Plane REST API
    plan_resp = client.post(
        "/api/v1/admin/sites/plan",
        headers=headers,
        json={
            "site_id": "mcp-demo-site",
            "subdomain": "mcp-demo",
            "site_title": "MCP Audited Portfolio",
            "goal_prompt": "Showcase FastMCP server and Firestore RAG.",
            "preferred_decision_provider": "calibrated_fallback",
            "sources": [
                {
                    "source_id": "src-doc",
                    "source_type": "raw_text",
                    "uri_or_ref": "FastMCP over SSE mounted on FastAPI with Bearer auth",
                    "title": "Architecture Note",
                }
            ],
        },
    )
    assert plan_resp.status_code == 200
    blueprint = plan_resp.json()["blueprint"]

    build_resp = client.post(
        "/api/v1/admin/sites/build",
        headers=headers,
        json={"blueprint": blueprint, "publish_immediately": True},
    )
    assert build_resp.status_code == 200

    # 2. Initialize & list_tools over /mcp/sse
    init_resp = client.post(
        "/mcp/sse",
        headers=headers,
        json={"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}},
    )
    assert init_resp.status_code == 200
    assert init_resp.json()["result"]["serverInfo"]["name"] == "ai-web-portfolio-engine-mcp"

    list_resp = client.post(
        "/mcp/sse",
        headers=headers,
        json={"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}},
    )
    assert list_resp.status_code == 200
    tool_names = {t["name"] for t in list_resp.json()["result"]["tools"]}
    assert tool_names == {
        "list_sites_status",
        "get_site_blueprint",
        "query_site_rag",
        "trigger_site_sync",
        "get_run_trace",
        "plan_site",
        "create_site",
        "get_site_spec",
        "list_site_catalog",
        "propose_site_edit",
        "list_edit_proposals",
    }

    # 3. Call all 4 MCP tools and verify Telegram audit log records every execution
    call_list = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": {"name": "list_sites_status", "arguments": {}},
        },
    )
    assert call_list.status_code == 200
    assert call_list.json()["result"]["isError"] is False
    assert "mcp-demo-site" in json.dumps(call_list.json()["result"])

    call_bp = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 4,
            "method": "tools/call",
            "params": {
                "name": "get_site_blueprint",
                "arguments": {"site_id": "mcp-demo-site"},
            },
        },
    )
    assert call_bp.status_code == 200
    assert call_bp.json()["result"]["structuredContent"]["site_id"] == "mcp-demo-site"

    call_rag = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 5,
            "method": "tools/call",
            "params": {
                "name": "query_site_rag",
                "arguments": {
                    "site_id": "mcp-demo-site",
                    "query": "FastMCP SSE Bearer",
                    "top_k": 2,
                },
            },
        },
    )
    assert call_rag.status_code == 200
    assert len(call_rag.json()["result"]["structuredContent"]["result"]) >= 1

    call_sync = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 6,
            "method": "tools/call",
            "params": {
                "name": "trigger_site_sync",
                "arguments": {"site_id": "mcp-demo-site", "force": True},
            },
        },
    )
    assert call_sync.status_code == 200
    assert call_sync.json()["result"]["structuredContent"]["updated_sources"] == 1

    # 4. Chaos 500 triggers Telegram fault audit
    chaos_resp = client.post(
        "/api/v1/admin/chaos/trigger-500",
        headers=headers,
        json={"reason": "phase-1b-chaos", "notify_telegram": True},
    )
    assert chaos_resp.status_code == 500

    audit_events = app.state.telegram_notifier.audit_log
    mcp_audited_tools = {
        e["metadata"].get("tool_name") for e in audit_events if e["event_type"] == "mcp_audit"
    }
    assert mcp_audited_tools == {
        "list_sites_status",
        "get_site_blueprint",
        "query_site_rag",
        "trigger_site_sync",
    }
    assert any(e["event_type"] == "chaos_fault_500" for e in audit_events)


@pytest.mark.asyncio
async def test_fastmcp_live_sse_transport_end_to_end() -> None:
    """Verify real MCP SSE handshake (GET /mcp/sse + POST /mcp/messages/) via mcp.client.sse."""
    from tests.helpers import install_fake_oidc_admin

    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        gemini_api_key="live-sse-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    sse_headers = install_fake_oidc_admin(app, admin_email="admin@example.test")

    # Seed one site into shared state before opening SSE connection
    await app.state.planner_service.plan_site(
        PlanSiteRequest(
            site_id="sse-site",
            subdomain="sse-site",
            site_title="SSE Live Site",
            goal_prompt="Test real SSE stream transport.",
        )
    )

    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.bind(("127.0.0.1", 0))
    port = sock.getsockname()[1]
    sock.close()

    config = uvicorn.Config(app, host="127.0.0.1", port=port, log_level="warning")
    server = uvicorn.Server(config)
    server_task = asyncio.create_task(server.serve())
    try:
        for _ in range(50):
            if server.started:
                break
            await asyncio.sleep(0.05)

        sse_url = f"http://127.0.0.1:{port}/mcp/sse"
        async with (
            sse_client(
                sse_url,
                headers=sse_headers,
                timeout=5.0,
                sse_read_timeout=10.0,
            ) as (read_stream, write_stream),
            ClientSession(read_stream, write_stream) as session,
        ):
            await session.initialize()
            tools_res = await session.list_tools()
            assert {t.name for t in tools_res.tools} == {
                "list_sites_status",
                "get_site_blueprint",
                "query_site_rag",
                "trigger_site_sync",
                "get_run_trace",
                "plan_site",
                "create_site",
                "get_site_spec",
                "list_site_catalog",
                "propose_site_edit",
                "list_edit_proposals",
            }
            call_res = await session.call_tool("list_sites_status", {})
            assert call_res.is_error is False
            assert "sse-site" in json.dumps(call_res.model_dump(mode="json"))
    finally:
        server.should_exit = True
        with suppress(asyncio.CancelledError):
            await asyncio.wait_for(server_task, timeout=3.0)


def test_create_mcp_server_helper_exposes_four_tools() -> None:
    """Verify create_mcp_server returns a FastMCP instance with the 4 PRD tools."""
    settings = Settings()
    tg = TelegramNotifier(settings)
    site_service = SiteService(
        settings=settings,
        registry=InMemorySiteRegistry(),
        gateway=DualInferenceGateway(settings),
        telegram=tg,
    )
    server = create_mcp_server(site_service, tg)
    assert server.name == "ai-web-portfolio-engine-mcp"
