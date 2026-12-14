"""Regression tests for MCP plan_site fidelity and CatalogBatchGenerateRequest limits."""

from __future__ import annotations

import json
from typing import Any

import pytest

from app.core.config import Settings
from app.main import create_app
from app.schemas.api import CatalogBatchGenerateRequest, PlanSiteRequest
from app.schemas.blueprint import ContextSource
from app.schemas.common import (
    CatalogGeneratableField,
    DecisionProvider,
    DeploymentTarget,
    GenerativeProvider,
    PlannedSectionType,
    SourceType,
    SpecialSectionKind,
    StyleTheme,
)
from tests.helpers import FakeCreationController, install_fake_creation_llm


def _make_settings() -> Settings:
    return Settings(
        app_env="test",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
        creation_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        creation_default_model="gemini-4-hydrogen",
    )


@pytest.mark.asyncio
async def test_plan_site_preserves_instructions_sources_theme_and_repeated_catalogs() -> None:
    app = create_app(_make_settings())
    ctrl = FakeCreationController()
    plan_payload: dict[str, Any] = {
        "site_description": "Portfolio breve",
        "planner_rationale": "Dos catálogos + evaluador + asistente RAG.",
        "collections": [
            {
                "collection_name": "projects",
                "purpose": "Proyectos técnicos",
                "fields": [{"name": "title", "field_type": "string", "filterable": True}],
            },
            {
                "collection_name": "skills",
                "purpose": "Habilidades técnicas",
                "fields": [{"name": "title", "field_type": "string", "filterable": True}],
            },
        ],
        "sections": [
            {
                "section_type": "catalog_db",
                "enabled": True,
                "title_es": "Proyectos",
                "title_en": "Projects",
                "layout_variant": "bento-grid",
                "purpose_instructions": "Catálogo de proyectos.",
                "widget_title_es": "Proyectos",
                "widget_title_en": "Projects",
                "rationale": "0 tokens.",
            },
            {
                "section_type": "catalog_db",
                "enabled": True,
                "title_es": "Habilidades Técnicas",
                "title_en": "Technical Skills",
                "layout_variant": "bento-grid",
                "purpose_instructions": "Catálogo de habilidades.",
                "widget_title_es": "Habilidades",
                "widget_title_en": "Skills",
                "rationale": "0 tokens.",
            },
            {
                "section_type": "decision_evaluator",
                "enabled": True,
                "title_es": "Evaluador de Encaje",
                "title_en": "Fit Evaluator",
                "layout_variant": "split-panel",
                "purpose_instructions": "Evaluar ofertas.",
                "widget_title_es": "Semáforo",
                "widget_title_en": "Semaphore",
                "rationale": "System 1.",
            },
            {
                "section_type": "rag_assistant",
                "enabled": True,
                "title_es": "Asistente CV",
                "title_en": "CV Assistant",
                "layout_variant": "interactive-island",
                "purpose_instructions": "Responder sobre CV.",
                "widget_title_es": "Chat CV",
                "widget_title_en": "CV Chat",
                "rationale": "RAG.",
            },
        ],
        "evaluator_criteria": [],
    }
    ctrl.raw_override_by_widget["planner-harness"] = json.dumps(plan_payload, ensure_ascii=False)
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    goal_prompt = "Texto literal completo del portfolio que no debe perderse."
    repo_source = ContextSource(
        source_id="repo-awb",
        source_type=SourceType.GITHUB_REPO,
        uri_or_ref="https://github.com/flm33p/gcp-agentic-web-builder",
        title="gcp-agentic-web-builder",
        sync_enabled=True,
    )
    req = PlanSiteRequest(
        site_id="portfolio-flm33p",
        subdomain="portfolio-flm33p",
        site_title="Francisco Latorre Mena — Portfolio",
        goal_prompt=goal_prompt,
        preferred_theme=StyleTheme.SHOWCASE,
        style_id="showcase",
        show_theme_selector=True,
        deployment_target=DeploymentTarget.HYBRID_LOAD_BALANCED,
        sources=[repo_source],
        requested_sections=[
            PlannedSectionType.CATALOG_DB,
            PlannedSectionType.CATALOG_DB,
            PlannedSectionType.DECISION_EVALUATOR,
            PlannedSectionType.RAG_ASSISTANT,
        ],
    )

    resp = await app.state.planner_service.plan_site(req)
    bp = resp.blueprint

    assert bp.general_instructions == goal_prompt
    assert len(bp.general_reference_sources) == 1
    assert bp.general_reference_sources[0].source_id == "repo-awb"
    assert bp.design_tokens.theme == StyleTheme.SHOWCASE
    assert bp.design_tokens.style_id == "showcase"
    assert bp.design_tokens.style_name == "Editorial Showcase"

    catalog_sections = [s for s in bp.sections if s.section_type == PlannedSectionType.CATALOG_DB]
    assert len(catalog_sections) == 2
    assert catalog_sections[0].section_id == "sec-catalog"
    assert catalog_sections[1].section_id == "sec-catalog-2"
    assert catalog_sections[0].widgets[0].collection_name == "projects"
    assert catalog_sections[1].widgets[0].collection_name == "skills"

    assert len(bp.special_sections) == 4
    special_catalogs = [s for s in bp.special_sections if s.kind == SpecialSectionKind.CATALOG]
    assert len(special_catalogs) == 2
    assert special_catalogs[0].catalog_config is not None
    assert special_catalogs[0].catalog_config.collection_name == "projects"
    assert special_catalogs[1].catalog_config is not None
    assert special_catalogs[1].catalog_config.collection_name == "skills"
    assert any(s.kind == SpecialSectionKind.EVALUATOR for s in bp.special_sections)
    assert any(s.kind == SpecialSectionKind.RAG for s in bp.special_sections)


def test_catalog_batch_generate_accepts_extended_instructions() -> None:
    req = CatalogBatchGenerateRequest(
        collection_name="projects",
        target_columns=[CatalogGeneratableField.TITLE, CatalogGeneratableField.DESCRIPTION],
        allow_new_items=True,
        new_items_count=6,
        instructions="x" * 3500,
    )
    assert len(req.instructions) == 3500
