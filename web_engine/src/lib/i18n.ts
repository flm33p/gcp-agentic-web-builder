import type { LocaleCode, SemaphoreLevel, SiteSpec } from "../types/openapi.ts";

const BUILTIN_STRINGS: Record<LocaleCode, Record<string, string>> = {
  es: {
    theme_label: "Estilo Refero",
    locale_label: "Idioma",
    zero_tokens_badge: "0 Tokens · Firestore Directo",
    search_placeholder: "Filtrar por título o tecnología...",
    all_tags: "Todas",
    no_items: "No hay elementos que coincidan con el filtro.",
    decision_badge: "Inferencia de Decisión · 0 Tokens de Salida",
    decision_placeholder:
      "Introduce las especificaciones o texto a evaluar contra la rúbrica...",
    decision_evaluate_cta: "Evaluar con Inferencia de Decisión",
    evaluating: "Evaluando...",
    confidence_label: "Confianza",
    latency_label: "Latencia",
    semaphore_strong: "Fuerte",
    semaphore_medium: "Medio",
    semaphore_weak: "Flojo",
    rag_badge: "Inferencia de RAG · Firestore Vector Search",
    rag_placeholder:
      "Pega una oferta de empleo o consulta técnica para sintetizar con RAG...",
    rag_submit_cta: "Generar Síntesis / CV Adaptado",
    generating: "Generando...",
    print_pdf_cta: "Imprimir / Guardar PDF",
    media_title: "Galería Multimedia (Cloud Storage + Cloudflare CDN)",
    sandbox_notice: "Bloque HTML aislado en Sandbox iframe seguro",
    data_plane_isolated: "Plano de Datos Aislado · $0/mes",
    maintenance_doc_title: "Sitio en mantenimiento (HTTP 503)",
    maintenance_doc_desc:
      "Este dominio está operativo en modo espera o en mantenimiento temporal.",
  },
  en: {
    theme_label: "Refero Style",
    locale_label: "Locale",
    zero_tokens_badge: "0 Tokens · Direct Firestore",
    search_placeholder: "Filter by title or tag...",
    all_tags: "All",
    no_items: "No items match the current filter.",
    decision_badge: "Decision Inference · 0 Output Tokens",
    decision_placeholder:
      "Enter item specifications or text to evaluate against the rubric...",
    decision_evaluate_cta: "Evaluate with Decision Inference",
    evaluating: "Evaluating...",
    confidence_label: "Confidence",
    latency_label: "Latency",
    semaphore_strong: "Strong",
    semaphore_medium: "Medium",
    semaphore_weak: "Weak",
    rag_badge: "RAG Inference · Firestore Vector Search",
    rag_placeholder:
      "Paste a job description or technical query to synthesize with RAG...",
    rag_submit_cta: "Generate Tailored Output / CV",
    generating: "Generating...",
    print_pdf_cta: "Print / Save as PDF",
    media_title: "Media Gallery (Cloud Storage + Cloudflare CDN)",
    sandbox_notice: "Isolated HTML block inside strict Sandbox iframe",
    data_plane_isolated: "Isolated Data Plane · $0/month",
    maintenance_doc_title: "Service in maintenance (HTTP 503)",
    maintenance_doc_desc:
      "This domain is temporarily paused for maintenance or awaiting publication.",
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
