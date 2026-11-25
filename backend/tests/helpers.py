"""Reusable deterministic test doubles for real AI Creation LLM integration tests."""

from __future__ import annotations

import base64
import hashlib
import json
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa

from app.core.config import Settings
from app.core.exceptions import ProviderExecutionError
from app.gateways.dual_gateway import DualInferenceGateway
from app.gateways.generative_gateway import _deterministic_unit_embedding
from app.schemas.common import GenerativeProvider, InferencePlane
from app.schemas.inference import (
    EmbeddingRequest,
    GenerativeSynthesisRequest,
    GenerativeSynthesisResponse,
)
from app.services.gcp_auth import GoogleOidcTokenVerifier

_CONTROL_BUILD_AND_PLAN_WIDGETS = {
    "planner-harness",
    "build-bilingual-copy",
    "build-structure-items",
    "build-synthesize-evaluator",
    "build-sandbox-html",
    "build-hybrid-ui",
    "catalog-batch-generate",
    "style-generate-ai",
    "sync-refresh-copy",
}


@dataclass
class FakeCreationController:
    """Tracks Creation LLM invocations and controls deterministic responses or errors."""

    calls: list[GenerativeSynthesisRequest] = field(default_factory=list)
    fail_on_widgets: set[str] = field(default_factory=set)
    raw_override_by_widget: dict[str, str] = field(default_factory=dict)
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
            "title_es": "Catálogo Estructurado",
            "title_en": "Structured Catalog",
            "layout_variant": "bento-grid",
            "purpose_instructions": "Indexar y mostrar ítems estructurados filtrables.",
            "widget_title_es": "Elementos Destacados",
            "widget_title_en": "Featured Items",
            "rationale": "Firestore catalog querying.",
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
                "title_es": "Cumple Requisitos Mínimos",
                "title_en": "Meets Minimum Baseline",
                "type": "noul",
                "instructions": "Verify minimum requirements based on purpose and reference files.",
                "noul_true_description": "Satisfies reference baseline criteria",
                "noul_false_description": "Fails reference baseline criteria",
            },
            {
                "question_id": "fit_bucket",
                "title_es": "Nivel de Ajuste",
                "title_en": "Fit Classification",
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
                "title_es": "Puntuación Global",
                "title_en": "Overall Fit Score",
                "type": "score",
                "instructions": "Rate overall alignment against purpose and reference documents.",
                "score_criteria": ["Weak", "Medium", "Strong"],
            },
        ]
        evaluator_input_schema = {
            "fields": [
                {
                    "field_id": "candidate_summary",
                    "field_type": "textarea",
                    "label_es": "Especificaciones o propuesta",
                    "label_en": "Specifications or proposal",
                    "placeholder_es": "Describe los detalles clave a evaluar...",
                    "placeholder_en": "Describe the key details to evaluate...",
                    "required": True,
                    "options": [],
                }
            ],
            "supports_comparison": False,
            "comparison_label_a_es": "Opción A",
            "comparison_label_a_en": "Option A",
            "comparison_label_b_es": "Opción B",
            "comparison_label_b_en": "Option B",
            "example_input_es": "Ejemplo de prueba adaptado al dominio.",
            "example_input_en": "Domain-adapted sample input.",
            "submit_label_es": "Evaluar",
            "submit_label_en": "Evaluate",
        }
        return json.dumps(
            {
                "evaluator_input_schema": evaluator_input_schema,
                "decision_questions": questions,
            },
            ensure_ascii=False,
        )

    if req.widget_id == "build-hybrid-ui":
        import re as _re

        slot_match = _re.search(r"Required slot IDs.*?:\s*(\[[^\]]*\])", req.prompt)
        try:
            slot_ids = json.loads(slot_match.group(1)) if slot_match else ["catalog"]
        except Exception:
            slot_ids = ["catalog"]
        slots_markup = "".join(f'<div data-awb-slot="{sid}"></div>' for sid in slot_ids)
        return json.dumps(
            {
                "html_template_es": (
                    '<section class="py-8 px-6" style="background:var(--refero-surface);color:var(--refero-text)">'
                    f'<h2 class="text-2xl font-bold">Sección</h2>{slots_markup}</section>'
                ),
                "html_template_en": (
                    '<section class="py-8 px-6" style="background:var(--refero-surface);color:var(--refero-text)">'
                    f'<h2 class="text-2xl font-bold">Section</h2>{slots_markup}</section>'
                ),
            },
            ensure_ascii=False,
        )

    if req.widget_id == "catalog-batch-generate":
        import re as _re

        item_ids = _re.findall(r'"item_id":\s*"([^"]+)"', req.prompt)
        generated_items = [
            {
                "item_id": iid,
                "title": f"AI Title {iid}",
                "summary": f"AI concise summary for {iid}.",
                "description": f"AI multimodal detailed description for {iid}.",
                "tags": ["ai-generated", "verified"],
                "url": f"https://example.com/{iid}",
                "attributes": {"enriched_by": "catalog-multimodal"},
            }
            for iid in item_ids
        ]
        return json.dumps({"items": generated_items}, ensure_ascii=False)

    if req.widget_id == "style-generate-ai":
        return json.dumps(
            {
                "description": "AI-crafted high-contrast obsidian slate theme.",
                "primary_color": "#3B82F6",
                "accent_color": "#10B981",
                "background_color": "#0F172A",
                "surface_color": "#1E293B",
                "text_color": "#F8FAFC",
                "muted_text_color": "#CBD5E1",
                "active_bg_color": "#2563EB",
                "active_text_color": "#FFFFFF",
                "font_heading": "Space Grotesk",
                "font_body": "Inter",
                "border_radius_px": 12,
            },
            ensure_ascii=False,
        )

    if req.widget_id == "sync-refresh-copy":
        return json.dumps(
            {
                "es": {
                    "hero_subtitle": "Actualizado dinámicamente tras sincronización en cascada.",
                    "meta_description": "Versión sincronizada automáticamente.",
                },
                "en": {
                    "hero_subtitle": "Dynamically updated after cascading synchronization.",
                    "meta_description": "Automatically synchronized version.",
                },
            },
            ensure_ascii=False,
        )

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


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _int_to_b64url(value: int) -> str:
    byte_len = max(1, (value.bit_length() + 7) // 8)
    return _b64url_encode(value.to_bytes(byte_len, "big"))


def rsa_key_to_jwk(private_key: rsa.RSAPrivateKey, kid: str) -> dict[str, str]:
    """Convert an RSA private key's public component into a Google OIDC JWK entry."""
    pub_numbers = private_key.public_key().public_numbers()
    return {
        "kty": "RSA",
        "alg": "RS256",
        "use": "sig",
        "kid": kid,
        "n": _int_to_b64url(pub_numbers.n),
        "e": _int_to_b64url(pub_numbers.e),
    }


def sign_rs256_jwt(
    private_key: rsa.RSAPrivateKey,
    kid: str,
    claims: dict[str, object],
) -> str:
    """Sign a JWT with RS256 for deterministic Google OIDC tests."""
    header = {"alg": "RS256", "typ": "JWT", "kid": kid}
    header_b64 = _b64url_encode(json.dumps(header, separators=(",", ":")).encode("utf-8"))
    payload_b64 = _b64url_encode(json.dumps(claims, separators=(",", ":")).encode("utf-8"))
    signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
    sig = private_key.sign(signing_input, padding.PKCS1v15(), hashes.SHA256())
    return f"{header_b64}.{payload_b64}.{_b64url_encode(sig)}"


@dataclass
class OidcTestHelper:
    """In-memory Google JWKS / RS256 signer fixture for Control Plane OIDC tests."""

    private_key: rsa.RSAPrivateKey
    kid: str
    verifier: GoogleOidcTokenVerifier

    @classmethod
    def create(cls, settings: Settings, kid: str = "test-oidc-key-1") -> OidcTestHelper:
        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        jwk_payload = {"keys": [rsa_key_to_jwk(key, kid)]}

        def _jwks_handler(request: httpx.Request) -> httpx.Response:
            if str(request.url) == settings.google_oidc_certs_url:
                return httpx.Response(200, json=jwk_payload)
            return httpx.Response(404)

        mock_client = httpx.AsyncClient(transport=httpx.MockTransport(_jwks_handler))
        verifier = GoogleOidcTokenVerifier(settings, http_client=mock_client)
        return cls(private_key=key, kid=kid, verifier=verifier)

    def mint_token(
        self,
        *,
        email: str,
        audience: str = "http://testserver",
        issuer: str = "https://accounts.google.com",
        email_verified: bool = True,
        expires_in_minutes: int = 10,
    ) -> str:
        now = datetime.now(UTC)
        return sign_rs256_jwt(
            self.private_key,
            self.kid,
            {
                "iss": issuer,
                "aud": audience,
                "email": email,
                "email_verified": email_verified,
                "iat": int(now.timestamp()),
                "exp": int((now + timedelta(minutes=expires_in_minutes)).timestamp()),
            },
        )
