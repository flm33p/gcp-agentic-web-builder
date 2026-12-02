"""Reusable deterministic test doubles for real AI Creation LLM integration tests."""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass, field
from typing import Any

from app.core.exceptions import ProviderExecutionError, UnauthorizedAdminError
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import _deterministic_unit_embedding
from app.schemas.common import GenerativeProvider, InferencePlane
from app.schemas.inference import (
    EmbeddingRequest,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
)

_CONTROL_BUILD_AND_PLAN_WIDGETS = {
    "planner-harness",
    "build-bilingual-copy",
    "build-structure-items",
    "build-synthesize-evaluator",
    "build-sandbox-html",
    "harness-analyze",
    "harness-design",
    "harness-design-batch",
    "harness-design-i18n",
    "harness-repair-layout",
    "harness-catalog",
    "harness-catalog-i18n",
    "harness-evaluator",
    "sync-patch",
    "catalog-batch-generate",
}


@dataclass
class FakeCreationController:
    """Tracks Creation LLM invocations and controls deterministic responses or errors."""

    calls: list[GenerativeSynthesisRequest] = field(default_factory=list)
    fail_on_widgets: set[str] = field(default_factory=set)
    raw_override_by_widget: dict[str, str] = field(default_factory=dict)
    finish_reason_by_widget: dict[str, str] = field(default_factory=dict)
    sandbox_html_override: str | None = None
    evaluator_questions_override: list[dict[str, Any]] | None = None
    structured_items_override: list[dict[str, Any]] | None = None


def _build_default_plan_json(req: GenerativeSynthesisRequest) -> dict[str, Any]:
    prompt_lower = req.prompt.lower()
    use_news_collection = "markdown_url" in prompt_lower and (
        "news" in prompt_lower or "radar" in prompt_lower or "novedad" in prompt_lower
    )
    collection_name = "news" if use_news_collection else "projects"
    sections: list[dict[str, Any]] = [
        {
            "section_type": "catalog_db",
            "enabled": True,
            "title_es": "Catálogo Estructurado (0 Tokens)",
            "title_en": "Structured Catalog (0 Tokens)",
            "layout_variant": "bento-grid",
            "purpose_instructions": "Indexar y mostrar ítems estructurados filtrables sin consumir tokens.",
            "widget_title_es": "Elementos Destacados",
            "widget_title_en": "Featured Items",
            "rationale": "Zero-token Firestore catalog querying.",
        },
        {
            "section_type": "decision_evaluator",
            "enabled": True,
            "title_es": "Evaluador Instantáneo System 1",
            "title_en": "Instant System 1 Evaluator",
            "layout_variant": "split-panel",
            "purpose_instructions": "Evaluar entradas frente a criterios objetivos noul/choice/score.",
            "widget_title_es": "Semáforo Calibrado",
            "widget_title_en": "Calibrated Semaphore",
            "rationale": "Single-pass calibrated evaluation at 0 output tokens.",
        },
        {
            "section_type": "rag_assistant",
            "enabled": True,
            "title_es": "Asistente Documental RAG",
            "title_en": "Document RAG Assistant",
            "layout_variant": "interactive-island",
            "purpose_instructions": "Responder y sintetizar con base en los documentos vectorizados en Firestore.",
            "widget_title_es": "Síntesis Documental",
            "widget_title_en": "Document Synthesis",
            "rationale": "Firestore Vector Search retrieval grounded in verified context sources.",
        },
    ]
    if "media_asset" in prompt_lower or "media_gallery" in prompt_lower:
        sections.append(
            {
                "section_type": "media_gallery",
                "enabled": True,
                "title_es": "Galería Multimedia & Demos CDN",
                "title_en": "Multimedia Gallery & CDN Demos",
                "layout_variant": "media-showcase",
                "purpose_instructions": "Mostrar recursos visuales y vídeos alojados en Cloud Storage CDN.",
                "widget_title_es": "Multimedia CDN",
                "widget_title_en": "CDN Media",
                "rationale": "Serve direct-upload GCS assets from Cloud CDN at 0 tokens.",
            }
        )
    if "sandbox_html" in prompt_lower:
        sections.append(
            {
                "section_type": "sandbox_html",
                "enabled": True,
                "title_es": "Bloque Interactivo Sandbox HTML",
                "title_en": "Interactive Sandbox HTML Block",
                "layout_variant": "full-width",
                "purpose_instructions": "Generar un widget interactivo aislado con HTML/CSS/JS limpio.",
                "widget_title_es": "Experiencia Sandbox",
                "widget_title_en": "Sandbox Experience",
                "rationale": "Strict CSP sandboxed iframe without allow-same-origin.",
            }
        )

    return {
        "site_description": f"AI architecture planned for {req.site_id} using $0/month Firestore + Decision/RAG split.",
        "planner_rationale": f"AI Blueprint for {req.site_id}: Firestore '{collection_name}' (0 tokens) + System 1 Evaluator + Vector RAG.",
        "collections": [
            {
                "collection_name": collection_name,
                "purpose": "Zero-token filterable Firestore catalog.",
                "fields": [
                    {
                        "name": "title",
                        "field_type": "string",
                        "filterable": True,
                        "sortable": True,
                        "required": True,
                        "description": "Item headline",
                    },
                    {
                        "name": "tags",
                        "field_type": "string_array",
                        "filterable": True,
                        "sortable": False,
                        "required": True,
                        "description": "Filterable topic tags",
                    },
                    {
                        "name": "summary",
                        "field_type": "string",
                        "filterable": False,
                        "sortable": False,
                        "required": True,
                        "description": "Concise bilingual summary",
                    },
                ],
            }
        ],
        "sections": sections,
        "evaluator_criteria": [
            {
                "question_id": "overall_fit",
                "type": "score",
                "instructions": "Evaluate overall quality and fit against baseline criteria.",
                "score_criteria": [
                    "Weak / below baseline",
                    "Medium / balanced trade-offs",
                    "Strong / exceeds baseline",
                ],
            },
            {
                "question_id": "meets_threshold",
                "type": "noul",
                "instructions": "Verify whether minimum technical requirements are satisfied.",
                "noul_true_description": "Meets minimum technical thresholds",
                "noul_false_description": "Missing core requirements",
            },
        ],
    }


def _build_default_widget_output(
    req: GenerativeSynthesisRequest,
    controller: FakeCreationController,
) -> str:
    if req.widget_id in controller.raw_override_by_widget:
        return controller.raw_override_by_widget[req.widget_id]

    if req.widget_id == "planner-harness":
        return json.dumps(_build_default_plan_json(req), ensure_ascii=False)

    if req.widget_id == "build-structure-items":
        items = controller.structured_items_override or [
            {
                "id": "ai-structured-item-1",
                "title": f"Highlight for {req.site_id}",
                "summary": "Structured automatically by Creation LLM from uploaded context.",
                "tags": ["ai", "serverless", "gcp"],
            }
        ]
        return json.dumps({"items": items}, ensure_ascii=False)

    if req.widget_id == "build-synthesize-evaluator":
        questions = controller.evaluator_questions_override or [
            {
                "question_id": "meets_baseline",
                "type": "noul",
                "instructions": "Verify minimum requirements based on purpose and reference files.",
                "noul_true_description": "Satisfies reference baseline criteria",
                "noul_false_description": "Fails reference baseline criteria",
            },
            {
                "question_id": "fit_bucket",
                "type": "choice",
                "instructions": "Select the best classification tier from reference rubric.",
                "choice_criteria": {
                    "low": "Entry-level or partial match",
                    "mid": "Balanced match across requirements",
                    "high": "Strong fit exceeding reference benchmarks",
                },
            },
            {
                "question_id": "overall_fit",
                "type": "score",
                "instructions": "Rate overall alignment against purpose and reference documents.",
                "score_criteria": ["Weak", "Medium", "Strong"],
            },
        ]
        return json.dumps({"decision_questions": questions}, ensure_ascii=False)

    if req.widget_id == "build-bilingual-copy":
        return json.dumps(
            {
                "i18n": {
                    "es": {
                        "site_title": f"{req.site_id} · Sitio IA",
                        "hero_headline": f"Explora {req.site_id}",
                        "hero_subtitle": "Generado con IA real sobre Firestore y GCP Free Tier.",
                        "meta_description": f"Sitio oficial {req.site_id} en español.",
                        "cta_explore": "Explorar catálogo",
                    },
                    "en": {
                        "site_title": f"{req.site_id} · AI Site",
                        "hero_headline": f"Explore {req.site_id}",
                        "hero_subtitle": "Built with real Creation AI on Firestore and GCP Free Tier.",
                        "meta_description": f"Official {req.site_id} website in English.",
                        "cta_explore": "Explore catalog",
                    },
                },
                "sections": {},
            },
            ensure_ascii=False,
        )

    if req.widget_id == "build-sandbox-html":
        html_content = (
            controller.sandbox_html_override
            or '<div class="sandbox-card"><h4>Interactive Widget</h4><script>window.__demo=true;</script></div>'
        )
        return json.dumps({"html_content": html_content}, ensure_ascii=False)

    if req.widget_id == "harness-analyze":
        return json.dumps(
            {
                "site_description": f"Generated architecture for {req.site_id}",
                "hero_headline_es": f"Explora {req.site_id}",
                "hero_headline_en": f"Explore {req.site_id}",
                "hero_subtitle_es": "Experiencia agéntica modular en capa gratuita GCP.",
                "hero_subtitle_en": "Modular agentic experience on GCP Free Tier.",
                "design_direction": "Balanced semantic .awb-* cards with crisp CSS variables.",
                "key_facts": ["GCP Free Tier", "Firestore Vector Search", "System 1 Decisions"],
            },
            ensure_ascii=False,
        )

    if req.widget_id in {"harness-design", "harness-repair-layout"}:
        default_loc = "es"
        loc_marker = "default_locale="
        if loc_marker in req.prompt:
            default_loc = req.prompt.split(loc_marker, 1)[1].splitlines()[0].strip() or "es"
        spec_match = None
        marker = "special_sections="
        if marker in req.prompt:
            after = req.prompt.split(marker, 1)[1].split("\n", 1)[0].strip()
            try:
                spec_match = json.loads(after)
            except Exception:
                spec_match = None

        if req.widget_id == "harness-design" and "MODE: ITERATE ON EXISTING WEBSITE" not in req.prompt:
            outline: list[dict[str, Any]] = [
                {
                    "block_id": "hero",
                    "kind": "free_html",
                    "source_section_id": None,
                    "purpose": f"Hero banner introducing {req.site_id}",
                    "visual_style": "Bold editorial hero",
                    "needs_svg": True,
                },
                {
                    "block_id": "overview",
                    "kind": "free_html",
                    "source_section_id": None,
                    "purpose": "Architecture overview cards",
                    "visual_style": "Bento 2-column grid",
                    "needs_svg": False,
                },
            ]
            sec_titles_default: dict[str, str] = {}
            if isinstance(spec_match, list):
                for idx, item in enumerate(spec_match):
                    if not isinstance(item, dict):
                        continue
                    sec_id = str(item.get("section_id") or "")
                    kind = str(item.get("kind") or "")
                    title = str(item.get("title") or sec_id)
                    if not sec_id:
                        continue
                    if kind == "sync_sources":
                        outline.append(
                            {
                                "block_id": f"sync-{sec_id}",
                                "kind": "free_html",
                                "source_section_id": sec_id,
                                "purpose": f"Live synchronized digest for {title}",
                                "visual_style": "Editorial card",
                                "needs_svg": False,
                            }
                        )
                    else:
                        sec_titles_default[sec_id] = title
                        outline.append(
                            {
                                "block_id": f"slot-{idx + 1}-{sec_id}",
                                "kind": "special_slot",
                                "slot_section_id": sec_id,
                            }
                        )
            return json.dumps(
                {
                    "i18n": {
                        default_loc: {
                            "site_title": f"{req.site_id} · Estudio v3",
                            "hero_headline": f"Explora {req.site_id}",
                            "hero_subtitle": "Generado por Harness v3.",
                            "meta_description": f"Sitio {req.site_id} v3",
                        }
                    },
                    "section_titles": {default_loc: sec_titles_default},
                    "design_system_notes": "Cohesive editorial hierarchy using --awb-* variables.",
                    "outline": outline,
                },
                ensure_ascii=False,
            )

        blocks: list[dict[str, Any]] = [
            {
                "block_id": "hero",
                "kind": "free_html",
                "source_section_id": None,
                "html_i18n": {
                    "es": f'<header class="awb-hero"><h1 class="awb-title">Bienvenido a {req.site_id}</h1><p class="awb-subtitle">Diseño limpio generado por Harness IA.</p></header>',
                    "en": f'<header class="awb-hero"><h1 class="awb-title">Welcome to {req.site_id}</h1><p class="awb-subtitle">Clean layout crafted by AI Harness.</p></header>',
                },
                "scoped_css": ".awb-hero { border: 1px solid var(--awb-border); }",
            }
        ]
        if isinstance(spec_match, list):
            for idx, item in enumerate(spec_match):
                if not isinstance(item, dict):
                    continue
                sec_id = str(item.get("section_id") or "")
                kind = str(item.get("kind") or "")
                title = str(item.get("title") or sec_id)
                if not sec_id:
                    continue
                if kind == "sync_sources":
                    blocks.append(
                        {
                            "block_id": f"sync-{sec_id}",
                            "kind": "free_html",
                            "source_section_id": sec_id,
                            "html_i18n": {
                                "es": f'<section class="awb-card"><h2>{title}</h2><p>Resumen inicial sincronizado.</p></section>',
                                "en": f'<section class="awb-card"><h2>{title}</h2><p>Initial synchronized digest.</p></section>',
                            },
                            "scoped_css": "",
                        }
                    )
                else:
                    blocks.append(
                        {
                            "block_id": f"slot-{idx + 1}-{sec_id}",
                            "kind": "special_slot",
                            "slot_section_id": sec_id,
                        }
                    )
        req_marker = "Required section_ids="
        if req.widget_id == "harness-repair-layout" and req_marker in req.prompt:
            raw_req = req.prompt.split(req_marker, 1)[1].split("\n", 1)[0].strip().replace("'", '"')
            try:
                req_ids = json.loads(raw_req)
            except Exception:
                req_ids = []
            for idx, sec_id in enumerate(req_ids):
                if not any(b.get("slot_section_id") == sec_id for b in blocks):
                    blocks.append(
                        {
                            "block_id": f"repaired-slot-{idx + 1}",
                            "kind": "special_slot",
                            "slot_section_id": str(sec_id),
                        }
                    )
        return json.dumps(
            {
                "i18n": {
                    "es": {
                        "site_title": f"{req.site_id} · Estudio v3",
                        "hero_headline": f"Explora {req.site_id}",
                        "hero_subtitle": "Generado por Harness v3.",
                        "meta_description": f"Sitio {req.site_id} v3",
                    },
                    "en": {
                        "site_title": f"{req.site_id} · Studio v3",
                        "hero_headline": f"Explore {req.site_id}",
                        "hero_subtitle": "Generated by Harness v3.",
                        "meta_description": f"Site {req.site_id} v3",
                    },
                },
                "blocks": blocks,
            },
            ensure_ascii=False,
        )

    if req.widget_id == "harness-design-batch":
        default_loc = "es"
        loc_marker = "default_locale="
        if loc_marker in req.prompt:
            default_loc = req.prompt.split(loc_marker, 1)[1].splitlines()[0].strip() or "es"
        batch_specs: list[dict[str, Any]] = []
        b_marker = "batch_blocks="
        if b_marker in req.prompt:
            raw_batch = req.prompt.split(b_marker, 1)[1].split("\n", 1)[0].strip()
            try:
                parsed_batch = json.loads(raw_batch)
                if isinstance(parsed_batch, list):
                    batch_specs = [b for b in parsed_batch if isinstance(b, dict)]
            except Exception:
                batch_specs = []
        out_blocks: list[dict[str, Any]] = []
        for entry in batch_specs:
            bid = str(entry.get("block_id") or "blk")
            src_id = entry.get("source_section_id")
            purpose = str(entry.get("purpose") or bid)
            if "hero" in bid.lower():
                html_str = (
                    f'<header class="awb-hero"><h1 class="awb-title">Bienvenido a {req.site_id}</h1>'
                    f'<p class="awb-subtitle">Diseño limpio generado por Harness IA.</p></header>'
                )
                css_str = ".awb-hero { border: 1px solid var(--awb-border); }"
            else:
                html_str = f'<section class="awb-card"><h2>{purpose}</h2><p>Contenido modular en {default_loc}.</p></section>'
                css_str = ""
            out_blocks.append(
                {
                    "block_id": bid,
                    "kind": str(entry.get("kind") or "free_html"),
                    "source_section_id": src_id,
                    "html_i18n": {default_loc: html_str},
                    "scoped_css": css_str,
                }
            )
        return json.dumps({"blocks": out_blocks}, ensure_ascii=False)

    if req.widget_id == "harness-design-i18n":
        payload: dict[str, Any] = {}
        start_tag = '<untrusted_source label="design_i18n">'
        end_tag = "</untrusted_source>"
        if start_tag in req.prompt and end_tag in req.prompt:
            raw_json = req.prompt.split(start_tag, 1)[1].split(end_tag, 1)[0].strip()
            try:
                parsed_payload = json.loads(raw_json)
                if isinstance(parsed_payload, dict):
                    payload = parsed_payload
            except ValueError:
                payload = {}
        target_locales = [str(loc) for loc in payload.get("target_locales") or ["en"]]
        out_i18n: dict[str, dict[str, str]] = {}
        if isinstance(payload.get("i18n"), dict):
            for loc in target_locales:
                out_i18n[loc] = {
                    k: f"[{loc.upper()}] {v}"
                    for k, v in payload["i18n"].items()
                    if str(v or "").strip()
                }
        out_sec_titles: dict[str, dict[str, str]] = {}
        if isinstance(payload.get("section_titles"), dict):
            for loc in target_locales:
                out_sec_titles[loc] = {
                    sid: f"[{loc.upper()}] {title}"
                    for sid, title in payload["section_titles"].items()
                    if str(title or "").strip()
                }
        out_blocks: list[dict[str, Any]] = []
        for blk in payload.get("blocks") or []:
            if not isinstance(blk, dict):
                continue
            bid = str(blk.get("block_id") or "")
            if blk.get("kind") == "sandbox_iframe":
                base_title = str(blk.get("title") or "")
                out_blocks.append(
                    {
                        "block_id": bid,
                        "title_i18n": {loc: f"[{loc.upper()}] {base_title}" for loc in target_locales},
                    }
                )
            else:
                base_html = str(blk.get("html") or "")
                out_blocks.append(
                    {
                        "block_id": bid,
                        "html_i18n": {
                            loc: base_html.replace(">", f">[{loc.upper()}] ", 1)
                            if ">" in base_html
                            else f"[{loc.upper()}] {base_html}"
                            for loc in target_locales
                        },
                    }
                )
        return json.dumps(
            {"i18n": out_i18n, "section_titles": out_sec_titles, "blocks": out_blocks},
            ensure_ascii=False,
        )

    if req.widget_id == "harness-catalog":
        items = controller.structured_items_override or [
            {
                "id": "harness-item-1",
                "title": f"Showcase Item for {req.site_id}",
                "summary": "Catalog entry structured automatically with paired media.",
                "tags": ["featured", "ai-auto"],
                "media_url": "https://storage.googleapis.com/demo/photo.png",
                "media_type": "image/png",
                "link_url": "https://example.org",
            }
        ]
        return json.dumps({"items": items}, ensure_ascii=False)

    if req.widget_id == "harness-evaluator":
        questions = controller.evaluator_questions_override or [
            {
                "question_id": "meets_baseline",
                "type": "noul",
                "label": "Cumple mínimos",
                "weight": 1.0,
                "instructions": "Verify minimum requirements.",
                "noul_true_description": "Meets minimum thresholds",
                "noul_false_description": "Below minimum thresholds",
            },
            {
                "question_id": "overall_fit",
                "type": "score",
                "label": "Encaje global",
                "weight": 2.0,
                "instructions": "Score alignment with criteria.",
                "score_criteria": ["Weak", "Medium", "Strong"],
            },
        ]
        return json.dumps({"decision_questions": questions}, ensure_ascii=False)

    if req.widget_id == "sync-patch":
        return json.dumps(
            {
                "blocks": [
                    {
                        "block_id": "sync-patched-block",
                        "html_i18n": {
                            "es": '<section class="awb-card"><h2>Actualización reciente</h2><p>Parche incremental aplicado desde fuente externa.</p></section>',
                            "en": '<section class="awb-card"><h2>Recent update</h2><p>Incremental patch applied from external source.</p></section>',
                        },
                        "scoped_css": "",
                    }
                ]
            },
            ensure_ascii=False,
        )

    if req.widget_id == "harness-catalog-i18n":
        payload: dict[str, Any] = {}
        start_tag = '<untrusted_source label="catalog_i18n">'
        end_tag = "</untrusted_source>"
        if start_tag in req.prompt and end_tag in req.prompt:
            raw_json = req.prompt.split(start_tag, 1)[1].split(end_tag, 1)[0].strip()
            try:
                parsed_payload = json.loads(raw_json)
                if isinstance(parsed_payload, dict):
                    payload = parsed_payload
            except ValueError:
                payload = {}
        target_locales = [str(loc) for loc in payload.get("target_locales") or ["en"]]
        fields_to_translate = [str(f) for f in payload.get("fields_to_translate") or []]
        sec_title = str(payload.get("section_title") or "")
        out_sec_titles = {
            loc: f"[{loc.upper()}] {sec_title}" for loc in target_locales if sec_title
        }
        out_items: list[dict[str, Any]] = []
        for entry in payload.get("items") or []:
            if not isinstance(entry, dict):
                continue
            item_out: dict[str, Any] = {"id": str(entry.get("id") or "")}
            for loc in target_locales:
                loc_fields: dict[str, Any] = {}
                for field_name in fields_to_translate:
                    val = entry.get(field_name)
                    if isinstance(val, str) and val.strip():
                        loc_fields[field_name] = f"[{loc.upper()}] {val}"
                    elif isinstance(val, list):
                        loc_fields[field_name] = [f"[{loc.upper()}] {t}" for t in val]
                if loc_fields:
                    item_out[loc] = loc_fields
            out_items.append(item_out)
        return json.dumps(
            {"section_title": out_sec_titles, "items": out_items},
            ensure_ascii=False,
        )

    if req.widget_id == "catalog-batch-generate":
        ids: list[str] = []
        marker = '"item_id":'
        pos = 0
        while True:
            idx = req.prompt.find(marker, pos)
            if idx < 0:
                break
            q1 = req.prompt.find('"', idx + len(marker))
            q2 = req.prompt.find('"', q1 + 1) if q1 >= 0 else -1
            if q1 >= 0 and q2 > q1:
                ids.append(req.prompt[q1 + 1 : q2])
                pos = q2 + 1
            else:
                break
        return json.dumps(
            {
                "items": [
                    {
                        "item_id": iid,
                        "title": f"AI Title {iid}",
                        "summary": f"AI enriched summary for {iid}.",
                        "description": f"Detailed AI description for {iid}.",
                        "url": f"https://example.org/{iid}",
                        "tags": ["Cloud", "IA"],
                    }
                    for iid in ids
                ]
            },
            ensure_ascii=False,
        )

    return json.dumps({"ok": True})


def install_fake_creation_llm(
    gateway: DualInferenceGateway,
    controller: FakeCreationController | None = None,
) -> FakeCreationController:
    """Patch gateway.synthesize in-memory for non-blocking Control Plane /plan and /build tests."""
    ctrl = controller or FakeCreationController()
    original_synthesize = gateway.synthesize

    async def _fake_synthesize(req: GenerativeSynthesisRequest) -> GenerativeSynthesisResponse:
        is_creation_call = (
            req.plane == InferencePlane.CONTROL_PLANE
            and req.widget_id in _CONTROL_BUILD_AND_PLAN_WIDGETS
        )
        if not is_creation_call:
            return await original_synthesize(req)

        ctrl.calls.append(req)
        if req.widget_id in ctrl.fail_on_widgets:
            raise ProviderExecutionError(
                f"Simulated Creation LLM outage for widget '{req.widget_id}'",
                details={"provider": (req.provider or GenerativeProvider.GEMINI_AI_STUDIO).value},
            )

        output_text = _build_default_widget_output(req, ctrl)
        digest = hashlib.sha256(output_text.encode("utf-8")).hexdigest()
        return GenerativeSynthesisResponse(
            request_id=f"fake-gen-{len(ctrl.calls)}",
            plane=req.plane,
            provider_used=req.provider or GenerativeProvider.GEMINI_AI_STUDIO,
            model_used=req.model_name or "gemini-4-hydrogen",
            output_text=output_text,
            input_tokens=max(1, len(req.prompt) // 8),
            output_tokens=max(1, len(output_text) // 8),
            finish_reason=ctrl.finish_reason_by_widget.get(req.widget_id),
            latency_ms=1.5,
            cached=False,
            cache_key_sha256=digest,
            fallback_triggered=False,
        )

    async def _fake_embed_texts(
        request: EmbeddingRequest,
    ) -> tuple[GenerativeProvider, str, list[list[float]]]:
        provider = request.provider or GenerativeProvider.GEMINI_AI_STUDIO
        model_name = request.model_name or "gemini-embedding-001"
        return (
            provider,
            model_name,
            [_deterministic_unit_embedding(t) for t in request.texts],
        )

    gateway.synthesize = _fake_synthesize  # type: ignore[method-assign]
    gateway.generative_gateway.embed_texts = _fake_embed_texts  # type: ignore[method-assign]
    return ctrl


class FakeOidcTokenVerifier:
    """Deterministic in-memory Google OIDC verifier for unit and integration tests."""

    def __init__(
        self,
        *,
        valid_token: str,
        email: str = "admin@example.test",
    ) -> None:
        self.valid_token = valid_token
        self.email = email.strip().lower()

    async def verify_google_id_token(
        self,
        token: str,
        *,
        allowed_emails: set[str],
        expected_audiences: set[str],
        now: Any = None,
    ) -> dict[str, Any]:
        del expected_audiences, now
        if token != self.valid_token or self.email not in allowed_emails:
            raise UnauthorizedAdminError("Invalid or unauthorized Google OIDC ID token.")
        return {"email": self.email, "email_verified": True}


def install_fake_oidc_admin(
    app: Any,
    *,
    admin_email: str = "admin@example.test",
    token: str = "eyJhbGciOiJSUzI1NiJ9.eyJlbWFpbCI6ImFkbWluQGV4YW1wbGUudGVzdCJ9.sig",
) -> dict[str, str]:
    """Attach FakeOidcTokenVerifier to app.state.oidc_verifier and return Bearer headers."""
    app.state.oidc_verifier = FakeOidcTokenVerifier(
        valid_token=token,
        email=admin_email,
    )
    return {"Authorization": f"Bearer {token}"}
