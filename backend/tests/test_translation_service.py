"""Tests for Google Cloud Translation API v3 client with HTML/SVG preservation and batching."""

from __future__ import annotations

import json

import httpx
import pytest

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.services.translation_service import TranslationService


@pytest.mark.asyncio
async def test_translation_service_html_preserves_svg_style_and_awb_attributes() -> None:
    captured_payloads: list[dict] = []

    def handler(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content.decode("utf-8"))
        captured_payloads.append(body)
        assert request.headers["authorization"] == "Bearer test-token-123"
        assert request.headers["x-goog-user-project"] == "demo-gcp-proj"
        assert body["mimeType"] == "text/html"
        return httpx.Response(
            200,
            json={
                "translations": [
                    {
                        "translatedText": txt.replace("Hola mundo", "Hello world")
                    }
                    for txt in body["contents"]
                ]
            },
        )

    client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    settings = Settings(
        gcp_project_id="demo-gcp-proj",
        enable_gcp_translation=True,
    )
    svc = TranslationService(
        settings,
        http_client=client,
        access_token_override="test-token-123",
    )
    assert svc.is_available() is True

    raw_html = (
        '<section class="awb-hero" data-awb-fx="blur-text">'
        '<svg viewBox="0 0 10 10"><path d="M0 0 L10 10"/></svg>'
        "<h1>Hola mundo</h1>"
        "<code>npm run build</code>"
        "</section>"
    )
    out = await svc.translate_html_blocks(
        [raw_html],
        source_locale="es",
        target_locale="en",
    )
    await client.aclose()

    assert len(captured_payloads) == 1
    assert '<svg viewBox="0 0 10 10"><path d="M0 0 L10 10"/></svg>' not in captured_payloads[0]["contents"][0]
    assert "<h1>Hello world</h1>" in out[0]
    assert 'data-awb-fx="blur-text"' in out[0]
    assert '<svg viewBox="0 0 10 10"><path d="M0 0 L10 10"/></svg>' in out[0]
    assert "<code>npm run build</code>" in out[0]


@pytest.mark.asyncio
async def test_translation_service_raises_provider_error_on_http_failure() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(403, json={"error": {"message": "Permission denied"}})

    client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    settings = Settings(
        gcp_project_id="demo-gcp-proj",
        enable_gcp_translation=True,
    )
    svc = TranslationService(
        settings,
        http_client=client,
        access_token_override="test-token-123",
    )

    with pytest.raises(ProviderExecutionError):
        await svc.translate_texts(
            ["Hola"],
            source_locale="es",
            target_locale="en",
        )
    await client.aclose()
