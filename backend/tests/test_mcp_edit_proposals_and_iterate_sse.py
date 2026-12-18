"""Regression tests for SSE surgical iteration and MCP edit proposals with manual approval."""

from __future__ import annotations

import asyncio
import json
from datetime import UTC, datetime
from typing import Any

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.generative_gateway import StreamProgressUpdate
from app.main import create_app
from app.schemas.blueprint import CatalogItem, FirestoreCollectionSchema, SiteBlueprint
from app.schemas.common import (
    DeploymentTarget,
    DesignTokens,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    PageBlockKind,
    StyleTheme,
)
from app.schemas.inference import GenerativeSynthesisRequest, GenerativeSynthesisResponse
from app.schemas.site_spec import ComponentSpec, PageBlockSpec, PageSpec, SiteSpec


def _make_settings() -> Settings:
    return Settings(
        environment="test",
        require_oidc_auth=False,
        gemini_api_key="test-gemini-key",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
    )


def _auth_headers() -> dict[str, str]:
    return {"Authorization": "Bearer test-admin-token"}


def _parse_sse_frames(raw_text: str) -> list[tuple[str, dict[str, Any]]]:
    frames: list[tuple[str, dict[str, Any]]] = []
    normalized = raw_text.replace("\r\n", "\n")
    for block in normalized.split("\n\n"):
        if not block.strip():
            continue
        event_name = "message"
        data_lines: list[str] = []
        for line in block.split("\n"):
            if not line or line.startswith(":"):
                continue
            if line.startswith("event:"):
                event_name = line[6:].strip()
            elif line.startswith("data:"):
                data_lines.append(line[5:].strip())
        if data_lines:
            frames.append((event_name, json.loads("\n".join(data_lines))))
    return frames


def _seed_site(app: Any, site_id: str = "mcp-prop-site") -> SiteSpec:
    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id=f"bp-{site_id}",
        site_id=site_id,
        subdomain=site_id,
        site_title=f"Portfolio {site_id}",
        design_tokens=DesignTokens(theme=StyleTheme.SHOWCASE),
        deployment_target=DeploymentTarget.GCP_PRIMARY,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        collections=[
            FirestoreCollectionSchema(
                collection_name="projects",
                firestore_path_template=f"sites/{site_id}/collections/projects/items",
                purpose="Portfolio projects",
                fields=[],
            )
        ],
        created_at=now,
        updated_at=now,
    )
    app.state.site_service.registry.plans[bp.blueprint_id] = bp
    app.state.site_service.registry.blueprints[site_id] = bp

    spec = SiteSpec(
        spec_id=f"spec-{site_id}-v1",
        site_id=site_id,
        blueprint_id=bp.blueprint_id,
        subdomain=site_id,
        version=1,
        deployment_target=DeploymentTarget.GCP_PRIMARY,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        collections=bp.collections,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Portfolio ES", "en": "Portfolio EN"},
                meta_description_i18n={"es": "Desc ES", "en": "Desc EN"},
                blocks=[
                    PageBlockSpec(
                        block_id="hero",
                        kind=PageBlockKind.FREE_HTML,
                        order=0,
                        html_i18n={
                            "es": '<section class="awb-section"><h1>Hola</h1><a href="#slot-sec-catalog">Ver proyectos</a></section>',
                            "en": '<section class="awb-section"><h1>Hello</h1><a href="#slot-sec-catalog">View projects</a></section>',
                        },
                        scoped_css=".awb-section { padding: 2rem; }",
                    ),
                    PageBlockSpec(
                        block_id="slot-cat-3",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=1,
                        slot_section_id="cat-3",
                        component=ComponentSpec(
                            component_id="cmp-cat-3",
                            widget_id="cat-3",
                            component_kind="CatalogIsland",
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            binding_id="bind-cat-3",
                            collection_name="projects",
                            props={
                                "title": "Proyectos",
                                "title_es": "Proyectos",
                                "title_en": "Laboratory in images and demos",
                            },
                        ),
                    ),
                ],
            )
        ],
        published_at=now,
    )
    app.state.site_service.registry.specs[site_id] = spec
    app.state.site_service.registry.versions.setdefault(site_id, {})[1] = spec
    cat_items = [
        CatalogItem(
            item_id="item-keep-1",
            collection_name="projects",
            title="GCP Agentic Web Builder",
            summary="Multi-tenant studio",
            updated_at=now,
        ),
        CatalogItem(
            item_id="item-del-2",
            collection_name="projects",
            title="Placeholder Project",
            summary="Pending description",
            updated_at=now,
        ),
    ]
    app.state.site_service.registry.collections[site_id] = {
        "projects": [
            app.state.site_service._catalog_item_to_record(it) for it in cat_items
        ]
    }
    return spec


def test_iterate_stream_emits_status_heartbeat_and_done_and_passes_progress_callback(
    monkeypatch: Any,
) -> None:
    app = create_app(_make_settings())
    _seed_site(app, "stream-iter-site")
    app.state.harness_service.heartbeat_interval_seconds = 0.05

    saw_stream_callback = False

    async def _slow_synth(
        req: GenerativeSynthesisRequest,
        *,
        on_stream_progress: Any = None,
        on_text_delta: Any = None,
    ) -> GenerativeSynthesisResponse:
        nonlocal saw_stream_callback
        if req.widget_id == "harness-iterate-patch":
            saw_stream_callback = on_stream_progress is not None
            if on_stream_progress is not None:
                await on_stream_progress(
                    StreamProgressUpdate(
                        phase="generating",
                        output_tokens_estimate=42,
                        thinking_tokens_estimate=5,
                        elapsed_seconds=0.1,
                        tokens_per_second=120.0,
                        message="Generando parche...",
                    )
                )
            await asyncio.sleep(0.12)
            return GenerativeSynthesisResponse(
                request_id="req-test-1",
                plane=InferencePlane.CONTROL_PLANE,
                provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
                model_used=req.model_name,
                output_text=(
                    '<!-- AWB_PATCH op="update" id="hero" -->\n'
                    '<section class="awb-section"><h1>Hola v2</h1></section>\n'
                    "<!-- /AWB_PATCH -->"
                ),
                input_tokens=50,
                output_tokens=30,
                latency_ms=120.0,
                cache_key_sha256="test-sha-1",
            )
        return GenerativeSynthesisResponse(
            request_id="req-test-2",
            plane=InferencePlane.CONTROL_PLANE,
            provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
            model_used=req.model_name,
            output_text=json.dumps(
                {
                    "meta": {},
                    "blocks": [
                        {
                            "block_id": "hero",
                            "html_i18n": {
                                "en": '<section class="awb-section"><h1>Hello v2</h1></section>'
                            },
                        }
                    ],
                }
            ),
            input_tokens=20,
            output_tokens=15,
            latency_ms=50.0,
            cache_key_sha256="test-sha-2",
        )

    monkeypatch.setattr(app.state.dual_gateway, "synthesize", _slow_synth)

    client = TestClient(app)
    resp = client.post(
        "/api/v1/admin/sites/stream-iter-site/iterate/stream",
        headers=_auth_headers(),
        json={
            "instructions": "Actualiza el titular del hero a Hola v2",
            "target_block_ids": ["hero"],
        },
    )
    assert resp.status_code == 200
    assert resp.headers["content-type"].startswith("text/event-stream")
    assert saw_stream_callback is True

    frames = _parse_sse_frames(resp.text)
    events = [name for name, _ in frames]
    assert "status" in events
    assert "heartbeat" in events
    assert events[-1] == "done"

    done_payload = frames[-1][1]
    assert done_payload["previous_version"] == 1
    assert done_payload["site_spec"]["version"] == 2
    assert done_payload["modified_block_ids"] == ["hero"]


def test_iterate_stream_emits_error_frame_for_missing_site() -> None:
    app = create_app(_make_settings())
    client = TestClient(app)
    resp = client.post(
        "/api/v1/admin/sites/nonexistent-site/iterate/stream",
        headers=_auth_headers(),
        json={"instructions": "Cambia el hero"},
    )
    assert resp.status_code == 200
    frames = _parse_sse_frames(resp.text)
    assert any(name == "error" for name, _ in frames)
    err_payload = next(payload for name, payload in frames if name == "error")
    assert err_payload["status_code"] == 404


def test_mcp_propose_edit_requires_manual_approval_and_protects_live_site() -> None:
    app = create_app(_make_settings())
    _seed_site(app, "portfolio-mcp")
    client = TestClient(app)
    headers = _auth_headers()

    # 1. MCP read tools inspect live spec & catalog
    spec_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 10,
            "method": "tools/call",
            "params": {"name": "get_site_spec", "arguments": {"site_id": "portfolio-mcp"}},
        },
    )
    assert spec_call.status_code == 200
    assert spec_call.json()["result"]["isError"] is False
    assert spec_call.json()["result"]["structuredContent"]["version"] == 1

    cat_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 11,
            "method": "tools/call",
            "params": {
                "name": "list_site_catalog",
                "arguments": {"site_id": "portfolio-mcp", "collection_name": "projects"},
            },
        },
    )
    assert cat_call.status_code == 200
    assert cat_call.json()["result"]["structuredContent"]["total"] == 2

    # 2. MCP propose_site_edit stages sanitized proposal without mutating live spec/catalog
    prop_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 12,
            "method": "tools/call",
            "params": {
                "name": "propose_site_edit",
                "arguments": {
                    "site_id": "portfolio-mcp",
                    "summary": "Fix anchor links, English Projects title, and clean catalog",
                    "block_patches": [
                        {
                            "op": "update",
                            "block_id": "hero",
                            "html_i18n": {
                                "es": '<section class="awb-section"><h1>Hola</h1><a href="#slot-cat-3">Ver proyectos</a><script>evil()</script></section>',
                                "en": '<section class="awb-section"><h1>Hello</h1><a href="#slot-cat-3">View projects</a></section>',
                            },
                        },
                        {
                            "op": "update",
                            "block_id": "slot-cat-3",
                            "slot_titles": {"title_en": "Projects"},
                        },
                        {
                            "op": "delete",
                            "block_id": "slot-cat-3",
                        },
                    ],
                    "catalog_upserts": [
                        {
                            "item_id": "item-keep-1",
                            "collection_name": "projects",
                            "title": "GCP Agentic Web Builder (Updated)",
                            "summary": "Updated summary",
                        },
                        {
                            "collection_name": "projects",
                            "title": "Homelab WireGuard + Gitea",
                            "summary": "Self-hosted lab",
                        },
                    ],
                    "catalog_deletes": [
                        {"collection_name": "projects", "item_id": "item-del-2"}
                    ],
                },
            },
        },
    )
    assert prop_call.status_code == 200
    assert prop_call.json()["result"]["isError"] is False
    proposal = prop_call.json()["result"]["structuredContent"]
    proposal_id = proposal["proposal_id"]
    assert proposal["status"] == "pending"
    assert proposal["base_version"] == 1
    assert any("slot especial" in w.lower() or "slot" in w.lower() for w in proposal["warnings"])

    # XSS stripped in staged proposal blocks
    staged_hero = next(b for b in proposal["proposed_blocks"] if b["block_id"] == "hero")
    assert "<script" not in staged_hero["html_i18n"]["es"]
    assert "#slot-cat-3" in staged_hero["html_i18n"]["es"]

    # Live site & catalog are STILL untouched at v1
    live_spec = app.state.site_service.registry.specs["portfolio-mcp"]
    assert live_spec.version == 1
    assert "#slot-sec-catalog" in live_spec.pages[0].blocks[0].html_i18n["es"]
    assert live_spec.pages[0].blocks[1].component.props["title_en"] == "Laboratory in images and demos"
    assert len(app.state.site_service.registry.collections["portfolio-mcp"]["projects"]) == 2

    # 3. MCP list_edit_proposals returns pending proposal
    list_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 13,
            "method": "tools/call",
            "params": {
                "name": "list_edit_proposals",
                "arguments": {"site_id": "portfolio-mcp", "status": "pending"},
            },
        },
    )
    assert list_call.status_code == 200
    listed = list_call.json()["result"]["structuredContent"]
    assert listed["pending_count"] == 1
    assert listed["proposals"][0]["proposal_id"] == proposal_id

    # 4. REST GET /api/v1/admin/proposals lists pending proposal
    rest_list = client.get("/api/v1/admin/proposals?site_id=portfolio-mcp", headers=headers)
    assert rest_list.status_code == 200
    assert rest_list.json()["pending_count"] == 1

    # 5. Approve manually from Admin Panel REST API
    approve_resp = client.post(
        f"/api/v1/admin/proposals/{proposal_id}/approve",
        headers={**headers, "X-Admin-User-Email": "fran@flm33p.com"},
    )
    assert approve_resp.status_code == 200
    approved_body = approve_resp.json()
    assert approved_body["proposal"]["status"] == "approved"
    assert approved_body["proposal"]["reviewed_by"] == "fran@flm33p.com"
    assert approved_body["proposal"]["applied_version"] == 2
    assert approved_body["site_spec"]["version"] == 2
    assert approved_body["catalog_upserts_applied"] == 2
    assert approved_body["catalog_deletes_applied"] == 1

    # Live spec & catalog updated + rollback snapshot recorded
    updated_live = app.state.site_service.registry.specs["portfolio-mcp"]
    assert updated_live.version == 2
    assert "#slot-cat-3" in updated_live.pages[0].blocks[0].html_i18n["es"]
    assert updated_live.pages[0].blocks[1].component.props["title_en"] == "Projects"
    live_projects = app.state.site_service.registry.collections["portfolio-mcp"]["projects"]
    titles = {rec["title"] for rec in live_projects}
    assert titles == {"GCP Agentic Web Builder (Updated)", "Homelab WireGuard + Gitea"}
    assert 1 in app.state.site_service.registry.versions["portfolio-mcp"]
    assert 2 in app.state.site_service.registry.versions["portfolio-mcp"]

    # Double-approve returns 409
    dup_approve = client.post(
        f"/api/v1/admin/proposals/{proposal_id}/approve",
        headers=headers,
    )
    assert dup_approve.status_code == 409

    # Telegram audit recorded MCP tools + approval
    audit_events = app.state.telegram_notifier.audit_log
    assert any(
        e["event_type"] == "mcp_audit" and e["metadata"].get("tool_name") == "propose_site_edit"
        for e in audit_events
    )
    assert any(e["event_type"] == "proposal_approved" for e in audit_events)


def test_reject_edit_proposal_leaves_site_untouched() -> None:
    app = create_app(_make_settings())
    _seed_site(app, "reject-site")
    client = TestClient(app)
    headers = _auth_headers()

    prop_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 21,
            "method": "tools/call",
            "params": {
                "name": "propose_site_edit",
                "arguments": {
                    "site_id": "reject-site",
                    "summary": "Unwanted change",
                    "title_i18n": {"es": "Otro título"},
                },
            },
        },
    )
    assert prop_call.status_code == 200
    proposal_id = prop_call.json()["result"]["structuredContent"]["proposal_id"]

    rej_resp = client.post(
        f"/api/v1/admin/proposals/{proposal_id}/reject",
        headers={**headers, "X-Admin-User-Email": "fran@flm33p.com"},
        json={"reason": "No encaja con el portfolio"},
    )
    assert rej_resp.status_code == 200
    rej_body = rej_resp.json()["proposal"]
    assert rej_body["status"] == "rejected"
    assert rej_body["rejection_reason"] == "No encaja con el portfolio"

    # Live site remained at v1
    assert app.state.site_service.registry.specs["reject-site"].version == 1
    assert app.state.site_service.registry.specs["reject-site"].pages[0].title_i18n["es"] == "Portfolio ES"

    # Second reject returns 409
    dup_rej = client.post(
        f"/api/v1/admin/proposals/{proposal_id}/reject",
        headers=headers,
        json={"reason": "again"},
    )
    assert dup_rej.status_code == 409


def test_mcp_proposal_preserves_canonical_youtube_embed() -> None:
    app = create_app(_make_settings())
    _seed_site(app, "yt-embed-site")
    client = TestClient(app)
    headers = _auth_headers()

    embed_es = (
        '<iframe src="https://www.youtube-nocookie.com/embed/ZvbDVAlta4M?rel=0" '
        'title="Vídeo ES" onload="evil()" allowfullscreen></iframe>'
    )
    embed_en = (
        '<iframe src="https://www.youtube-nocookie.com/embed/CuGVVQYejR4" '
        'title="Video EN" allowfullscreen></iframe>'
    )
    prop_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 31,
            "method": "tools/call",
            "params": {
                "name": "propose_site_edit",
                "arguments": {
                    "site_id": "yt-embed-site",
                    "summary": "Embed YouTube walkthroughs per language",
                    "block_patches": [
                        {
                            "op": "update",
                            "block_id": "hero",
                            "html_i18n": {
                                "es": f'<section class="awb-section"><h1>Hola</h1>{embed_es}</section>',
                                "en": f'<section class="awb-section"><h1>Hello</h1>{embed_en}</section>',
                            },
                        }
                    ],
                },
            },
        },
    )
    assert prop_call.status_code == 200
    assert prop_call.json()["result"]["isError"] is False
    proposal = prop_call.json()["result"]["structuredContent"]
    assert proposal["status"] == "pending"

    staged_hero = next(b for b in proposal["proposed_blocks"] if b["block_id"] == "hero")
    staged_es = staged_hero["html_i18n"]["es"]
    staged_en = staged_hero["html_i18n"]["en"]
    assert 'src="https://www.youtube-nocookie.com/embed/ZvbDVAlta4M"' in staged_es
    assert 'src="https://www.youtube-nocookie.com/embed/CuGVVQYejR4"' in staged_en
    assert 'loading="lazy"' in staged_es
    assert 'referrerpolicy="strict-origin-when-cross-origin"' in staged_es
    assert "rel=0" not in staged_es
    assert "onload" not in staged_es

    # A non-allowlisted iframe is stripped from the staged proposal
    evil_call = client.post(
        "/mcp/sse",
        headers=headers,
        json={
            "jsonrpc": "2.0",
            "id": 32,
            "method": "tools/call",
            "params": {
                "name": "propose_site_edit",
                "arguments": {
                    "site_id": "yt-embed-site",
                    "summary": "Embed from wrong domain",
                    "block_patches": [
                        {
                            "op": "update",
                            "block_id": "hero",
                            "html_i18n": {
                                "es": '<section><iframe src="https://www.youtube.com/embed/ZvbDVAlta4M" title="x"></iframe></section>',
                                "en": "<section><p>Hello</p></section>",
                            },
                        }
                    ],
                },
            },
        },
    )
    assert evil_call.status_code == 200
    evil_proposal = evil_call.json()["result"]["structuredContent"]
    evil_hero = next(b for b in evil_proposal["proposed_blocks"] if b["block_id"] == "hero")
    assert "<iframe" not in evil_hero["html_i18n"]["es"]
