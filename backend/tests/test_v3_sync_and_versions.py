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
    assert res_updated.failed_sections == []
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
async def test_sync_site_reports_failed_sync_section_and_accepts_flat_block_json(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """sync_site surfaces failed_sections on LLM failure, and flat/single-block JSON patches cleanly."""
    from app.schemas.api import SyncSiteRequest

    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {"body": "# AI News\nInitial snapshot v1"}

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"])

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint(site_id="sync-fail-and-flat")
    await _publish_via_harness(app, bp)

    # 1) When LLM returns None, sync_site surfaces failed_sections instead of hiding the failure
    async def _fail_llm(**kwargs):
        return None

    monkeypatch.setattr(app.state.site_service, "_try_creation_llm_json", _fail_llm)
    feed_state["body"] = "# AI News\nDec 17 release"
    failed = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=False), notify_telegram=False
    )
    assert failed.updated_sources == 0
    assert failed.failed_sections == [
        {"section_id": "feed-1", "reason": "invalid_or_failed_llm_patch"}
    ]

    # 2) When LLM returns a top-level single block with flat html_es/html_en, it patches cleanly
    captured_prompts: list[str] = []

    async def _flat_llm(**kwargs):
        captured_prompts.append(str(kwargs.get("prompt") or ""))
        return {
            "block_id": "sync-feed-1",
            "html_es": "<section><h2>Actualizado 17 dic</h2></section>",
            "html_en": "<section><h2>Updated Dec 17</h2></section>",
        }

    monkeypatch.setattr(app.state.site_service, "_try_creation_llm_json", _flat_llm)
    ok = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=False), notify_telegram=False
    )
    assert ok.updated_sources == 1
    assert ok.failed_sections == []
    assert captured_prompts
    today_iso = datetime.now(UTC).strftime("%Y-%m-%d")
    assert f"current_utc_date={today_iso}" in captured_prompts[0]
    assert "REPLACE AND PRUNE OLD ITEMS" in captured_prompts[0]


@pytest.mark.asyncio
async def test_sync_sources_isolated_single_block_preserves_hero_catalog_and_independent_rag() -> None:
    """sync_sources acts as its own special section: RSS auto-discovery patches ONLY its single HTML block without touching hero, catalogs, or independent RAG."""
    from app.schemas.api import SyncSiteRequest
    from app.schemas.blueprint import RagSectionConfig

    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController(
        raw_override_by_widget={
            "sync-patch": json.dumps(
                {
                    "blocks": [
                        {
                            "block_id": "sync-1-updates",
                            "html_i18n": {
                                "es": '<section class="awb-card"><h2>Vertex AI Agent Engine GA</h2><a href="https://cloud.google.com/blog/vertex-agent-ga">Leer</a></section>',
                                "en": '<section class="awb-card"><h2>Vertex AI Agent Engine GA</h2><a href="https://cloud.google.com/blog/vertex-agent-ga">Read</a></section>',
                            },
                        },
                        {
                            "block_id": "extra-block-must-be-ignored",
                            "html_i18n": {"es": "<p>Extra</p>", "en": "<p>Extra</p>"},
                        },
                    ]
                }
            )
        }
    )
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    rss_xml = """<?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0"><channel><title>Cloud AI Feed</title>
      <item>
        <title>Vertex AI Agent Engine GA</title>
        <link>https://cloud.google.com/blog/vertex-agent-ga</link>
        <pubDate>Thu, 17 Dec 2026 10:00:00 GMT</pubDate>
        <description>General availability of Vertex AI Agent Engine with native tracing.</description>
        <category>GCP</category>
      </item>
    </channel></rss>"""

    def _handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        if "markdown.new" in url:
            return httpx.Response(403, text="Forbidden")
        if url.endswith("/feed.xml"):
            return httpx.Response(200, text=rss_xml, headers={"ETag": '"rss-v1"'})
        if "cloud.google.com/blog" in url:
            return httpx.Response(
                200,
                text='<html><head><link rel="alternate" type="application/rss+xml" href="/feed.xml" /></head><body>Blog</body></html>',
            )
        return httpx.Response(404)

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )

    bp = SiteBlueprint(
        blueprint_id="bp-clean-radar",
        site_id="clean-radar",
        subdomain="clean-radar",
        site_title="Clean AI Radar",
        site_description="Clean cover + isolated sync block + catalog + independent RAG",
        general_instructions="Portada limpia + bloque sync independiente + RAG independiente.",
        recommended_theme=StyleTheme.BRUTALIST,
        design_tokens=DesignTokens(theme=StyleTheme.BRUTALIST),
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-news",
                kind=SpecialSectionKind.CATALOG,
                title="Fuentes",
                instructions="Catálogo independiente.",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.AI_AUTO,
                    collection_name="news_feed",
                ),
            ),
            SpecialSectionSpec(
                section_id="sec-rag",
                kind=SpecialSectionKind.RAG,
                title="Consultor",
                instructions="Busca solo en dominios permitidos.",
                rag_config=RagSectionConfig(),
            ),
            SpecialSectionSpec(
                section_id="sync-1",
                kind=SpecialSectionKind.SYNC_SOURCES,
                title="Novedades",
                instructions="Monitoriza blogs oficiales.",
                sync_config=SyncSourcesSectionConfig(
                    source_urls=[
                        ContextSource(
                            source_id="src-gcp-blog",
                            source_type=SourceType.MARKDOWN_URL,
                            uri_or_ref="https://cloud.google.com/blog/ai",
                            title="Google Cloud AI",
                        )
                    ],
                    sync_interval=SyncInterval.EVERY_24H,
                    max_patches_per_day=3,
                ),
            ),
        ],
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )
    assert bp.special_sections[1].rag_config is not None
    assert bp.special_sections[1].rag_config.include_sync_sources is False

    await _publish_via_harness(app, bp)
    spec_before = app.state.site_registry.specs[bp.site_id]
    hero_before = next(b for b in spec_before.pages[0].blocks if b.kind == PageBlockKind.FREE_HTML and b.source_section_id != "sync-1")
    catalog_before = list(app.state.site_registry.collections.get(bp.site_id, {}).get("news_feed") or [])

    res = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=True), notify_telegram=False
    )
    assert res.failed_sources == 0
    assert res.failed_sections == []
    assert res.updated_sources == 1
    assert res.patched_blocks == 1  # Strictly 1 block even when LLM returned 2
    assert res.embeddings_recomputed == 0  # Independent RAG skipped sync embeddings
    assert res.source_results[0].extractor == "rss_atom"
    assert res.source_results[0].status == "updated"

    # Hero, sibling catalog, and special_slots remain untouched; ONLY sync-1's single block updated
    spec_after = app.state.site_registry.specs[bp.site_id]
    hero_after = next(b for b in spec_after.pages[0].blocks if b.block_id == hero_before.block_id)
    assert hero_after.html_i18n == hero_before.html_i18n
    sync_blocks = [b for b in spec_after.pages[0].blocks if b.source_section_id == "sync-1"]
    assert len(sync_blocks) == 1
    assert "Vertex AI Agent Engine GA" in sync_blocks[0].html_i18n["es"]
    assert list(app.state.site_registry.collections.get(bp.site_id, {}).get("news_feed") or []) == catalog_before


@pytest.mark.asyncio
async def test_sync_reports_failed_sources_without_poisoning_fingerprints() -> None:
    """When upstream URLs return HTTP errors, sync reports failed_sources and does not cache fallback SHA."""
    from app.schemas.api import SyncSiteRequest

    settings = _make_settings()
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

    fail_upstream = {"broken": False}

    def _handler(_request: httpx.Request) -> httpx.Response:
        if fail_upstream["broken"]:
            return httpx.Response(503, text="Service Unavailable")
        return httpx.Response(200, text="# Feed\nInitial ok content")

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    bp = _sync_blueprint(site_id="sync-error-reporting")
    await _publish_via_harness(app, bp)

    fail_upstream["broken"] = True
    res = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=False), notify_telegram=False
    )
    assert res.failed_sources == 1
    assert res.updated_sources == 0
    assert res.failed_sections == [{"section_id": "feed-1", "reason": "all_sources_failed"}]
    assert len(res.source_results) == 1
    assert res.source_results[0].status == "failed"
    assert res.source_results[0].http_status == 503
    assert res.source_results[0].error is not None


