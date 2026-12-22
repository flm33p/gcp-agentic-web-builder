"""Regression tests for catalog media resolution, signed GET fallback, and media_catalogue extraction."""

from __future__ import annotations

from datetime import UTC, datetime

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.blueprint import (
    CatalogManualItem,
    CatalogSectionConfig,
    ContextSource,
    SiteBlueprint,
    SpecialSectionSpec,
)
from app.schemas.common import CatalogMode, SourceType, SpecialSectionKind
from app.schemas.site_spec import SiteSpec
from app.services.gcp_auth import GcpMetadataTokenProvider
from app.services.media_service import MediaService
from app.services.site_service import FirestoreRepository, SiteService
from tests.helpers import install_fake_creation_llm


def _make_settings(*, use_metadata: bool = False) -> Settings:
    return Settings(
        app_env="test",
        require_oidc_auth=False,
        gemini_api_key="test-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        gcs_media_bucket="test-media-bucket",
        gcp_use_metadata_auth=use_metadata,
    )


def _publish_empty_catalog_site(client: TestClient, site_id: str) -> None:
    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id=f"bp-{site_id}",
        site_id=site_id,
        subdomain=site_id,
        site_title=f"Site {site_id}",
        general_instructions="Catálogo de prueba.",
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-1",
                kind=SpecialSectionKind.CATALOG,
                title="Catálogo",
                instructions="Elementos de catálogo",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.MANUAL,
                    collection_name="items",
                ),
            )
        ],
        created_at=now,
        updated_at=now,
    )
    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        assert resp.status_code == 200
        list(resp.iter_lines())


def test_signed_url_registers_media_for_live_site_and_catalog_item() -> None:
    """Uploading via /media/signed-url registers assets so /sites/{id}/media/{asset_id} returns 302."""
    app = create_app(_make_settings())
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        _publish_empty_catalog_site(client, "mascotas-live")

        # 1. Non-draft upload immediately registers into spec.media_catalogue
        signed_live = client.post(
            "/api/v1/admin/media/signed-url",
            json={
                "site_id": "mascotas-live",
                "is_draft": False,
                "files": [
                    {
                        "filename": "doggy.png",
                        "content_type": "image/png",
                        "size_bytes": 2048,
                    }
                ],
            },
        )
        assert signed_live.status_code == 200
        asset_id_live = signed_live.json()["targets"][0]["asset_id"]

        item_resp = client.post(
            "/api/v1/admin/sites/mascotas-live/catalog",
            json={
                "collection_name": "items",
                "title": "Doggy",
                "media_asset_ids": [asset_id_live],
            },
        )
        assert item_resp.status_code == 200

        media_resp = client.get(
            f"/api/v1/sites/mascotas-live/media/{asset_id_live}",
            follow_redirects=False,
        )
        assert media_resp.status_code == 302
        assert "X-Goog-Signature=" in media_resp.headers["location"]

        spec_json = client.get("/api/v1/sites/mascotas-live/spec").json()
        assert any(a["asset_id"] == asset_id_live for a in spec_json["media_catalogue"])

        # 2. Draft upload followed by attaching asset_id to catalog item syncs onto live spec
        signed_draft = client.post(
            "/api/v1/admin/media/signed-url",
            json={
                "site_id": "mascotas-live",
                "blueprint_id": "bp-mascotas-live",
                "is_draft": True,
                "files": [
                    {
                        "filename": "fiz.webp",
                        "content_type": "image/webp",
                        "size_bytes": 1024,
                    }
                ],
            },
        )
        assert signed_draft.status_code == 200
        asset_id_draft = signed_draft.json()["targets"][0]["asset_id"]

        draft_item_resp = client.post(
            "/api/v1/admin/sites/mascotas-live/catalog",
            json={
                "collection_name": "items",
                "title": "Fiz",
                "media_asset_ids": [asset_id_draft],
            },
        )
        assert draft_item_resp.status_code == 200

        media_draft_resp = client.get(
            f"/api/v1/sites/mascotas-live/media/{asset_id_draft}",
            follow_redirects=False,
        )
        assert media_draft_resp.status_code == 302
        assert "X-Goog-Signature=" in media_draft_resp.headers["location"]


@pytest.mark.asyncio
async def test_legacy_gcs_prefix_lookup_resolves_unregistered_asset() -> None:
    """Legacy assets uploaded to GCS before media_catalogue registration still resolve 302."""

    def handler(request: httpx.Request) -> httpx.Response:
        if "computeMetadata/v1/instance/service-accounts/default/token" in str(request.url):
            return httpx.Response(200, json={"access_token": "tok-test", "expires_in": 3600})
        if "/storage/v1/b/test-media-bucket/o" in str(request.url):
            prefix = request.url.params.get("prefix", "")
            if prefix == "sites/legacy-pets/media/abc123def456-":
                return httpx.Response(
                    200,
                    json={"items": [{"name": "sites/legacy-pets/media/abc123def456-doggy.png"}]},
                )
            return httpx.Response(200, json={})
        if ":signBlob" in str(request.url):
            return httpx.Response(200, json={"signedBlob": "c2lnbmVk"})
        if "firestore.googleapis.com" in str(request.url):
            if request.method == "PATCH":
                return httpx.Response(200, json={})
            return httpx.Response(404)
        return httpx.Response(404)

    settings = _make_settings(use_metadata=True)
    app = create_app(settings)
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as mock_http:
        token_provider = GcpMetadataTokenProvider(settings, http_client=mock_http)
        media_service = MediaService(
            settings,
            token_provider=token_provider,
            http_client=mock_http,
        )
        app.state.media_service = media_service
        site_service: SiteService = app.state.site_service
        site_service.media_service = media_service
        site_service.firestore = FirestoreRepository(
            settings,
            http_client=mock_http,
            token_provider=token_provider,
        )
        site_service.registry.specs["legacy-pets"] = SiteSpec(
            spec_id="spec-legacy-pets-v1",
            site_id="legacy-pets",
            blueprint_id="bp-legacy-pets",
            subdomain="legacy-pets",
            media_catalogue=[],
            published_at=datetime.now(UTC),
        )

        with TestClient(app) as client:
            resp = client.get(
                "/api/v1/sites/legacy-pets/media/abc123def456",
                follow_redirects=False,
            )
            assert resp.status_code == 302
            assert (
                "https://storage.googleapis.com/test-media-bucket/sites/legacy-pets/media/abc123def456-doggy.png"
                in resp.headers["location"]
            )


def test_extract_media_catalogue_collects_general_and_section_sources() -> None:
    """_extract_media_catalogue collects media from general_reference_sources, sections, and manual items."""
    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id="bp-extract",
        site_id="extract-site",
        subdomain="extract-site",
        site_title="Extract",
        general_instructions="Test",
        general_reference_sources=[
            ContextSource(
                source_id="asset-gen",
                source_type=SourceType.MEDIA_ASSET,
                title="Hero",
                uri_or_ref="sites/extract-site/media/asset-gen-hero.png",
                metadata={"mime_type": "image/png"},
            )
        ],
        special_sections=[
            SpecialSectionSpec(
                section_id="cat-1",
                kind=SpecialSectionKind.CATALOG,
                title="Catalog",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.MANUAL,
                    collection_name="items",
                    media_sources=[
                        ContextSource(
                            source_id="asset-sec",
                            source_type=SourceType.MEDIA_ASSET,
                            title="Section photo",
                            uri_or_ref="sites/extract-site/media/asset-sec-pic.jpg",
                            metadata={"mime_type": "image/jpeg"},
                        )
                    ],
                    manual_items=[
                        CatalogManualItem(
                            item_id="m1",
                            title="Manual",
                            media_ref=ContextSource(
                                source_id="asset-man",
                                source_type=SourceType.MEDIA_ASSET,
                                title="Manual photo",
                                uri_or_ref="sites/extract-site/media/asset-man-pic.webp",
                                metadata={"mime_type": "image/webp"},
                            ),
                        )
                    ],
                ),
            )
        ],
        created_at=now,
        updated_at=now,
    )
    refs = SiteService._extract_media_catalogue(bp)
    assert {r.asset_id for r in refs} == {"asset-gen", "asset-sec", "asset-man"}


@pytest.mark.asyncio
async def test_media_prefix_lookup_rejects_short_prefixes_and_traversal() -> None:
    """Short or malformed asset_ids must never trigger GCS prefix listing enumeration."""
    gcs_list_calls = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal gcs_list_calls
        if "computeMetadata/v1/instance/service-accounts/default/token" in str(request.url):
            return httpx.Response(200, json={"access_token": "tok-test", "expires_in": 3600})
        if "/storage/v1/b/test-media-bucket/o" in str(request.url):
            gcs_list_calls += 1
            return httpx.Response(
                200,
                json={"items": [{"name": "sites/sec-site/media/abc123def456-secret.pdf"}]},
            )
        return httpx.Response(404)

    settings = _make_settings(use_metadata=True)
    app = create_app(settings)
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as mock_http:
        token_provider = GcpMetadataTokenProvider(settings, http_client=mock_http)
        media_service = MediaService(
            settings,
            token_provider=token_provider,
            http_client=mock_http,
        )
        app.state.media_service = media_service
        site_service: SiteService = app.state.site_service
        site_service.media_service = media_service
        site_service.firestore = FirestoreRepository(
            settings,
            http_client=mock_http,
            token_provider=token_provider,
        )
        site_service.registry.specs["sec-site"] = SiteSpec(
            spec_id="spec-sec-site-v1",
            site_id="sec-site",
            blueprint_id="bp-sec-site",
            subdomain="sec-site",
            media_catalogue=[],
            published_at=datetime.now(UTC),
        )

        with TestClient(app) as client:
            for probe in ("a", "ab", "abc123", "not-a-hex-id", "abc123def456.."):
                resp = client.get(
                    f"/api/v1/sites/sec-site/media/{probe}",
                    follow_redirects=False,
                )
                assert resp.status_code == 404
    assert gcs_list_calls == 0


def test_pdf_media_download_sets_attachment_disposition_noindex_and_rate_limit() -> None:
    """PDF downloads sign response-content-disposition, strip asset prefix, and enforce IP rate limit."""
    from urllib.parse import parse_qs, urlparse

    from app.schemas.site_spec import MediaAssetRef

    settings = _make_settings()
    app = create_app(settings)
    site_service: SiteService = app.state.site_service
    site_service.registry.specs["cv-site"] = SiteSpec(
        spec_id="spec-cv-site-v1",
        site_id="cv-site",
        blueprint_id="bp-cv-site",
        subdomain="cv-site",
        media_catalogue=[
            MediaAssetRef(
                asset_id="8c7e15d53f6b",
                gcs_object_path="drafts/bp-4c90b8836374/8c7e15d53f6b-cv_FranciscoLatorreMena.pdf",
                cdn_url="/api/sites/cv-site/media/8c7e15d53f6b",
                mime_type="application/pdf",
                size_bytes=86132,
            )
        ],
        published_at=datetime.now(UTC),
    )

    with TestClient(app) as client:
        resp = client.get(
            "/api/v1/sites/cv-site/media/8c7e15d53f6b",
            headers={"X-Forwarded-For": "198.51.100.10"},
            follow_redirects=False,
        )
        assert resp.status_code == 302
        assert resp.headers["cache-control"] == "private, no-store"
        assert resp.headers["x-robots-tag"] == "noindex, nofollow"
        assert resp.headers["x-awb-media-filename"] == "cv_FranciscoLatorreMena.pdf"
        assert resp.headers["x-awb-media-mime"] == "application/pdf"
        assert resp.headers["x-awb-media-disposition"] == "attachment"
        parsed = urlparse(resp.headers["location"])
        qs = parse_qs(parsed.query)
        assert qs["X-Goog-Expires"] == ["300"]
        assert qs["response-content-disposition"] == [
            'attachment; filename="cv_FranciscoLatorreMena.pdf"'
        ]

        # Exhaust per-IP download rate limit (20/min) -> 21st request must return 429
        for _ in range(19):
            ok_resp = client.get(
                "/api/v1/sites/cv-site/media/8c7e15d53f6b",
                headers={"X-Forwarded-For": "198.51.100.10"},
                follow_redirects=False,
            )
            assert ok_resp.status_code == 302
        blocked = client.get(
            "/api/v1/sites/cv-site/media/8c7e15d53f6b",
            headers={"X-Forwarded-For": "198.51.100.10"},
            follow_redirects=False,
        )
        assert blocked.status_code == 429
