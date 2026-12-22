"""Admin media replace-in-place and delete endpoints over the site media catalogue."""

from __future__ import annotations

from datetime import UTC, datetime
from typing import Any

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.blueprint import FirestoreCollectionSchema, SiteBlueprint
from app.schemas.common import (
    DeploymentTarget,
    GenerativeProvider,
    LocaleCode,
    PageBlockKind,
    StyleTheme,
)
from app.schemas.site_spec import MediaAssetRef, PageBlockSpec, PageSpec, SiteSpec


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


def _seed_media_site(app: Any, site_id: str = "media-site", *, referenced: bool = False) -> SiteSpec:
    now = datetime.now(UTC)
    bp = SiteBlueprint(
        blueprint_id=f"bp-{site_id}",
        site_id=site_id,
        subdomain=site_id,
        site_title=f"Media {site_id}",
        design_tokens={"theme": StyleTheme.SHOWCASE},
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
    app.state.site_service.registry.blueprints[site_id] = bp
    hero_html = (
        f'<section><img src="/api/sites/{site_id}/media/img-1" alt="Hero"></section>'
        if referenced
        else "<section><h1>Hola</h1></section>"
    )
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
                title_i18n={"es": "Inicio ES", "en": "Home EN"},
                meta_description_i18n={"es": "Desc ES", "en": "Desc EN"},
                blocks=[
                    PageBlockSpec(
                        block_id="hero",
                        kind=PageBlockKind.FREE_HTML,
                        order=0,
                        html_i18n={"es": hero_html, "en": hero_html},
                        scoped_css="",
                    )
                ],
            )
        ],
        media_catalogue=[
            MediaAssetRef(
                asset_id="img-1",
                gcs_object_path=f"sites/{site_id}/media/img-1-hero.png",
                cdn_url=f"/api/sites/{site_id}/media/img-1",
                mime_type="image/png",
                size_bytes=111,
                alt_text_es="hero.png",
                alt_text_en="hero.png",
            ),
            MediaAssetRef(
                asset_id="cv-1",
                gcs_object_path=f"sites/{site_id}/media/cv-1-cv.pdf",
                cdn_url=f"/api/sites/{site_id}/media/cv-1",
                mime_type="application/pdf",
                size_bytes=222,
                alt_text_es="cv.pdf",
                alt_text_en="cv.pdf",
            ),
        ],
        published_at=now,
    )
    app.state.site_service.registry.specs[site_id] = spec
    app.state.site_service.registry.versions.setdefault(site_id, {})[1] = spec
    return spec


def test_replace_media_asset_overwrites_same_object_path() -> None:
    app = create_app(_make_settings())
    _seed_media_site(app)
    client = TestClient(app)

    resp = client.post(
        "/api/v1/admin/sites/media-site/media/cv-1/replace-signed-url",
        headers=_auth_headers(),
        json={
            "filename": "cv-2026.pdf",
            "content_type": "application/pdf",
            "size_bytes": 999,
        },
    )
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert body["site_id"] == "media-site"
    assert body["asset"]["asset_id"] == "cv-1"
    assert body["asset"]["gcs_object_path"] == "sites/media-site/media/cv-1-cv.pdf"
    assert body["asset"]["mime_type"] == "application/pdf"
    assert body["asset"]["size_bytes"] == 999
    assert "/sites/media-site/media/cv-1-cv.pdf" in body["upload_url"]
    assert "X-Goog-Signature=" in body["upload_url"]

    live = app.state.site_service.registry.specs["media-site"]
    updated = next(a for a in live.media_catalogue if a.asset_id == "cv-1")
    assert updated.size_bytes == 999
    assert updated.alt_text_es == "cv-2026.pdf"


def test_replace_media_asset_unknown_and_bad_mime() -> None:
    app = create_app(_make_settings())
    _seed_media_site(app)
    client = TestClient(app)

    missing = client.post(
        "/api/v1/admin/sites/media-site/media/nope-9/replace-signed-url",
        headers=_auth_headers(),
        json={"filename": "x.png", "content_type": "image/png", "size_bytes": 1},
    )
    assert missing.status_code == 404

    bad_mime = client.post(
        "/api/v1/admin/sites/media-site/media/img-1/replace-signed-url",
        headers=_auth_headers(),
        json={"filename": "x.html", "content_type": "text/html", "size_bytes": 1},
    )
    assert bad_mime.status_code == 415


def test_delete_media_asset_removes_from_catalogue() -> None:
    app = create_app(_make_settings())
    _seed_media_site(app)
    client = TestClient(app)

    resp = client.request(
        "DELETE",
        "/api/v1/admin/sites/media-site/media/cv-1",
        headers=_auth_headers(),
    )
    assert resp.status_code == 200, resp.text
    assert resp.json() == {"site_id": "media-site", "asset_id": "cv-1", "deleted": True}

    live = app.state.site_service.registry.specs["media-site"]
    assert [a.asset_id for a in live.media_catalogue] == ["img-1"]

    again = client.request(
        "DELETE",
        "/api/v1/admin/sites/media-site/media/cv-1",
        headers=_auth_headers(),
    )
    assert again.status_code == 404


def test_delete_media_asset_referenced_in_block_returns_409() -> None:
    app = create_app(_make_settings())
    _seed_media_site(app, referenced=True)
    client = TestClient(app)

    resp = client.request(
        "DELETE",
        "/api/v1/admin/sites/media-site/media/img-1",
        headers=_auth_headers(),
    )
    assert resp.status_code == 409

    live = app.state.site_service.registry.specs["media-site"]
    assert {a.asset_id for a in live.media_catalogue} == {"img-1", "cv-1"}
