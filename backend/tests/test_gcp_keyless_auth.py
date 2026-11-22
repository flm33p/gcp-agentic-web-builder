"""Tests for keyless GCP Metadata Server auth, IAM signBlob Signed URLs, and Firestore REST auth."""

from __future__ import annotations

import base64
import json
from urllib.parse import parse_qs, urlparse

import httpx
import pytest
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.exceptions import DomainError
from app.main import create_app
from app.schemas.api import SignedUrlFileItem, SignedUrlRequest
from app.services.gcp_auth import GcpMetadataTokenProvider
from app.services.media_service import MediaService
from app.services.site_service import FirestoreRepository


@pytest.mark.asyncio
async def test_metadata_token_provider_caching_and_errors(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify Metadata Server token fetching, caching, K_SERVICE auto-enable, and error handling."""
    monkeypatch.delenv("K_SERVICE", raising=False)
    disabled_provider = GcpMetadataTokenProvider(Settings(gcp_use_metadata_auth=False))
    assert disabled_provider.is_enabled() is False

    monkeypatch.setenv("K_SERVICE", "awb-backend")
    assert disabled_provider.is_enabled() is True
    monkeypatch.delenv("K_SERVICE", raising=False)

    calls = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        assert request.headers.get("Metadata-Flavor") == "Google"
        return httpx.Response(200, json={"access_token": f"tok-{calls}", "expires_in": 3600})

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        provider = GcpMetadataTokenProvider(
            Settings(
                gcp_use_metadata_auth=True,
                gcp_metadata_server_url="http://metadata.test",
            ),
            http_client=client,
        )
        assert provider.is_enabled() is True
        t1 = await provider.get_access_token()
        t2 = await provider.get_access_token()
        assert t1 == "tok-1"
        assert t2 == "tok-1"
        assert calls == 1

        provider.invalidate()
        t3 = await provider.get_access_token()
        assert t3 == "tok-2"
        assert calls == 2

    def error_handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(503, text="unavailable")

    async with httpx.AsyncClient(transport=httpx.MockTransport(error_handler)) as err_client:
        failing = GcpMetadataTokenProvider(
            Settings(gcp_use_metadata_auth=True),
            http_client=err_client,
        )
        with pytest.raises(DomainError) as exc_info:
            await failing.get_access_token()
        assert exc_info.value.status_code == 502
        assert exc_info.value.error_code == "gcp_metadata_auth_failed"


@pytest.mark.asyncio
async def test_media_service_keyless_iam_sign_blob_v4_signature() -> None:
    """Verify MediaService signs V4 PUT URLs via IAM Credentials signBlob with zero static keys."""
    test_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    sign_blob_calls: list[dict[str, str]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/token"):
            assert request.headers.get("Metadata-Flavor") == "Google"
            return httpx.Response(200, json={"access_token": "gcp-run-token", "expires_in": 3600})

        if request.url.path.endswith(":signBlob"):
            assert request.headers.get("Authorization") == "Bearer gcp-run-token"
            payload_json = json.loads(request.content.decode("utf-8"))
            raw_payload = base64.b64decode(payload_json["payload"])
            sig = test_key.sign(raw_payload, padding.PKCS1v15(), hashes.SHA256())
            sign_blob_calls.append({"url": str(request.url), "text": raw_payload.decode("utf-8")})
            return httpx.Response(200, json={"signedBlob": base64.b64encode(sig).decode("ascii")})

        return httpx.Response(404)

    settings = Settings(
        gcs_media_bucket="prod-media-bucket",
        gcs_signing_service_account_email="awb-backend-sa@demo-proj.iam.gserviceaccount.com",
        gcp_use_metadata_auth=True,
        gcp_metadata_server_url="http://metadata.test",
        iam_credentials_base_url="https://iamcredentials.test",
    )

    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        media_service = MediaService(settings, http_client=client)
        response = await media_service.generate_signed_urls_async(
            SignedUrlRequest(
                site_id="portfolio",
                files=[
                    SignedUrlFileItem(
                        filename="demo.mp4",
                        content_type="video/mp4",
                        size_bytes=2048000,
                    )
                ],
            )
        )

    assert len(sign_blob_calls) == 1
    assert "awb-backend-sa@demo-proj.iam.gserviceaccount.com:signBlob" in sign_blob_calls[0]["url"]
    assert len(response.targets) == 1
    target = response.targets[0]
    assert target.upload_url.startswith("https://storage.googleapis.com/prod-media-bucket/")

    parsed = urlparse(target.upload_url)
    qs = parse_qs(parsed.query)
    assert qs["X-Goog-Algorithm"] == ["GOOG4-RSA-SHA256"]
    sig_bytes = bytes.fromhex(qs["X-Goog-Signature"][0])
    # Verify signature against the test public key using the string_to_sign sent to signBlob
    test_key.public_key().verify(
        sig_bytes,
        sign_blob_calls[0]["text"].encode("utf-8"),
        padding.PKCS1v15(),
        hashes.SHA256(),
    )

    # Also test FastAPI endpoint wiring uses generate_signed_urls_async
    app = create_app(Settings(mcp_admin_token="test-admin-token", gcs_media_bucket="local-bucket"))
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        app.state.media_service = MediaService(settings, http_client=client)
        with TestClient(app) as api_client:
            res = api_client.post(
                "/api/v1/admin/media/signed-url",
                headers={"Authorization": "Bearer test-admin-token"},
                json={
                    "site_id": "repo-landing",
                    "files": [
                        {
                            "filename": "arch.webp",
                            "content_type": "image/webp",
                            "size_bytes": 12000,
                        }
                    ],
                },
            )
    assert res.status_code == 200
    assert len(sign_blob_calls) == 2


@pytest.mark.asyncio
async def test_media_service_emulator_ignores_sign_blob() -> None:
    """When GCS_EMULATOR_HOST is configured, local RSA key signs instead of IAM signBlob."""
    calls = 0

    def handler(_request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(500)

    settings = Settings(
        gcs_media_bucket="local-media-bucket",
        gcs_emulator_host="localhost:4443",
        gcp_use_metadata_auth=True,
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        service = MediaService(settings, http_client=client)
        resp = await service.generate_signed_urls_async(
            SignedUrlRequest(
                site_id="portfolio",
                files=[
                    SignedUrlFileItem(
                        filename="shot.png",
                        content_type="image/png",
                        size_bytes=4096,
                    )
                ],
            )
        )
    assert calls == 0
    assert resp.targets[0].upload_url.startswith("http://localhost:4443/")


@pytest.mark.asyncio
async def test_firestore_repository_uses_metadata_bearer_token_in_production() -> None:
    """Verify FirestoreRepository attaches Metadata Server OAuth2 Bearer token when keyless auth is on."""
    seen_auth_headers: list[str | None] = []
    seen_urls: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.url.path.endswith("/token"):
            return httpx.Response(200, json={"access_token": "fs-keyless-token", "expires_in": 3600})
        seen_auth_headers.append(request.headers.get("Authorization"))
        seen_urls.append(str(request.url))
        if request.method == "PATCH":
            return httpx.Response(200, json={"fields": {}})
        if request.method == "GET" and "collections" in request.url.path:
            return httpx.Response(
                200,
                json={"documents": [{"fields": {"title": {"stringValue": "Item 1"}}}]},
            )
        return httpx.Response(200, json={"fields": {"site_id": {"stringValue": "portfolio"}}})

    settings = Settings(
        gcp_project_id="prod-project",
        firestore_database="(default)",
        gcp_use_metadata_auth=True,
        gcp_metadata_server_url="http://metadata.test",
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
        token_provider = GcpMetadataTokenProvider(settings, http_client=client)
        repo = FirestoreRepository(settings, http_client=client, token_provider=token_provider)
        assert repo.is_remote_enabled() is True

        ok = await repo.upsert_document("sites/portfolio", {"site_id": "portfolio"})
        doc = await repo.get_document("sites/portfolio")
        items = await repo.list_documents("sites/portfolio/collections/projects")

    assert ok is True
    assert doc == {"site_id": "portfolio"}
    assert items == [{"title": "Item 1"}]
    assert seen_auth_headers == [
        "Bearer fs-keyless-token",
        "Bearer fs-keyless-token",
        "Bearer fs-keyless-token",
    ]
    assert all(u.startswith("https://firestore.googleapis.com/v1/projects/prod-project/") for u in seen_urls)
