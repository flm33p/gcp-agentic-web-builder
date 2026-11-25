"""Layer 1 & Layer 3: 6-Layer Harness v3 Orchestrator and 4 Specialized Workers."""

from __future__ import annotations

import html
import json
import logging
import re
from collections.abc import Awaitable, Callable
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Any

from pydantic import ValidationError

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError
from app.gateways.dual_gateway import DualInferenceGateway
from app.schemas.api import CatalogBatchGenerateRequest, CatalogBatchGenerateResponse
from app.schemas.blueprint import (
    CatalogItem,
    ContextSource,
    SectionBlueprint,
    SiteBlueprint,
)
from app.schemas.common import (
    CatalogGeneratableField,
    ConnectionRole,
    DecisionProvider,
    DecisionQuestionType,
    EvaluatorInputFieldType,
    GenerativeProvider,
    HarnessSkillId,
    InferencePlane,
    LocaleCode,
    ModelTier,
    PlannedSectionType,
    ReasoningEffort,
)
from app.schemas.inference import (
    DecisionEvaluationRequest,
    DecisionQuestionSpec,
    EvaluatorInputField,
    EvaluatorInputSchema,
    GenerativeSynthesisRequest,
    MediaInputPart,
    supported_efforts_for_model,
)
from app.schemas.site_spec import MediaAssetRef
from app.services.guardrail_service import ControlPlaneStructuredHarness
from app.services.harness_skills import SECTION_CANONICAL_SLOTS, SkillRegistry
from app.services.harness_validator import (
    canonical_slot_for_section,
    sanitize_public_copy,
    validate_hybrid_section_html,
)
from app.services.media_service import MediaService
from app.services.readiness import check_connection_ready, check_generative_provider_ready

logger = logging.getLogger(__name__)

CreationJsonInvoker = Callable[
    ...,
    Awaitable[dict[str, Any] | None],
]


@dataclass(frozen=True)
class HybridSectionResult:
    """Validated bilingual HTML/Tailwind templates for a hybrid page section."""

    html_template_es: str
    html_template_en: str
    slot_ids: list[str]
    repair_attempts: int = 0
    warnings: list[str] = field(default_factory=list)


@dataclass(frozen=True)
class EvaluatorSynthesisResult:
    """Synthesized System 1 rubric questions and adaptive domain input schema."""

    decision_questions: list[DecisionQuestionSpec]
    evaluator_input_schema: EvaluatorInputSchema | None
    repair_attempts: int = 0
    warnings: list[str] = field(default_factory=list)


def unify_blueprint_sources(bp: SiteBlueprint) -> list[ContextSource]:
    """Consolidate site-level sources and any legacy section/widget reference_sources into one deduplicated list."""
    by_id: dict[str, ContextSource] = {}

    def _merge(src: ContextSource, *, section_id: str | None = None) -> None:
        existing = by_id.get(src.source_id)
        if existing is None:
            applies = list(src.applies_to_sections)
            if section_id and section_id not in applies:
                applies.append(section_id)
            by_id[src.source_id] = src.model_copy(update={"applies_to_sections": applies})
            return
        merged_applies = list(
            dict.fromkeys(
                [
                    *existing.applies_to_sections,
                    *src.applies_to_sections,
                    *([section_id] if section_id else []),
                ]
            )
        )
        by_id[src.source_id] = existing.model_copy(
            update={
                "applies_to_sections": merged_applies,
                "sync_enabled": existing.sync_enabled or src.sync_enabled,
                "metadata": {**src.metadata, **existing.metadata},
            }
        )

    for src in bp.sources:
        _merge(src)
    for sec in bp.sections:
        for src in sec.reference_sources:
            _merge(src, section_id=sec.section_id)
        for widget in sec.widgets:
            for src in widget.reference_sources:
                _merge(src, section_id=sec.section_id)

    return list(by_id.values())


def _is_field_empty(item: CatalogItem, field_name: CatalogGeneratableField) -> bool:
    if field_name == CatalogGeneratableField.TITLE:
        return not (item.title or "").strip()
    if field_name == CatalogGeneratableField.SUMMARY:
        return not (item.summary or "").strip()
    if field_name == CatalogGeneratableField.DESCRIPTION:
        return not (item.description or "").strip()
    if field_name == CatalogGeneratableField.URL:
        return not (item.url or "").strip()
    if field_name == CatalogGeneratableField.TAGS:
        return not [t for t in item.tags if t.strip()]
    if field_name == CatalogGeneratableField.ATTRIBUTES:
        return not bool(item.attributes)
    return False


def _clean_slug_id(raw: str, fallback: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_-]+", "_", (raw or "").strip()).strip("_-")[:64]
    return cleaned or fallback


class HarnessOrchestrator:
    """Coordinates Layer 2 Skills, Layer 3 Workers, and Layer 4 Deterministic Validator."""

    def __init__(
        self,
        settings: Settings,
        gateway: DualInferenceGateway,
        *,
        skill_registry: SkillRegistry | None = None,
        media_service: MediaService | None = None,
        vault_service: Any = None,
    ) -> None:
        self.settings = settings
        self.gateway = gateway
        self.skills = skill_registry or SkillRegistry()
        self.media_service = media_service
        self.vault_service = vault_service

    # ------------------------------------------------------------------
    # Worker 1: Catalog Multimodal & System 1 Tag Classifier
    # ------------------------------------------------------------------
    async def run_catalog_structuring_worker(
        self,
        bp: SiteBlueprint,
        *,
        collection_name: str,
        collection_purpose: str,
        fields_spec: list[dict[str, Any]],
        doc_snippets: str,
        invoke_json: CreationJsonInvoker,
    ) -> list[dict[str, Any]]:
        """Extract initial structured catalog items using the catalog-multimodal skill."""
        if not doc_snippets.strip():
            return []
        system_instruction = self.skills.build_system_instruction(
            HarnessSkillId.CATALOG_MULTIMODAL,
            base_instruction=(
                "Extract accurate structured catalog records from the provided site sources. "
                "Output strict JSON only."
            ),
            include_output_contract=False,
        )
        prompt = (
            f"Extract structured catalog items for Firestore collection '{collection_name}'. "
            "Return ONLY valid JSON: "
            '{"items": [{"id": "slug-1", "title": "...", "summary": "...", "tags": ["tag1"]}]}\n'
            f"Collection purpose: {collection_purpose}\n"
            f"Fields: {json.dumps(fields_spec, ensure_ascii=False)}\n"
            f"Source content:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('catalog_sources', doc_snippets[:5000])}"
        )
        data = await invoke_json(
            site_id=bp.site_id,
            widget_id="build-structure-items",
            system_instruction=system_instruction,
            prompt=prompt,
            max_output_tokens=2048,
            connection_id=bp.creation_connection_id,
        )
        raw_items = data.get("items") if isinstance(data, dict) else None
        if not isinstance(raw_items, list):
            return []

        structured: list[dict[str, Any]] = []
        for idx, entry in enumerate(raw_items[:25]):
            if not isinstance(entry, dict):
                continue
            title = str(entry.get("title") or entry.get("name") or "").strip()
            if not title:
                continue
            item_id = re.sub(
                r"[^a-zA-Z0-9_-]+",
                "-",
                str(entry.get("id") or f"item-{idx + 1}").strip().lower(),
            ).strip("-")[:80] or f"item-{idx + 1}"
            tags_raw = entry.get("tags")
            tags = (
                [str(t).strip() for t in tags_raw if str(t).strip()][:10]
                if isinstance(tags_raw, list)
                else []
            )
            structured.append(
                {
                    **entry,
                    "id": item_id,
                    "title": title[:200],
                    "summary": str(entry.get("summary") or entry.get("description") or title)[:600],
                    "tags": tags,
                }
            )
        return structured

    async def _classify_tags_with_system1(
        self,
        *,
        site_id: str,
        items_to_tag: list[CatalogItem],
        allowed_tags: list[str],
        decision_connection_id: str | None,
    ) -> tuple[dict[str, list[str]], bool]:
        """Classify closed-vocabulary tags using System 1 Decision Model (0 output tokens)."""
        clean_tags = [t.strip() for t in allowed_tags if t.strip()][:20]
        if not clean_tags or not items_to_tag:
            return {}, False

        provider: DecisionProvider | None = None
        model_name: str | None = None
        conn_id = decision_connection_id
        if self.vault_service is not None:
            if conn_id:
                conn = self.vault_service.resolve_connection(conn_id)
                if conn is not None:
                    provider = DecisionProvider(conn.provider)
                    model_name = conn.model_name
            else:
                for c in self.vault_service.list_connections(role=ConnectionRole.DECISION):
                    if c.configured:
                        resolved = self.vault_service.resolve_connection(c.connection_id)
                        if resolved is not None:
                            conn_id = resolved.connection_id
                            provider = DecisionProvider(resolved.provider)
                            model_name = resolved.model_name
                            break

        questions = [
            DecisionQuestionSpec(
                question_id=f"tag_{idx}",
                type=DecisionQuestionType.NOUL,
                instructions=f"Does this catalog item belong to category/tag '{tag}'?",
                noul_true_description=f"Fits '{tag}'",
                noul_false_description=f"Does not fit '{tag}'",
            )
            for idx, tag in enumerate(clean_tags)
        ]

        assigned: dict[str, list[str]] = {}
        used_decision = False
        for item in items_to_tag:
            context = json.dumps(
                {
                    "item_id": item.item_id,
                    "title": item.title,
                    "summary": item.summary,
                    "description": item.description,
                    "attributes": item.attributes,
                },
                ensure_ascii=False,
            )
            try:
                resp = await self.gateway.evaluate_decision(
                    DecisionEvaluationRequest(
                        site_id=site_id,
                        widget_id="catalog-tag-classifier",
                        plane=InferencePlane.CONTROL_PLANE,
                        provider=provider or DecisionProvider.CALIBRATED_FALLBACK,
                        connection_id=conn_id,
                        model_name=model_name,
                        input_text=context,
                        questions=questions,
                        use_cache=False,
                    )
                )
                used_decision = True
                matched = [
                    clean_tags[idx]
                    for idx, q in enumerate(questions)
                    if (ans := resp.answers.get(q.question_id)) is not None
                    and (ans.winning_option == "true" or (ans.noul_probability or 0.0) >= 0.5)
                ]
                if not matched and clean_tags:
                    # Pick highest-probability tag so closed classification always assigns at least 1
                    best_idx = max(
                        range(len(questions)),
                        key=lambda i: (
                            (resp.answers.get(questions[i].question_id).noul_probability or 0.0)
                            if resp.answers.get(questions[i].question_id) is not None
                            else 0.0
                        ),
                    )
                    matched = [clean_tags[best_idx]]
                assigned[item.item_id] = matched[:6]
            except (ProviderExecutionError, ValueError) as exc:
                logger.warning(
                    "System 1 tag classification fallback for item '%s': %s",
                    item.item_id,
                    exc,
                )
        return assigned, used_decision

    async def run_catalog_batch_worker(
        self,
        *,
        site_id: str,
        collection_name: str,
        items: list[CatalogItem],
        media_assets_by_id: dict[str, MediaAssetRef],
        body: CatalogBatchGenerateRequest,
        creation_connection_id: str | None = None,
        decision_connection_id: str | None = None,
    ) -> CatalogBatchGenerateResponse:
        """Enrich only selected empty columns of catalog items with Multimodal LLM + System 1."""
        target_set = set(body.target_columns)
        selected_ids = set(body.item_ids)
        candidates = [
            it for it in items if not selected_ids or it.item_id in selected_ids
        ]

        items_needing_work: list[tuple[CatalogItem, list[CatalogGeneratableField]]] = []
        for item in candidates:
            cols_for_item = [
                col
                for col in body.target_columns
                if not body.only_empty_fields or _is_field_empty(item, col)
            ]
            if cols_for_item:
                items_needing_work.append((item, cols_for_item))

        if not items_needing_work:
            return CatalogBatchGenerateResponse(
                site_id=site_id,
                collection_name=collection_name,
                updated_items=[],
                items_processed=0,
                fields_filled=0,
                used_decision_model_for_tags=False,
                provider_used="none",
                model_used="none",
            )

        # Optional System 1 closed-tag classification when tags requested with allowed_tags
        system1_tags_map: dict[str, list[str]] = {}
        used_decision_for_tags = False
        if CatalogGeneratableField.TAGS in target_set and body.allowed_tags:
            items_needing_tags = [
                it for it, cols in items_needing_work if CatalogGeneratableField.TAGS in cols
            ]
            system1_tags_map, used_decision_for_tags = await self._classify_tags_with_system1(
                site_id=site_id,
                items_to_tag=items_needing_tags,
                allowed_tags=body.allowed_tags,
                decision_connection_id=decision_connection_id,
            )

        # Determine if open generative columns remain after System 1 tags
        generative_items_payload: list[dict[str, Any]] = []
        media_parts: list[MediaInputPart] = []
        for item, cols_for_item in items_needing_work:
            gen_cols = [
                c.value
                for c in cols_for_item
                if not (c == CatalogGeneratableField.TAGS and item.item_id in system1_tags_map)
            ]
            if not gen_cols:
                continue
            item_media_info: list[dict[str, str]] = []
            for asset_id in item.media_asset_ids:
                ref = media_assets_by_id.get(asset_id)
                if ref is None:
                    continue
                item_media_info.append(
                    {
                        "asset_id": ref.asset_id,
                        "mime_type": ref.mime_type,
                        "alt_text": ref.alt_text_es if body.locale == LocaleCode.ES else ref.alt_text_en,
                        "proxy_url": f"/api/sites/{site_id}/media/{ref.asset_id}",
                    }
                )
                if self.media_service is not None and len(media_parts) < 6:
                    try:
                        signed_get = await self.media_service.generate_signed_get_url_async(
                            ref.gcs_object_path, expires_in_seconds=600
                        )
                        if signed_get.startswith("https://"):
                            media_parts.append(
                                MediaInputPart(
                                    mime_type=ref.mime_type,
                                    file_uri=signed_get,
                                    label=f"{item.item_id}:{ref.asset_id}",
                                )
                            )
                    except Exception as exc:
                        logger.debug(
                            "Skipping signed GET preview for catalog media %s: %s",
                            ref.asset_id,
                            exc,
                        )

            generative_items_payload.append(
                {
                    "item_id": item.item_id,
                    "columns_to_fill": gen_cols,
                    "existing_fields": {
                        "title": item.title,
                        "summary": item.summary,
                        "description": item.description,
                        "url": item.url,
                        "tags": item.tags,
                        "attributes": item.attributes,
                    },
                    "attached_media": item_media_info,
                }
            )

        ai_results_by_id: dict[str, dict[str, Any]] = {}
        provider_used = "system1"
        model_used = "decision-tag-classifier"

        if generative_items_payload:
            provider, model_name, effort, conn_id = self._resolve_creation_settings(
                creation_connection_id
            )
            system_instruction = ControlPlaneStructuredHarness.hardened_json_system_instruction(
                self.skills.build_system_instruction(
                    HarnessSkillId.CATALOG_MULTIMODAL,
                    include_output_contract=True,
                )
            )
            prompt = (
                f"Generate missing catalog fields in locale '{body.locale.value}' for site '{site_id}'.\n"
                f"Extra admin instructions: {body.instructions or 'None'}\n"
                f"Allowed tags vocabulary (if non-empty): {json.dumps(body.allowed_tags, ensure_ascii=False)}\n"
                "Items to enrich (fill ONLY columns listed in columns_to_fill):\n"
                f"{ControlPlaneStructuredHarness.wrap_untrusted_source('catalog_batch', json.dumps(generative_items_payload, ensure_ascii=False))}"
            )
            synth_req = GenerativeSynthesisRequest(
                site_id=site_id,
                widget_id="catalog-batch-generate",
                plane=InferencePlane.CONTROL_PLANE,
                provider=provider,
                connection_id=conn_id,
                model_name=model_name,
                model_tier=ModelTier.LOW,
                reasoning_effort=effort,
                system_instruction=system_instruction,
                prompt=prompt,
                media_parts=media_parts,
                response_locale=body.locale,
                temperature=0.2,
                max_output_tokens=2048,
                fallback_providers=[],
                use_cache=False,
            )
            parsed, synth_resp = await ControlPlaneStructuredHarness.invoke_json_with_repair(
                self.gateway, synth_req
            )
            provider_used = synth_resp.provider_used.value
            model_used = synth_resp.model_used
            raw_out = parsed.get("items") if isinstance(parsed, dict) else None
            if isinstance(raw_out, list):
                for entry in raw_out:
                    if isinstance(entry, dict) and entry.get("item_id"):
                        ai_results_by_id[str(entry["item_id"])] = entry

        now = datetime.now(UTC)
        updated_items: list[CatalogItem] = []
        fields_filled = 0

        for item, cols_for_item in items_needing_work:
            col_names = {c for c in cols_for_item}
            updates: dict[str, Any] = {}
            ai_entry = ai_results_by_id.get(item.item_id, {})

            if CatalogGeneratableField.TITLE in col_names and isinstance(ai_entry.get("title"), str):
                val = ai_entry["title"].strip()[:256]
                if val:
                    updates["title"] = val
                    fields_filled += 1
            if CatalogGeneratableField.SUMMARY in col_names and isinstance(ai_entry.get("summary"), str):
                val = ai_entry["summary"].strip()[:4000]
                if val:
                    updates["summary"] = val
                    fields_filled += 1
            if CatalogGeneratableField.DESCRIPTION in col_names and isinstance(ai_entry.get("description"), str):
                val = ai_entry["description"].strip()[:10000]
                if val:
                    updates["description"] = val
                    fields_filled += 1
            if CatalogGeneratableField.URL in col_names and isinstance(ai_entry.get("url"), str):
                val = ai_entry["url"].strip()[:2048]
                if val:
                    updates["url"] = val
                    fields_filled += 1
            if CatalogGeneratableField.TAGS in col_names:
                if item.item_id in system1_tags_map:
                    new_tags = system1_tags_map[item.item_id]
                elif isinstance(ai_entry.get("tags"), list):
                    new_tags = [str(t).strip() for t in ai_entry["tags"] if str(t).strip()][:12]
                    if body.allowed_tags:
                        allowed_set = {t.lower(): t for t in body.allowed_tags}
                        new_tags = [allowed_set[t.lower()] for t in new_tags if t.lower() in allowed_set]
                else:
                    new_tags = []
                if new_tags:
                    updates["tags"] = new_tags
                    fields_filled += 1
            if CatalogGeneratableField.ATTRIBUTES in col_names and isinstance(ai_entry.get("attributes"), dict):
                cleaned_attrs = {str(k): v for k, v in ai_entry["attributes"].items() if str(k).strip()}
                if cleaned_attrs:
                    updates["attributes"] = {**item.attributes, **cleaned_attrs}
                    fields_filled += 1

            if updates:
                updates["updated_at"] = now
                updated_items.append(item.model_copy(update=updates))

        return CatalogBatchGenerateResponse(
            site_id=site_id,
            collection_name=collection_name,
            updated_items=updated_items,
            items_processed=len(items_needing_work),
            fields_filled=fields_filled,
            used_decision_model_for_tags=used_decision_for_tags,
            provider_used=provider_used,
            model_used=model_used,
        )

    # ------------------------------------------------------------------
    # Worker 2: System 1 Rubric & Adaptive Input Schema Worker
    # ------------------------------------------------------------------
    @staticmethod
    def _parse_evaluator_payload(
        data: dict[str, Any] | None,
        *,
        purpose_text: str,
    ) -> tuple[list[DecisionQuestionSpec], EvaluatorInputSchema | None, list[str]]:
        errors: list[str] = []
        questions: list[DecisionQuestionSpec] = []
        seen_ids: set[str] = set()

        raw_questions = data.get("decision_questions") if isinstance(data, dict) else None
        if isinstance(raw_questions, list):
            for idx, item in enumerate(raw_questions[:12]):
                if not isinstance(item, dict):
                    continue
                qid = _clean_slug_id(str(item.get("question_id") or ""), f"eval_{idx + 1}")
                if qid in seen_ids:
                    qid = f"eval_{idx + 1}"
                seen_ids.add(qid)
                human_fallback = qid.replace("_", " ").strip().title()
                candidate = {
                    "question_id": qid,
                    "title_es": str(item.get("title_es") or human_fallback)[:200],
                    "title_en": str(item.get("title_en") or human_fallback)[:200],
                    "type": str(item.get("type") or "score").strip().lower(),
                    "instructions": str(item.get("instructions") or purpose_text).strip()[:4000],
                    "noul_true_description": item.get("noul_true_description"),
                    "noul_false_description": item.get("noul_false_description"),
                    "choice_criteria": item.get("choice_criteria"),
                    "score_criteria": item.get("score_criteria"),
                }
                try:
                    questions.append(DecisionQuestionSpec.model_validate(candidate))
                except ValidationError as exc:
                    errors.append(f"Question '{qid}' invalid: {exc}")

        parsed_schema: EvaluatorInputSchema | None = None
        raw_schema = data.get("evaluator_input_schema") if isinstance(data, dict) else None
        if isinstance(raw_schema, dict):
            raw_fields = raw_schema.get("fields")
            valid_fields: list[EvaluatorInputField] = []
            seen_field_ids: set[str] = set()
            if isinstance(raw_fields, list):
                for idx, rf in enumerate(raw_fields[:10]):
                    if not isinstance(rf, dict):
                        continue
                    fid = _clean_slug_id(str(rf.get("field_id") or ""), f"field_{idx + 1}")
                    if fid in seen_field_ids:
                        fid = f"field_{idx + 1}"
                    seen_field_ids.add(fid)
                    raw_type = str(rf.get("field_type") or "textarea").strip().lower()
                    try:
                        ftype = EvaluatorInputFieldType(raw_type)
                    except ValueError:
                        ftype = EvaluatorInputFieldType.TEXTAREA
                    try:
                        valid_fields.append(
                            EvaluatorInputField(
                                field_id=fid,
                                field_type=ftype,
                                label_es=str(rf.get("label_es") or fid.replace("_", " ").title())[:200],
                                label_en=str(rf.get("label_en") or fid.replace("_", " ").title())[:200],
                                placeholder_es=str(rf.get("placeholder_es") or "")[:500],
                                placeholder_en=str(rf.get("placeholder_en") or "")[:500],
                                required=bool(rf.get("required", True)),
                                options=[
                                    str(opt).strip()
                                    for opt in (rf.get("options") or [])
                                    if str(opt).strip()
                                ][:20],
                                min_value=rf.get("min_value"),
                                max_value=rf.get("max_value"),
                                unit=str(rf.get("unit")).strip()[:32] if rf.get("unit") else None,
                            )
                        )
                    except ValidationError as exc:
                        errors.append(f"Input field '{fid}' invalid: {exc}")
            try:
                parsed_schema = EvaluatorInputSchema(
                    fields=valid_fields,
                    supports_comparison=bool(raw_schema.get("supports_comparison", False)),
                    comparison_label_a_es=str(raw_schema.get("comparison_label_a_es") or "Opción A")[:120],
                    comparison_label_a_en=str(raw_schema.get("comparison_label_a_en") or "Option A")[:120],
                    comparison_label_b_es=str(raw_schema.get("comparison_label_b_es") or "Opción B")[:120],
                    comparison_label_b_en=str(raw_schema.get("comparison_label_b_en") or "Option B")[:120],
                    example_input_es=str(raw_schema.get("example_input_es") or "")[:2000],
                    example_input_en=str(raw_schema.get("example_input_en") or "")[:2000],
                    submit_label_es=str(raw_schema.get("submit_label_es") or "Evaluar")[:120],
                    submit_label_en=str(raw_schema.get("submit_label_en") or "Evaluate")[:120],
                )
            except ValidationError as exc:
                errors.append(f"EvaluatorInputSchema invalid: {exc}")

        return questions, parsed_schema, errors

    async def run_evaluator_worker(
        self,
        bp: SiteBlueprint,
        *,
        purpose_text: str,
        reference_docs_text: str,
        existing_schema: EvaluatorInputSchema | None,
        invoke_json: CreationJsonInvoker,
    ) -> EvaluatorSynthesisResult:
        """Synthesize domain-adapted System 1 criteria + input schema with 1x repair loop."""
        system_instruction = self.skills.build_system_instruction(
            HarnessSkillId.SYSTEM1_RUBRIC,
            base_instruction="You design calibrated System 1 decision rubrics and domain inputs. Output strict JSON only.",
            include_output_contract=False,
        )
        base_prompt = (
            "Synthesize structured Decision Model (System 1) evaluation criteria AND an adaptive "
            "visitor `evaluator_input_schema` from the purpose instructions and site/reference sources. "
            "Use typed questions: 'noul' (boolean), 'choice' (>=2 choice_criteria), 'score' (2..5 score_criteria). "
            "Include human-readable `title_es` and `title_en` on every question. Return ONLY valid JSON:\n"
            "{\n"
            '  "evaluator_input_schema": {\n'
            '    "fields": [{"field_id": "details", "field_type": "textarea", "label_es": "Detalles", "label_en": "Details", "placeholder_es": "...", "placeholder_en": "...", "required": true, "options": [], "min_value": null, "max_value": null, "unit": null}],\n'
            '    "supports_comparison": false,\n'
            '    "comparison_label_a_es": "Opción A", "comparison_label_a_en": "Option A",\n'
            '    "comparison_label_b_es": "Opción B", "comparison_label_b_en": "Option B",\n'
            '    "example_input_es": "...", "example_input_en": "...",\n'
            '    "submit_label_es": "Evaluar", "submit_label_en": "Evaluate"\n'
            "  },\n"
            '  "decision_questions": [\n'
            '    {"question_id": "snake_id", "title_es": "Ajuste General", "title_en": "Overall Fit", "type": "score", "instructions": "...", "score_criteria": ["Weak", "Medium", "Strong"]}\n'
            "  ]\n"
            "}\n\n"
            f"Site: {bp.site_title}\n"
            f"Purpose instructions: {purpose_text}\n"
            f"Reference materials:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('evaluator_references', reference_docs_text[:6000])}"
        )

        data = await invoke_json(
            site_id=bp.site_id,
            widget_id="build-synthesize-evaluator",
            system_instruction=system_instruction,
            prompt=base_prompt,
            max_output_tokens=2048,
            connection_id=bp.creation_connection_id,
        )
        questions, parsed_schema, errors = self._parse_evaluator_payload(
            data, purpose_text=purpose_text
        )

        repair_attempts = 0
        if data is not None and (not questions or errors):
            repair_attempts = 1
            repair_prompt = (
                f"{base_prompt}\n\n"
                "REPAIR REQUIRED — Fix the following validation issues:\n"
                + "\n".join(f"- {e}" for e in (errors or ["decision_questions cannot be empty"]))
            )
            repaired_data = await invoke_json(
                site_id=bp.site_id,
                widget_id="build-synthesize-evaluator",
                system_instruction=system_instruction,
                prompt=repair_prompt,
                max_output_tokens=2048,
                connection_id=bp.creation_connection_id,
            )
            if repaired_data is not None:
                r_qs, r_schema, r_errs = self._parse_evaluator_payload(
                    repaired_data, purpose_text=purpose_text
                )
                if r_qs:
                    questions = r_qs
                if r_schema is not None:
                    parsed_schema = r_schema
                errors = r_errs

        final_schema = existing_schema or parsed_schema
        return EvaluatorSynthesisResult(
            decision_questions=questions,
            evaluator_input_schema=final_schema,
            repair_attempts=repair_attempts,
            warnings=errors if not questions else [],
        )

    # ------------------------------------------------------------------
    # Worker 3: Hybrid UI Section Composition + 1x Deterministic Repair
    # ------------------------------------------------------------------
    @staticmethod
    def build_fallback_section_html(
        *,
        site_id: str,
        section: SectionBlueprint,
        slot_ids: list[str],
        title_es: str,
        title_en: str,
        subtitle_es: str,
        subtitle_en: str,
        media_assets: list[MediaAssetRef],
    ) -> tuple[str, str]:
        """Generate clean, WCAG-AA-safe fallback HTML/Tailwind templates containing required slots."""
        slots_html = "\n  ".join(
            f'<div class="awb-slot-mount mt-6" data-awb-slot="{html.escape(slot_id, quote=True)}"></div>'
            for slot_id in slot_ids
        )
        media_hint = ""
        if section.section_type == PlannedSectionType.MEDIA_GALLERY and media_assets:
            first_asset = media_assets[0]
            media_src = html.escape(f"/api/sites/{site_id}/media/{first_asset.asset_id}", quote=True)
            if first_asset.mime_type.startswith("image/"):
                media_hint = (
                    f'<figure class="mt-4 overflow-hidden rounded-[var(--refero-radius)]">'
                    f'<img src="{media_src}" alt="{html.escape(first_asset.alt_text_es or title_es, quote=True)}" '
                    f'class="w-full h-auto object-cover" loading="lazy" /></figure>'
                )

        def _render(title: str, subtitle: str) -> str:
            sub_block = (
                f'<p class="mt-2 text-base" style="color:var(--refero-muted)">{html.escape(subtitle)}</p>'
                if subtitle
                else ""
            )
            return (
                f'<section id="{html.escape(section.section_id, quote=True)}" '
                'class="py-10 px-6 rounded-[var(--refero-radius)] border border-slate-700/30" '
                'style="background:var(--refero-surface);color:var(--refero-text)">\n'
                f'  <header class="max-w-3xl">\n'
                f'    <h2 class="text-2xl md:text-3xl font-bold tracking-tight" style="font-family:var(--refero-font-heading)">{html.escape(title)}</h2>\n'
                f"    {sub_block}\n"
                f"  </header>\n"
                f"  {media_hint}\n"
                f"  {slots_html}\n"
                "</section>"
            )

        return _render(title_es, subtitle_es), _render(title_en, subtitle_en)

    async def run_hybrid_ui_worker(
        self,
        bp: SiteBlueprint,
        *,
        section: SectionBlueprint,
        title_es: str,
        title_en: str,
        subtitle_es: str,
        subtitle_en: str,
        media_assets: list[MediaAssetRef],
        invoke_json: CreationJsonInvoker,
    ) -> HybridSectionResult:
        """Compose bilingual hybrid HTML/Tailwind section with deterministic 1x repair loop."""
        canonical_slot = canonical_slot_for_section(section.section_type)
        slot_ids = list(dict.fromkeys(section.slot_ids or [canonical_slot]))
        valid_asset_ids = {asset.asset_id for asset in media_assets}
        ext_urls = {
            src.uri_or_ref.strip()
            for src in bp.sources
            if src.uri_or_ref.strip().startswith("https://")
        }

        system_instruction = self.skills.build_system_instruction(
            HarnessSkillId.MODERN_UI_WEB,
            base_instruction="Compose modern, clean bilingual HTML5/Tailwind section templates. Output strict JSON only.",
            include_output_contract=True,
        )
        media_refs_brief = [
            {
                "asset_id": a.asset_id,
                "src": f"/api/sites/{bp.site_id}/media/{a.asset_id}",
                "mime_type": a.mime_type,
                "alt_es": a.alt_text_es,
                "alt_en": a.alt_text_en,
            }
            for a in media_assets[:8]
        ]
        prompt = (
            f"Compose hybrid HTML5/Tailwind templates for section '{section.section_id}' "
            f"(type={section.section_type.value}, layout={section.layout_variant}) of site '{bp.site_title}'.\n"
            f"Required slot IDs (must appear ONCE in both ES and EN HTML): {json.dumps(slot_ids)}\n"
            f"ES Heading: {title_es} | ES Subtitle: {subtitle_es}\n"
            f"EN Heading: {title_en} | EN Subtitle: {subtitle_en}\n"
            f"Functional purpose: {section.purpose_instructions}\n"
            f"Approved media references: {json.dumps(media_refs_brief, ensure_ascii=False)}\n"
            f'Return JSON: {{"html_template_es": "...", "html_template_en": "..."}}'
        )

        data = await invoke_json(
            site_id=bp.site_id,
            widget_id="build-hybrid-ui",
            system_instruction=system_instruction,
            prompt=prompt,
            max_output_tokens=2048,
            connection_id=bp.creation_connection_id,
        )

        if not isinstance(data, dict) or not (
            isinstance(data.get("html_template_es"), str)
            and isinstance(data.get("html_template_en"), str)
        ):
            fb_es, fb_en = self.build_fallback_section_html(
                site_id=bp.site_id,
                section=section,
                slot_ids=slot_ids,
                title_es=title_es,
                title_en=title_en,
                subtitle_es=subtitle_es,
                subtitle_en=subtitle_en,
                media_assets=media_assets,
            )
            return HybridSectionResult(
                html_template_es=fb_es,
                html_template_en=fb_en,
                slot_ids=slot_ids,
                repair_attempts=0,
            )

        html_es = data["html_template_es"].strip()
        html_en = data["html_template_en"].strip()
        report = validate_hybrid_section_html(
            site_id=bp.site_id,
            section_id=section.section_id,
            html_es=html_es,
            html_en=html_en,
            expected_slot_ids=slot_ids,
            valid_asset_ids=valid_asset_ids,
            verified_external_urls=ext_urls,
        )

        repair_attempts = 0
        warnings: list[str] = []
        if not report.passed:
            repair_attempts = 1
            repair_prompt = (
                f"{prompt}\n\n"
                "DETERMINISTIC VALIDATION FAILED. Fix ALL violations below in ONE repaired JSON response:\n"
                f"{report.error_summary()}"
            )
            repaired = await invoke_json(
                site_id=bp.site_id,
                widget_id="build-hybrid-ui",
                system_instruction=system_instruction,
                prompt=repair_prompt,
                max_output_tokens=2048,
                connection_id=bp.creation_connection_id,
            )
            if isinstance(repaired, dict) and (
                isinstance(repaired.get("html_template_es"), str)
                and isinstance(repaired.get("html_template_en"), str)
            ):
                cand_es = repaired["html_template_es"].strip()
                cand_en = repaired["html_template_en"].strip()
                recheck = validate_hybrid_section_html(
                    site_id=bp.site_id,
                    section_id=section.section_id,
                    html_es=cand_es,
                    html_en=cand_en,
                    expected_slot_ids=slot_ids,
                    valid_asset_ids=valid_asset_ids,
                    verified_external_urls=ext_urls,
                )
                if recheck.passed:
                    return HybridSectionResult(
                        html_template_es=cand_es,
                        html_template_en=cand_en,
                        slot_ids=slot_ids,
                        repair_attempts=repair_attempts,
                    )
                warnings = [f"{v.rule}: {v.message}" for v in recheck.violations]
            else:
                warnings = [f"{v.rule}: {v.message}" for v in report.violations]

            # Fall back to guaranteed deterministic safe HTML if 1x repair still violates safety/slots
            fb_es, fb_en = self.build_fallback_section_html(
                site_id=bp.site_id,
                section=section,
                slot_ids=slot_ids,
                title_es=title_es,
                title_en=title_en,
                subtitle_es=subtitle_es,
                subtitle_en=subtitle_en,
                media_assets=media_assets,
            )
            return HybridSectionResult(
                html_template_es=fb_es,
                html_template_en=fb_en,
                slot_ids=slot_ids,
                repair_attempts=repair_attempts,
                warnings=warnings,
            )

        return HybridSectionResult(
            html_template_es=html_es,
            html_template_en=html_en,
            slot_ids=slot_ids,
            repair_attempts=0,
        )

    # ------------------------------------------------------------------
    # Worker 4: Editorial Copy & LaTeX-CV Prompt Enrichment
    # ------------------------------------------------------------------
    async def run_editorial_worker(
        self,
        bp: SiteBlueprint,
        *,
        active_sections: list[SectionBlueprint],
        corpus_excerpt: str,
        invoke_json: CreationJsonInvoker,
    ) -> dict[str, Any] | None:
        """Generate clean bilingual ES/EN marketing copy free of internal technical badges."""
        sections_brief = [
            {
                "section_id": s.section_id,
                "section_type": s.section_type.value,
                "title_es": sanitize_public_copy(s.title_es),
                "title_en": sanitize_public_copy(s.title_en),
                "purpose": s.purpose_instructions,
            }
            for s in active_sections
        ]
        prompt = (
            "Generate bilingual ES/EN marketing copy and localized section titles for this website. "
            "Never include technical system labels like '0 Tokens', 'Sandbox iframe', or model names. "
            "Return ONLY valid JSON:\n"
            "{\n"
            '  "i18n": {\n'
            '    "es": {"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "...", "cta_explore": "..."},\n'
            '    "en": {"site_title": "...", "hero_headline": "...", "hero_subtitle": "...", "meta_description": "...", "cta_explore": "..."}\n'
            "  },\n"
            '  "sections": {\n'
            '    "<section_id>": {"title_es": "...", "title_en": "...", "subtitle_es": "...", "subtitle_en": "..."}\n'
            "  }\n"
            "}\n\n"
            f"Site title: {bp.site_title}\n"
            f"Description: {bp.site_description}\n"
            f"Sections: {json.dumps(sections_brief, ensure_ascii=False)}\n"
            f"Context excerpt:\n"
            f"{ControlPlaneStructuredHarness.wrap_untrusted_source('corpus_excerpt', corpus_excerpt[:3000])}"
        )
        return await invoke_json(
            site_id=bp.site_id,
            widget_id="build-bilingual-copy",
            system_instruction="You are a bilingual ES/EN UX copywriter. Output strict JSON only.",
            prompt=prompt,
            max_output_tokens=1500,
            connection_id=bp.creation_connection_id,
        )

    def build_rag_system_instruction(
        self,
        base_instruction: str | None,
        *,
        latex_pdf_mode: bool,
    ) -> str:
        """Inject the latex-cv modular skill when a RAG widget uses LaTeX PDF mode."""
        if not latex_pdf_mode:
            return (base_instruction or "").strip()
        return self.skills.build_system_instruction(
            HarnessSkillId.LATEX_CV,
            base_instruction=base_instruction,
            include_output_contract=True,
        )

    def _resolve_creation_settings(
        self, connection_id: str | None
    ) -> tuple[GenerativeProvider, str, ReasoningEffort | None, str | None]:
        if self.vault_service is not None:
            conn = None
            if connection_id:
                conn = self.vault_service.resolve_connection(connection_id)
            if conn is None:
                for item in self.vault_service.list_connections(role=ConnectionRole.CREATION):
                    if item.configured:
                        conn = self.vault_service.resolve_connection(item.connection_id)
                        break
            if conn is not None:
                ready, _ = check_connection_ready(
                    conn.provider,
                    endpoint_url=conn.endpoint_url,
                    model_name=conn.model_name,
                    api_key=conn.api_key,
                    cloudflare_account_id=conn.cloudflare_account_id,
                    gcp_project_id=conn.gcp_project_id,
                    settings=self.settings,
                )
                if ready:
                    return (
                        GenerativeProvider(conn.provider),
                        conn.model_name,
                        conn.reasoning_effort,
                        conn.connection_id,
                    )

        provider = self.settings.creation_default_provider
        model_name = self.settings.creation_default_model
        ready, missing = check_generative_provider_ready(self.settings, provider)
        if not ready or not model_name.strip():
            raise DomainError(
                f"Creation LLM ({provider.value}) not configured: {missing}.",
                status_code=422,
                error_code="missing_prerequisites",
                details={"missing": missing},
            )
        effort = self.settings.creation_default_effort
        allowed = supported_efforts_for_model(model_name, ModelTier.LOW, provider=provider.value)
        if not allowed:
            effort = None
        elif effort is not None and effort not in allowed:
            effort = allowed[0]
        return provider, model_name, effort, None


__all__ = [
    "SECTION_CANONICAL_SLOTS",
    "EvaluatorSynthesisResult",
    "HarnessOrchestrator",
    "HybridSectionResult",
    "unify_blueprint_sources",
]
