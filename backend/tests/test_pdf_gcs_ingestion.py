"""Tests for authenticated GCS PDF ingestion and pypdf text extraction."""

from __future__ import annotations

from typing import Any

import httpx
import pytest

from app.core.config import Settings
from app.schemas.blueprint import ContextSource
from app.schemas.common import SourceType
from app.services.ingestion_service import DocumentParser
from app.services.media_service import GcsObjectDownload, MediaService
from tests.test_phase_2_ingestion import _build_minimal_flate_pdf


class _FakeMediaService:
    """Stub MediaService returning a configured GcsObjectDownload."""

    def __init__(self, result: GcsObjectDownload | None) -> None:
        self.result = result
        self.calls: list[tuple[str, dict[str, Any]]] = []

    async def download_object_async(
        self,
        object_ref: str,
        **kwargs: Any,
    ) -> GcsObjectDownload | None:
        self.calls.append((object_ref, kwargs))
        return self.result


class _FakeTokenProvider:
    """Stub GCP Metadata token provider for unit tests."""

    def is_enabled(self) -> bool:
        return True

    async def get_access_token(self) -> str:
        return "tok"

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        return None


@pytest.mark.asyncio
async def test_document_parser_downloads_pdf_from_private_gcs() -> None:
    """DocumentParser extracts CV PDF bytes via MediaService instead of anonymous HTTP."""
    pdf_bytes = _build_minimal_flate_pdf(
        [
            "EDUCACION",
            "Grado en Ingenieria Informatica 2015 - 2019",
        ]
    )
    fake_media = _FakeMediaService(
        GcsObjectDownload(pdf_bytes, '"etag1"', "application/pdf")
    )
    parser = DocumentParser(Settings(), media_service=fake_media)  # type: ignore[arg-type]
    source = ContextSource(
        source_id="cv-1",
        source_type=SourceType.PDF_DOCUMENT,
        uri_or_ref="https://storage.googleapis.com/bucket/drafts/bp/a1-cv.pdf",
        title="cv.pdf",
        metadata={
            "gcs_object_path": "drafts/bp/a1-cv.pdf",
            "mime_type": "application/pdf",
        },
    )

    result = await parser.extract(source)

    assert result.from_live_source is True
    assert result.etag == '"etag1"'
    assert "2015 - 2019" in result.cleaned_markdown
    assert not result.cleaned_markdown.startswith("[pdf_document]")
    assert fake_media.calls == [
        ("drafts/bp/a1-cv.pdf", {"if_none_match": None}),
    ]


@pytest.mark.asyncio
async def test_media_service_download_object_async_json_api_etag_and_403() -> None:
    """MediaService downloads via GCS JSON API with Bearer token, handles 304 and 403."""
    pdf_bytes = _build_minimal_flate_pdf(["CV Header", "Experience 2020 - 2026"])
    mode = {"status": 200}

    def _handler(request: httpx.Request) -> httpx.Response:
        assert (
            request.url.raw_path.split(b"?", 1)[0]
            == b"/storage/v1/b/test-media-bucket/o/drafts%2Fbp%2Fa1-cv.pdf"
        )
        assert request.url.params.get("alt") == "media"
        assert request.headers.get("Authorization") == "Bearer tok"

        if mode["status"] == 304:
            assert request.headers.get("If-None-Match") == '"etag1"'
            return httpx.Response(304)
        if mode["status"] == 403:
            return httpx.Response(403, text="Forbidden")
        return httpx.Response(
            200,
            content=pdf_bytes,
            headers={"ETag": '"etag1"', "Content-Type": "application/pdf"},
        )

    settings = Settings(gcs_media_bucket="test-media-bucket")
    async with httpx.AsyncClient(transport=httpx.MockTransport(_handler)) as client:
        media_service = MediaService(
            settings,
            token_provider=_FakeTokenProvider(),  # type: ignore[arg-type]
            http_client=client,
        )

        dl_ok = await media_service.download_object_async("drafts/bp/a1-cv.pdf")
        assert dl_ok is not None
        assert dl_ok.not_modified is False
        assert dl_ok.content == pdf_bytes
        assert dl_ok.etag == '"etag1"'
        assert dl_ok.content_type == "application/pdf"

        mode["status"] = 304
        dl_304 = await media_service.download_object_async(
            "drafts/bp/a1-cv.pdf",
            if_none_match='"etag1"',
        )
        assert dl_304 is not None
        assert dl_304.not_modified is True
        assert dl_304.etag == '"etag1"'

        mode["status"] = 403
        dl_403 = await media_service.download_object_async("drafts/bp/a1-cv.pdf")
        assert dl_403 is None


@pytest.mark.asyncio
async def test_document_parser_falls_back_when_gcs_and_http_403_fail() -> None:
    """When GCS download returns None and HTTP fallback returns 403, keep metadata fallback."""
    fake_media = _FakeMediaService(None)
    source = ContextSource(
        source_id="cv-403",
        source_type=SourceType.PDF_DOCUMENT,
        uri_or_ref="https://storage.googleapis.com/bucket/drafts/bp/a1-cv.pdf",
        title="cv.pdf",
        metadata={
            "gcs_object_path": "drafts/bp/a1-cv.pdf",
            "mime_type": "application/pdf",
        },
    )

    async with httpx.AsyncClient(
        transport=httpx.MockTransport(lambda _req: httpx.Response(403))
    ) as client:
        parser = DocumentParser(
            Settings(),
            http_client=client,
            media_service=fake_media,  # type: ignore[arg-type]
        )
        result = await parser.extract(source)

    assert result.cleaned_markdown.startswith("[pdf_document]")
    assert "drafts/bp/a1-cv.pdf" in result.cleaned_markdown
