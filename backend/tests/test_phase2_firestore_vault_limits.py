"""Phase 2 hardening tests: global Data Plane rate limit/LRU, Firestore strict mode, Vault immutability, no default models, and Cache-Control."""

from __future__ import annotations

import json
import time
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError, RateLimitExceededError
from app.gateways.dual_gateway import DualInferenceGateway
from app.main import create_app
from app.schemas.api import (
    BuildSiteRequest,
    PlanSiteRequest,
    UpsertSecretRequest,
    UpsertTelegramRequest,
)
from app.schemas.blueprint import ContextSource
from app.schemas.common import (
    DecisionProvider,
    DecisionQuestionType,
    GenerativeProvider,
    InferencePlane,
    SecretProviderKey,
    SourceType,
    StyleTheme,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    EmbeddingRequest,
    GenerativeSynthesisRequest,
)
from app.services.ingestion_service import IngestionService
from app.services.planner_service import PlannerService
from app.services.secret_vault_service import SecretVaultService
from app.services.site_service import (
    FirestoreRepository,
    FirestoreVector,
    InMemorySiteRegistry,
    SiteService,
    from_firestore_fields,
    to_firestore_fields,
)
from app.services.telegram_service import TelegramNotifier
from tests.helpers import install_fake_creation_llm

REPO_ROOT = Path(__file__).resolve().parents[2]


@pytest.mark.asyncio
async def test_data_plane_global_rate_limit_and_lru_ttl_bounds(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify global Data Plane rate cap across IPs and bounded LRU/TTL caches + rate windows."""
    fake_now = [1000.0]
    monkeypatch.setattr(time, "monotonic", lambda: fake_now[0])

    settings = Settings(
        data_plane_rate_limit_per_min=5,
        data_plane_global_rate_limit_per_min=10,
        gateway_cache_max_entries=32,
        gateway_cache_ttl_seconds=30,
        gateway_rate_window_max_keys=64,
    )
    gw = DualInferenceGateway(settings)

    q = DecisionQuestionSpec(
        question_id="q1",
        type=DecisionQuestionType.NOUL,
        instructions="Does text match criteria?",
    )

    # 10 requests across 5 different IPs consume the global 10/min Data Plane quota (no per-IP limit hit)
    for idx in range(10):
        resp = await gw.evaluate_decision(
            DecisionEvaluationRequest(
                site_id=f"site-{idx % 2}",
                widget_id="eval-1",
                plane=InferencePlane.DATA_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text=f"Sample payload {idx}",
                questions=[q],
                use_cache=True,
                client_ip=f"198.51.100.{idx % 5 + 1}",
            )
        )
        assert resp.output_tokens == 0

    # 11th request from a brand new IP is still rejected by the global cap
    with pytest.raises(RateLimitExceededError) as exc_global:
        await gw.evaluate_decision(
            DecisionEvaluationRequest(
                site_id="site-other",
                widget_id="eval-1",
                plane=InferencePlane.DATA_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text="Brand new IP payload",
                questions=[q],
                use_cache=False,
                client_ip="203.0.113.99",
            )
        )
    assert exc_global.value.status_code == 429
    assert exc_global.value.details.get("scope") == "global_data_plane"

    # Advancing monotonic clock expires TTL entries cleanly
    fake_now[0] += 31.0
    assert len(gw._decision_cache) == 0

    # Separate gateway with higher global quota verifies LRU cache maxsize=32 & rate_window_max_keys=64
    gw_bounds = DualInferenceGateway(
        Settings(
            data_plane_rate_limit_per_min=5,
            data_plane_global_rate_limit_per_min=200,
            gateway_cache_max_entries=32,
            gateway_cache_ttl_seconds=300,
            gateway_rate_window_max_keys=64,
        )
    )
    for idx in range(80):
        await gw_bounds.evaluate_decision(
            DecisionEvaluationRequest(
                site_id="site-bounds",
                widget_id="eval-1",
                plane=InferencePlane.DATA_PLANE,
                provider=DecisionProvider.CALIBRATED_FALLBACK,
                input_text=f"Distinct payload {idx}",
                questions=[q],
                use_cache=True,
                client_ip=f"198.51.101.{idx + 1}",
            )
        )
    assert len(gw_bounds._decision_cache) == 32
    assert len(gw_bounds._rate_windows) <= 64


@pytest.mark.asyncio
async def test_generate_embeddings_covered_by_rate_limit_cache_and_circuit_breaker() -> None:
    """Verify generate_embeddings enforces Data Plane rate limit, LRU cache, and circuit breaker."""
    settings = Settings(
        data_plane_rate_limit_per_min=2,
        data_plane_global_rate_limit_per_min=10,
        decision_circuit_breaker_threshold=2,
        circuit_breaker_cooldown_seconds=60,
    )
    gw = DualInferenceGateway(settings)
    calls = {"count": 0, "fail": False}

    async def _fake_embed_texts(
        req: EmbeddingRequest,
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        calls["count"] += 1
        if calls["fail"]:
            raise ProviderExecutionError("Simulated embedding upstream 503")
        return GenerativeProvider.GEMINI_AI_STUDIO, "gemini-embedding-001", [[0.5, 0.5] for _ in req.texts]

    gw.generative_gateway.embed_texts = _fake_embed_texts  # type: ignore[method-assign]

    # First Data Plane call executes upstream; second identical text hits cache
    r1 = await gw.generate_embeddings(
        EmbeddingRequest(
            site_id="site-emb",
            plane=InferencePlane.DATA_PLANE,
            client_ip="192.0.2.10",
            texts=["hello world"],
        )
    )
    r2 = await gw.generate_embeddings(
        EmbeddingRequest(
            site_id="site-emb",
            plane=InferencePlane.DATA_PLANE,
            client_ip="192.0.2.10",
            texts=["hello world"],
        )
    )
    assert r1.vectors == r2.vectors == [[0.5, 0.5]]
    assert calls["count"] == 1

    # Third call from same IP exceeds Data Plane per-IP limit=2/min
    with pytest.raises(RateLimitExceededError) as exc_rate:
        await gw.generate_embeddings(
            EmbeddingRequest(
                site_id="site-emb",
                plane=InferencePlane.DATA_PLANE,
                client_ip="192.0.2.10",
                texts=["third uncached query"],
            )
        )
    assert exc_rate.value.status_code == 429

    # Two upstream failures on Control Plane open the embedding circuit breaker
    calls["fail"] = True
    for i in range(2):
        with pytest.raises(ProviderExecutionError):
            await gw.generate_embeddings(
                EmbeddingRequest(
                    site_id="site-emb",
                    plane=InferencePlane.CONTROL_PLANE,
                    texts=[f"fail-{i}"],
                )
            )
    calls_at_open = calls["count"]
    with pytest.raises(ProviderExecutionError) as exc_open:
        await gw.generate_embeddings(
            EmbeddingRequest(
                site_id="site-emb",
                plane=InferencePlane.CONTROL_PLANE,
                texts=["after-open"],
            )
        )
    assert "Circuit breaker open" in exc_open.value.message
    assert calls["count"] == calls_at_open


@pytest.mark.asyncio
async def test_firestore_pagination_errors_codec_atomic_commit_and_strict_vector_search() -> None:
    """Verify full pagination (>100 docs), explicit 503 errors, native types, :commit, and strict findNearest."""
    # 1. Codec check for datetime -> timestampValue & FirestoreVector -> __vector__ mapValue
    dt = datetime(2026, 11, 26, 12, 0, 0, tzinfo=UTC)
    encoded = to_firestore_fields({"ts": dt, "vec": FirestoreVector([0.25, 0.75])})
    assert encoded["ts"] == {"timestampValue": "2026-11-26T12:00:00Z"}
    assert encoded["vec"] == {
        "mapValue": {
            "fields": {
                "__type__": {"stringValue": "__vector__"},
                "value": {
                    "arrayValue": {
                        "values": [{"doubleValue": 0.25}, {"doubleValue": 0.75}]
                    }
                },
            }
        }
    }
    decoded = from_firestore_fields(encoded)
    assert decoded["ts"] == "2026-11-26T12:00:00Z"
    assert decoded["vec"] == [0.25, 0.75]

    # 2. Pagination (>100 docs) + explicit 503 error propagation + strict :runQuery findNearest
    all_items = [
        {"name": f"projects/p/databases/(default)/documents/items/doc-{i}", "fields": to_firestore_fields({"idx": i})}
        for i in range(125)
    ]
    fail_mode = {"active": False, "runquery_500": False}
    recorded: list[tuple[str, str, dict[str, Any] | None]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        recorded.append(
            (
                request.method,
                str(request.url),
                json.loads(request.content.decode("utf-8")) if request.content else None,
            )
        )
        if fail_mode["active"]:
            return httpx.Response(500, json={"error": "firestore down"})

        if request.method == "POST" and request.url.path.endswith("/documents:runQuery"):
            if fail_mode["runquery_500"]:
                return httpx.Response(500, json={"error": "index failure"})
            return httpx.Response(
                200,
                json=[
                    {
                        "document": {
                            "name": "projects/p/databases/(default)/documents/sites/vec-site/rag_chunks/c1",
                            "fields": to_firestore_fields(
                                {"text": "Nearest result via Firestore findNearest"}
                            ),
                        }
                    }
                ],
            )

        if request.method == "POST" and request.url.path.endswith("/documents:commit"):
            return httpx.Response(200, json={"writeResults": []})

        if request.method == "GET" and request.url.path.endswith("/documents/items"):
            token = request.url.params.get("pageToken")
            if not token:
                return httpx.Response(200, json={"documents": all_items[:50], "nextPageToken": "p2"})
            if token == "p2":
                return httpx.Response(200, json={"documents": all_items[50:100], "nextPageToken": "p3"})
            return httpx.Response(200, json={"documents": all_items[100:]})

        if request.method == "GET" and request.url.path.endswith("/documents/missing"):
            return httpx.Response(404, json={"error": "not found"})
        if request.method == "DELETE" and request.url.path.endswith("/documents/missing"):
            return httpx.Response(404, json={"error": "not found"})
        return httpx.Response(200, json={"fields": {}})

    # Production GCP mode (no emulator host)
    prod_settings = Settings(
        gcp_project_id="prod-proj",
        firestore_emulator_host=None,
        gemini_api_key="prod-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as fs_client:
        repo = FirestoreRepository(prod_settings, http_client=fs_client)
        assert repo.is_production_gcp() is True

        # Multi-page list_documents returns all 125 items
        listed = await repo.list_documents("items", page_size=50)
        assert len(listed) == 125
        assert listed[0]["idx"] == 0 and listed[-1]["idx"] == 124

        # 404 semantics preserved
        assert await repo.get_document("missing") is None
        assert await repo.delete_document("missing") is True

        # 500 propagates explicitly as DomainError(503 persistence_unavailable)
        fail_mode["active"] = True
        for op in (
            repo.get_document("sites/x"),
            repo.list_documents("sites"),
            repo.upsert_document("sites/x", {"a": 1}),
            repo.delete_document("sites/x"),
            repo.commit_writes([repo.build_update_write("sites/x", {"a": 1})]),
            repo.find_nearest_rag_chunks("x", [0.1, 0.2]),
        ):
            with pytest.raises(DomainError) as fs_err:
                await op
            assert fs_err.value.status_code == 503
            assert fs_err.value.error_code == "persistence_unavailable"
        fail_mode["active"] = False

        # Atomic publish_site_atomically sends single :commit with stale version cleanup
        gw = DualInferenceGateway(prod_settings)
        install_fake_creation_llm(gw)
        site_service = SiteService(
            settings=prod_settings,
            registry=InMemorySiteRegistry(),
            gateway=gw,
            telegram=TelegramNotifier(prod_settings),
            firestore=repo,
        )
        planner = PlannerService(prod_settings, gw, site_service)
        recorded.clear()
        plan = await planner.plan_site(
            PlanSiteRequest(
                site_id="vec-site",
                subdomain="vec-site",
                site_title="Vector Site",
                goal_prompt="Vector site test.",
                preferred_theme=StyleTheme.MINIMAL,
                preferred_decision_provider=DecisionProvider.CALIBRATED_FALLBACK,
                sources=[
                    ContextSource(
                        source_id="note",
                        source_type=SourceType.RAW_TEXT,
                        uri_or_ref="Cloud Run vector search",
                    )
                ],
            )
        )
        recorded.clear()
        build = await site_service.build_site(
            BuildSiteRequest(blueprint=plan.blueprint, publish_immediately=True)
        )
        assert build.site_spec.version == 1

        commit_reqs = [c for c in recorded if c[0] == "POST" and c[1].endswith(":commit")]
        # At least one commit for RAG chunks (containing FirestoreVector + timestampValue) and one for publish
        assert len(commit_reqs) >= 2
        rag_commit = commit_reqs[0][2]
        assert rag_commit is not None
        first_chunk_fields = rag_commit["writes"][0]["update"]["fields"]
        assert "__type__" in first_chunk_fields["embedding"]["mapValue"]["fields"]
        assert "timestampValue" in first_chunk_fields["indexed_at"]

        publish_commit = commit_reqs[-1][2]
        assert publish_commit is not None
        write_names = [
            w["update"]["name"]
            for w in publish_commit["writes"]
            if "update" in w
        ]
        assert any(n.endswith("/sites/vec-site") for n in write_names)
        assert any("/versions/v1" in n for n in write_names)
        assert any("/specs/" in n for n in write_names)

        # Strict :runQuery findNearest in production GCP (never scans GET /rag_chunks)
        recorded.clear()
        rag_results = await site_service.query_site_rag(
            "vec-site", "vector search query", section_id="rag-assistant", top_k=3
        )
        assert rag_results == ["Nearest result via Firestore findNearest"]
        assert any(":runQuery" in url for _, url, _ in recorded)
        assert not any(m == "GET" and "/rag_chunks" in url for m, url, _ in recorded)

        runquery_payload = next(body for _, url, body in recorded if ":runQuery" in url)
        assert runquery_payload is not None
        sq = runquery_payload["structuredQuery"]
        assert sq["findNearest"]["distanceMeasure"] == "COSINE"
        assert sq["findNearest"]["vectorField"]["fieldPath"] == "embedding"
        assert sq["findNearest"]["queryVector"]["mapValue"]["fields"]["__type__"]["stringValue"] == "__vector__"

        # Strict failure: if :runQuery fails in prod GCP, raise 503 with zero cosine fallback
        fail_mode["runquery_500"] = True
        recorded.clear()
        with pytest.raises(DomainError) as rq_err:
            await site_service.query_site_rag("vec-site", "will fail", top_k=3)
        assert rq_err.value.status_code == 503
        assert not any(m == "GET" and "/rag_chunks" in url for m, url, _ in recorded)


@pytest.mark.asyncio
async def test_secret_vault_ttl_physical_delete_hmac_and_on_demand_consumers(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify Vault 60s hydration TTL, physical DELETE, keyed HMAC fingerprint, immutable Settings, and cold-start resolution."""
    fake_now = [5000.0]
    monkeypatch.setattr(time, "monotonic", lambda: fake_now[0])

    docs: dict[str, dict[str, Any]] = {}
    fs_calls: list[tuple[str, str]] = []

    def fs_handler(request: httpx.Request) -> httpx.Response:
        fs_calls.append((request.method, request.url.path))
        marker = "/documents/"
        rel = request.url.path.split(marker, 1)[1].strip("/") if marker in request.url.path else ""
        if request.method == "PATCH":
            body = json.loads(request.content.decode("utf-8"))
            docs[rel] = {
                "name": f"projects/p/databases/(default)/documents/{rel}",
                "fields": body.get("fields", {}),
            }
            return httpx.Response(200, json=docs[rel])
        if request.method == "DELETE":
            docs.pop(rel, None)
            return httpx.Response(200, json={})
        if request.method == "GET":
            if rel in docs:
                return httpx.Response(200, json=docs[rel])
            prefix = f"{rel}/"
            children = [
                d
                for k, d in docs.items()
                if k.startswith(prefix) and "/" not in k[len(prefix) :]
            ]
            return httpx.Response(200, json={"documents": children})
        return httpx.Response(405)

    settings = Settings(
        gcp_project_id="vault-phase2-proj",
        firestore_emulator_host="localhost:8085",
        secret_vault_key="vault-phase2-master-key-123456789",
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(fs_handler)) as fs_client:
        repo = FirestoreRepository(settings, http_client=fs_client)
        vault = SecretVaultService(settings, firestore=repo)

        exp = datetime.now(UTC) + timedelta(days=5)
        await vault.upsert_telegram(
            UpsertTelegramRequest(
                bot_token="bot-secret-phase2",
                chat_id="-10011223344",
                expires_at=exp,
            )
        )
        gh_resp = await vault.upsert_secret(
            UpsertSecretRequest(
                secret_key=SecretProviderKey.GITHUB_TOKEN,
                secret_value="ghp_phase2_token_value",
                expires_at=exp,
            )
        )

        # Settings object in RAM is NEVER mutated with plaintext secrets
        assert settings.telegram_bot_token is None
        assert settings.telegram_chat_id is None
        assert settings.github_token is None

        # Keyed HMAC-SHA256 fingerprint & native timestampValue expire_at stored in Firestore
        gh_status = next(s for s in gh_resp.secrets if s.secret_key == SecretProviderKey.GITHUB_TOKEN)
        assert gh_status.fingerprint_sha256.startswith("hmac-sha256:")
        assert "timestampValue" in docs["_admin_vault/github_token"]["fields"]["expire_at"]

        # Within 60s TTL, repeated mutations/reads do NOT re-list _admin_vault from Firestore
        fs_calls.clear()
        await vault.get_admin_settings()
        await vault.get_admin_settings()
        assert not any(m == "GET" and "_admin_vault" in p for m, p in fs_calls)

        # Cold-start consumers resolve Telegram + GitHub tokens lazily from Vault without Settings mutation
        cold_settings = Settings(
            gcp_project_id="vault-phase2-proj",
            firestore_emulator_host="localhost:8085",
            secret_vault_key="vault-phase2-master-key-123456789",
        )
        cold_repo = FirestoreRepository(cold_settings, http_client=fs_client)
        cold_vault = SecretVaultService(cold_settings, firestore=cold_repo)

        tg_posts: list[str] = []
        gh_auths: list[str] = []

        def tg_handler(request: httpx.Request) -> httpx.Response:
            tg_posts.append(str(request.url))
            return httpx.Response(200, json={"ok": True})

        def gh_handler(request: httpx.Request) -> httpx.Response:
            gh_auths.append(request.headers.get("Authorization", ""))
            return httpx.Response(
                200,
                json={"full_name": "acme/repo", "default_branch": "main", "name": "repo"},
            )

        async with (
            httpx.AsyncClient(transport=httpx.MockTransport(tg_handler)) as tg_client,
            httpx.AsyncClient(transport=httpx.MockTransport(gh_handler)) as gh_client,
        ):
            notifier = TelegramNotifier(cold_settings, http_client=tg_client, vault_service=cold_vault)
            sent = await notifier.send_alert("Cold start alert")
            assert sent is True
            assert tg_posts and "bot-secret-phase2" in tg_posts[0]

            ingestion = IngestionService(cold_settings, github_http_client=gh_client, vault_service=cold_vault)
            await ingestion.extract_source(
                ContextSource(
                    source_id="gh-1",
                    source_type=SourceType.GITHUB_REPO,
                    uri_or_ref="https://github.com/acme/repo",
                )
            )
            assert gh_auths and gh_auths[0] == "Bearer ghp_phase2_token_value"

        assert cold_settings.telegram_bot_token is None
        assert cold_settings.github_token is None

        # Delete performs physical DELETE (no tombstone retained)
        fs_calls.clear()
        await vault.delete_secret(SecretProviderKey.GITHUB_TOKEN)
        assert ("DELETE", "/v1/projects/vault-phase2-proj/databases/(default)/documents/_admin_vault/github_token") in fs_calls
        assert "_admin_vault/github_token" not in docs


@pytest.mark.asyncio
async def test_no_default_generative_models_and_clef_model_fixed() -> None:
    """Verify no default generative models exist, synthesize fails 422 without model, and Clef uses @cf/cloudflare/clef-flash."""
    defaults = Settings()
    assert defaults.gemini_model_low == ""
    assert defaults.gemini_model_mid == ""
    assert defaults.gemini_model_high == ""
    assert defaults.creation_default_model == ""
    assert defaults.rag_default_model == ""
    assert defaults.ollama_default_model == ""
    assert defaults.byok_openai_model == ""
    assert defaults.cf_clef_model == "@cf/cloudflare/clef-flash"

    gw = DualInferenceGateway(Settings(gemini_api_key="key-no-model"))
    with pytest.raises(DomainError) as exc_info:
        await gw.synthesize(
            GenerativeSynthesisRequest(
                plane=InferencePlane.CONTROL_PLANE,
                provider=GenerativeProvider.GEMINI_AI_STUDIO,
                prompt="Generate without explicit model",
                fallback_providers=[],
            )
        )
    assert exc_info.value.status_code == 422
    assert exc_info.value.error_code == "model_not_configured"

    agents_md = (REPO_ROOT / "AGENTS.md").read_text(encoding="utf-8")
    assert "@cf/cloudflare/clef-flash" in agents_md
    assert "Sin modelos generativos por defecto" in agents_md


def test_public_read_cache_control_headers_and_astro_index() -> None:
    """Verify public read endpoints emit edge Cache-Control and mutations/404s do not."""
    settings = Settings(
        gemini_api_key="cache-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    install_fake_creation_llm(app.state.dual_gateway)

    with TestClient(app) as client:
        plan_res = client.post(
            "/api/v1/admin/sites/plan",
            json={
                "site_id": "cache-site",
                "subdomain": "cache-site",
                "site_title": "Cache Site",
                "goal_prompt": "Test Cache-Control headers on public endpoints.",
                "preferred_decision_provider": "calibrated_fallback",
                "sources": [],
            },
        )
        assert plan_res.status_code == 200
        build_res = client.post(
            "/api/v1/admin/sites/build",
            json={"blueprint": plan_res.json()["blueprint"], "publish_immediately": True},
        )
        assert build_res.status_code == 200

        expected_cc = "public, max-age=30, s-maxage=60, stale-while-revalidate=30"
        res_resolve = client.get("/api/v1/sites/resolve?site_id=cache-site")
        assert res_resolve.status_code == 200
        assert res_resolve.headers.get("cache-control") == expected_cc

        res_spec = client.get("/api/v1/sites/cache-site/spec")
        assert res_spec.status_code == 200
        assert res_spec.headers.get("cache-control") == expected_cc

        res_col = client.get("/api/v1/sites/cache-site/collections/projects")
        assert res_col.status_code == 200
        assert res_col.headers.get("cache-control") == expected_cc

        # 404 must not receive public read caching
        res_missing = client.get("/api/v1/sites/unknown-site/spec")
        assert res_missing.status_code == 404
        assert "public" not in (res_missing.headers.get("cache-control") or "")

        # Visitor POST /ai-action must not emit public Cache-Control
        res_ai = client.post(
            "/api/v1/sites/cache-site/ai-action",
            json={
                "widget_id": "system1-evaluator",
                "locale": "es",
                "input_text": "Evaluate cache safety",
            },
        )
        assert res_ai.status_code == 200
        assert "public" not in (res_ai.headers.get("cache-control") or "")

    astro_src = (REPO_ROOT / "web_engine" / "src" / "pages" / "index.astro").read_text(
        encoding="utf-8"
    )
    loader_src = (REPO_ROOT / "web_engine" / "src" / "lib" / "ssr-site-loader.ts").read_text(
        encoding="utf-8"
    )
    assert "loadSsrSitePage" in astro_src
    assert "public, max-age=60, s-maxage=300, stale-while-revalidate=120" in loader_src
    assert "no-store, no-cache, must-revalidate" in loader_src


@pytest.mark.asyncio
async def test_index_site_rag_chunks_batches_by_item_count_and_char_budget() -> None:
    """Verify _index_site_rag_chunks splits >100 items, respects char budget, and handles oversized single chunks."""
    settings = Settings(
        gcp_project_id="batch-proj",
        firestore_emulator_host=None,
        gemini_api_key="batch-key",
        creation_default_model="gemini-4-hydrogen",
        rag_default_model="gemini-4-hydrogen",
    )
    gw = DualInferenceGateway(settings)
    recorded_batches: list[list[str]] = []

    async def _fake_embed_texts(
        req: EmbeddingRequest,
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        recorded_batches.append(list(req.texts))
        return (
            GenerativeProvider.GEMINI_AI_STUDIO,
            "gemini-embedding-001",
            [[float(len(t)), 1.0] for t in req.texts],
        )

    gw.generative_gateway.embed_texts = _fake_embed_texts  # type: ignore[method-assign]
    site_service = SiteService(
        settings=settings,
        registry=InMemorySiteRegistry(),
        gateway=gw,
        telegram=TelegramNotifier(settings),
        firestore=FirestoreRepository(settings),
    )

    # 1) 174 chunks -> batches <= 50 items (and <= 100), >= 4 calls, preserves order
    chunks_174 = [
        {
            "chunk_id": f"c-{idx}",
            "section_title": f"Section {idx}",
            "text": f"Chunk body {idx}",
            "content_sha256": f"sha-{idx}",
        }
        for idx in range(174)
    ]
    indexed_174 = await site_service._index_site_rag_chunks(
        "large-rag-site",
        chunks_174,
        section_id="sec-rag",
        rag_index_id="rag_docs",
    )
    assert len(indexed_174) == 174
    assert len(recorded_batches) >= 4
    assert all(1 <= len(b) <= 50 for b in recorded_batches)
    assert [d["chunk_id"] for d in indexed_174] == [f"c-{idx}" for idx in range(174)]
    assert [d["text"] for d in indexed_174] == [f"Chunk body {idx}" for idx in range(174)]
    assert all(d["embedding"] == [float(len(d["text"])), 1.0] for d in indexed_174)

    # 2) 30 chunks of 2,500 chars each (75,000 chars total <= 50 items) -> splits by char budget
    recorded_batches.clear()
    chunks_char_budget = [
        {
            "chunk_id": f"cb-{idx}",
            "section_title": f"Long {idx}",
            "text": f"{idx:02d}-" + ("x" * 2497),
            "content_sha256": f"cb-sha-{idx}",
        }
        for idx in range(30)
    ]
    indexed_cb = await site_service._index_site_rag_chunks(
        "char-budget-site",
        chunks_char_budget,
        section_id="sec-rag",
        rag_index_id="rag_docs",
    )
    assert len(indexed_cb) == 30
    assert len(recorded_batches) >= 2
    assert all(sum(len(t) for t in b) <= 40_000 for b in recorded_batches)

    # 3) Single chunk exceeding 40,000 chars (60,000 chars) -> commits in 1 batch without looping
    recorded_batches.clear()
    oversized = [
        {
            "chunk_id": "huge-0",
            "section_title": "Huge",
            "text": "y" * 60_000,
            "content_sha256": "huge-sha",
        }
    ]
    indexed_huge = await site_service._index_site_rag_chunks(
        "huge-chunk-site",
        oversized,
        section_id="sec-rag",
        rag_index_id="rag_docs",
    )
    assert len(indexed_huge) == 1
    assert len(recorded_batches) == 1
    assert len(recorded_batches[0]) == 1


@pytest.mark.asyncio
async def test_firestore_commit_writes_respects_byte_budget(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Verify FirestoreRepository.commit_writes splits batches by serialized JSON byte cap."""
    import app.services.site_service as site_service_mod

    monkeypatch.setattr(site_service_mod, "_FIRESTORE_COMMIT_MAX_BYTES", 2000)

    commit_bodies: list[dict[str, Any]] = []

    def handler(request: httpx.Request) -> httpx.Response:
        if request.method == "POST" and request.url.path.endswith("/documents:commit"):
            commit_bodies.append(json.loads(request.content.decode("utf-8")))
            return httpx.Response(200, json={"writeResults": []})
        return httpx.Response(200, json={})

    settings = Settings(
        gcp_project_id="commit-proj",
        firestore_emulator_host="127.0.0.1:8080",
    )
    async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as fs_client:
        repo = FirestoreRepository(settings, http_client=fs_client)
        writes = [
            repo.build_update_write(f"sites/s/rag_chunks/c{i}", {"text": "a" * 600})
            for i in range(6)
        ]
        # Add one single write larger than the 2000-byte cap
        writes.append(
            repo.build_update_write("sites/s/rag_chunks/oversized", {"text": "b" * 2400})
        )
        ok = await repo.commit_writes(writes)
        assert ok is True

    assert len(commit_bodies) >= 3
    committed_writes = [w for body in commit_bodies for w in body["writes"]]
    assert len(committed_writes) == 7
    for body in commit_bodies:
        if len(body["writes"]) > 1:
            raw_size = len(json.dumps(body["writes"], separators=(",", ":")).encode("utf-8"))
            assert raw_size <= 2000
    assert commit_bodies[-1]["writes"][0]["update"]["name"].endswith("/oversized")
