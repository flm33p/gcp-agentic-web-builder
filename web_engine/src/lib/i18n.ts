import type { LocaleCode, SemaphoreLevel, SiteSpec } from "../types/openapi.ts";

const BUILTIN_STRINGS: Record<LocaleCode, Record<string, string>> = {
  es: {
    theme_label: "Estilo",
    locale_label: "Idioma",
    menu_toggle_label: "Abrir navegación",
    search_placeholder: "Buscar por título, categoría o etiqueta...",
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
    thinking_label: "Pensando...",
    thinking_sublabel: "Consultando contexto y generando respuesta...",
    timeout_error:
      "El servidor tardó demasiado en responder. Inténtalo de nuevo en unos segundos.",
    provider_unavailable_error:
      "El proveedor de IA no está disponible temporalmente. Inténtalo de nuevo en breve.",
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
    footer_legal_link: "Privacidad y Aviso Legal",
    ai_inline_notice:
      "Asistente IA: las consultas y respuestas se registran de forma anónima durante 30 días por seguridad y calidad. Evita introducir datos sensibles.",
    legal_modal_title: "Privacidad y Aviso Legal",
    legal_modal_subtitle: "Transparencia de datos, analítica sin cookies y uso de IA",
    legal_owner_heading: "Titular y Contacto",
    legal_owner_label: "Titular",
    legal_contact_label: "Contacto RGPD",
    legal_cookies_heading: "1. Política de Cookies (0 Cookies de Rastreo)",
    legal_cookies_body:
      "Este sitio web no utiliza cookies publicitarias, de analítica ni almacenamiento local persistente para rastreo. Solo pueden intervenir cookies estrictamente técnicas y necesarias de infraestructura/seguridad (como mitigación anti-bot de Cloudflare).",
    legal_telemetry_heading: "2. Telemetría Sin Cookies y Retención ({days} días)",
    legal_telemetry_body:
      "Se registran métricas agregadas de visitas, descargas de documentos y eventos técnicos de seguridad usando un identificador hash diario anonimizado (sin almacenar direcciones IP en texto plano) y país aproximado. Los registros se eliminan automáticamente a los {days} días.",
    legal_ai_heading: "3. Transparencia en Funciones de Inteligencia Artificial",
    legal_ai_body:
      "Los widgets interactivos generan respuestas o evaluaciones automatizadas mediante modelos de IA (Google Gemini / Vertex AI, Cloudflare Workers AI u Ollama). Las consultas enviadas y las respuestas generadas se registran de forma anonimizada durante 30 días para monitorización operativa y prevención de abusos. No introduzcas datos personales sensibles ni confidenciales.",
    legal_rights_heading: "4. Derechos (RGPD)",
    legal_rights_body:
      "Puedes solicitar información o la supresión anticipada de una consulta concreta contactando a través del medio indicado arriba",
  },
  en: {
    theme_label: "Style",
    locale_label: "Locale",
    menu_toggle_label: "Toggle navigation",
    search_placeholder: "Search title, category, or tag...",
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
    thinking_label: "Thinking...",
    thinking_sublabel: "Reviewing context and generating response...",
    timeout_error:
      "The server took too long to respond. Please try again in a few seconds.",
    provider_unavailable_error:
      "The AI provider is temporarily unavailable. Please try again shortly.",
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
    footer_legal_link: "Privacy & Legal Notice",
    ai_inline_notice:
      "AI-powered feature: prompts and responses are logged anonymously for 30 days for security and monitoring. Do not submit sensitive personal data.",
    legal_modal_title: "Privacy & Legal Notice",
    legal_modal_subtitle: "Data transparency, cookieless analytics, and AI disclosure",
    legal_owner_heading: "Owner & Contact",
    legal_owner_label: "Owner",
    legal_contact_label: "Privacy Contact",
    legal_cookies_heading: "1. Cookie Policy (Zero Tracking Cookies)",
    legal_cookies_body:
      "This website does not set advertising, analytics, or cross-site tracking cookies. Only strictly necessary technical security cookies from infrastructure providers (such as Cloudflare bot mitigation) may apply.",
    legal_telemetry_heading: "2. Cookieless Telemetry & {days}-Day Retention",
    legal_telemetry_body:
      "Page views, document downloads, and security events are logged using a daily rotating anonymized hash (no plaintext IP addresses are stored) and approximate country code. Records expire automatically after {days} days.",
    legal_ai_heading: "3. AI Transparency Disclosure",
    legal_ai_body:
      "Interactive assistants and evaluators generate automated outputs using AI models (Google Gemini / Vertex AI, Cloudflare Workers AI, or Ollama). Submitted prompts and generated outputs are retained anonymously for 30 days for quality and abuse prevention. Please avoid entering sensitive personal information.",
    legal_rights_heading: "4. Your Rights (GDPR)",
    legal_rights_body:
      "You may request information or early deletion of a specific submission using the contact details above",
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
