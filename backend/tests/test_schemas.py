"""Strict Pydantic v2 domain contract tests for SiteBlueprint, InferenceBinding, and SiteSpec."""

from datetime import UTC, datetime

import pytest
from pydantic import ValidationError

from app.schemas import (
    CatalogManualItem,
    CatalogMode,
    CatalogSectionConfig,
    CollectionFieldSpec,
    ColorSchemeMode,
    ContextSource,
    DecisionProvider,
    DecisionQuestionSpec,
    DecisionQuestionType,
    DesignTokens,
    EvaluatorCriterionSpec,
    EvaluatorSectionConfig,
    FirestoreCollectionSchema,
    GenerativeProvider,
    GlobalDecisionScore,
    GuardrailFailurePolicy,
    HarnessBudgetLimits,
    InferenceBinding,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    ModelTier,
    PageBlockKind,
    PageBlockSpec,
    PageSectionSpec,
    PageSpec,
    RagIndexConfig,
    RagSectionConfig,
    ReasoningEffort,
    SecretStorageTarget,
    SectionBlueprint,
    SemaphoreLevel,
    SiteBlueprint,
    SiteSpec,
    SiteStatus,
    SourceType,
    SpecialSectionKind,
    SpecialSectionSpec,
    StorageStrategy,
    StyleTheme,
    SyncInterval,
    SyncSourcesSectionConfig,
    VisitorAIActionRequest,
    WidgetBlueprint,
)
from app.services.site_service import (
    _sanitize_legacy_blueprint_dict,
    _sanitize_legacy_site_spec_dict,
)


def test_strict_extra_forbid_rejects_unknown_fields() -> None:
    """Ensure extra='forbid' prevents schema drift across Python/Dart/TS contracts."""
    with pytest.raises(ValidationError):
        InferenceBinding(
            binding_id="b-1",
            widget_id="w-1",
            engine_type=InferenceEngineType.DECISION_MODEL,
            primary_provider=DecisionProvider.GEMINI_DECISIONS,
            model_name="gemini-decision-1",
            unexpected_field="drift",
        )


def test_decision_question_validation_rules() -> None:
    """Verify choice and score criteria constraints match Gemini Decisions API limits."""
    with pytest.raises(ValidationError):
        DecisionQuestionSpec(
            question_id="q_choice",
            type=DecisionQuestionType.CHOICE,
            instructions="Choose tier",
            choice_criteria={"only_one": "Needs at least 2 options"},
        )

    with pytest.raises(ValidationError):
        DecisionQuestionSpec(
            question_id="q_score",
            type=DecisionQuestionType.SCORE,
            instructions="Rate GPU",
            score_criteria=["Only one level"],
        )

    valid_score = DecisionQuestionSpec(
        question_id="gpu_tier",
        type=DecisionQuestionType.SCORE,
        instructions="Score laptop GPU",
        score_criteria=["Weak", "Medium", "Strong"],
    )
    assert valid_score.type == DecisionQuestionType.SCORE


def test_per_model_reasoning_effort_validation() -> None:
    """Hydrogen supports minimal..xhigh, while Argon and Carbon support only low/medium/high."""
    hydrogen_xhigh = InferenceBinding(
        binding_id="b-h",
        widget_id="w-h",
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        primary_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        model_name="gemini-4-hydrogen",
        model_tier=ModelTier.LOW,
        reasoning_effort=ReasoningEffort.XHIGH,
    )
    assert hydrogen_xhigh.reasoning_effort == ReasoningEffort.XHIGH

    with pytest.raises(ValidationError):
        InferenceBinding(
            binding_id="b-a",
            widget_id="w-a",
            engine_type=InferenceEngineType.GENERATIVE_RAG,
            primary_provider=GenerativeProvider.GEMINI_AI_STUDIO,
            model_name="gemini-4-argon",
            model_tier=ModelTier.MID,
            reasoning_effort=ReasoningEffort.XHIGH,
        )

    with pytest.raises(ValidationError):
        InferenceBinding(
            binding_id="b-c",
            widget_id="w-c",
            engine_type=InferenceEngineType.GENERATIVE_RAG,
            primary_provider=GenerativeProvider.GEMINI_AI_STUDIO,
            model_name="gemini-4-carbon",
            model_tier=ModelTier.HIGH,
            reasoning_effort=ReasoningEffort.MINIMAL,
        )


def test_site_blueprint_and_site_spec_roundtrip_for_prd_use_cases() -> None:
    """Validate SiteBlueprint -> SiteSpec instantiation covering Decision + RAG + DB."""
    now = datetime.now(UTC)
    bindings = [
        InferenceBinding(
            binding_id="bind-projects-db",
            widget_id="projects-grid",
            plane=InferencePlane.DATA_PLANE,
            engine_type=InferenceEngineType.DATABASE_ONLY,
            primary_provider="firestore_native",
            model_name="firestore-query-v1",
            rag_collection="projects",
        ),
        InferenceBinding(
            binding_id="bind-laptop-decision",
            widget_id="laptop-semaphore",
            plane=InferencePlane.DATA_PLANE,
            engine_type=InferenceEngineType.DECISION_MODEL,
            primary_provider=DecisionProvider.GEMINI_DECISIONS,
            model_name="gemini-decision-1",
            decision_questions=[
                DecisionQuestionSpec(
                    question_id="cpu_eval",
                    type=DecisionQuestionType.SCORE,
                    instructions="Evaluate CPU performance",
                    score_criteria=["Weak", "Medium", "Strong"],
                ),
                DecisionQuestionSpec(
                    question_id="suitable_ml",
                    type=DecisionQuestionType.NOUL,
                    instructions="Is this laptop suitable for local ML?",
                    noul_true_description="Dedicated RTX GPU and >=16GB RAM",
                    noul_false_description="Integrated GPU or low RAM",
                ),
            ],
        ),
        InferenceBinding(
            binding_id="bind-cv-rag",
            widget_id="cv-tailor",
            plane=InferencePlane.DATA_PLANE,
            engine_type=InferenceEngineType.GENERATIVE_RAG,
            primary_provider=GenerativeProvider.GEMINI_AI_STUDIO,
            model_name="gemini-4-hydrogen",
            model_tier=ModelTier.LOW,
            reasoning_effort=ReasoningEffort.MEDIUM,
            use_vertex_ai=False,
            rag_collection="cv_chunks",
        ),
    ]

    blueprint = SiteBlueprint(
        blueprint_id="bp-portfolio-01",
        site_id="portfolio-main",
        subdomain="alex-dev",
        site_title="Alex Dev Portfolio",
        site_description="AI & Cloud Portfolio with tailored CV generation and project catalog.",
        recommended_theme=StyleTheme.BENTO,
        supported_locales=[LocaleCode.ES, LocaleCode.EN],
        default_locale=LocaleCode.ES,
        sources=[
            ContextSource(
                source_id="src-gh",
                source_type=SourceType.GITHUB_REPO,
                uri_or_ref="https://github.com/example/ai-engine",
            ),
            ContextSource(
                source_id="src-cv",
                source_type=SourceType.PDF_DOCUMENT,
                uri_or_ref="gs://bucket/cv.pdf",
            ),
        ],
        collections=[
            FirestoreCollectionSchema(
                collection_name="projects",
                firestore_path_template="sites/portfolio-main/collections/projects",
                purpose="Filterable project grid",
                fields=[
                    CollectionFieldSpec(
                        name="stack",
                        field_type="string_array",
                        filterable=True,
                    )
                ],
                zero_token_runtime=True,
            )
        ],
        rag_indexes=[
            RagIndexConfig(
                index_id="rag-cv",
                collection_name="cv_chunks",
                source_ids=["src-gh", "src-cv"],
            )
        ],
        sections=[
            SectionBlueprint(
                section_id="sec-1",
                order=0,
                title_es="Proyectos",
                title_en="Projects",
                storage_strategy=StorageStrategy.FIRESTORE_COLLECTION,
                widgets=[
                    WidgetBlueprint(
                        widget_id="projects-grid",
                        widget_type="FilterableCardGrid",
                        title_es="Proyectos",
                        title_en="Projects",
                        storage_strategy=StorageStrategy.FIRESTORE_COLLECTION,
                        engine_type=InferenceEngineType.DATABASE_ONLY,
                        binding_id="bind-projects-db",
                        collection_name="projects",
                        rationale="Zero-token runtime filtering.",
                    )
                ],
            )
        ],
        inference_bindings=bindings,
        planner_rationale="Splits Firestore DB, Gemini Decisions API, and Gemini Flash RAG.",
        estimated_monthly_cost_usd=0.0,
        created_at=now,
        updated_at=now,
    )

    spec = SiteSpec(
        spec_id="spec-01",
        site_id=blueprint.site_id,
        blueprint_id=blueprint.blueprint_id,
        version=1,
        status=SiteStatus.PUBLISHED,
        subdomain=blueprint.subdomain,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "Inicio", "en": "Home"},
                meta_description_i18n={"es": "Portfolio", "en": "Portfolio"},
                sections=[PageSectionSpec(section_id="sec-1", order=0, title_i18n={"es": "Proyectos", "en": "Projects"})],
            )
        ],
        collections=blueprint.collections,
        rag_indexes=blueprint.rag_indexes,
        inference_bindings=blueprint.inference_bindings,
        is_root_portfolio=True,
        maintenance_mode=False,
        live_urls=["https://flm33p.com"],
        published_at=now,
    )

    payload = spec.model_dump(mode="json")
    restored = SiteSpec.model_validate(payload)
    assert restored.site_id == "portfolio-main"
    assert restored.is_root_portfolio is True
    assert restored.maintenance_mode is False
    assert restored.live_urls == ["https://flm33p.com"]
    assert len(restored.inference_bindings) == 3
    assert restored.rag_indexes[0].embedding_model == "gemini-embedding-001"


def test_v2_removed_visitor_byok_and_sandbox_toggle_rejected() -> None:
    """Verify removed v1 fields (visitor BYOK, section sandbox switch, legacy vault targets) are rejected."""
    assert list(SecretStorageTarget) == [SecretStorageTarget.FIRESTORE_AES256_GCM]

    with pytest.raises(ValidationError):
        InferenceBinding(
            binding_id="b-no-byok",
            widget_id="w-1",
            engine_type=InferenceEngineType.GENERATIVE_RAG,
            primary_provider=GenerativeProvider.GEMINI_AI_STUDIO,
            model_name="gemini-4-hydrogen",
            allow_visitor_byok=True,
        )

    with pytest.raises(ValidationError):
        VisitorAIActionRequest(
            widget_id="rag-assistant",
            input_text="Test",
            byok_api_key="sk-visitor",
        )

    with pytest.raises(ValidationError):
        SectionBlueprint(
            section_id="sec-sbx",
            order=0,
            title_es="Sandbox",
            title_en="Sandbox",
            storage_strategy=StorageStrategy.STATIC_CDN,
            sandbox_html_allowed=True,
        )


def test_v3_special_sections_hybrid_blocks_and_legacy_migration() -> None:
    """Validate v3 SpecialSectionSpec union rules, hybrid PageBlockSpec, and legacy migration."""
    now = datetime.now(UTC)

    # Mismatched config for kind must fail strict validation
    with pytest.raises(ValidationError):
        SpecialSectionSpec(
            section_id="sec-bad",
            kind=SpecialSectionKind.CATALOG,
            rag_config=RagSectionConfig(rag_index_id="idx-1"),
        )

    catalog = SpecialSectionSpec(
        section_id="sec-cat-1",
        kind=SpecialSectionKind.CATALOG,
        title="Proyectos",
        instructions="Mostrar proyectos destacados",
        catalog_config=CatalogSectionConfig(
            mode=CatalogMode.MANUAL,
            collection_name="projects",
            manual_items=[
                CatalogManualItem(
                    item_id="proj-1",
                    title="Agentic Studio",
                    description="GCP $0/mes",
                    tags=["gcp", "ai"],
                )
            ],
        ),
    )
    evaluator = SpecialSectionSpec(
        section_id="sec-eval-1",
        kind=SpecialSectionKind.EVALUATOR,
        title="Comparador",
        evaluator_config=EvaluatorSectionConfig(
            decisions_prompt="Evalúa RAM y GPU",
            criteria=[
                EvaluatorCriterionSpec(
                    question=DecisionQuestionSpec(
                        question_id="gpu",
                        type=DecisionQuestionType.SCORE,
                        instructions="Score GPU",
                        label="GPU",
                        weight=2.0,
                        score_criteria=["Low", "Mid", "High"],
                    ),
                    weight=2.0,
                )
            ],
        ),
    )
    rag = SpecialSectionSpec(
        section_id="sec-rag-1",
        kind=SpecialSectionKind.RAG,
        title="CV Tailor",
        rag_config=RagSectionConfig(
            rag_index_id="rag-cv",
            task_guardrail_instructions="Solo adaptar CVs a ofertas laborales.",
            guardrail_failure_policy=GuardrailFailurePolicy.FAIL_CLOSED,
        ),
    )
    sync_sec = SpecialSectionSpec(
        section_id="sec-sync-1",
        kind=SpecialSectionKind.SYNC_SOURCES,
        title="Novedades",
        sync_config=SyncSourcesSectionConfig(sync_interval=SyncInterval.EVERY_12H),
    )

    bp = SiteBlueprint(
        blueprint_id="bp-v3",
        site_id="v3-site",
        subdomain="v3-site",
        site_title="V3 Hybrid Site",
        status=SiteStatus.DRAFT,
        general_instructions="Crea una landing moderna con hero y métricas.",
        recommended_theme=StyleTheme.OBSIDIAN,
        design_tokens=DesignTokens(
            theme=StyleTheme.OBSIDIAN,
            color_scheme=ColorSchemeMode.DARK,
        ),
        special_sections=[catalog, evaluator, rag, sync_sec],
        harness_limits=HarnessBudgetLimits(max_steps=10, max_total_tokens=60000),
        created_at=now,
        updated_at=now,
    )
    assert len(bp.special_sections) == 4
    assert bp.special_sections[0].catalog_config is not None
    assert bp.special_sections[3].sync_config is not None

    block = PageBlockSpec(
        block_id="blk-hero",
        kind=PageBlockKind.FREE_HTML,
        order=0,
        html_i18n={"es": "<section class='awb-hero'><h1>Hola</h1></section>"},
        scoped_css="[data-awb-block='blk-hero'] .awb-hero { padding: 2rem; }",
    )
    score = GlobalDecisionScore(
        weighted_score=0.85,
        percentage=85,
        semaphore=SemaphoreLevel.STRONG,
        total_weight=2.0,
        criteria_count=1,
    )
    assert block.kind == PageBlockKind.FREE_HTML
    assert score.percentage == 85

    # Legacy Firestore documents with obsolete keys migrate cleanly without ValidationError
    legacy_bp = {
        "blueprint_id": "bp-old",
        "site_id": "old-site",
        "subdomain": "old-site",
        "site_title": "Legacy",
        "site_description": "Old desc",
        "planner_rationale": "Old rationale",
        "obsolete_top_key": 123,
        "design_tokens": {"theme": "bento", "legacy_token": "x"},
        "sections": [
            {
                "section_id": "s1",
                "order": 0,
                "title_es": "Sec",
                "title_en": "Sec",
                "storage_strategy": "static_cdn",
                "sandbox_html_allowed": True,
                "widgets": [],
            }
        ],
        "created_at": now.isoformat(),
        "updated_at": now.isoformat(),
    }
    migrated_bp = SiteBlueprint.model_validate(_sanitize_legacy_blueprint_dict(legacy_bp))
    assert migrated_bp.site_id == "old-site"

    legacy_spec = {
        "spec_id": "spec-old",
        "site_id": "old-site",
        "blueprint_id": "bp-old",
        "subdomain": "old-site",
        "design_tokens": {"theme": "minimal", "obsolete_token": True},
        "pages": [
            {
                "page_id": "home",
                "slug": "/",
                "title_i18n": {"es": "Inicio"},
                "meta_description_i18n": {"es": "Desc"},
                "legacy_page_field": "drop",
                "sections": [],
            }
        ],
        "published_at": now.isoformat(),
        "legacy_spec_field": "drop",
    }
    migrated_spec = SiteSpec.model_validate(_sanitize_legacy_site_spec_dict(legacy_spec))
    assert migrated_spec.design_tokens.theme == StyleTheme.MINIMAL

