import type { LocaleCode, SemaphoreLevel, SiteSpec } from "../types/openapi.ts";

const BUILTIN_STRINGS: Record<LocaleCode, Record<string, string>> = {
  es: {
    theme_label: "Estilo",
    theme_system_label: "Sistema",
    theme_light_group: "Claros",
    theme_dark_group: "Oscuros",
    theme_light_short: "Claro",
    theme_dark_short: "Oscuro",
    locale_label: "Idioma",
    menu_toggle_label: "Abrir navegación",
    search_placeholder: "Buscar por título, categoría o etiqueta...",
    all_categories: "Todas las categorías",
    category_label: "Categoría",
    all_tags: "Todas",
    no_items: "No hay elementos que coincidan con el filtro.",
    decision_placeholder: "Describe el elemento o especificaciones a evaluar...",
    decision_evaluate_cta: "Evaluar",
    evaluating: "Evaluando...",
    compare_mode_single: "Evaluación individual",
    compare_mode_ab: "Comparar A vs B",
    load_example: "Cargar ejemplo",
    semaphore_strong: "Fuerte",
    semaphore_medium: "Medio",
    semaphore_weak: "Flojo",
    winner_a: "Ventaja para",
    winner_b: "Ventaja para",
    winner_tie: "Empate técnico",
    rag_placeholder: "Escribe tu consulta...",
    rag_web_placeholder:
      "Escribe tu consulta o pega un enlace https:// para contrastar con las fuentes...",
    rag_submit_cta: "Consultar",
    rag_mode_selector_label: "Modo del asistente",
    rag_mode_ask_tab: "Preguntar al asistente",
    rag_mode_pdf_tab: "Generar PDF",
    latex_placeholder:
      "Describe tu consulta o pega una oferta para generar el documento LaTeX compilable a PDF...",
    latex_submit_cta: "Generar documento PDF",
    thinking_label: "Pensando...",
    thinking_sublabel: "Consultando contexto y generando respuesta...",
    streaming_phase_retrieving: "Buscando en el contexto...",
    streaming_phase_thinking: "Razonando...",
    streaming_phase_generating: "Generando respuesta...",
    streaming_phase_repairing: "Validando y ajustando documento LaTeX...",
    cancel_stream_cta: "Detener",
    timeout_error:
      "El servidor tardó demasiado en responder. Inténtalo de nuevo en unos segundos.",
    provider_unavailable_error:
      "El proveedor de IA no está disponible temporalmente. Inténtalo de nuevo en breve.",
    copy_markdown: "Copiar respuesta",
    copied_markdown: "Copiado",
    copied_prompt_label: "✓ Copiado",
    copied_email_label: "Copiado",
    notifications_region_label: "Notificaciones",
    tabs_all_sections: "Vista completa",
    latex_editor_label: "Código fuente LaTeX (.tex)",
    download_tex_cta: "Descargar .tex",
    compile_pdf_cta: "Generar PDF",
    compiling_pdf: "Compilando PDF...",
    pdf_ready_label: "PDF listo",
    media_title: "Galería Multimedia",
    sandbox_notice: "Módulo interactivo aislado",
    maintenance_doc_title: "En mantenimiento",
    maintenance_doc_desc:
      "Este sitio está temporalmente en mantenimiento. Volveremos muy pronto.",
    coming_soon_doc_title: "Próximamente",
    not_found_doc_title: "Sitio no encontrado",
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
    footer_powered: "Creado con",
    footer_back_to_top: "Volver arriba",
    footer_sections_label: "Secciones",
    footer_legal_link: "Privacidad y Aviso Legal",
    ai_inline_notice:
      "Asistente IA: las consultas y respuestas se registran de forma anónima durante 30 días por seguridad y calidad. Evita introducir datos sensibles.",
    legal_modal_title: "Privacidad y Aviso Legal",
    legal_modal_subtitle: "Transparencia de datos, analítica sin cookies y uso de IA",
    legal_telemetry_heading: "1. Telemetría Sin Cookies y Retención ({days} días)",
    legal_telemetry_body:
      "Se registran métricas agregadas de visitas, descargas de documentos y eventos técnicos de seguridad usando un identificador hash diario anonimizado (sin almacenar direcciones IP en texto plano) y país aproximado. Los registros se eliminan automáticamente a los {days} días.",
    legal_ai_heading: "2. Transparencia en Funciones de Inteligencia Artificial",
    legal_ai_body:
      "Los widgets interactivos generan respuestas o evaluaciones automatizadas mediante modelos de IA (Google Gemini / Vertex AI, Cloudflare Workers AI u Ollama). Las consultas enviadas y las respuestas generadas se registran de forma anonimizada durante 30 días para monitorización operativa y prevención de abusos. No introduzcas datos personales sensibles ni confidenciales.",
  },
  en: {
    theme_label: "Style",
    theme_system_label: "System",
    theme_light_group: "Light",
    theme_dark_group: "Dark",
    theme_light_short: "Light",
    theme_dark_short: "Dark",
    locale_label: "Locale",
    menu_toggle_label: "Toggle navigation",
    search_placeholder: "Search title, category, or tag...",
    all_categories: "All categories",
    category_label: "Category",
    all_tags: "All",
    no_items: "No items match the current filter.",
    decision_placeholder: "Describe the item or specifications to evaluate...",
    decision_evaluate_cta: "Evaluate",
    evaluating: "Evaluating...",
    compare_mode_single: "Single evaluation",
    compare_mode_ab: "Compare A vs B",
    load_example: "Load example",
    semaphore_strong: "Strong",
    semaphore_medium: "Medium",
    semaphore_weak: "Weak",
    winner_a: "Winner:",
    winner_b: "Winner:",
    winner_tie: "Close tie",
    rag_placeholder: "Write your question...",
    rag_web_placeholder:
      "Ask a question or paste an https:// link to cross-check against sources...",
    rag_submit_cta: "Ask",
    rag_mode_selector_label: "Assistant mode",
    rag_mode_ask_tab: "Ask assistant",
    rag_mode_pdf_tab: "Generate PDF",
    latex_placeholder:
      "Describe your request or paste a job brief to generate a LaTeX → PDF document...",
    latex_submit_cta: "Generate PDF document",
    thinking_label: "Thinking...",
    thinking_sublabel: "Reviewing context and generating response...",
    streaming_phase_retrieving: "Searching context...",
    streaming_phase_thinking: "Reasoning...",
    streaming_phase_generating: "Generating response...",
    streaming_phase_repairing: "Validating and refining LaTeX document...",
    cancel_stream_cta: "Stop",
    timeout_error:
      "The server took too long to respond. Please try again in a few seconds.",
    provider_unavailable_error:
      "The AI provider is temporarily unavailable. Please try again shortly.",
    copy_markdown: "Copy response",
    copied_markdown: "Copied",
    copied_prompt_label: "✓ Copied",
    copied_email_label: "Copied",
    notifications_region_label: "Notifications",
    tabs_all_sections: "All sections",
    latex_editor_label: "LaTeX Source (.tex)",
    download_tex_cta: "Download .tex",
    compile_pdf_cta: "Generate PDF",
    compiling_pdf: "Compiling PDF...",
    pdf_ready_label: "PDF ready",
    media_title: "Media Gallery",
    sandbox_notice: "Isolated interactive module",
    maintenance_doc_title: "Under maintenance",
    maintenance_doc_desc:
      "This site is temporarily under maintenance. We'll be back shortly.",
    coming_soon_doc_title: "Coming soon",
    not_found_doc_title: "Site not found",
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
    footer_powered: "Built with",
    footer_back_to_top: "Back to top",
    footer_sections_label: "Sections",
    footer_legal_link: "Privacy & Legal Notice",
    ai_inline_notice:
      "AI-powered feature: prompts and responses are logged anonymously for 30 days for security and monitoring. Do not submit sensitive personal data.",
    legal_modal_title: "Privacy & Legal Notice",
    legal_modal_subtitle: "Data transparency, cookieless analytics, and AI disclosure",
    legal_telemetry_heading: "1. Cookieless Telemetry & {days}-Day Retention",
    legal_telemetry_body:
      "Page views, document downloads, and security events are logged using a daily rotating anonymized hash (no plaintext IP addresses are stored) and approximate country code. Records expire automatically after {days} days.",
    legal_ai_heading: "2. AI Transparency Disclosure",
    legal_ai_body:
      "Interactive assistants and evaluators generate automated outputs using AI models (Google Gemini / Vertex AI, Cloudflare Workers AI, or Ollama). Submitted prompts and generated outputs are retained anonymously for 30 days for quality and abuse prevention. Please avoid entering sensitive personal information.",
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
