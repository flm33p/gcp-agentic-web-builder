"""Regression tests for download telemetry dedup/filtering, drafts media promotion, and structured RSS sync."""

from __future__ import annotations

from datetime import UTC, datetime
from unittest.mock import AsyncMock

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.api import HarnessExecuteRequest, SyncSiteRequest
from app.schemas.blueprint import (
    ContextSource,
    DesignTokens,
    RagSectionConfig,
    SiteBlueprint,
    SpecialSectionSpec,
    SyncSourcesSectionConfig,
)
from app.schemas.common import (
    DecisionProvider,
    GenerativeProvider,
    LocaleCode,
    PageBlockKind,
    SiteStatus,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
    SyncInterval,
)
from app.schemas.site_spec import (
    ExportConfig,
    MediaAssetRef,
    PageBlockSpec,
    PageSpec,
    SiteSpec,
)
from app.services.ingestion_service import IngestionService, MarkdownUrlExtractor
from app.services.media_service import MediaService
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


def _published_pdf_spec(
    site_id: str = "portfolio-dedup",
    *,
    gcs_path: str = "sites/portfolio-dedup/media/8c7e15d53f6b-cv.pdf",
) -> SiteSpec:
    return SiteSpec(
        spec_id=f"spec-{site_id}-v1",
        site_id=site_id,
        blueprint_id=f"bp-{site_id}",
        version=1,
        status=SiteStatus.PUBLISHED,
        subdomain=site_id,
        design_tokens=DesignTokens(theme=StyleTheme.SHOWCASE),
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Portfolio", "en": "Portfolio"},
                meta_description_i18n={"es": "Desc", "en": "Desc"},
                blocks=[
                    PageBlockSpec(
                        block_id="hero",
                        kind=PageBlockKind.FREE_HTML,
                        order=0,
                        html_i18n={"es": "<section><h1>Hola</h1></section>", "en": "<section><h1>Hi</h1></section>"},
                    )
                ],
            )
        ],
        media_catalogue=[
            MediaAssetRef(
                asset_id="8c7e15d53f6b",
                gcs_object_path=gcs_path,
                cdn_url=f"/api/sites/{site_id}/media/8c7e15d53f6b",
                mime_type="application/pdf",
                size_bytes=86132,
                alt_text_es="CV",
                alt_text_en="CV",
            )
        ],
        export_config=ExportConfig(),
        published_at=datetime.now(UTC),
    )


def test_download_telemetry_deduplicates_click_and_filters_bots_and_prefetch(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """1 click (link_download + media_asset x2) logs once; bots and prefetch log 0 downloads/alerts."""
    app = create_app(_make_settings())
    spec = _published_pdf_spec()
    app.state.site_registry.specs[spec.site_id] = spec

    sent_alerts: list[str] = []

    async def _fake_alert(message: str, *, event_type: str = "operational", metadata=None) -> bool:
        sent_alerts.append(event_type)
        return True

    monkeypatch.setattr(app.state.telegram_notifier, "send_alert", _fake_alert)

    with TestClient(app) as client:
        # 1. Bot request to PDF media -> 302 works, but 0 download events and 0 Telegram alerts
        bot_resp = client.get(
            f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
            headers={
                "X-Forwarded-For": "198.51.100.10",
                "User-Agent": "Googlebot/2.1 (+http://www.google.com/bot.html)",
            },
            follow_redirects=False,
        )
        assert bot_resp.status_code == 302

        # 2. Browser prefetch request to PDF media -> 0 download events
        prefetch_resp = client.get(
            f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
            headers={
                "X-Forwarded-For": "198.51.100.11",
                "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)",
                "Sec-Purpose": "prefetch",
            },
            follow_redirects=False,
        )
        assert prefetch_resp.status_code == 302

        # 3. Real visitor clicks link_download, then browser fetches /media/8c7e15d53f6b twice
        visitor_headers = {
            "X-Forwarded-For": "198.51.100.20",
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)",
        }
        ev = client.post(
            f"/api/v1/sites/{spec.site_id}/events",
            json={
                "event_type": "download",
                "path": "/",
                "asset_id": "8c7e15d53f6b",
                "asset_kind": "link_download",
                "locale": "es",
            },
            headers=visitor_headers,
        )
        assert ev.status_code == 200
        dl1 = client.get(
            f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
            headers=visitor_headers,
            follow_redirects=False,
        )
        dl2 = client.get(
            f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
            headers=visitor_headers,
            follow_redirects=False,
        )
        assert dl1.status_code == 302
        assert dl2.status_code == 302

        summary = client.get("/api/v1/admin/telemetry/summary", params={"days": 1}).json()
        assert summary["total_downloads"] == 1
        assert sent_alerts.count("telemetry_download") == 1


def test_download_telemetry_filters_spoofed_modern_ua_and_expanded_bots(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Stealth scrapers missing Fetch Metadata and runtime/AI bots log 0 downloads; real browsers keep country."""
    app = create_app(_make_settings())
    spec = _published_pdf_spec(site_id="portfolio-stealth")
    app.state.site_registry.specs[spec.site_id] = spec

    sent_messages: list[str] = []

    async def _fake_alert(message: str, *, event_type: str = "operational", metadata=None) -> bool:
        if event_type == "telemetry_download":
            sent_messages.append(message)
        return True

    monkeypatch.setattr(app.state.telegram_notifier, "send_alert", _fake_alert)

    with TestClient(app) as client:
        # 1. Spoofed Edge/155 and Firefox/148 over HTTPS with Referer and NO Sec-Fetch-* headers
        for idx, ua in enumerate(
            (
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/155.0.0.0 Safari/537.36 Edg/155.0.0.0",
                "Mozilla/5.0 (X11; Linux x86_64; rv:148.0) Gecko/20100101 Firefox/148.0",
            ),
            start=1,
        ):
            r = client.get(
                f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
                headers={
                    "X-Forwarded-For": f"198.51.100.{30 + idx}",
                    "User-Agent": ua,
                    "Referer": "https://flm33p.com/",
                },
                follow_redirects=False,
            )
            assert r.status_code == 302

        # 2. Expanded bot & runtime User-Agents (including Node's default UA)
        for idx, ua in enumerate(
            ("node", "undici", "GPTBot/1.0", "Bytespider", "Go-http-client/1.1"),
            start=1,
        ):
            r = client.get(
                f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
                headers={
                    "X-Forwarded-For": f"198.51.100.{40 + idx}",
                    "User-Agent": ua,
                },
                follow_redirects=False,
            )
            assert r.status_code == 302

        # 3. Real modern browser with Fetch Metadata + CF-IPCountry -> recorded and alerted with ES
        real_resp = client.get(
            f"/api/v1/sites/{spec.site_id}/media/8c7e15d53f6b",
            headers={
                "X-Forwarded-For": "198.51.100.99",
                "User-Agent": "Mozilla/5.0 (X11; Linux x86_64; rv:148.0) Gecko/20100101 Firefox/148.0",
                "Referer": "https://flm33p.com/",
                "Sec-Fetch-Site": "same-origin",
                "Sec-Fetch-Mode": "navigate",
                "Sec-Fetch-Dest": "document",
                "CF-IPCountry": "ES",
            },
            follow_redirects=False,
        )
        assert real_resp.status_code == 302

        summary = client.get("/api/v1/admin/telemetry/summary", params={"days": 1}).json()
        assert summary["total_downloads"] == 1
        events = client.get(
            "/api/v1/admin/telemetry/events",
            params={"site_id": spec.site_id},
        ).json()["events"]
        assert len(events) == 1
        assert events[0]["country"] == "ES"
        assert len(sent_messages) == 1
        assert "ES" in sent_messages[0]
        assert events[0]["visitor_hash"][:8] in sent_messages[0]


@pytest.mark.asyncio
async def test_draft_media_promoted_on_publish_and_opportunistic_resolve() -> None:
    """Drafts under drafts/{bp_id}/ are copied to sites/{site_id}/media/ on publish and on resolve."""
    settings = _make_settings()
    settings.gcs_emulator_host = "http://gcs-emu.test"
    copy_calls: list[str] = []

    def _gcs_handler(request: httpx.Request) -> httpx.Response:
        if request.method == "POST" and "/copyTo/" in str(request.url):
            copy_calls.append(str(request.url))
            return httpx.Response(200, json={"name": "copied"})
        return httpx.Response(404)

    app = create_app(settings)
    app.state.media_service = MediaService(
        settings,
        http_client=httpx.AsyncClient(transport=httpx.MockTransport(_gcs_handler)),
    )
    app.state.site_service.media_service = app.state.media_service

    # 1. Publish promotes draft asset path
    spec = _published_pdf_spec(
        site_id="promo-site",
        gcs_path="drafts/bp-promo/8c7e15d53f6b-cv.pdf",
    )
    app.state.site_registry.specs[spec.site_id] = spec
    await app.state.site_service.publish_site_atomically(spec, change_summary="Publish test")
    promoted_spec = app.state.site_registry.specs["promo-site"]
    assert promoted_spec.media_catalogue[0].gcs_object_path == "sites/promo-site/media/8c7e15d53f6b-cv.pdf"
    assert len(copy_calls) == 1

    # 2. Legacy already-published site still referencing drafts/ is rescued on media resolve
    legacy_spec = _published_pdf_spec(
        site_id="legacy-site",
        gcs_path="drafts/bp-legacy/8c7e15d53f6b-cv.pdf",
    )
    app.state.site_registry.specs[legacy_spec.site_id] = legacy_spec
    resolved = await app.state.site_service.resolve_media_asset_download("legacy-site", "8c7e15d53f6b")
    assert "sites/legacy-site/media/8c7e15d53f6b-cv.pdf" in resolved.signed_url
    assert app.state.site_registry.specs["legacy-site"].media_catalogue[0].gcs_object_path == (
        "sites/legacy-site/media/8c7e15d53f6b-cv.pdf"
    )
    assert len(copy_calls) == 2


@pytest.mark.asyncio
async def test_markdown_extractor_prefers_rss_when_markdown_new_lacks_dates() -> None:
    """When markdown.new returns dateless HTML, extractor auto-discovers sibling RSS with ISO dates."""
    rss_xml = """<?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0"><channel><title>AWS ML Blog</title>
      <item>
        <title>Amazon Bedrock AgentCore Guardrails</title>
        <link>https://aws.amazon.com/blogs/machine-learning/agentcore-guardrails/</link>
        <pubDate>Wed, 23 Dec 2026 14:30:00 GMT</pubDate>
        <description>Third-party guardrails now supported in AgentCore.</description>
      </item>
    </channel></rss>"""

    def _handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        if "markdown.new" in url:
            return httpx.Response(200, text="# Artificial Intelligence\n\n## Some Post\nNo date here at all.")
        if url.endswith("/feed/"):
            return httpx.Response(200, text=rss_xml, headers={"ETag": '"rss-aws-1"'})
        return httpx.Response(200, text="<html><body>No link tag</body></html>")

    ext = MarkdownUrlExtractor(
        _make_settings(),
        http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )
    src = ContextSource(
        source_id="src-aws",
        source_type=SourceType.MARKDOWN_URL,
        uri_or_ref="https://aws.amazon.com/blogs/machine-learning/",
        title="AWS ML",
    )
    res = await ext.extract(src, force=True)
    assert res.extractor_used == "rss_atom"
    assert len(res.structured_items) == 1
    assert res.structured_items[0]["published_at"] == "2026-12-23"
    assert "2026-12-23" in res.cleaned_markdown


@pytest.mark.asyncio
async def test_sync_sources_structured_json_renders_deterministically_and_rolls_back_even_with_rag(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Structured items render newest-first HTML; failed LLM patch rolls back even when RAG reindexes."""
    settings = _make_settings()
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    feed_state = {"body": "# Feed\nInitial snapshot."}

    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(200, text=feed_state["body"])

    app.state.site_service.ingestion_service = IngestionService(
        settings,
        web_http_client=httpx.AsyncClient(transport=httpx.MockTransport(_handler)),
    )

    bp = SiteBlueprint(
        blueprint_id="bp-ai-radar-test",
        site_id="ai-radar-test",
        subdomain="ai-radar-test",
        site_title="AI Radar",
        site_description="Radar with RAG include_sync_sources=True",
        general_instructions="Radar de IA.",
        recommended_theme=StyleTheme.BRUTALIST,
        design_tokens=DesignTokens(theme=StyleTheme.BRUTALIST),
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        special_sections=[
            SpecialSectionSpec(
                section_id="sec-rag",
                kind=SpecialSectionKind.RAG,
                title="Asistente",
                instructions="Responde con fuentes.",
                rag_config=RagSectionConfig(include_sync_sources=True),
            ),
            SpecialSectionSpec(
                section_id="sync-3",
                kind=SpecialSectionKind.SYNC_SOURCES,
                title="Novedades",
                instructions="8-12 tarjetas.",
                sync_config=SyncSourcesSectionConfig(
                    source_urls=[
                        ContextSource(
                            source_id="src-1",
                            source_type=SourceType.MARKDOWN_URL,
                            uri_or_ref="https://news.example.com/feed",
                            title="News Feed",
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

    async for _ in app.state.harness_service.execute_stream(HarnessExecuteRequest(blueprint=bp)):
        pass

    # Mock RAG chunk indexing so embeddings_recomputed > 0 even when LLM patch fails
    monkeypatch.setattr(
        app.state.site_service,
        "_index_site_rag_chunks",
        AsyncMock(return_value=[{"chunk_id": "c1", "source_id": "src-1", "section_id": "sync-3"}]),
    )

    # 1. LLM fails -> MUST fail & NOT poison fingerprints or consume patches_today
    feed_state["body"] = "# Feed\nNew Dec 23 release!"
    fp_before = dict(app.state.site_registry.source_fingerprints.get(bp.site_id, {}))
    ver_before = app.state.site_registry.specs[bp.site_id].version
    monkeypatch.setattr(app.state.site_service, "_try_creation_llm_json", AsyncMock(return_value=None))

    failed = await app.state.site_service.sync_sync_sources_section(
        bp.site_id, "sync-3", notify_telegram=False
    )
    assert failed["status"] == "failed"
    assert failed["reason"] == "invalid_or_failed_llm_patch"
    assert app.state.site_registry.specs[bp.site_id].version == ver_before
    assert app.state.site_registry.source_fingerprints.get(bp.site_id, {}) == fp_before
    stored_bp = app.state.site_registry.blueprints[bp.site_id]
    sync_sec = next(s for s in stored_bp.special_sections if s.section_id == "sync-3")
    assert sync_sec.sync_config is not None
    assert sync_sec.sync_config.patches_today == 0

    # 2. LLM returns compact structured JSON items (unsorted) -> deterministic newest-first HTML
    structured_payload = {
        "eyebrow": {"es": "Fuentes sincronizadas", "en": "Synced sources"},
        "heading": {"es": "Novedades verificadas", "en": "Verified updates"},
        "items": [
            {
                "date": "2026-12-18",
                "source": "Gemini API",
                "url": "https://ai.google.dev/gemini-api/docs/changelog",
                "title": {"es": "Gemini Helium GA", "en": "Gemini Helium GA"},
                "summary": {"es": "Disponible en GA.", "en": "Now generally available."},
            },
            {
                "date": "2026-12-23",
                "source": "OpenAI News",
                "url": "https://openai.com/index/animating-worlds/",
                "title": {"es": "Animating worlds", "en": "Animating worlds"},
                "summary": {"es": "Investigación reciente.", "en": "Recent research."},
            },
        ],
    }
    monkeypatch.setattr(
        app.state.site_service,
        "_try_creation_llm_json",
        AsyncMock(return_value=structured_payload),
    )
    ok = await app.state.site_service.sync_site(
        bp.site_id, SyncSiteRequest(force=False), notify_telegram=False
    )
    assert ok.updated_sources == 1
    assert ok.patched_blocks == 1
    assert ok.failed_sections == []
    updated_spec = app.state.site_registry.specs[bp.site_id]
    assert updated_spec.version == ver_before + 1
    sync_blk = next(b for b in updated_spec.pages[0].blocks if b.source_section_id == "sync-3")
    html_es = sync_blk.html_i18n["es"]
    html_en = sync_blk.html_i18n["en"]
    # Strictly sorted newest-first: 2026-12-23 appears BEFORE 2026-12-18
    assert html_es.index("2026-12-23") < html_es.index("2026-12-18")
    assert "23 de diciembre de 2026" in html_es
    assert "December 23, 2026" in html_en
    assert 'class="awb-updates__card"' in html_es
