"""Strict Pydantic v2 domain contract tests for SiteBlueprint, InferenceBinding, and SiteSpec."""

from datetime import UTC, datetime

import pytest
from pydantic import ValidationError

from app.schemas import (
    CollectionFieldSpec,
    ContextSource,
    DecisionProvider,
    DecisionQuestionSpec,
    DecisionQuestionType,
    DesignTokens,
    FirestoreCollectionSchema,
    GenerativeProvider,
    InferenceBinding,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    ModelTier,
    PageSectionSpec,
    PageSpec,
    RagIndexConfig,
    ReasoningEffort,
    SecretStorageTarget,
    SectionBlueprint,
    SiteBlueprint,
    SiteSpec,
    SiteStatus,
    SourceType,
    StorageStrategy,
    StyleTheme,
    VisitorAIActionRequest,
    WidgetBlueprint,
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
