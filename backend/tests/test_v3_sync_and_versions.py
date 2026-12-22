"""Tests for Bloque 5: surgical sync_sources patching, quota cap, rollback, and /sync/dispatch."""

from __future__ import annotations

import json
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.api import HarnessExecuteRequest
from app.schemas.blueprint import (
    CatalogManualItem,
    CatalogSectionConfig,
    ContextSource,
    DesignTokens,
    HarnessBudgetLimits,
    SiteBlueprint,
    SpecialSectionSpec,
    SyncSourcesSectionConfig,
)
from app.schemas.common import (
    CatalogMode,
    DecisionProvider,
    GenerativeProvider,
    LocaleCode,
    PageBlockKind,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
    SyncInterval,
)
from app.services.ingestion_service import IngestionService
from tests.helpers import FakeCreationController, install_fake_creation_llm


def _make_settings() -> Settings:
    return Settings(
        app_env="test",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
    )


def _auth_headers() -> dict[str, str]:
    return {}


def _sync_blueprint(
    *,
    site_id: str = "sync-portal",
    blueprint_id: str = "bp-sync-portal",
    section_id: str = "feed-1",
    sync_interval: SyncInterval = SyncInterval.EVERY_6H,
    max_patches_per_day: int = 2,
    next_sync_at: datetime | None = None,
    feed_url: str = "https://news.example.com/feed",
) -> SiteBlueprint:
    return SiteBlueprint(
        blueprint_id=blueprint_id,
        site_id=site_id,
        subdomain=site_id,
        site_title=f"{site_id} Title",
        site_description="Portal with sync_sources section",
        general_instructions="Crea un portal limpio con sección sincronizada.",
        recommended_theme=StyleTheme.BENTO,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        harness_limits=HarnessBudgetLimits(
            max_steps=10,
            max_total_tokens=150000,
            max_duration_seconds=300,
            max_repair_attempts=1,
        ),
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-keep",
                kind=SpecialSectionKind.CATALOG,
                title="Catálogo Fijo",
                instructions="Elementos que no deben tocarse al sincronizar.",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.MANUAL,
                    collection_name="kept_items",
                    manual_items=[
                        CatalogManualItem(
                            item_id="item-1",
                            title="Fixed Entry",
                            description="Must survive sync patches intact",
                            tags=["stable"],
                        )
                    ],
                ),
            ),
            SpecialSectionSpec(
                section_id=section_id,
                kind=SpecialSectionKind.SYNC_SOURCES,
                title="Radar Sincronizado",
                instructions="Resume novedades externas en un bloque HTML limpio.",
                sync_config=SyncSourcesSectionConfig(
                    source_urls=[
                        ContextSource(
                            source_id=f"src-{site_id}",
                            source_type=SourceType.MARKDOWN_URL,
                            uri_or_ref=feed_url,
                            title="AI Updates Feed",
                        )
                    ],
                    sync_interval=sync_interval,
                    max_patches_per_day=max_patches_per_day,
                    next_sync_at=next_sync_at,
                ),
            ),
        ],
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )


async def _publish_via_harness(app: Any, bp: SiteBlueprint) -> None:
    req = HarnessExecuteRequest(blueprint=bp)
    async for _frame in app.state.harness_service.execute_stream(req):
        pass


@pytest.mark.asyncio
async def test_sync_sources_unchanged_uses_zero_llm_tokens() -> None:
    """Identical ETag / SHA-256 content must skip at 0 LLM tokens and keep SiteSpec version."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = install_fake_creation_llm(app.state.dual_gateway)

    feed_state = {
        "etag": '"etag-v1"',
        "body": "# Novedades\n\n## Lanzamiento 1\nDetalles iniciales estables.",
    }

    def _handler(request: httpx.Request) -> httpx.Response:
        if request.headers.get("If-None-Match") == feed_state["etag"]:
            return httpx.Response(304, headers={"ETag": feed_state["etag"]})
        return httpx.Response(200, text=feed_state["body"], headers={"ETag": feed_state["etag"]})

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint()
    await _publish_via_harness(app, bp)

    initial_spec = app.state.site_registry.specs[bp.site_id]
    calls_before = len([c for c in ctrl.calls if c.widget_id == "sync-patch"])
    assert calls_before == 0

    res1 = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert res1["status"] == "skipped_unchanged"
    assert res1["llm_tokens_used"] == 0
    assert app.state.site_registry.specs[bp.site_id].version == initial_spec.version
    assert len([c for c in ctrl.calls if c.widget_id == "sync-patch"]) == 0


@pytest.mark.asyncio
async def test_sync_sources_delta_applies_surgical_patch_and_preserves_siblings() -> None:
    """Changed external content patches only matching source_section_id blocks, sanitizes with nh3, and snapshots version."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController(
        raw_override_by_widget={
            "sync-patch": json.dumps(
                {
                    "blocks": [
                        {
                            "block_id": "feed-patched",
                            "html_i18n": {
                                "es": '<section class="awb-card"><h2>Actualización Delta</h2><p>Nuevo modelo publicado</p><script>alert(1)</script></section>',
                                "en": '<section class="awb-card"><h2>Delta Update</h2><p>New release available</p></section>',
                            },
                            "scoped_css": ".awb-card { border-left: 3px solid var(--awb-accent); }",
                        }
                    ]
                }
            )
        }
    )
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {
        "etag": '"etag-v1"',
        "body": "# Novedades\n\n## Lanzamiento 1\nVersión inicial.",
    }

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"], headers={"ETag": feed_state["etag"]})

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint()
    await _publish_via_harness(app, bp)
    spec_v1 = app.state.site_registry.specs[bp.site_id]
    non_sync_blocks_before = [
        b.model_dump(mode="json")
        for b in spec_v1.pages[0].blocks
        if b.source_section_id != "feed-1"
    ]

    # Simulate upstream content change
    feed_state["etag"] = '"etag-v2"'
    feed_state["body"] = "# Novedades\n\n## Lanzamiento 2\nContenido completamente nuevo y ampliado."

    res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert res["status"] == "patched"
    assert res["version"] == spec_v1.version + 1
    assert len([c for c in ctrl.calls if c.widget_id == "sync-patch"]) == 1

    spec_v2 = app.state.site_registry.specs[bp.site_id]
    patched_blocks = [b for b in spec_v2.pages[0].blocks if b.source_section_id == "feed-1"]
    assert len(patched_blocks) == 1
    assert "<script" not in patched_blocks[0].html_i18n["es"].lower()
    assert "Actualización Delta" in patched_blocks[0].html_i18n["es"]
    assert f'[data-awb-block="{patched_blocks[0].block_id}"]' in patched_blocks[0].scoped_css

    # Non-target blocks (hero, cat-keep slot) must keep their kind, html, slot_section_id, etc.
    non_sync_blocks_after = [
        b for b in spec_v2.pages[0].blocks if b.source_section_id != "feed-1"
    ]
    assert len(non_sync_blocks_after) == len(non_sync_blocks_before)
    assert any(
        b.kind == PageBlockKind.SPECIAL_SLOT and b.slot_section_id == "cat-keep"
        for b in non_sync_blocks_after
    )

    versions = await app.state.site_service.list_site_versions(bp.site_id)
    assert versions.active_version == spec_v2.version
    assert len(versions.versions) >= 2


@pytest.mark.asyncio
async def test_sync_sources_daily_quota_and_invalid_patch_rollback() -> None:
    """Respect max_patches_per_day cap and preserve live SiteSpec intact when sync-patch LLM fails."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {"body": "# Feed\nInitial content."}

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"])

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint(max_patches_per_day=1)
    await _publish_via_harness(app, bp)

    # 1. Invalid / empty LLM response -> rollback safety (SiteSpec & fingerprints preserved)
    feed_state["body"] = "# Feed\nChanged release v2."
    ctrl.raw_override_by_widget["sync-patch"] = json.dumps({"blocks": []})
    version_before = app.state.site_registry.specs[bp.site_id].version
    blocks_before = [b.model_copy() for b in app.state.site_registry.specs[bp.site_id].pages[0].blocks]

    failed_res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert failed_res["status"] == "failed"
    assert app.state.site_registry.specs[bp.site_id].version == version_before
    assert app.state.site_registry.specs[bp.site_id].pages[0].blocks == blocks_before

    # 2. Failed LLM exception -> also preserves SiteSpec intact
    ctrl.raw_override_by_widget.pop("sync-patch", None)
    ctrl.fail_on_widgets.add("sync-patch")
    failed_exc_res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert failed_exc_res["status"] == "failed"
    assert app.state.site_registry.specs[bp.site_id].version == version_before

    # 3. Allow LLM to succeed once (consumes the 1 patch/day quota)
    ctrl.fail_on_widgets.discard("sync-patch")
    ok_res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert ok_res["status"] == "patched"
    assert ok_res["version"] == version_before + 1

    # 4. Second delta on same UTC day must hit max_patches_per_day cap at 0 LLM tokens
    feed_state["body"] = "# Feed\nChanged release v3."
    calls_before_cap = len([c for c in ctrl.calls if c.widget_id == "sync-patch"])
    capped_res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert capped_res["status"] == "skipped_rate_limited"
    assert capped_res["version"] == version_before + 1
    assert len([c for c in ctrl.calls if c.widget_id == "sync-patch"]) == calls_before_cap


def test_sync_dispatch_endpoint_runs_only_due_sections() -> None:
    """POST /api/v1/admin/sync/dispatch requires OIDC auth and executes only due periodic sections."""
    from tests.helpers import install_fake_oidc_admin

    settings = Settings(
        app_env="test",
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    oidc_headers = install_fake_oidc_admin(app, admin_email="admin@example.test")

    bodies: dict[str, str] = {
        "due-site": "# Due\nInitial due body",
        "future-site": "# Future\nInitial future body",
        "manual-site": "# Manual\nInitial manual body",
    }

    def _handler(request: httpx.Request) -> httpx.Response:
        url_str = str(request.url)
        for key, text in bodies.items():
            if key in url_str:
                return httpx.Response(200, text=text)
        return httpx.Response(404)

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )

    now = datetime.now(UTC)
    bp_due = _sync_blueprint(
        site_id="due-site",
        blueprint_id="bp-due",
        section_id="sec-due",
        sync_interval=SyncInterval.EVERY_6H,
        next_sync_at=now - timedelta(minutes=10),
        feed_url="https://due-site.example.com/feed",
    )
    bp_future = _sync_blueprint(
        site_id="future-site",
        blueprint_id="bp-future",
        section_id="sec-future",
        sync_interval=SyncInterval.EVERY_24H,
        next_sync_at=now + timedelta(hours=5),
        feed_url="https://future-site.example.com/feed",
    )
    bp_manual = _sync_blueprint(
        site_id="manual-site",
        blueprint_id="bp-manual",
        section_id="sec-manual",
        sync_interval=SyncInterval.MANUAL,
        next_sync_at=now - timedelta(hours=1),
        feed_url="https://manual-site.example.com/feed",
    )

    with TestClient(app) as client:
        for bp_obj in (bp_due, bp_future, bp_manual):
            with client.stream(
                "POST",
                "/api/v1/admin/projects/run",
                headers=oidc_headers,
                json={"blueprint": bp_obj.model_dump(mode="json")},
            ) as resp:
                assert resp.status_code == 200
                list(resp.iter_lines())

        # Force due-site's next_sync_at into the past and mutate upstream feed content
        stored_due = app.state.site_registry.blueprints["due-site"]
        updated_secs = [
            sec.model_copy(
                update={
                    "sync_config": sec.sync_config.model_copy(
                        update={"next_sync_at": datetime.now(UTC) - timedelta(minutes=5)}
                    )
                }
            )
            if sec.section_id == "sec-due" and sec.sync_config is not None
            else sec
            for sec in stored_due.special_sections
        ]
        app.state.site_registry.blueprints["due-site"] = stored_due.model_copy(
            update={"special_sections": updated_secs}
        )
        bodies["due-site"] = "# Due\nUpdated delta content for dispatcher!"
        bodies["future-site"] = "# Future\nShould not be polled yet!"
        bodies["manual-site"] = "# Manual\nShould remain untouched!"

        unauth = client.post("/api/v1/admin/sync/dispatch")
        assert unauth.status_code == 401

        dispatched = client.post("/api/v1/admin/sync/dispatch", headers=oidc_headers)
        assert dispatched.status_code == 200
        payload = dispatched.json()
        assert payload["checked_sites"] == 3
        assert payload["due_sections"] == 1
        assert payload["patched_sections"] == 1
        assert payload["failed_sections"] == 0
        assert len(payload["details"]) == 1
        assert payload["details"][0]["site_id"] == "due-site"
        assert payload["details"][0]["status"] == "patched"


@pytest.mark.asyncio
async def test_manual_sync_site_runs_v3_sync_sources_and_reports_counts() -> None:
    """Manual sync_site must inspect v3/v4 sync_sources sections even when legacy bp.sources is empty."""
    from app.schemas.api import SyncSiteRequest

    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {"body": "# AI News\nInitial release."}

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"])

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint(site_id="manual-v3-sync")
    assert bp.sources == []
    await _publish_via_harness(app, bp)

    # First manual sync with unchanged content -> checks 1 source, skips 1, 0 updates
    res_unchanged = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=False), notify_telegram=False
    )
    assert res_unchanged.checked_sources == 1
    assert res_unchanged.updated_sources == 0
    assert res_unchanged.skipped_unchanged == 1

    # Delta arrives -> manual sync patches the HTML block and reports 1 updated source
    feed_state["body"] = "# AI News\nBrand new Gemini & Cloudflare launch!"
    version_before = app.state.site_registry.specs[bp.site_id].version
    res_updated = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=False), notify_telegram=False
    )
    assert res_updated.checked_sources == 1
    assert res_updated.updated_sources == 1
    assert app.state.site_registry.specs[bp.site_id].version == version_before + 1


def test_clean_dynamic_noise_preserves_html_time_datetime_attribute() -> None:
    """HTML <time datetime=...> tags must retain ISO dates for news sync accuracy."""
    from app.services.ingestion_service import clean_dynamic_noise

    raw = (
        '<article><h2><a href="https://cloud.google.com/blog/ai">Vertex Update</a></h2>'
        '<time datetime="2026-12-22T08:00:00Z">Today</time></article>'
    )
    cleaned = clean_dynamic_noise(raw)
    assert "2026-12-22" in cleaned
    assert "Vertex Update" in cleaned


@pytest.mark.asyncio
async def test_sync_sources_skips_offline_fallback_without_calling_llm() -> None:
    """Transient HTTP 503 from markdown.new must not trigger an LLM patch or corrupt fingerprints."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = install_fake_creation_llm(app.state.dual_gateway)

    fail_upstream = False

    def _handler(_request: httpx.Request) -> httpx.Response:
        if fail_upstream:
            return httpx.Response(503, text="Service Unavailable")
        return httpx.Response(200, text="# AI News\nStable release 2026-12-20.", headers={"ETag": '"v1"'})

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint(site_id="offline-skip-sync")
    await _publish_via_harness(app, bp)
    fp_before = dict(app.state.site_registry.source_fingerprints[bp.site_id])

    fail_upstream = True
    res = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "feed-1", notify_telegram=False
    )
    assert res["status"] == "skipped_unchanged"
    assert res["updated_sources"] == 0
    assert len([c for c in ctrl.calls if c.widget_id == "sync-patch"]) == 0
    assert app.state.site_registry.source_fingerprints[bp.site_id] == fp_before


@pytest.mark.asyncio
async def test_sync_sources_injects_utc_date_prunes_stale_catalog_items_and_deletes_from_firestore() -> None:
    """sync_sources passes current_utc_date, preserves manual items, and deletes expired sync-* items in Firestore."""
    from datetime import UTC, datetime, timedelta
    from unittest.mock import AsyncMock

    from app.schemas.blueprint import CatalogSectionConfig
    from app.schemas.common import CatalogMode

    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController(
        raw_override_by_widget={
            "sync-patch": json.dumps(
                {
                    "blocks": [
                        {
                            "block_id": "feed-updates",
                            "html_i18n": {
                                "es": "<section><h2>Noticias 2026-12-22</h2></section>",
                                "en": "<section><h2>News 2026-12-22</h2></section>",
                            },
                        }
                    ],
                    "catalog_items": [
                        {
                            "title": "Brand New Release Dec 22",
                            "category": "Cloud AI",
                            "summary": "2026-12-22 fresh release.",
                            "url": "https://example.com/fresh-dec-22",
                            "tags": ["AI"],
                        }
                    ],
                }
            )
        }
    )
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {"body": "# AI News\n2026-12-20 Initial entry."}

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"])

    site_svc = app.state.site_service
    site_svc.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint(site_id="prune-sync-site")
    bp = bp.model_copy(
        update={
            "special_sections": [
                SpecialSectionSpec(
                    section_id="auto-cat",
                    kind=SpecialSectionKind.CATALOG,
                    title="Auto News",
                    catalog_config=CatalogSectionConfig(
                        mode=CatalogMode.AI_AUTO,
                        collection_name="news_feed",
                    ),
                ),
                *[s for s in bp.special_sections if s.kind == SpecialSectionKind.SYNC_SOURCES],
            ]
        }
    )
    await _publish_via_harness(app, bp)

    stale_ts = (datetime.now(UTC) - timedelta(days=30)).isoformat()
    recent_ts = (datetime.now(UTC) - timedelta(days=2)).isoformat()
    app.state.site_registry.collections[bp.site_id]["news_feed"] = [
        {
            "id": "manual-keep",
            "item_id": "manual-keep",
            "title": "Manual Pinned Source",
            "manually_edited": True,
            "updated_at": stale_ts,
        },
        {
            "id": "sync-oldstale0001",
            "item_id": "sync-oldstale0001",
            "title": "Old News From Last Month",
            "manually_edited": False,
            "updated_at": stale_ts,
        },
        {
            "id": "sync-recent000002",
            "item_id": "sync-recent000002",
            "title": "Recent News Two Days Ago",
            "manually_edited": False,
            "updated_at": recent_ts,
        },
    ]

    committed_writes: list[list[dict]] = []

    async def _capture_commit(writes: list[dict]) -> bool:
        committed_writes.append(writes)
        return True

    site_svc.firestore.is_remote_enabled = lambda: True  # type: ignore[method-assign]
    site_svc.firestore.commit_writes = _capture_commit  # type: ignore[method-assign]
    site_svc.firestore.get_document = AsyncMock(return_value=None)  # type: ignore[method-assign]
    site_svc.firestore.upsert_document = AsyncMock(return_value=True)  # type: ignore[method-assign]
    site_svc.firestore.list_documents = AsyncMock(return_value=[])  # type: ignore[method-assign]

    feed_state["body"] = "# AI News\n2026-12-22 Brand New Release Dec 22."
    res = await site_svc.sync_sync_sources_section(bp.site_id, "feed-1", notify_telegram=False)

    assert res["status"] == "patched"
    assert res["catalog_items_upserted"] == 1
    assert res["catalog_items_pruned"] == 1

    # Verify prompt injected current_utc_date and bumped output token budget
    sync_calls = [c for c in ctrl.calls if c.widget_id == "sync-patch"]
    assert len(sync_calls) == 1
    today_iso = datetime.now(UTC).strftime("%Y-%m-%d")
    assert f"current_utc_date={today_iso}" in sync_calls[0].prompt
    assert "REPLACE AND PRUNE OLD ITEMS" in sync_calls[0].prompt

    # Verify stale sync-* item was evicted from memory and deleted in Firestore while manual & recent stayed
    remaining_ids = {
        str(rec["id"]) for rec in app.state.site_registry.collections[bp.site_id]["news_feed"]
    }
    assert "manual-keep" in remaining_ids
    assert "sync-recent000002" in remaining_ids
    assert "sync-oldstale0001" not in remaining_ids
    assert any(
        "delete" in w and "sync-oldstale0001" in str(w["delete"])
        for batch in committed_writes
        for w in batch
    )


