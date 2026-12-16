"""Tests for template-based LaTeX CV/document synthesis, preamble preservation, and config propagation."""

from __future__ import annotations

import hashlib
from datetime import UTC, datetime

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.blueprint import (
    DesignTokens,
    RagSectionConfig,
    SiteBlueprint,
    SpecialSectionSpec,
)
from app.schemas.common import (
    DecisionProvider,
    DeploymentTarget,
    GenerativeProvider,
    InferenceEngineType,
    InferencePlane,
    LocaleCode,
    PageBlockKind,
    RagMode,
    SiteStatus,
    SpecialSectionKind,
    StyleTheme,
)
from app.schemas.inference import (
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
    InferenceBinding,
)
from app.schemas.site_spec import ComponentSpec, PageBlockSpec, PageSpec, SiteSpec
from app.services.harness_validator import (
    extract_clean_latex,
    preserve_template_preamble,
    validate_latex_document,
)
from tests.helpers import FakeCreationController, install_fake_creation_llm

_MODERNCV_TEMPLATE = r"""\documentclass[11pt,a4paper,sans]{moderncv}

\moderncvstyle{banking}
\moderncvcolor{blue}

\usepackage[utf8]{inputenc}
\usepackage[scale=0.85]{geometry}

\name{Alex}{Rivera}
\title{Ingeniero de Software y Cloud}
\address{Madrid, España}{}{}
\phone[mobile]{+34 600 00 00 00}
\email{alex.rivera@example.com}
\social[linkedin]{alexrivera}

\begin{document}
\makecvtitle

\section{Perfil Profesional}
Perfil base.

\end{document}"""


def test_latex_validator_checks_balanced_braces_and_preserves_moderncv_preamble() -> None:
    unbalanced = r"\documentclass{article}\begin{document}\section{Perfil\end{document}"
    report = validate_latex_document(unbalanced)
    assert not report.passed
    assert any(v.rule == "latex_balanced_braces" for v in report.violations)

    # Escaped braces and % comments should not break brace balancing.
    escaped_ok = (
        r"\documentclass{article}\begin{document}"
        r"% comment with { stray brace"
        "\n"
        r"Set \{a, b\} ok.\end{document}"
    )
    assert validate_latex_document(escaped_ok).passed

    # If the LLM dropped moderncv and switched to article, restore the template preamble.
    llm_altered = r"""\documentclass{article}
\title{Wrong Class}
\begin{document}
\section{Perfil Profesional}
Ingeniero Cloud y MLOps.
\end{document}"""
    preserved = preserve_template_preamble(llm_altered, _MODERNCV_TEMPLATE)
    assert r"\documentclass[11pt,a4paper,sans]{moderncv}" in preserved
    assert r"\name{Alex}{Rivera}" in preserved
    assert r"\section{Perfil Profesional}" in preserved
    assert "Ingeniero Cloud y MLOps." in preserved


def test_rag_config_latex_template_propagates_via_apply_config_and_public_ai_action() -> None:
    settings = Settings(
        environment="test",
        secret_vault_key="latex-template-test-key-32-bytes!",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)
    base_fake_synthesize = app.state.dual_gateway.synthesize

    captured_prompts: list[str] = []

    async def _latex_aware_synthesize(
        req: GenerativeSynthesisRequest,
    ) -> GenerativeSynthesisResponse:
        if req.widget_id == "rag-cv":
            captured_prompts.append(req.prompt)
            # Simulate an LLM returning article instead of moderncv so preamble preservation is exercised too.
            output_text = (
                "```latex\n"
                "\\documentclass{article}\n"
                "\\begin{document}\n"
                "\\makecvtitle\n"
                "\\section{Perfil Profesional}\n"
                "Especialista en GCP y Vertex AI.\n"
                "\\end{document}\n"
                "```"
            )
            return GenerativeSynthesisResponse(
                request_id="fake-latex-1",
                plane=req.plane,
                provider_used=req.provider or GenerativeProvider.GEMINI_AI_STUDIO,
                model_used=req.model_name or "gemini-4-hydrogen",
                output_text=output_text,
                input_tokens=50,
                output_tokens=60,
                latency_ms=2.0,
                cached=False,
                cache_key_sha256=hashlib.sha256(output_text.encode("utf-8")).hexdigest(),
                fallback_triggered=False,
            )
        return await base_fake_synthesize(req)

    app.state.dual_gateway.synthesize = _latex_aware_synthesize  # type: ignore[method-assign]

    now = datetime.now(UTC)
    site_id = "latex-cv-site"
    bp = SiteBlueprint(
        blueprint_id="bp-latex-cv",
        site_id=site_id,
        subdomain=site_id,
        site_title="CV LaTeX Demo",
        site_description="Portfolio con CV LaTeX basado en plantilla",
        general_instructions="Generar CV técnico.",
        recommended_theme=StyleTheme.BENTO,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        deployment_target=DeploymentTarget.HYBRID_LOAD_BALANCED,
        supported_locales=[LocaleCode.ES],
        default_locale=LocaleCode.ES,
        special_sections=[
            SpecialSectionSpec(
                section_id="rag-cv",
                kind=SpecialSectionKind.RAG,
                title="Generador CV",
                instructions="Adapta el CV al puesto.",
                rag_config=RagSectionConfig(
                    rag_index_id="rag_cv",
                    rag_mode=RagMode.LATEX_DOCUMENT,
                    latex_pdf_mode=True,
                    latex_template="",
                    guardrail_system1_enabled=False,
                ),
            )
        ],
        created_at=now,
        updated_at=now,
    )
    binding = InferenceBinding(
        binding_id="bind-rag-cv",
        widget_id="rag-cv",
        plane=InferencePlane.DATA_PLANE,
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        primary_provider=GenerativeProvider.GEMINI_AI_STUDIO.value,
        section_id="rag-cv",
        model_name="gemini-4-hydrogen",
        rag_mode=RagMode.LATEX_DOCUMENT,
        latex_pdf_mode=True,
        rag_collection="rag_cv",
        guardrail_system1_enabled=False,
    )
    comp = ComponentSpec(
        component_id="comp-rag-cv",
        widget_id="rag-cv",
        component_kind="RagSynthesisBox",
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        binding_id="bind-rag-cv",
        rag_mode=RagMode.LATEX_DOCUMENT,
        latex_pdf_mode=True,
        props={"section_id": "rag-cv", "rag_index_id": "rag_cv"},
    )
    spec = SiteSpec(
        spec_id=f"spec-{site_id}-v1",
        site_id=site_id,
        blueprint_id=bp.blueprint_id,
        version=1,
        status=SiteStatus.PUBLISHED,
        subdomain=site_id,
        design_tokens=bp.design_tokens,
        supported_locales=[LocaleCode.ES],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": bp.site_title},
                meta_description_i18n={"es": bp.site_description},
                blocks=[
                    PageBlockSpec(
                        block_id="blk-rag-cv",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=0,
                        slot_section_id="rag-cv",
                        component=comp,
                    )
                ],
            )
        ],
        inference_bindings=[binding],
        published_at=now,
    )

    with TestClient(app) as client:
        svc = app.state.site_service
        svc.registry.plans[bp.blueprint_id] = bp
        svc.registry.blueprints[site_id] = bp
        svc.registry.specs[site_id] = spec
        svc.registry.rag_chunks[site_id] = [
            {
                "chunk_id": "c1",
                "rag_collection": "rag_cv",
                "section_id": "rag-cv",
                "text": "Alex Rivera tiene certificación Build generative AI agents with Vertex AI and Flutter.",
            }
        ]

        # Apply config at 0 tokens with the moderncv template
        updated_bp = bp.model_copy(
            update={
                "special_sections": [
                    bp.special_sections[0].model_copy(
                        update={
                            "rag_config": bp.special_sections[0].rag_config.model_copy(
                                update={"latex_template": _MODERNCV_TEMPLATE}
                            )
                        }
                    )
                ]
            }
        )
        apply_resp = client.post(
            "/api/v1/admin/projects/apply-config",
            json={"blueprint": updated_bp.model_dump(mode="json")},
        )
        assert apply_resp.status_code == 200, apply_resp.text
        updated_binding = apply_resp.json()["site_spec"]["inference_bindings"][0]
        assert updated_binding["latex_template"] == _MODERNCV_TEMPLATE
        assert updated_binding["latex_pdf_mode"] is True

        # Visitor generates tailored CV using the template
        action_resp = client.post(
            f"/api/v1/sites/{site_id}/ai-action",
            json={
                "widget_id": "rag-cv",
                "locale": "es",
                "input_text": "Adapta mi CV a un puesto de Cloud AI Engineer.",
            },
        )
        assert action_resp.status_code == 200, action_resp.text
        payload = action_resp.json()
        assert payload["rag_mode"] == "latex_document"
        assert captured_prompts and "<latex_template>" in captured_prompts[0]
        assert r"\moderncvstyle{banking}" in captured_prompts[0]
        assert r"\documentclass[11pt,a4paper,sans]{moderncv}" in payload["latex_source"]
        assert r"\name{Alex}{Rivera}" in payload["latex_source"]
        assert "Especialista en GCP y Vertex AI." in payload["latex_source"]


def test_extract_clean_latex_handles_prose_fences_and_unclosed_blocks() -> None:
    prose_wrapped = (
        "Aquí tienes el CV adaptado:\n\n"
        "```latex\n"
        "\\documentclass{article}\n"
        "\\begin{document}\n"
        "Experiencia en Terraform y GCP.\n"
        "\\end{document}\n"
        "```\n\n"
        "Espero que te sea útil."
    )
    extracted = extract_clean_latex(prose_wrapped)
    assert extracted.startswith(r"\documentclass{article}")
    assert extracted.endswith(r"\end{document}")
    assert "Aquí tienes" not in extracted
    assert "Espero que" not in extracted

    unfenced_prose = (
        "Claro, aquí está el documento:\n"
        "\\documentclass{article}\n"
        "\\begin{document}\n"
        "Contenido.\n"
        "\\end{document}\n"
        "Nota adicional."
    )
    extracted_unfenced = extract_clean_latex(unfenced_prose)
    assert extracted_unfenced.startswith(r"\documentclass{article}")
    assert extracted_unfenced.endswith(r"\end{document}")
    assert "Nota adicional" not in extracted_unfenced

    unclosed_fence = (
        "Generando documento:\n"
        "```tex\n"
        "\\documentclass{article}\n"
        "\\begin{document}\n"
        "Truncado por límite"
    )
    extracted_unclosed = extract_clean_latex(unclosed_fence)
    assert extracted_unclosed.startswith(r"\documentclass{article}")
    assert "Truncado por límite" in extracted_unclosed
    assert "```" not in extracted_unclosed


def test_public_ai_action_extracts_prose_wrapped_latex_and_falls_back_on_pure_prose() -> None:
    settings = Settings(
        environment="test",
        secret_vault_key="latex-prose-test-key-32-bytes!!",
        gemini_api_key="test-gemini-key",
        decision_default_provider=DecisionProvider.CALIBRATED_FALLBACK,
        rag_default_provider=GenerativeProvider.GEMINI_AI_STUDIO,
        rag_default_model="gemini-4-hydrogen",
    )
    app = create_app(settings)
    ctrl = FakeCreationController()
    install_fake_creation_llm(app.state.dual_gateway, ctrl)

    mode_holder = {"mode": "prose_wrapped_latex"}

    async def _mock_synthesize(
        req: GenerativeSynthesisRequest,
    ) -> GenerativeSynthesisResponse:
        if mode_holder["mode"] == "prose_wrapped_latex":
            output_text = (
                "Aquí tienes tu CV adaptado a Terraform y GCP:\n\n"
                "```latex\n"
                "\\documentclass{article}\n"
                "\\begin{document}\n"
                "\\section{Perfil}\n"
                "Experiencia en Terraform y GCP.\n"
                "\\end{document}\n"
                "```\n"
                "Avísame si necesitas más cambios."
            )
        else:
            output_text = "No tengo suficiente información en el contexto para responder eso."
        return GenerativeSynthesisResponse(
            request_id="fake-latex-prose",
            plane=req.plane,
            provider_used=req.provider or GenerativeProvider.GEMINI_AI_STUDIO,
            model_used=req.model_name or "gemini-4-hydrogen",
            output_text=output_text,
            input_tokens=40,
            output_tokens=50,
            latency_ms=2.0,
            cached=False,
            cache_key_sha256=hashlib.sha256(output_text.encode("utf-8")).hexdigest(),
            fallback_triggered=False,
        )

    app.state.dual_gateway.synthesize = _mock_synthesize  # type: ignore[method-assign]

    now = datetime.now(UTC)
    site_id = "latex-prose-site"
    binding = InferenceBinding(
        binding_id="bind-rag-cv",
        widget_id="rag-cv",
        plane=InferencePlane.DATA_PLANE,
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        primary_provider=GenerativeProvider.GEMINI_AI_STUDIO.value,
        section_id="rag-cv",
        model_name="gemini-4-hydrogen",
        rag_mode=RagMode.LATEX_DOCUMENT,
        latex_pdf_mode=True,
        rag_collection="rag_cv",
        guardrail_system1_enabled=False,
    )
    comp = ComponentSpec(
        component_id="comp-rag-cv",
        widget_id="rag-cv",
        component_kind="RagSynthesisBox",
        engine_type=InferenceEngineType.GENERATIVE_RAG,
        binding_id="bind-rag-cv",
        rag_mode=RagMode.LATEX_DOCUMENT,
        latex_pdf_mode=True,
        props={"section_id": "rag-cv", "rag_index_id": "rag_cv"},
    )
    spec = SiteSpec(
        spec_id=f"spec-{site_id}-v1",
        site_id=site_id,
        blueprint_id="bp-latex-prose",
        version=1,
        status=SiteStatus.PUBLISHED,
        subdomain=site_id,
        design_tokens=DesignTokens(theme=StyleTheme.BENTO),
        supported_locales=[LocaleCode.ES],
        default_locale=LocaleCode.ES,
        pages=[
            PageSpec(
                page_id="home",
                slug="/",
                title_i18n={"es": "CV Demo"},
                meta_description_i18n={"es": "Demo"},
                blocks=[
                    PageBlockSpec(
                        block_id="blk-rag-cv",
                        kind=PageBlockKind.SPECIAL_SLOT,
                        order=0,
                        slot_section_id="rag-cv",
                        component=comp,
                    )
                ],
            )
        ],
        inference_bindings=[binding],
        published_at=now,
    )

    with TestClient(app) as client:
        svc = app.state.site_service
        svc.registry.specs[site_id] = spec
        svc.registry.rag_chunks[site_id] = [
            {
                "chunk_id": "c1",
                "rag_collection": "rag_cv",
                "section_id": "rag-cv",
                "text": "Experiencia en Terraform y GCP.",
            }
        ]

        resp_ok = client.post(
            f"/api/v1/sites/{site_id}/ai-action",
            json={
                "widget_id": "rag-cv",
                "locale": "es",
                "input_text": "¿Cuál es tu experiencia con Terraform y GCP?",
            },
        )
        assert resp_ok.status_code == 200, resp_ok.text
        payload_ok = resp_ok.json()
        assert payload_ok["latex_source"].startswith(r"\documentclass{article}")
        assert payload_ok["latex_source"].endswith(r"\end{document}")
        assert "Aquí tienes" not in payload_ok["latex_source"]

        mode_holder["mode"] = "pure_prose"
        resp_prose = client.post(
            f"/api/v1/sites/{site_id}/ai-action",
            json={
                "widget_id": "rag-cv",
                "locale": "es",
                "input_text": "Otra pregunta sin LaTeX",
            },
        )
        assert resp_prose.status_code == 200, resp_prose.text
        payload_prose = resp_prose.json()
        assert payload_prose["latex_source"] is None
        assert "No tengo suficiente información" in payload_prose["generated_text"]

        # Visitor explicitly choosing 'markdown_assistant' on a LaTeX-capable widget gets Markdown Q&A
        resp_ask = client.post(
            f"/api/v1/sites/{site_id}/ai-action",
            json={
                "widget_id": "rag-cv",
                "locale": "es",
                "input_text": "¿Qué proyectos de Terraform y GCP tienes?",
                "requested_rag_mode": "markdown_assistant",
            },
        )
        assert resp_ask.status_code == 200, resp_ask.text
        payload_ask = resp_ask.json()
        assert payload_ask["rag_mode"] == "markdown_assistant"
        assert payload_ask["latex_source"] is None

        # Short meaningless input 'va' is blocked deterministically at 0 tokens before calling LLM
        resp_va = client.post(
            f"/api/v1/sites/{site_id}/ai-action",
            json={
                "widget_id": "rag-cv",
                "locale": "es",
                "input_text": "va",
                "requested_rag_mode": "latex_document",
            },
        )
        assert resp_va.status_code == 200, resp_va.text
        payload_va = resp_va.json()
        assert payload_va["provider_used"] == "guardrail_deterministic"
        assert payload_va["input_tokens"] == 0
        assert payload_va["output_tokens"] == 0
        assert payload_va["latex_source"] is None
        assert "demasiado corto" in (payload_va["generated_text"] or "").lower()

        # Manual 0-token footer configuration update via UpdateSiteContentRequest
        headers = {"Authorization": "Bearer test-admin-token"}
        footer_resp = client.put(
            f"/api/v1/admin/sites/{site_id}/content",
            headers=headers,
            json={
                "blocks": [b.model_dump(mode="json") for b in spec.pages[0].blocks],
                "footer_config": {
                    "brand_i18n": {"es": "Francisco Latorre", "en": "Francisco Latorre"},
                    "tagline_i18n": {"es": "Cloud & Platform", "en": "Cloud & Platform"},
                    "copyright_i18n": {"es": "© 2026 FLM", "en": "© 2026 FLM"},
                    "show_powered_by": False,
                    "show_sections": True,
                    "custom_links": [
                        {"label_es": "GitHub", "label_en": "GitHub", "url": "https://github.com/flm33p"},
                        {"label_es": "Bad", "label_en": "Bad", "url": "javascript:alert(1)"},
                    ],
                },
                "change_summary": "Editar pie de página manualmente",
            },
        )
        assert footer_resp.status_code == 200, footer_resp.text
        footer_data = footer_resp.json()
        saved_footer = footer_data["site_spec"]["footer_config"]
        assert saved_footer["brand_i18n"]["es"] == "Francisco Latorre"
        assert saved_footer["show_powered_by"] is False
        assert len(saved_footer["custom_links"]) == 1
        assert saved_footer["custom_links"][0]["url"] == "https://github.com/flm33p"
        assert any("esquema no permitido" in w for w in footer_data["warnings"])

