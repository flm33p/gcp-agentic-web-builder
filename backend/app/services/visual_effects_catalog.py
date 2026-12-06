"""Single source of truth for curated lightweight React Bits visual effects."""

from __future__ import annotations

from app.schemas.api import VisualEffectDescriptor
from app.schemas.common import VisualEffectsMode

_CURATED_EFFECTS: tuple[VisualEffectDescriptor, ...] = (
    VisualEffectDescriptor(
        effect_id="blur-text",
        name="BlurText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Revelado progresivo palabra a palabra desde desenfoque suave hasta nitidez.",
        description_en="Staggered word-by-word blur-to-sharp reveal on viewport entry.",
        usage_hint='Use on hero <h1> or key section <h2>: <h1 class="awb-title" data-awb-fx="blur-text">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="split-text",
        name="SplitText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Aparición escalonada ascendente por palabra con ritmo editorial fluido.",
        description_en="Staggered upward word entrance animation with editorial spring timing.",
        usage_hint='Use on editorial headlines: <h2 data-awb-fx="split-text">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="shiny-text",
        name="ShinyText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Destello especular diagonal sutil sobre titulares cortos, badges o eyebrows.",
        description_en="Subtle diagonal metallic sheen sweep for short headlines, badges, or eyebrows.",
        usage_hint='Use on eyebrows or short labels: <span class="awb-eyebrow" data-awb-fx="shiny-text">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="gradient-text",
        name="GradientText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Gradiente fluido animado con los tokens --awb-primary y --awb-accent del tema.",
        description_en="Smooth animated gradient text powered by --awb-primary and --awb-accent tokens.",
        usage_hint='Use on emphasized words or hero accent spans: <span data-awb-fx="gradient-text">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="count-up",
        name="CountUp",
        category="text",
        attr_name="data-awb-fx",
        description_es="Contador numérico animado desde 0 hasta la cifra final respetando sufijos (€, %, +).",
        description_en="Animated number counter from 0 to target value preserving prefixes and suffixes.",
        usage_hint='Use on KPI metrics: <div class="awb-kpi" data-awb-fx="count-up">99.9%</div>',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="spotlight-card",
        name="SpotlightCard",
        category="card",
        attr_name="data-awb-fx",
        description_es="Halo radial interactivo que sigue el cursor sobre tarjetas .awb-card o bento.",
        description_en="Interactive radial spotlight glow tracking cursor position over .awb-card surfaces.",
        usage_hint='Use on feature or bento cards: <article class="awb-card" data-awb-fx="spotlight-card">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="tilted-card",
        name="TiltedCard",
        category="card",
        attr_name="data-awb-fx",
        description_es="Inclinación 3D sutil con brillo dinámico al mover el puntero sobre la tarjeta.",
        description_en="Subtle 3D perspective tilt with dynamic glare following pointer hover.",
        usage_hint='Use on showcase frames or highlighted cards: <div class="awb-card" data-awb-fx="tilted-card">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="animated-content",
        name="AnimatedContent",
        category="card",
        attr_name="data-awb-fx",
        description_es="Entrada suave con desplazamiento y opacidad al aparecer en pantalla.",
        description_en="Scroll-triggered smooth fade and slide entrance when entering viewport.",
        usage_hint='Use on section grids or content blocks: <div class="awb-grid" data-awb-fx="animated-content">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="aurora",
        name="Aurora",
        category="background",
        attr_name="data-awb-bg",
        description_es="Fondo orgánico tipo aurora boreal usando los colores primarios del tema.",
        description_en="Lightweight organic aurora gradient backdrop tinted with theme tokens.",
        usage_hint='Use sparingly on Hero or key CTA section wrapper: <div class="awb-hero" data-awb-bg="aurora">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="dot-grid",
        name="DotGrid",
        category="background",
        attr_name="data-awb-bg",
        description_es="Malla de puntos Canvas 2D ligera que reacciona suavemente al cursor.",
        description_en="Lightweight interactive 2D dot-matrix canvas background reacting gently to pointer.",
        usage_hint='Use on technical or showcase section wrappers: <div class="awb-showcase-stage" data-awb-bg="dot-grid">',
        default_enabled=True,
    ),
)

_EFFECTS_BY_ID: dict[str, VisualEffectDescriptor] = {
    eff.effect_id: eff for eff in _CURATED_EFFECTS
}

VALID_VISUAL_EFFECT_IDS: frozenset[str] = frozenset(_EFFECTS_BY_ID.keys())


def list_visual_effects() -> list[VisualEffectDescriptor]:
    """Return all curated React Bits visual effect descriptors in display order."""
    return list(_CURATED_EFFECTS)


def resolve_active_effects(
    mode: VisualEffectsMode,
    enabled_ids: list[str] | None = None,
) -> list[VisualEffectDescriptor]:
    """Resolve active visual effects according to mode ('off', 'auto', 'custom')."""
    if mode == VisualEffectsMode.OFF:
        return []
    if mode == VisualEffectsMode.AUTO:
        return list(_CURATED_EFFECTS)
    seen: set[str] = set()
    resolved: list[VisualEffectDescriptor] = []
    for raw_id in enabled_ids or ():
        clean_id = str(raw_id or "").strip().lower()
        if clean_id in _EFFECTS_BY_ID and clean_id not in seen:
            seen.add(clean_id)
            resolved.append(_EFFECTS_BY_ID[clean_id])
    return resolved


def build_visual_effects_prompt_section(
    mode: VisualEffectsMode,
    enabled_ids: list[str] | None = None,
) -> str:
    """Build deterministic prompt instructions for curated React Bits attributes."""
    active = resolve_active_effects(mode, enabled_ids)
    if not active:
        return ""
    lines = [
        "CURATED INTERACTIVE VISUAL EFFECTS (React Bits declarative attributes — NO <script> tags):",
        "- Add these safe `data-awb-*` attributes directly on semantic HTML elements (`web_engine` hydrates them automatically and respects `prefers-reduced-motion`).",
        "- Choose 2 to 4 complementary effects sparingly for editorial polish (do NOT apply effects to every element):",
    ]
    for eff in active:
        lines.append(
            f'  * `{eff.attr_name}="{eff.effect_id}"` ({eff.name}, {eff.category}): {eff.usage_hint}'
        )
    if mode == VisualEffectsMode.CUSTOM:
        lines.append(
            "- Strictly restrict `data-awb-fx` / `data-awb-bg` values to the exact IDs listed above."
        )
    return "\n".join(lines) + "\n"
