"""Phase 2 tests: GitHub API connector, pure-Python PDF parser, markdown.new ETag + SHA-256 delta sync, and ZIP export."""

from __future__ import annotations

import base64
import io
import json
import zipfile
import zlib
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas.api import BuildSiteRequest, PlanSiteRequest, SyncSiteRequest
from app.schemas.blueprint import ContextSource
from app.schemas.common import DecisionProvider, LocaleCode, SourceType, StyleTheme
from app.services.ingestion_service import (
    DocumentParser,
    GitHubRepoExtractor,
    IngestionService,
    MarkdownUrlExtractor,
    clean_dynamic_noise,
)
from app.services.planner_service import PlannerService
from app.services.site_service import (
    FirestoreRepository,
    InMemorySiteRegistry,
    SiteService,
)
from app.services.telegram_service import TelegramNotifier
from tests.helpers import install_fake_creation_llm


class _FakeFirestoreEmulator:
    """In-memory Firestore REST v1 emulator for Phase 2 ingestion tests."""

    def __init__(self) -> None:
        self.documents: dict[str, dict[str, Any]] = {}

    def handler(self, request: httpx.Request) -> httpx.Response:
        if request.method == "POST" and request.url.path.endswith("/documents:commit"):
            body = json.loads(request.content.decode("utf-8"))
            marker = "/documents/"
            for write in body.get("writes", []):
                if not isinstance(write, dict):
                    continue
                if "update" in write and isinstance(write["update"], dict):
                    name = str(write["update"].get("name") or "")
                    if marker in name:
                        rel = name.split(marker, 1)[1].strip("/")
                        self.documents[rel] = {
                            "name": f"projects/local/databases/(default)/documents/{rel}",
                            "fields": write["update"].get("fields", {}),
                        }
                elif "delete" in write and isinstance(write["delete"], str):
                    name = write["delete"]
                    if marker in name:
                        rel = name.split(marker, 1)[1].strip("/")
                        self.documents.pop(rel, None)
            return httpx.Response(200, json={"writeResults": []})

        marker = "/documents/"
        if marker not in request.url.path:
            return httpx.Response(404)
        rel_path = request.url.path.split(marker, 1)[1].strip("/")
        if request.method == "PATCH":
            body = json.loads(request.content.decode("utf-8"))
            self.documents[rel_path] = {
                "name": f"projects/local/databases/(default)/documents/{rel_path}",
                "fields": body.get("fields", {}),
            }
            return httpx.Response(200, json=self.documents[rel_path])
        if request.method == "GET":
            if rel_path in self.documents:
                return httpx.Response(200, json=self.documents[rel_path])
            prefix = f"{rel_path}/"
            children = [
                doc
                for doc_path, doc in self.documents.items()
                if doc_path.startswith(prefix) and "/" not in doc_path[len(prefix) :]
            ]
            if children:
                return httpx.Response(200, json={"documents": children})
            if len(rel_path.split("/")) % 2 == 1:
                return httpx.Response(200, json={"documents": []})
            return httpx.Response(404)
        if request.method == "DELETE":
            self.documents.pop(rel_path, None)
            return httpx.Response(200, json={})
        return httpx.Response(405)


def _build_minimal_flate_pdf(lines: list[str]) -> bytes:
    """Construct a valid binary PDF 1.4 with a compressed FlateDecode text stream."""
    stream_ops = ["BT", "/F1 12 Tf", "72 720 Td"]
    for idx, line in enumerate(lines):
        escaped = line.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
        if idx > 0:
            stream_ops.append("0 -18 Td")
        stream_ops.append(f"({escaped}) Tj")
    stream_ops.append("ET")
    raw_stream = "\n".join(stream_ops).encode("latin-1")
    compressed = zlib.compress(raw_stream)

    objects = [
        b"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n",
        b"2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n",
        (
            b"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
            b"/Contents 4 0 R >>\nendobj\n"
        ),
        (
            f"4 0 obj\n<< /Length {len(compressed)} /Filter /FlateDecode >>\nstream\n".encode(
                "ascii"
            )
            + compressed
            + b"\nendstream\nendobj\n"
        ),
    ]
    out = bytearray(b"%PDF-1.4\n")
    offsets: list[int] = []
    for obj in objects:
        offsets.append(len(out))
        out.extend(obj)
    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode("ascii"))
    for off in offsets:
        out.extend(f"{off:010d} 00000 n \n".encode("ascii"))
    out.extend(
        f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n".encode(
            "ascii"
        )
    )
    return bytes(out)


@pytest.mark.asyncio
async def test_github_repo_extractor_live_and_304_etag() -> None:
    """GitHubRepoExtractor parses repo, README, tree, releases and honors HTTP 304 ETag."""
    state = {"etag": '"gh-etag-v1"', "calls": 0}
    readme_b64 = base64.b64encode(
        b"# Awesome Engine\n\nBuilt with FastAPI and Firestore.\n\n## Features\n- Zero cost\n"
    ).decode("ascii")

    def _gh_handler(request: httpx.Request) -> httpx.Response:
        state["calls"] += 1
        path = request.url.path
        if path == "/repos/acme/awesome-engine":
            if request.headers.get("If-None-Match") == state["etag"]:
                return httpx.Response(304, headers={"ETag": state["etag"]})
            return httpx.Response(
                200,
                headers={"ETag": state["etag"]},
                json={
                    "name": "awesome-engine",
                    "full_name": "acme/awesome-engine",
                    "description": "Serverless AI portfolio builder",
                    "stargazers_count": 420,
                    "language": "Python",
                    "topics": ["fastapi", "gcp", "astro"],
                    "default_branch": "main",
                    "html_url": "https://github.com/acme/awesome-engine",
                },
            )
        if path == "/repos/acme/awesome-engine/readme":
            return httpx.Response(200, json={"encoding": "base64", "content": readme_b64})
        if path == "/repos/acme/awesome-engine/git/trees/main":
            return httpx.Response(
                200,
                json={"tree": [{"path": "backend/app/main.py"}, {"path": "web_engine/astro.config.mjs"}]},
            )
        if path == "/repos/acme/awesome-engine/releases":
            return httpx.Response(
                200,
                json=[
                    {
                        "tag_name": "v1.2.0",
                        "name": "Phase 2 Release",
                        "published_at": "2026-11-17T00:00:00Z",
                        "body": "Added ETag + SHA-256 ingestion",
                    }
                ],
            )
        return httpx.Response(404)

    settings = Settings()
    src = ContextSource(
        source_id="gh-awesome",
        source_type=SourceType.GITHUB_REPO,
        uri_or_ref="https://github.com/acme/awesome-engine",
        title="Awesome Engine",
    )

    async with httpx.AsyncClient(transport=httpx.MockTransport(_gh_handler)) as client:
        extractor = GitHubRepoExtractor(settings, http_client=client)
        first = await extractor.extract(src)
        assert first.not_modified is False
        assert first.from_live_source is True
        assert first.etag == '"gh-etag-v1"'
        assert "backend/app/main.py" in first.cleaned_markdown
        assert "v1.2.0" in first.cleaned_markdown
        assert "Built with FastAPI and Firestore." in first.cleaned_markdown
        assert len(first.structured_items) == 1
        item = first.structured_items[0]
        assert item["stars"] == 420
        assert item["latest_release"] == "v1.2.0"
        assert "fastapi" in item["tags"]

        calls_before_304 = state["calls"]
        second = await extractor.extract(src, stored_etag=first.etag)
        assert second.not_modified is True
        assert state["calls"] == calls_before_304 + 1


@pytest.mark.asyncio
async def test_document_parser_flate_pdf_and_markdown_file(tmp_path: Path) -> None:
    """DocumentParser extracts FlateDecode PDF streams and local .md files into SHA-256 chunks."""
    pdf_bytes = _build_minimal_flate_pdf(
        [
            "Jane Doe - Senior Cloud Architect",
            "Experience",
            "Led GCP Cloud Run and Firestore Vector Search platform.",
            "Skills",
            "Python 3.12, FastAPI, Astro, React, Terraform",
        ]
    )
    pdf_b64 = base64.b64encode(pdf_bytes).decode("ascii")
    parser = DocumentParser(Settings())

    pdf_src = ContextSource(
        source_id="cv-pdf",
        source_type=SourceType.PDF_DOCUMENT,
        uri_or_ref=f"data:application/pdf;base64,{pdf_b64}",
        title="LinkedIn Export CV",
    )
    pdf_res = await parser.extract(pdf_src)
    assert pdf_res.from_live_source is True
    assert "Senior Cloud Architect" in pdf_res.cleaned_markdown
    assert "## Experience" in pdf_res.cleaned_markdown
    assert "## Skills" in pdf_res.cleaned_markdown
    assert len(pdf_res.chunks) >= 2
    assert pdf_res.chunks[0].chunk_id == "src-cv-pdf"
    assert len(pdf_res.content_sha256) == 64

    md_path = tmp_path / "notes.md"
    md_path.write_text("# Notes\n\nGenerated at: 2026-11-17T10:00:00Z\n\nClean content here.", encoding="utf-8")
    md_res = await parser.extract(
        ContextSource(
            source_id="notes-md",
            source_type=SourceType.RAW_TEXT,
            uri_or_ref=str(md_path),
        )
    )
    assert md_res.from_live_source is True
    assert "Generated at" not in md_res.cleaned_markdown
    assert "Clean content here." in md_res.cleaned_markdown


@pytest.mark.asyncio
async def test_two_stage_etag_sha256_sync_and_selective_embedding_recompute() -> None:
    """Verify Stage 1 (HTTP 304), Stage 2 (noise-only SHA-256 match), and partial chunk recomputation."""
    remote_state = {
        "etag": '"news-etag-1"',
        "body": (
            "# AI Radar\n\n"
            "Generated at: 2026-11-17T08:00:00Z\n"
            "Advertisement: Buy widgets\n\n"
            "## Gemini Decisions API Released\n"
            "Zero output tokens with calibrated scoring.\n\n"
            "## Astro Islands Guide\n"
            "Ship zero JavaScript by default.\n"
        ),
    }

    def _md_handler(request: httpx.Request) -> httpx.Response:
        if request.headers.get("If-None-Match") == remote_state["etag"]:
            return httpx.Response(304, headers={"ETag": remote_state["etag"]})
        return httpx.Response(
            200,
            headers={"ETag": remote_state["etag"], "Last-Modified": "Tue, 17 Nov 2026 08:00:00 GMT"},
            text=remote_state["body"],
        )

    fake_fs = _FakeFirestoreEmulator()
    tg_calls: list[dict[str, Any]] = []

    def _tg_handler(request: httpx.Request) -> httpx.Response:
        tg_calls.append(json.loads(request.content.decode("utf-8")))
        return httpx.Response(200, json={"ok": True})

    settings = Settings(
        gcp_project_id="phase2-test",
        firestore_emulator_host="localhost:8085",
        gemini_api_key="phase2-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
        telegram_bot_token="tg-token",
        telegram_chat_id="tg-chat",
    )

    async with (
        httpx.AsyncClient(transport=httpx.MockTransport(fake_fs.handler)) as fs_client,
        httpx.AsyncClient(transport=httpx.MockTransport(_md_handler)) as web_client,
        httpx.AsyncClient(transport=httpx.MockTransport(_tg_handler)) as tg_client,
    ):
        gateway = DualInferenceGateway(settings)
        install_fake_creation_llm(gateway)
        tg = TelegramNotifier(settings, http_client=tg_client)
        fs_repo = FirestoreRepository(settings, http_client=fs_client)
        ingestion = IngestionService(settings, web_http_client=web_client)
        site_service = SiteService(
            settings=settings,
            registry=InMemorySiteRegistry(),
            gateway=gateway,
            telegram=tg,
            firestore=fs_repo,
            ingestion_service=ingestion,
        )
        planner = PlannerService(settings, gateway, site_service)

        plan_resp = await planner.plan_site(
            PlanSiteRequest(
                site_id="ai-radar",
                subdomain="ai-radar",
                site_title="AI Radar News",
                goal_prompt="Daily AI news portal powered by markdown.new and SHA-256 sync.",
                preferred_theme=StyleTheme.MINIMAL,
                supported_locales=[LocaleCode.ES, LocaleCode.EN],
                preferred_decision_provider=DecisionProvider.CALIBRATED_FALLBACK,
                sources=[
                    ContextSource(
                        source_id="ai-feed",
                        source_type=SourceType.MARKDOWN_URL,
                        uri_or_ref="https://example.org/ai-feed",
                        title="AI Feed",
                    )
                ],
            )
        )
        await site_service.build_site(
            BuildSiteRequest(blueprint=plan_resp.blueprint, publish_immediately=True)
        )

        # Verify news collection auto-populated from markdown.new extraction
        news_col = await site_service.query_collection("ai-radar", "news")
        assert news_col.tokens_consumed == 0
        assert news_col.total >= 2

        # Spy on generate_embeddings to verify exact chunk texts sent for vectorization
        embedding_calls: list[list[str]] = []
        orig_generate_embeddings = gateway.generate_embeddings

        async def _spied_generate_embeddings(req: Any) -> Any:
            embedding_calls.append(list(req.texts))
            return await orig_generate_embeddings(req)

        gateway.generate_embeddings = _spied_generate_embeddings  # type: ignore[method-assign]

        # Stage 1: HTTP 304 Not Modified -> 0 embeddings recomputed
        sync_304 = await site_service.sync_site("ai-radar", SyncSiteRequest(force=False))
        assert sync_304.skipped_unchanged == 1
        assert sync_304.updated_sources == 0
        assert sync_304.embeddings_recomputed == 0
        assert embedding_calls == []

        # Stage 2: ETag rotates, ONLY dynamic noise (timestamp + ad) changes -> 0 embeddings recomputed!
        remote_state["etag"] = '"news-etag-2"'
        remote_state["body"] = (
            "# AI Radar\n\n"
            "Generated at: 2026-11-17T09:30:00Z\n"
            "Advertisement: Different banner today\n\n"
            "## Gemini Decisions API Released\n"
            "Zero output tokens with calibrated scoring.\n\n"
            "## Astro Islands Guide\n"
            "Ship zero JavaScript by default.\n"
        )
        assert clean_dynamic_noise(remote_state["body"]).startswith("# AI Radar")
        sync_noise = await site_service.sync_site("ai-radar", SyncSiteRequest(force=False))
        assert sync_noise.skipped_unchanged == 1
        assert sync_noise.updated_sources == 0
        assert sync_noise.embeddings_recomputed == 0
        assert embedding_calls == []

        # Stage 3: Only ONE section changes -> ONLY 1 chunk embedding recomputed!
        remote_state["etag"] = '"news-etag-3"'
        remote_state["body"] = (
            "# AI Radar\n\n"
            "## Gemini Decisions API Released\n"
            "Zero output tokens with calibrated scoring.\n\n"
            "## Astro Islands Guide\n"
            "Ship zero JavaScript by default with React islands and Design Tokens.\n"
        )
        sync_delta = await site_service.sync_site("ai-radar", SyncSiteRequest(force=False))
        assert sync_delta.updated_sources == 1
        assert sync_delta.embeddings_recomputed == 1
        assert len(embedding_calls) == 1
        assert len(embedding_calls[0]) == 1
        assert "Design Tokens" in embedding_calls[0][0]
        assert any("Site Synced" in msg["text"] for msg in tg_calls)


def test_markdown_new_url_builder_and_zip_export_endpoint() -> None:
    """Verify markdown.new URL formatting and Admin-only GET /api/v1/admin/sites/{site_id}/export.zip."""
    extractor = MarkdownUrlExtractor(Settings())
    assert extractor.build_markdown_new_url("https://news.ycombinator.com") == (
        "https://markdown.new/https://news.ycombinator.com"
    )
    assert extractor.build_markdown_new_url("https://markdown.new/https://example.com") == (
        "https://markdown.new/https://example.com"
    )

    from tests.helpers import install_fake_oidc_admin

    settings = Settings(
        require_oidc_auth=True,
        admin_allowed_emails="admin@example.test",
        gemini_api_key="zip-gemini-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)
    headers = install_fake_oidc_admin(app, admin_email="admin@example.test")
    client = TestClient(app)

    plan_resp = client.post(
        "/api/v1/admin/sites/plan",
        headers=headers,
        json={
            "site_id": "zip-portfolio",
            "subdomain": "zip-portfolio",
            "site_title": "ZIP Export Portfolio",
            "goal_prompt": "Portfolio with downloadable static Astro ZIP package.",
            "preferred_theme": "bento",
            "preferred_decision_provider": "calibrated_fallback",
            "sources": [
                {
                    "source_id": "bio",
                    "source_type": "raw_text",
                    "uri_or_ref": "Cloud engineer building zero-cost serverless platforms.",
                    "title": "Bio",
                }
            ],
        },
    )
    assert plan_resp.status_code == 200
    blueprint = plan_resp.json()["blueprint"]
    build_resp = client.post(
        "/api/v1/admin/sites/build",
        headers=headers,
        json={"blueprint": blueprint, "publish_immediately": True},
    )
    assert build_resp.status_code == 200

    # Public export route was removed for security; admin route requires Bearer Auth
    public_zip_resp = client.get("/api/v1/sites/zip-portfolio/export.zip")
    assert public_zip_resp.status_code == 404

    unauth_zip_resp = client.get("/api/v1/admin/sites/zip-portfolio/export.zip")
    assert unauth_zip_resp.status_code == 401

    zip_resp = client.get(
        "/api/v1/admin/sites/zip-portfolio/export.zip",
        headers=headers,
    )
    assert zip_resp.status_code == 200
    assert zip_resp.headers["content-type"] == "application/zip"

    with zipfile.ZipFile(io.BytesIO(zip_resp.content), "r") as zf:
        names = set(zf.namelist())
        assert {
            "README.md",
            "package.json",
            "wrangler.toml",
            "styles/design-tokens.css",
            "data/site-spec.json",
            "data/collections/projects.json",
            "index.html",
            "es/index.html",
            "en/index.html",
        }.issubset(names)
        spec_json = json.loads(zf.read("data/site-spec.json").decode("utf-8"))
        assert spec_json["site_id"] == "zip-portfolio"
        assert "bento" in zf.read("index.html").decode("utf-8")
