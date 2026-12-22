"""Tests verifying FinOps cost-optimization guardrails across SiteService, MediaService, Telemetry, and LaTeX repair."""

from __future__ import annotations

from datetime import UTC, datetime
from unittest.mock import AsyncMock

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas.api import AdminSettingsPayload
from app.schemas.common import (
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    RagMode,
    SiteStatus,
    TelemetryEventType,
)
from app.schemas.inference import GenerativeSynthesisResponse
from app.schemas.site_spec import (
    ComponentSpec,
    InferenceBinding,
    MediaAssetRef,
    PageSectionSpec,
    PageSpec,
    SiteSpec,
)
from app.services.media_service import MediaService
from app.services.site_service import InMemorySiteRegistry, SiteService
from app.services.telegram_service import TelegramNotifier
from app.services.telemetry_service import TelemetryService


def _make_published_spec(site_id: str, *, is_root: bool = False) -> SiteSpec:
    return SiteSpec(
        spec_id=f"spec-{site_id}",
        site_id=site_id,
        blueprint_id=f"bp-{site_id}",
        version=1,
        status=SiteStatus.PUBLISHED,
        is_root_portfolio=is_root,
        subdomain=site_id,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": site_id, "en": site_id},
                meta_description_i18n={"es": site_id, "en": site_id},
                sections=[
                    PageSectionSpec(
                        section_id="sec-rag",
                        order=1,
                        title_i18n={"es": "CV", "en": "CV"},
                        components=[
                            ComponentSpec(
                                component_id="cmp-rag",
                                component_kind="RagSynthesisBox",
                                widget_id="w-cv",
                                binding_id="b-cv",
                                engine_type=InferenceEngineType.GENERATIVE_RAG,
                                props={},
                            )
                        ],
                    )
                ],
            )
        ],
        inference_bindings=[
            InferenceBinding(
                binding_id="b-cv",
                widget_id="w-cv",
                engine_type=InferenceEngineType.GENERATIVE_RAG,
                primary_provider="gemini_ai_studio",
                model_name="gemini-4-hydrogen",
                rag_mode=RagMode.LATEX_DOCUMENT,
                latex_pdf_mode=True,
                guardrail_system1_enabled=False,
            )
        ],
        media_catalogue=[
            MediaAssetRef(
                asset_id="hero-img",
                mime_type="image/webp",
                size_bytes=2048,
                gcs_object_path=f"sites/{site_id}/media/hero-img-hero.webp",
                cdn_url=f"https://storage.googleapis.com/local-media-bucket/sites/{site_id}/media/hero-img-hero.webp",
            ),
            MediaAssetRef(
                asset_id="cv-doc",
                mime_type="application/pdf",
                size_bytes=4096,
                gcs_object_path=f"sites/{site_id}/media/cv-doc-cv.pdf",
                cdn_url=f"https://storage.googleapis.com/local-media-bucket/sites/{site_id}/media/cv-doc-cv.pdf",
            ),
        ],
        i18n_dictionary={"es": {"site_title": site_id}, "en": {"site_title": site_id}},
        published_at=datetime.now(UTC),
    )


@pytest.mark.asyncio
async def test_site_service_hydrates_all_sites_with_ttl_and_invalidation() -> None:
    settings = Settings(environment="development")
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    telegram = TelegramNotifier(settings)
    svc = SiteService(settings, registry, gateway, telegram)

    spec = _make_published_spec("finops-root", is_root=True)
    svc.firestore.is_remote_enabled = lambda: True  # type: ignore[method-assign]
    list_mock = AsyncMock(return_value=[{"site_id": spec.site_id, "site_spec": spec.model_dump(mode="json")}])
    svc.firestore.list_documents = list_mock  # type: ignore[method-assign]

    res1 = await svc.resolve_public_site(root=True)
    res2 = await svc.resolve_public_site(root=True)
    assert res1.found is True
    assert res2.found is True
    assert list_mock.await_count == 1

    svc.invalidate_sites_hydration_cache()
    res3 = await svc.resolve_public_site(root=True)
    assert res3.found is True
    assert list_mock.await_count == 2


@pytest.mark.asyncio
async def test_media_service_caches_signed_get_urls_across_repeated_calls(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    settings = Settings(
        environment="development",
        gcp_use_metadata_auth=True,
        gcs_media_bucket="finops-bucket",
    )
    media_svc = MediaService(settings)
    media_svc._token_provider.get_access_token = AsyncMock(return_value="fake-access-token")  # type: ignore[method-assign]

    sign_calls = 0

    async def _fake_sign_blob(**kwargs) -> bytes:
        nonlocal sign_calls
        sign_calls += 1
        return b"\x01\x02\x03\x04"

    monkeypatch.setattr("app.services.media_service.sign_blob_via_iam_credentials", _fake_sign_blob)

    url1 = await media_svc.generate_signed_get_url_async("sites/s1/media/pic.webp")
    url2 = await media_svc.generate_signed_get_url_async("sites/s1/media/pic.webp")
    assert url1 == url2
    assert sign_calls == 1

    # Explicit 'now' bypasses cache for deterministic tests
    url3 = await media_svc.generate_signed_get_url_async(
        "sites/s1/media/pic.webp",
        now=datetime(2026, 12, 3, 12, 0, tzinfo=UTC),
    )
    assert url3 != url1
    assert sign_calls == 2


@pytest.mark.asyncio
async def test_telemetry_skips_firestore_writes_for_bot_pageviews() -> None:
    settings = Settings(environment="development")
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    telegram = TelegramNotifier(settings)
    site_svc = SiteService(settings, registry, gateway, telegram)
    vault_mock = AsyncMock()
    vault_mock.get_settings_payload = lambda: AdminSettingsPayload()
    tel = TelemetryService(
        settings,
        firestore=site_svc.firestore,
        vault_service=vault_mock,
        telegram=telegram,
    )
    site_svc.firestore.is_remote_enabled = lambda: True  # type: ignore[method-assign]
    upsert_mock = AsyncMock(return_value=True)
    site_svc.firestore.upsert_document = upsert_mock  # type: ignore[method-assign]

    class _FakeReq:
        def __init__(self, ua: str) -> None:
            self.headers = {"user-agent": ua}
            self.client = None

    await tel.record_event(
        event_type=TelemetryEventType.PAGEVIEW,
        site_id="s1",
        request=_FakeReq("Googlebot/2.1 (+http://www.google.com/bot.html)"),  # type: ignore[arg-type]
        client_ip="198.51.100.1",
    )
    assert upsert_mock.await_count == 0

    await tel.record_event(
        event_type=TelemetryEventType.PAGEVIEW,
        site_id="s1",
        request=_FakeReq("Mozilla/5.0 (Windows NT 10.0; Win64; x64)"),  # type: ignore[arg-type]
        client_ip="198.51.100.2",
    )
    assert upsert_mock.await_count == 1


def test_media_redirect_skips_download_telemetry_for_embedded_images_and_sums_latex_repair_tokens(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    app = create_app(Settings(environment="development"))
    spec = _make_published_spec("finops-site", is_root=True)
    app.state.site_registry.specs[spec.site_id] = spec

    synth_responses = [
        GenerativeSynthesisResponse(
            request_id="req-1",
            plane=InferencePlane.DATA_PLANE,
            provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
            model_used="gemini-4-hydrogen",
            output_text="broken latex output without documentclass",
            input_tokens=100,
            output_tokens=50,
            latency_ms=10.5,
            cached=False,
            cache_key_sha256="a" * 64,
            fallback_triggered=False,
        ),
        GenerativeSynthesisResponse(
            request_id="req-2",
            plane=InferencePlane.DATA_PLANE,
            provider_used=GenerativeProvider.GEMINI_AI_STUDIO,
            model_used="gemini-4-hydrogen",
            output_text="\\documentclass{article}\n\\begin{document}\nCV OK\n\\end{document}",
            input_tokens=120,
            output_tokens=60,
            latency_ms=15.0,
            cached=False,
            cache_key_sha256="b" * 64,
            fallback_triggered=False,
        ),
    ]

    async def _fake_synth(_req):
        return synth_responses.pop(0)

    monkeypatch.setattr(app.state.dual_gateway, "synthesize", _fake_synth)
    monkeypatch.setattr(
        app.state.rag_service,
        "query",
        AsyncMock(return_value=["Python and GCP Terraform experience."]),
    )

    with TestClient(app) as client:
        # 1. Embedded image load -> 302 with s-maxage=900 and NO download telemetry recorded
        img_resp = client.get(
            f"/api/v1/sites/{spec.site_id}/media/hero-img",
            follow_redirects=False,
        )
        assert img_resp.status_code == 302
        assert "s-maxage=900" in img_resp.headers["cache-control"]

        # 2. PDF asset -> records download telemetry
        pdf_resp = client.get(
            f"/api/v1/sites/{spec.site_id}/media/cv-doc",
            follow_redirects=False,
        )
        assert pdf_resp.status_code == 302

        # 3. Explicit ?download=1 on image -> records download telemetry
        dl_img_resp = client.get(
            f"/api/v1/sites/{spec.site_id}/media/hero-img?download=1",
            follow_redirects=False,
        )
        assert dl_img_resp.status_code == 302

        summary = client.get("/api/v1/admin/telemetry/summary").json()
        assert summary["total_downloads"] == 2

        # 4. LaTeX repair sums tokens from both initial and repair calls
        ai_resp = client.post(
            f"/api/v1/sites/{spec.site_id}/ai-action",
            json={
                "widget_id": "w-cv",
                "locale": "es",
                "input_text": "Adapta mi CV para ingeniero cloud",
            },
        )
        assert ai_resp.status_code == 200
        ai_json = ai_resp.json()
        assert ai_json["input_tokens"] == 220
        assert ai_json["output_tokens"] == 110


@pytest.mark.asyncio
async def test_publish_site_triggers_edge_kv_mirror_purge(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Publishing a site purges/warms Cloudflare Worker KV mirror via ORIGIN_VERIFY_SECRET."""
    import json as _json

    import httpx

    captured: list[tuple[str, str, dict[str, object]]] = []

    class _FakeAsyncClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc, tb) -> None:
            return None

        async def post(self, url: str, *, json=None, headers=None):
            captured.append((url, (headers or {}).get("X-AWB-Origin-Verify", ""), dict(json or {})))
            return httpx.Response(200, content=_json.dumps({"purged": True}).encode())

    monkeypatch.setattr("app.services.site_service.httpx.AsyncClient", _FakeAsyncClient)

    settings = Settings(
        environment="development",
        public_base_domain="flm33p.com",
        origin_verify_secret="edge-purge-secret-123",
    )
    registry = InMemorySiteRegistry()
    gateway = DualInferenceGateway(settings)
    telegram = TelegramNotifier(settings)
    site_svc = SiteService(settings, registry, gateway, telegram)

    root_spec = _make_published_spec("portfolio-flm33p", is_root=True)
    registry.specs[root_spec.site_id] = root_spec
    await site_svc.publish_site_atomically(root_spec, change_summary="Test KV purge")

    urls = [item[0] for item in captured]
    assert "https://flm33p.com/__awb_edge/purge" in urls
    assert "https://portfolio-flm33p.flm33p.com/__awb_edge/purge" in urls
    assert all(item[1] == "edge-purge-secret-123" for item in captured)
    assert all(item[2] == {"paths": ["/"], "warm": True} for item in captured)

    # Maintenance mode must purge without warming
    captured.clear()
    maint_spec = root_spec.model_copy(update={"maintenance_mode": True})
    await site_svc._purge_edge_mirror_cache(maint_spec, warm=True)
    assert len(captured) == 2
    assert all(item[2] == {"paths": ["/"], "warm": False} for item in captured)
