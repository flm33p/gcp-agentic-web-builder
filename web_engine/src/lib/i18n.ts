import type { LocaleCode, SemaphoreLevel, SiteSpec } from "../types/openapi.ts";

const BUILTIN_STRINGS: Record<LocaleCode, Record<string, string>> = {
  es: {
    theme_label: "Estilo",
    locale_label: "Idioma",
    search_placeholder: "Buscar por título, resumen, categoría o etiqueta...",
    all_categories: "Todas las categorías",
    category_label: "Categoría",
    all_tags: "Todas",
    filter_all: "Todas",
    no_items: "No hay elementos que coincidan con el filtro.",
    empty_collection: "No hay elementos que coincidan con el filtro.",
    decision_placeholder: "Describe el elemento o especificaciones a evaluar...",
    decision_evaluate_cta: "Evaluar",
    decision_cta: "Evaluar",
    evaluating: "Evaluando...",
    compare_mode_single: "Evaluación individual",
    compare_mode_ab: "Comparar A vs B",
    load_example: "Cargar ejemplo",
    confidence_label: "Confianza",
    semaphore_strong: "Fuerte",
    semaphore_medium: "Medio",
    semaphore_weak: "Flojo",
    winner_a: "Ventaja para",
    winner_b: "Ventaja para",
    winner_tie: "Empate técnico",
    rag_placeholder: "Escribe tu consulta...",
    rag_submit_cta: "Consultar",
    latex_placeholder:
      "Describe tu consulta o pega una oferta para generar el documento LaTeX...",
    latex_submit_cta: "Generar documento",
    generating: "Generando...",
    copy_markdown: "Copiar respuesta",
    copied_markdown: "Copiado",
    latex_editor_label: "Código fuente LaTeX (.tex)",
    download_tex_cta: "Descargar .tex",
    compile_pdf_cta: "Generar PDF",
    compiling_pdf: "Compilando PDF...",
    pdf_ready_label: "PDF listo",
    media_title: "Galería Multimedia",
    sandbox_notice: "Módulo interactivo aislado",
    maintenance_doc_title: "Sitio en mantenimiento (HTTP 503)",
    maintenance_doc_desc:
      "Este dominio está operativo en modo espera o en mantenimiento temporal.",
    verdict_label: "Veredicto",
    alerts_label: "Alertas y costes ocultos",
    no_alerts_detected: "Sin alertas graves detectadas",
    components_label: "Desglose por componente",
    sources_accordion_label: "Ficha y fuentes consultadas",
    web_enrichment_active: "Enlace web + búsqueda activa",
    url_fetch_badge: "Enlace web seguro",
    web_search_badge: "Búsqueda web",
    smart_input_placeholder:
      "Pega un enlace https:// del producto, escribe el modelo o pega sus especificaciones...",
    quick_view: "Ver detalle",
    close_label: "Cerrar",
    evaluate_in_widget: "Evaluar en Semáforo",
    ask_in_rag: "Preguntar al Asistente",
    showing_items: "Mostrando",
    of_items: "de",
    view_grid: "Cuadrícula",
    view_list: "Lista",
    suggested_prompts_label: "Pruebas sugeridas",
    explore_cta: "Explorar",
    footer_powered: "Motor editorial modular",
  },
  en: {
    theme_label: "Style",
    locale_label: "Locale",
    search_placeholder: "Search by title, summary, category, or tag...",
    all_categories: "All categories",
    category_label: "Category",
    all_tags: "All",
    filter_all: "All",
    no_items: "No items match the current filter.",
    empty_collection: "No items match the current filter.",
    decision_placeholder: "Describe the item or specifications to evaluate...",
    decision_evaluate_cta: "Evaluate",
    decision_cta: "Evaluate",
    evaluating: "Evaluating...",
    compare_mode_single: "Single evaluation",
    compare_mode_ab: "Compare A vs B",
    load_example: "Load example",
    confidence_label: "Confidence",
    semaphore_strong: "Strong",
    semaphore_medium: "Medium",
    semaphore_weak: "Weak",
    winner_a: "Winner:",
    winner_b: "Winner:",
    winner_tie: "Close tie",
    rag_placeholder: "Write your question...",
    rag_submit_cta: "Ask",
    latex_placeholder:
      "Describe your request or paste a brief to generate the LaTeX document...",
    latex_submit_cta: "Generate document",
    generating: "Generating...",
    copy_markdown: "Copy response",
    copied_markdown: "Copied",
    latex_editor_label: "LaTeX Source (.tex)",
    download_tex_cta: "Download .tex",
    compile_pdf_cta: "Generate PDF",
    compiling_pdf: "Compiling PDF...",
    pdf_ready_label: "PDF ready",
    media_title: "Media Gallery",
    sandbox_notice: "Isolated interactive module",
    maintenance_doc_title: "Service in maintenance (HTTP 503)",
    maintenance_doc_desc:
      "This domain is temporarily paused for maintenance or awaiting publication.",
    verdict_label: "Verdict",
    alerts_label: "Alerts & hidden costs",
    no_alerts_detected: "No major red flags detected",
    components_label: "Component breakdown",
    sources_accordion_label: "Extracted spec sheet & sources",
    web_enrichment_active: "Live URL + web search active",
    url_fetch_badge: "Safe URL fetch",
    web_search_badge: "Web search",
    smart_input_placeholder:
      "Paste an https:// product link, type a model name, or paste full specs...",
    quick_view: "Quick view",
    close_label: "Close",
    evaluate_in_widget: "Evaluate fit",
    ask_in_rag: "Ask Assistant",
    showing_items: "Showing",
    of_items: "of",
    view_grid: "Grid",
    view_list: "List",
    suggested_prompts_label: "Suggested prompts",
    explore_cta: "Explore",
    footer_powered: "Modular editorial engine",
  },
};

export function pickLocalizedText(
  i18nMap: Record<string, string> | undefined,
  locale: LocaleCode,
  fallback = "",
): string {
  if (!i18nMap) return fallback;
  return (
    i18nMap[locale] ??
    i18nMap[locale === "es" ? "en" : "es"] ??
    Object.values(i18nMap)[0] ??
    fallback
  );
}

export function t(
  spec: Pick<SiteSpec, "i18n_dictionary"> | null,
  locale: LocaleCode,
  key: string,
): string {
  return (
    spec?.i18n_dictionary?.[locale]?.[key] ??
    BUILTIN_STRINGS[locale]?.[key] ??
    BUILTIN_STRINGS.en[key] ??
    key
  );
}

export function semaphoreLabel(
  level: SemaphoreLevel,
  locale: LocaleCode,
): string {
  if (level === "strong") return t(null, locale, "semaphore_strong");
  if (level === "medium") return t(null, locale, "semaphore_medium");
  return t(null, locale, "semaphore_weak");
}
