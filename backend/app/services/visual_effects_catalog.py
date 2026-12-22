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
    VisualEffectDescriptor(
        effect_id="decrypted-text",
        name="DecryptedText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Decodificación progresiva carácter a carácter estilo terminal al entrar en pantalla o pasar el cursor.",
        description_en="Matrix/scramble character decode reveal on viewport entry and hover.",
        usage_hint='Use on technical subtitles or badges: <span data-awb-fx="decrypted-text">Arquitectura Edge</span>',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="glitch-text",
        name="GlitchText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Desfase cromático sutil con los colores --awb-primary y --awb-accent sobre titulares o etiquetas.",
        description_en="Subtle chromatic split glitch effect tinted with --awb-primary and --awb-accent.",
        usage_hint='Use sparingly on short accent headings: <span data-awb-fx="glitch-text">SYSTEM 1</span>',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="rotating-text",
        name="RotatingText",
        category="text",
        attr_name="data-awb-fx",
        description_es="Rota suavemente entre frases separadas por '|' con transición vertical elástica.",
        description_en="Cycles smoothly through '|'-separated phrases with vertical spring transition.",
        usage_hint='Use inside hero headlines with pipe-separated phrases: <span data-awb-fx="rotating-text">Rápido|Serverless|$0/mes</span>',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="glare-hover",
        name="GlareHover",
        category="card",
        attr_name="data-awb-fx",
        description_es="Destello diagonal tipo cristal especular que recorre la tarjeta o botón al pasar el cursor.",
        description_en="Diagonal specular glass glare sweep across .awb-card or CTA surfaces on hover.",
        usage_hint='Use on featured cards or primary CTAs: <article class="awb-card" data-awb-fx="glare-hover">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="star-border",
        name="StarBorder",
        category="card",
        attr_name="data-awb-fx",
        description_es="Haz luminoso orbital recorriendo el borde de una tarjeta destacada o botón CTA.",
        description_en="Animated luminous border beam orbiting around a highlighted card or CTA button.",
        usage_hint='Use on highlighted pricing/CTA cards: <div class="awb-card" data-awb-fx="star-border">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="magnet",
        name="Magnet",
        category="card",
        attr_name="data-awb-fx",
        description_es="Atracción magnética sutil hacia el cursor con retorno elástico al salir.",
        description_en="Subtle magnetic pull toward the pointer on hover with smooth spring return.",
        usage_hint='Use on interactive buttons, pills, or mini-cards: <a class="awb-btn" data-awb-fx="magnet">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="squares",
        name="Squares",
        category="background",
        attr_name="data-awb-bg",
        description_es="Cuadrícula geométrica animada en Canvas 2D que resalta la celda bajo el cursor.",
        description_en="Drifting 2D geometric square grid canvas highlighting the hovered cell with --awb-primary.",
        usage_hint='Use on hero or technical section wrappers: <section class="awb-section" data-awb-bg="squares">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="particles",
        name="Particles",
        category="background",
        attr_name="data-awb-bg",
        description_es="Partículas ambientales ligeras en Canvas 2D con reacción suave al puntero.",
        description_en="Lightweight ambient floating 2D canvas particles reacting gently to pointer movement.",
        usage_hint='Use on dark/editorial hero or showcase wrappers: <div class="awb-hero" data-awb-bg="particles">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="variable-proximity",
        name="VariableProximity",
        category="text",
        attr_name="data-awb-fx",
        description_es="Varía dinámicamente el peso tipográfico de cada carácter según la cercanía del cursor.",
        description_en="Dynamically morphs character font weight based on pointer proximity.",
        usage_hint='Use on interactive hero headlines or display titles: <h1 class="awb-title" data-awb-fx="variable-proximity">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="text-type",
        name="TextType",
        category="text",
        attr_name="data-awb-fx",
        description_es="Efecto máquina de escribir con cursor parpadeante (soporta frases separadas por '|').",
        description_en="Typewriter text animation with blinking accent cursor (supports '|'-separated phrases).",
        usage_hint='Use on technical taglines or hero subtitles: <span data-awb-fx="text-type">Cloud Native|Terraform|Kubernetes</span>',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="click-spark",
        name="ClickSpark",
        category="card",
        attr_name="data-awb-fx",
        description_es="Emite chispas radiales ligeras en los colores del tema al hacer clic sobre botones o tarjetas.",
        description_en="Emits subtle theme-colored radial sparks on click over buttons, cards, or interactive blocks.",
        usage_hint='Use on primary CTAs or interactive showcase cards: <div class="awb-card" data-awb-fx="click-spark">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="border-beam",
        name="BorderBeam",
        category="card",
        attr_name="data-awb-fx",
        description_es="Haz fino y minimalista que recorre suavemente el contorno de una tarjeta destacada.",
        description_en="Minimalist luminous gradient beam gliding smoothly along a featured card border.",
        usage_hint='Use on highlighted feature or hero cards: <article class="awb-card" data-awb-fx="border-beam">',
        default_enabled=True,
    ),
    VisualEffectDescriptor(
        effect_id="waves",
        name="Waves",
        category="background",
        attr_name="data-awb-bg",
        description_es="Líneas onduladas interactivas en Canvas 2D que responden suavemente al movimiento del cursor.",
        description_en="Interactive lightweight 2D canvas topographic waves reacting smoothly to pointer movement.",
        usage_hint='Use on editorial hero or architectural section wrappers: <section class="awb-section" data-awb-bg="waves">',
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
