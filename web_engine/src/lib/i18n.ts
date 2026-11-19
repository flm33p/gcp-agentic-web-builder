import type { LocaleCode, SemaphoreLevel, SiteSpec } from "../types/openapi.ts";

const BUILTIN_STRINGS: Record<LocaleCode, Record<string, string>> = {
  es: {
    hub_title: "Motor Web Multisitio (Astro + React + Styles Refero)",
    hub_subtitle:
      "Renderizador serverless por subdominio conectado al Data Plane aislado, con motores System 1 (0 output tokens), RAG Vector Search y exportador .zip.",
    open_site: "Abrir Sitio",
    export_zip: "Exportar .zip",
    theme_label: "Estilo Refero",
    locale_label: "Idioma",
    zero_tokens_badge: "0 Tokens · Firestore Directo",
    search_placeholder: "Filtrar por título o tecnología...",
    all_tags: "Todas",
    no_items: "No hay elementos que coincidan con el filtro.",
    decision_badge: "System 1 · 0 Tokens de Salida",
    decision_placeholder:
      "Introduce las especificaciones o texto a evaluar contra la rúbrica...",
    decision_evaluate_cta: "Evaluar con System 1",
    evaluating: "Evaluando...",
    confidence_label: "Confianza",
    latency_label: "Latencia",
    semaphore_strong: "Fuerte",
    semaphore_medium: "Medio",
    semaphore_weak: "Flojo",
    rag_badge: "System 2 · Firestore Vector RAG",
    rag_placeholder:
      "Pega una oferta de empleo o consulta técnica para sintetizar con RAG...",
    rag_submit_cta: "Generar Síntesis / CV Adaptado",
    generating: "Generando...",
    byok_toggle: "Usar clave BYOK propia (opcional, no se guarda)",
    byok_placeholder: "sk-... (solo en memoria para esta petición)",
    print_pdf_cta: "Imprimir / Guardar PDF",
    media_title: "Galería Multimedia (Cloud Storage + Cloudflare CDN)",
    sandbox_notice: "Bloque HTML aislado en Sandbox iframe seguro",
    data_plane_isolated: "Plano de Datos Aislado · $0/mes",
  },
  en: {
    hub_title: "Multisite Web Engine (Astro + React + Styles Refero)",
    hub_subtitle:
      "Subdomain-routed serverless renderer connected to the isolated Data Plane, supporting System 1 decision models (0 output tokens), Vector RAG, and .zip export.",
    open_site: "Open Site",
    export_zip: "Export .zip",
    theme_label: "Refero Style",
    locale_label: "Locale",
    zero_tokens_badge: "0 Tokens · Direct Firestore",
    search_placeholder: "Filter by title or tag...",
    all_tags: "All",
    no_items: "No items match the current filter.",
    decision_badge: "System 1 · 0 Output Tokens",
    decision_placeholder:
      "Enter item specifications or text to evaluate against the rubric...",
    decision_evaluate_cta: "Evaluate with System 1",
    evaluating: "Evaluating...",
    confidence_label: "Confidence",
    latency_label: "Latency",
    semaphore_strong: "Strong",
    semaphore_medium: "Medium",
    semaphore_weak: "Weak",
    rag_badge: "System 2 · Firestore Vector RAG",
    rag_placeholder:
      "Paste a job description or technical query to synthesize with RAG...",
    rag_submit_cta: "Generate Tailored Output / CV",
    generating: "Generating...",
    byok_toggle: "Use visitor BYOK API key (optional, never stored)",
    byok_placeholder: "sk-... (kept in memory for this request only)",
    print_pdf_cta: "Print / Save as PDF",
    media_title: "Media Gallery (Cloud Storage + Cloudflare CDN)",
    sandbox_notice: "Isolated HTML block inside strict Sandbox iframe",
    data_plane_isolated: "Isolated Data Plane · $0/month",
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
