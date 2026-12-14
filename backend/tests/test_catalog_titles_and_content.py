"""Tests for preserving user special-section titles and 0-token manual slot title editing."""

from __future__ import annotations

import asyncio
from datetime import UTC, datetime
from typing import Any
from unittest.mock import AsyncMock

from app.main import create_app
from app.schemas.api import (
    ApplyConfigNoAiRequest,
    HarnessExecuteRequest,
    UpdateSiteContentRequest,
)
from app.schemas.blueprint import (
    CatalogMode,
    CatalogSectionConfig,
    HarnessRunRecord,
    SiteBlueprint,
    SpecialSectionKind,
    SpecialSectionSpec,
)
from app.schemas.common import (
    DeploymentTarget,
    HarnessRunStatus,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    PageBlockKind,
    SiteStatus,
    StyleTheme,
)
from app.schemas.inference import InferenceBinding
from app.schemas.site_spec import (
    ComponentSpec,
    PageBlockSpec,
    PageSectionSpec,
    PageSpec,
    SiteSpec,
)
from app.services.harness_service import _HarnessRunContext


def _make_blueprint(title_es: str = "Proyectos") -> SiteBlueprint:
    now = datetime.now(UTC)
    return SiteBlueprint(
        blueprint_id="bp-titles",
        site_id="titles-site",
        subdomain="titles-site",
        site_title="Mi Portfolio",
        general_instructions="Portfolio técnico",
        recommended_theme=StyleTheme.BENTO,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        deployment_target=DeploymentTarget.GCP_PRIMARY,
        created_at=now,
        updated_at=now,
        special_sections=[
            SpecialSectionSpec(
                section_id="cat_3",
                kind=SpecialSectionKind.CATALOG,
                title=title_es,
                instructions="Catálogo de proyectos",
                catalog_config=CatalogSectionConfig(
                    mode=CatalogMode.AI_AUTO,
                    collection_name="catalog_cat_3",
                ),
            )
        ],
    )


def _make_site_spec(
    title_es: str = "Laboratorio en imágenes y demos",
    title_en: str = "Lab in images and demos",
) -> SiteSpec:
    comp = ComponentSpec(
        component_id="comp-cat_3",
        widget_id="cat_3",
        component_kind="CatalogIsland",
        engine_type=InferenceEngineType.DATABASE_ONLY,
        binding_id="bind-cat_3",
        collection_name="catalog_cat_3",
        props={
            "section_id": "cat_3",
            "title": title_es,
            "title_es": title_es,
            "title_en": title_en,
            "collection_name": "catalog_cat_3",
        },
    )
    return SiteSpec(
        spec_id="spec-titles-site-v1",
        site_id="titles-site",
        blueprint_id="bp-titles",
        version=1,
        status=SiteStatus.PUBLISHED,
        subdomain="titles-site",
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Mi Portfolio", "en": "My Portfolio"},
                meta_description_i18n={"es": "Desc", "en": "Desc EN"},
                blocks=[
                    PageBlockSpec(
                        block_id="hero",
                        kind=PageBlockKind.FREE_HTML,
                        order=0,
                        html_i18n={
                            "es": "<section><h1>Hola</h1></section>",
                            "en": "<section><h1>Hi</h1></section>",
                        },
                    ),
                    PageBlockSpec(
                        block_id="slot-cat_3",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=1,
                        slot_section_id="cat_3",
                        component=comp,
                    ),
                ],
                sections=[
                    PageSectionSpec(
                        section_id="cat_3",
                        order=1,
                        title_i18n={"es": title_es, "en": title_en},
                        layout_variant="interactive-island",
                        components=[comp],
                    )
                ],
            )
        ],
        inference_bindings=[
            InferenceBinding(
                binding_id="bind-cat_3",
                widget_id="cat_3",
                plane=InferencePlane.DATA_PLANE,
                engine_type=InferenceEngineType.DATABASE_ONLY,
                section_id="cat_3",
                primary_provider="firestore_native",
                model_name="firestore-native",
            )
        ],
        published_at=datetime.now(UTC),
    )


def test_harness_step3_and_step7_preserve_user_section_title_in_default_locale(
    monkeypatch: Any,
) -> None:
    app = create_app()
    site_service = app.state.site_service
    harness = app.state.harness_service
    registry = site_service.registry

    bp = _make_blueprint(title_es="Proyectos")
    run_rec = HarnessRunRecord(
        run_id="run-titles-1",
        blueprint_id=bp.blueprint_id,
        site_id=bp.site_id,
        status=HarnessRunStatus.RUNNING,
        started_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
    )
    ctx = _HarnessRunContext(
        run=run_rec,
        blueprint=bp,
        request=HarnessExecuteRequest(blueprint=bp),
        started_mono=0.0,
        queue=asyncio.Queue(),
        special_sections=list(bp.special_sections),
        site_description="Portfolio técnico",
    )

    llm_output = (
        "<!-- AWB_META\n"
        "{\n"
        '  "i18n": {"es": {"site_title": "Mi Portfolio", "hero_headline": "Hola", "hero_subtitle": "Sub", "meta_description": "Meta"}},\n'
        '  "section_titles": {"es": {"cat_3": "Laboratorio en imágenes y demos"}}\n'
        "}\n"
        "-->\n"
        '<!-- AWB_BLOCK id="hero" kind="free_html" -->\n'
        '<section class="awb-hero"><h1 class="awb-title">Hola</h1></section>\n'
        "<!-- /AWB_BLOCK -->\n"
        '<!-- AWB_SLOT section_id="cat_3" -->\n'
    )

    async def fake_invoke_creation_text(*args: Any, **kwargs: Any) -> str:
        return llm_output

    async def fake_translate(
        _ctx: _HarnessRunContext,
        *,
        raw_blocks: list[dict[str, Any]],
        raw_i18n: dict[str, Any],
        raw_section_titles: dict[str, Any],
        fallback_i18n: dict[str, dict[str, str]],
    ) -> None:
        # Must receive the user's exact default-locale title, not the LLM-invented one.
        assert raw_section_titles["es"]["cat_3"] == "Proyectos"
        raw_section_titles.setdefault("en", {})["cat_3"] = "Projects"
        raw_i18n.setdefault("en", {})["site_title"] = "My Portfolio"
        for blk in raw_blocks:
            if isinstance(blk.get("html_i18n"), dict) and "es" in blk["html_i18n"]:
                blk["html_i18n"]["en"] = blk["html_i18n"]["es"]

    monkeypatch.setattr(harness, "_invoke_creation_text", fake_invoke_creation_text)
    monkeypatch.setattr(harness, "_translate_layout_secondary_locales", fake_translate)
    monkeypatch.setattr(harness, "_emit", AsyncMock())

    asyncio.run(harness._step_3_design_layout_and_blocks(ctx))

    assert ctx.section_titles_i18n["cat_3"]["es"] == "Proyectos"
    assert ctx.section_titles_i18n["cat_3"]["en"] == "Projects"

    # Even if ctx.section_titles_i18n had a stale default-locale entry, Step 7 keeps sec.title.
    ctx.section_titles_i18n["cat_3"]["es"] = "Titulo Inventado"
    ctx.planned_blocks = [
        {
            "block_id": "hero",
            "kind": "free_html",
            "html_i18n": {
                "es": "<section><h1>Hola</h1></section>",
                "en": "<section><h1>Hi</h1></section>",
            },
            "scoped_css": "",
        },
        {"block_id": "slot-cat_3", "kind": "special_slot", "slot_section_id": "cat_3"},
    ]
    asyncio.run(harness._step_7_publish_and_version(ctx))
    spec = registry.specs[bp.site_id]
    slot_blk = next(
        b for b in spec.pages[0].blocks if b.kind == PageBlockKind.SPECIAL_SLOT
    )
    assert slot_blk.component is not None
    assert slot_blk.component.props["title"] == "Proyectos"
    assert slot_blk.component.props["title_es"] == "Proyectos"
    assert slot_blk.component.props["title_en"] == "Projects"


def test_update_site_content_edits_special_slot_titles_while_preserving_protected_fields() -> None:
    app = create_app()
    site_service = app.state.site_service
    registry = site_service.registry
    spec = _make_site_spec()
    registry.specs[spec.site_id] = spec

    slot_block = spec.pages[0].blocks[1]
    assert slot_block.component is not None
    tampered_comp = slot_block.component.model_copy(
        update={
            "binding_id": "evil-binding",
            "collection_name": "evil_collection",
            "component_kind": "EvilWidget",
            "props": {
                **slot_block.component.props,
                "title": "Proyectos",
                "title_es": "Proyectos",
                "title_en": "Projects",
                "collection_name": "evil_collection",
            },
        }
    )
    edited_slot = slot_block.model_copy(update={"component": tampered_comp})

    resp = asyncio.run(
        site_service.update_site_content(
            spec.site_id,
            UpdateSiteContentRequest(
                blocks=[spec.pages[0].blocks[0], edited_slot],
                change_summary="Renombrar catálogo",
            ),
        )
    )

    assert resp.version == 2
    saved_slot = resp.site_spec.pages[0].blocks[1]
    assert saved_slot.component is not None
    assert saved_slot.component.binding_id == "bind-cat_3"
    assert saved_slot.component.collection_name == "catalog_cat_3"
    assert saved_slot.component.component_kind == "CatalogIsland"
    assert saved_slot.component.props["collection_name"] == "catalog_cat_3"
    assert saved_slot.component.props["title"] == "Proyectos"
    assert saved_slot.component.props["title_es"] == "Proyectos"
    assert saved_slot.component.props["title_en"] == "Projects"


def test_apply_config_no_ai_propagates_updated_special_section_title() -> None:
    app = create_app()
    site_service = app.state.site_service
    registry = site_service.registry
    old_bp = _make_blueprint(title_es="Laboratorio en imágenes y demos")
    spec = _make_site_spec(
        title_es="Laboratorio en imágenes y demos",
        title_en="Lab in images and demos",
    )
    registry.blueprints[old_bp.site_id] = old_bp
    registry.plans[old_bp.blueprint_id] = old_bp
    registry.specs[spec.site_id] = spec

    updated_bp = old_bp.model_copy(
        update={
            "special_sections": [
                old_bp.special_sections[0].model_copy(update={"title": "Proyectos"})
            ]
        }
    )
    resp = asyncio.run(
        site_service.apply_config_no_ai(ApplyConfigNoAiRequest(blueprint=updated_bp))
    )

    saved_slot = resp.site_spec.pages[0].blocks[1]
    assert saved_slot.component is not None
    assert saved_slot.component.props["title"] == "Proyectos"
    assert saved_slot.component.props["title_es"] == "Proyectos"
    # Existing translated EN title stays intact when it wasn't an untranslated copy of old_title.
    assert saved_slot.component.props["title_en"] == "Lab in images and demos"
    assert resp.site_spec.pages[0].sections[0].title_i18n["es"] == "Proyectos"
