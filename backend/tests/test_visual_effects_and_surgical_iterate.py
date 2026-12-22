"""Tests for curated React Bits visual effects catalog, nh3 preservation, and surgical site iteration."""

from __future__ import annotations

import json
from datetime import UTC, datetime

import httpx
import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.blueprint import SiteBlueprint
from app.schemas.common import (
    DeploymentTarget,
    GenerativeProvider,
    HarnessEventKind,
    InferenceEngineType,
    LocaleCode,
    PageBlockKind,
    StyleTheme,
    VisualEffectsMode,
)
from app.schemas.site_spec import (
    ComponentSpec,
    PageBlockSpec,
    PageSpec,
    SiteSpec,
)
from app.services.html_sanitizer import sanitize_free_html
from app.services.translation_service import TranslationService
from app.services.visual_effects_catalog import (
    VALID_VISUAL_EFFECT_IDS,
    build_visual_effects_prompt_section,
)
from tests.helpers import FakeCreationController, install_fake_creation_llm


def _make_settings() -> Settings:
    return Settings(
        environment="test",
        require_oidc_auth=False,
        gemini_api_key="test-gemini-key",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        web_engine_public_url="https://web.example.com",
    )


def _auth_headers() -> dict[str, str]:
    return {"Authorization": "Bearer test-admin-token"}


def test_visual_effects_catalog_endpoint_and_nh3_sanitization() -> None:
    app = create_app(_make_settings())
    client = TestClient(app)

    resp = client.get("/api/v1/admin/visual-effects", headers=_auth_headers())
    assert resp.status_code == 200
    payload = resp.json()
    assert payload["preview_base_url"] == "https://web.example.com"
    ids = {e["effect_id"] for e in payload["effects"]}
    assert ids == set(VALID_VISUAL_EFFECT_IDS)
    assert len(ids) == 23
    assert {
        "decrypted-text",
        "glitch-text",
        "rotating-text",
        "glare-hover",
        "star-border",
        "magnet",
        "squares",
        "particles",
        "variable-proximity",
        "text-type",
        "click-spark",
        "border-beam",
        "waves",
    } <= ids

    dirty = (
        '<div class="awb-card" data-awb-fx="glare-hover" data-awb-bg="squares" '
        'onclick="alert(1)"><script>evil()</script><h2 data-awb-fx="decrypted-text">Hola</h2>'
        '<span data-awb-fx="rotating-text">A|B</span></div>'
    )
    cleaned = sanitize_free_html(dirty)
    assert 'data-awb-fx="glare-hover"' in cleaned
    assert 'data-awb-bg="squares"' in cleaned
    assert 'data-awb-fx="decrypted-text"' in cleaned
    assert 'data-awb-fx="rotating-text"' in cleaned
    assert "onclick" not in cleaned
    assert "<script" not in cleaned


def test_visual_effects_prompt_section_respects_mode() -> None:
    assert build_visual_effects_prompt_section(VisualEffectsMode.OFF, ["blur-text"]) == ""

    custom_prompt = build_visual_effects_prompt_section(
        VisualEffectsMode.CUSTOM, ["blur-text", "aurora", "unknown-fx"]
    )
    assert "blur-text" in custom_prompt
    assert "aurora" in custom_prompt
    assert "spotlight-card" not in custom_prompt
    assert "unknown-fx" not in custom_prompt

    auto_prompt = build_visual_effects_prompt_section(VisualEffectsMode.AUTO, [])
    assert "spotlight-card" in auto_prompt
    assert "dot-grid" in auto_prompt


def test_surgical_iterate_patches_only_target_block_and_preserves_intact_and_slots() -> None:
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    now = datetime.now(UTC)
    untouched_es = '<section class="awb-section"><h2>Sobre nosotros intacto</h2><p>Texto original.</p></section>'
    untouched_en = '<section class="awb-section"><h2>About us intact</h2><p>Original copy.</p></section>'

    spec = SiteSpec(
        spec_id="spec-surg-v1",
        site_id="surg-site",
        blueprint_id="bp-surg",
        subdomain="surg-site",
        version=1,
        deployment_target=DeploymentTarget.GCP_PRIMARY,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Sitio Quirúrgico", "en": "Surgical Site"},
                meta_description_i18n={"es": "Desc ES", "en": "Desc EN"},
                blocks=[
                    PageBlockSpec(
                        block_id="hero",
                        kind=PageBlockKind.FREE_HTML,
                        order=0,
                        html_i18n={
                            "es": '<header class="awb-hero"><h1>Título v1</h1></header>',
                            "en": '<header class="awb-hero"><h1>Title v1</h1></header>',
                        },
                        scoped_css=".awb-hero { padding: 1rem; }",
                    ),
                    PageBlockSpec(
                        block_id="about",
                        kind=PageBlockKind.FREE_HTML,
                        order=1,
                        html_i18n={"es": untouched_es, "en": untouched_en},
                        scoped_css=".awb-section { margin-top: 2rem; }",
                    ),
                    PageBlockSpec(
                        block_id="slot-catalog",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=2,
                        slot_section_id="catalog",
                        component=ComponentSpec(
                            component_id="comp-cat",
                            widget_id="w-cat",
                            component_kind="CatalogIsland",
                            engine_type=InferenceEngineType.DATABASE_ONLY,
                            binding_id="b-cat",
                            props={"title_es": "Catálogo", "title_en": "Catalog"},
                        ),
                    ),
                ],
            )
        ],
        published_at=now,
    )
    app.state.site_service.registry.specs["surg-site"] = spec
    app.state.site_service._record_in_memory_site_version(spec, change_summary="v1")

    # LLM attempts to update 'hero' and accidentally delete 'slot-catalog'
    ctrl.raw_override_by_widget["harness-iterate-patch"] = (
        '<!-- AWB_PATCH op="update" id="hero" -->\n'
        "<style>.awb-hero { padding-top: 3rem; }</style>\n"
        '<header class="awb-hero"><h1 data-awb-fx="blur-text">Título v2</h1></header>\n'
        "<!-- /AWB_PATCH -->\n"
        '<!-- AWB_PATCH op="delete" id="slot-catalog" -->'
    )

    resp = client.post(
        "/api/v1/admin/sites/surg-site/iterate",
        headers=_auth_headers(),
        json={
            "instructions": "Cambia el título del hero a Título v2 con efecto blur-text",
            "target_block_ids": ["hero"],
            "visual_effects_mode": "custom",
            "enabled_visual_effects": ["blur-text"],
        },
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["previous_version"] == 1
    assert data["site_spec"]["version"] == 2
    assert data["modified_block_ids"] == ["hero"]
    assert data["deleted_block_ids"] == []
    assert data["translated_via"] == "llm"
    assert any("slot especial" in w.lower() for w in data["warnings"])

    blocks = {b["block_id"]: b for b in data["site_spec"]["pages"][0]["blocks"]}
    assert "Título v2" in blocks["hero"]["html_i18n"]["es"]
    assert 'data-awb-fx="blur-text"' in blocks["hero"]["html_i18n"]["es"]
    assert "[EN]" in blocks["hero"]["html_i18n"]["en"]
    # Untouched block preserved bit-for-bit across ES and EN
    assert blocks["about"]["html_i18n"]["es"] == untouched_es
    assert blocks["about"]["html_i18n"]["en"] == untouched_en
    # Protected special slot still exists
    assert "slot-catalog" in blocks
    # Only patch + patch_i18n were invoked (no harness-analyze, harness-catalog, harness-evaluator)
    assert [c.widget_id for c in ctrl.calls] == [
        "harness-iterate-patch",
        "harness-iterate-i18n",
    ]


@pytest.mark.asyncio
async def test_harness_uses_gcp_translation_when_available() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.content.decode("utf-8"))
        return httpx.Response(
            200,
            json={
                "translations": [
                    {"translatedText": f"[GCP-EN] {txt}"} for txt in body["contents"]
                ]
            },
        )

    http_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    settings = _make_settings().model_copy(
        update={"gcp_project_id": "prod-proj-123", "enable_gcp_translation": True}
    )
    app = create_app(settings)
    app.state.harness_service.translation_service = TranslationService(
        settings,
        http_client=http_client,
        access_token_override="gcp-tok",
    )
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    client = TestClient(app)

    bp = SiteBlueprint(
        blueprint_id="bp-gcp-tr",
        site_id="gcp-tr-site",
        subdomain="gcp-tr-site",
        site_title="GCP Translation Test",
        general_instructions="Sitio de prueba",
        recommended_theme=StyleTheme.BENTO,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        special_sections=[],
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )

    with client.stream(
        "POST",
        "/api/v1/admin/projects/run",
        headers=_auth_headers(),
        json={"blueprint": bp.model_dump(mode="json")},
    ) as resp:
        events = [
            json.loads(ln[5:].strip())
            for ln in resp.iter_lines()
            if ln.startswith("data:")
        ]

    await http_client.aclose()
    assert events[-1]["kind"] == HarnessEventKind.RUN_COMPLETED.value
    # LLM translation was NOT called because GCP Cloud Translation handled it
    assert "harness-design-i18n" not in [c.widget_id for c in ctrl.calls]
    spec = client.get("/api/v1/sites/gcp-tr-site/spec").json()
    assert "[GCP-EN]" in spec["pages"][0]["blocks"][0]["html_i18n"]["en"]
