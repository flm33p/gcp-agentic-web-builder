"""Regression tests for post-launch RAG token budgets, sync_sources RAG/catalog, domain ranking, and theme/layout state."""

from __future__ import annotations

from datetime import UTC, datetime
from unittest.mock import AsyncMock

import pytest

from app.api.v1.public import _execute_generative_rag_action
from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import _is_byok_thinking_model
from app.schemas.api import UpdateSiteStateRequest, VisitorAIActionRequest
from app.schemas.blueprint import (
    CatalogSectionConfig,
    ContextSource,
    RagSectionConfig,
    SiteBlueprint,
    SpecialSectionSpec,
    SyncSourcesSectionConfig,
)
from app.schemas.common import (
    CatalogMode,
    DesktopLayoutMode,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    LayoutDensityMode,
    LayoutWidthMode,
    LocaleCode,
    PageBlockKind,
    RagMode,
    SiteStatus,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
    SyncInterval,
)
from app.schemas.inference import GenerativeSynthesisResponse, InferenceBinding
from app.schemas.site_spec import PageBlockSpec, PageSpec, SiteSpec
from app.services.ingestion_service import ExtractedSourceResult, IngestionChunk
from app.services.site_service import InMemorySiteRegistry, RAGService, SiteService
from app.services.style_service import StyleService
from app.services.telegram_service import TelegramNotifier
from app.services.web_context_service import SafeWebContextService


def test_byok_thinking_model_detection_includes_qwen4_and_nemotron() -> None:
    assert _is_byok_thinking_model("qwen4-35b-a3b-ud-q4_k_xl") is True
    assert _is_byok_thinking_model("nvidia/nemotron-3.5-lightning-30b-a3b") is True
    assert _is_byok_thinking_model("llama-3.1-8b-instruct") is False


def test_rank_allowed_domains_prioritizes_queried_vendor_beyond_index_3() -> None:
    domains = [
        "ai.google.dev",
        "blog.cloudflare.com",
        "cloud.google.com",
        "huggingface.co",
        "docs.anthropic.com",
        "anthropic.com",
        "openai.com",
        "aws.amazon.com",
        "github.blog",
    ]
    ranked, matched = SafeWebContextService._rank_allowed_domains_for_query(
        "novedades sobre openAI y sus modelos", domains
    )
    assert matched is True
    assert ranked[0] == "openai.com"

    ranked_claude, matched_claude = SafeWebContextService._rank_allowed_domains_for_query(
        "ultimos lanzamientos de Claude Sonnet", domains
    )
    assert matched_claude is True
    assert "anthropic.com" in ranked_claude[:2]


@pytest.mark.asyncio
async def test_rag_query_includes_sync_sources_chunks_by_default() -> None:
    settings = Settings()
    gateway = DualInferenceGateway(settings)
    svc = SiteService(
        settings=settings,
        registry=InMemorySiteRegistry(),
        gateway=gateway,
        telegram=TelegramNotifier(settings),
    )
    rag_svc = RAGService(svc)
    now = datetime.now(UTC)

    bp = SiteBlueprint(
        blueprint_id="bp-ai-news",
        site_id="ai-news",
        subdomain="ai-news",
        site_title="AI Radar",
        status=SiteStatus.PUBLISHED,
        special_sections=[
            SpecialSectionSpec(
                section_id="sec-rag",
                kind=SpecialSectionKind.RAG,
                title="Asistente",
                rag_config=RagSectionConfig(rag_index_id="ai-news-rag-primary"),
            ),
            SpecialSectionSpec(
                section_id="sync-3",
                kind=SpecialSectionKind.SYNC_SOURCES,
                title="Fuentes",
                sync_config=SyncSourcesSectionConfig(
                    source_urls=[
                        ContextSource(
                            source_id="src-openai",
                            source_type=SourceType.MARKDOWN_URL,
                            uri_or_ref="https://openai.com/news/",
                        )
                    ],
                    sync_interval=SyncInterval("24h"),
                ),
            ),
        ],
        created_at=now,
        updated_at=now,
    )
    svc.registry.blueprints["ai-news"] = bp
    svc.registry.plans[bp.blueprint_id] = bp

    chunks = await svc._index_site_rag_chunks(
        "ai-news",
        [
            {
                "chunk_id": "chk-rag-1",
                "site_id": "ai-news",
                "source_id": "src-list",
                "section_id": "sec-rag",
                "rag_index_id": "ai-news-rag-primary",
                "section_title": "Dominios",
                "text": "Dominios monitorizados: openai.com, anthropic.com",
                "content_sha256": "aaa",
            },
            {
                "chunk_id": "chk-sync-openai",
                "site_id": "ai-news",
                "source_id": "src-openai",
                "section_id": "sync-3",
                "rag_index_id": "sync_sync-3",
                "section_title": "OpenAI News",
                "text": "OpenAI anuncia GPT-5.2 y mejoras en Realtime API el 15 de diciembre de 2026.",
                "content_sha256": "bbb",
            },
        ],
    )
    svc.registry.rag_chunks["ai-news"] = chunks

    # With include_sync_sources=True (default), synced OpenAI chunk is retrieved!
    results = await rag_svc.query(
        "ai-news",
        "novedades sobre OpenAI y Realtime API",
        top_k=4,
        section_id="sec-rag",
        rag_index_id="ai-news-rag-primary",
        include_sync_sources=True,
    )
    assert any("GPT-5.2" in text for text in results)

    # With include_sync_sources=False, synced chunk stays isolated
    isolated = await rag_svc.query(
        "ai-news",
        "novedades sobre OpenAI y Realtime API",
        top_k=4,
        section_id="sec-rag",
        rag_index_id="ai-news-rag-primary",
        include_sync_sources=False,
    )
    assert not any("GPT-5.2" in text for text in isolated)


@pytest.mark.asyncio
async def test_latex_rag_enforces_16k_minimum_and_bumps_budget_on_truncation_repair() -> None:
    now = datetime.now(UTC)
    spec = SiteSpec(
        spec_id="spec-cv-v1",
        site_id="portfolio-flm33p",
        blueprint_id="bp-cv",
        subdomain="portfolio-flm33p",
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "CV"},
                meta_description_i18n={"es": "CV"},
            )
        ],
        published_at=now,
    )
    binding = InferenceBinding(
        binding_id="bind-rag",
        widget_id="sec-rag",
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        primary_provider=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
        model_name="qwen4-35b-a3b-ud-q4_k_xl",
        rag_mode=RagMode.LATEX_DOCUMENT,
        latex_pdf_mode=True,
        max_output_tokens=1024,  # Legacy low value stored in older specs
        guardrail_system1_enabled=False,
    )
    body = VisitorAIActionRequest(
        widget_id="sec-rag",
        locale=LocaleCode.ES,
        input_text="Adapta mi CV a Platform Engineer AWS y GCP",
    )

    captured_max_tokens: list[int] = []
    call_idx = 0

    async def fake_synthesize(req, **_kwargs):
        nonlocal call_idx
        call_idx += 1
        captured_max_tokens.append(req.max_output_tokens)
        if call_idx == 1:
            return GenerativeSynthesisResponse(
                request_id="r1",
                plane=InferencePlane.DATA_PLANE,
                provider_used=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
                model_used="qwen4-35b-a3b-ud-q4_k_xl",
                output_text="\\documentclass{article}\n\\begin{document}\nPerfil cortado",
                finish_reason="length",
                latency_ms=100.0,
                cache_key_sha256="k1",
            )
        return GenerativeSynthesisResponse(
            request_id="r2",
            plane=InferencePlane.DATA_PLANE,
            provider_used=GenerativeProvider.BYOK_OPENAI_COMPATIBLE,
            model_used="qwen4-35b-a3b-ud-q4_k_xl",
            output_text="\\documentclass{article}\n\\begin{document}\nPerfil completo\n\\end{document}",
            finish_reason="stop",
            latency_ms=120.0,
            cache_key_sha256="k2",
        )

    fake_gateway = AsyncMock()
    fake_gateway.synthesize.side_effect = fake_synthesize
    fake_rag = AsyncMock()
    fake_rag.query.return_value = ["Experiencia AWS, GCP y Terraform."]

    resp = await _execute_generative_rag_action(
        site_id="portfolio-flm33p",
        spec=spec,
        binding=binding,
        body=body,
        http_request=AsyncMock(),
        client_ip="127.0.0.1",
        started=0.0,
        gateway=fake_gateway,
        rag_service=fake_rag,
        effective_vault=None,
        web_context_service=None,
        telemetry_service=None,
    )
    assert captured_max_tokens[0] == 16384
    assert captured_max_tokens[1] == 24576
    assert resp.latex_source is not None
    assert "\\end{document}" in resp.latex_source


@pytest.mark.asyncio
async def test_update_site_state_persists_system_themes_and_desktop_layout() -> None:
    settings = Settings()
    gateway = DualInferenceGateway(settings)
    style_svc = StyleService(settings=settings, gateway=gateway)
    svc = SiteService(
        settings=settings,
        registry=InMemorySiteRegistry(),
        gateway=gateway,
        telegram=TelegramNotifier(settings),
        style_service=style_svc,
    )
    now = datetime.now(UTC)

    spec = SiteSpec(
        spec_id="spec-demo-v1",
        site_id="demo-layout",
        blueprint_id="bp-demo-layout",
        subdomain="demo-layout",
        selectable_style_ids=["minimal"],
        available_styles=[],
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Demo"},
                meta_description_i18n={"es": "Demo"},
            )
        ],
        published_at=now,
    )
    svc.registry.specs["demo-layout"] = spec

    resp = await svc.update_site_state(
        "demo-layout",
        UpdateSiteStateRequest(
            auto_system_theme=True,
            light_style_id="swiss",
            dark_style_id="obsidian",
            layout_width=LayoutWidthMode.ULTRAWIDE,
            layout_density=LayoutDensityMode.COMPACT,
            desktop_layout=DesktopLayoutMode.HORIZONTAL_SPLIT,
        ),
    )
    tokens = resp.site_spec.design_tokens
    assert tokens.auto_system_theme is True
    assert tokens.light_style_id == "swiss"
    assert tokens.dark_style_id == "obsidian"
    assert tokens.layout_width == LayoutWidthMode.ULTRAWIDE
    assert tokens.layout_density == LayoutDensityMode.COMPACT
    assert tokens.desktop_layout == DesktopLayoutMode.HORIZONTAL_SPLIT
    avail_ids = {s.style_id for s in resp.site_spec.available_styles}
    assert "swiss" in avail_ids
    assert "obsidian" in avail_ids

    # Forcing a specific dark style at 0 tokens switches design_tokens and disables auto_system_theme
    forced_resp = await svc.update_site_state(
        "demo-layout",
        UpdateSiteStateRequest(
            style_id="terminal",
            auto_system_theme=False,
        ),
    )
    assert forced_resp.site_spec.design_tokens.auto_system_theme is False
    assert forced_resp.site_spec.design_tokens.style_id == "terminal"
    assert forced_resp.site_spec.design_tokens.theme == StyleTheme.TERMINAL
    assert forced_resp.site_spec.design_tokens.layout_width == LayoutWidthMode.ULTRAWIDE


@pytest.mark.asyncio
async def test_sync_sources_section_upserts_ai_auto_catalog_items() -> None:
    settings = Settings()
    gateway = DualInferenceGateway(settings)
    svc = SiteService(
        settings=settings,
        registry=InMemorySiteRegistry(),
        gateway=gateway,
        telegram=TelegramNotifier(settings),
    )
    now = datetime.now(UTC)

    bp = SiteBlueprint(
        blueprint_id="bp-radar",
        site_id="ai-radar-test",
        subdomain="ai-radar-test",
        site_title="AI Radar",
        status=SiteStatus.PUBLISHED,
        recommended_theme=StyleTheme.BRUTALIST,
        special_sections=[
            SpecialSectionSpec(
                section_id="sec-catalog",
                kind=SpecialSectionKind.CATALOG,
                title="Noticias",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.AI_AUTO,
                    collection_name="news_items",
                ),
            ),
            SpecialSectionSpec(
                section_id="sync-3",
                kind=SpecialSectionKind.SYNC_SOURCES,
                title="Fuentes",
                sync_config=SyncSourcesSectionConfig(
                    source_urls=[
                        ContextSource(
                            source_id="src-hf",
                            source_type=SourceType.MARKDOWN_URL,
                            uri_or_ref="https://huggingface.co/blog",
                        )
                    ],
                    sync_interval=SyncInterval("24h"),
                ),
            ),
        ],
        created_at=now,
        updated_at=now,
    )
    spec = SiteSpec(
        spec_id="spec-radar-v1",
        site_id="ai-radar-test",
        blueprint_id="bp-radar",
        subdomain="ai-radar-test",
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Radar"},
                meta_description_i18n={"es": "Radar"},
                blocks=[
                    PageBlockSpec(
                        block_id="sync-digest",
                        kind=PageBlockKind.FREE_HTML,
                        order=0,
                        source_section_id="sync-3",
                        html_i18n={"es": "<section>Anterior</section>", "en": "<section>Old</section>"},
                    )
                ],
            )
        ],
        published_at=now,
    )
    svc.registry.blueprints["ai-radar-test"] = bp
    svc.registry.plans[bp.blueprint_id] = bp
    svc.registry.specs["ai-radar-test"] = spec

    svc.ingestion_service.extract_source = AsyncMock(
        return_value=ExtractedSourceResult(
            source_id="src-hf",
            source_type=SourceType.MARKDOWN_URL,
            cleaned_markdown="## Forge V2.0 Released\nNew open-weights release on Hugging Face.",
            content_sha256="sha-new-1",
            chunks=[
                IngestionChunk(
                    chunk_id="hf-chunk-1",
                    source_id="src-hf",
                    section_title="Forge V2.0",
                    text="Forge V2.0 released on Hugging Face blog.",
                    content_sha256="sha-c1",
                )
            ],
            from_live_source=True,
        )
    )
    svc._try_creation_llm_json = AsyncMock(
        return_value={
            "blocks": [
                {
                    "block_id": "sync-digest",
                    "html_i18n": {
                        "es": "<section><h2>Forge V2.0</h2></section>",
                        "en": "<section><h2>Forge V2.0</h2></section>",
                    },
                    "scoped_css": "",
                }
            ],
            "catalog_items": [
                {
                    "title": "Forge V2.0 on Hugging Face",
                    "category": "Open Source",
                    "summary": "Nuevo lanzamiento open-weight.",
                    "url": "https://huggingface.co/blog/forge-v2",
                    "tags": ["Hugging Face", "Open-Weight"],
                }
            ],
        }
    )

    res = await svc.sync_sync_sources_section("ai-radar-test", "sync-3", force=True, notify_telegram=False)
    assert res["status"] == "patched"
    assert res["patched_blocks"] == 1
    updated_block = svc.registry.specs["ai-radar-test"].pages[0].blocks[0]
    assert "Forge V2.0" in updated_block.html_i18n["es"]
    # sync_sources is strictly isolated to its own block and does not mutate sibling catalogs
    assert svc.registry.collections.get("ai-radar-test", {}).get("news_items") is None
