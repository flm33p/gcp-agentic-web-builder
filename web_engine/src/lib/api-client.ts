import type {
  CollectionQueryResponse,
  LocaleCode,
  MediaAssetRef,
  ResolveSiteResponse,
  SiteSpec,
  VisitorAIActionRequest,
  VisitorAIActionResponse,
  VisitorEventRequest,
} from "../types/openapi.ts";
import { t } from "./i18n.ts";

export function isProductionRuntime(
  envOverride?: Record<string, string | undefined>,
): boolean {
  const procEnv =
    envOverride ??
    (
      globalThis as {
        process?: { env?: Record<string, string | undefined> };
      }
    ).process?.env;
  const nodeEnv = procEnv?.NODE_ENV?.trim().toLowerCase();
  if (nodeEnv === "production") return true;
  if (nodeEnv === "development" || nodeEnv === "test") return false;

  const metaEnv = (
    import.meta as unknown as { env?: { PROD?: boolean; MODE?: string } }
  )?.env;
  if (metaEnv) {
    if (metaEnv.MODE === "production" || metaEnv.PROD === true) {
      return true;
    }
  }
  return false;
}

export const FALLBACK_SITE_SPECS: Record<string, SiteSpec> = {
  portfolio: {
    spec_id: "spec-portfolio-v1",
    site_id: "portfolio",
    blueprint_id: "bp-portfolio",
    version: 1,
    status: "published",
    subdomain: "portfolio",
    custom_domain: null,
    deployment_target: "hybrid_load_balanced",
    is_root_portfolio: true,
    maintenance_mode: false,
    live_urls: [],
    supported_locales: ["es", "en"],
    default_locale: "es",
    show_theme_selector: true,
    visual_effects_speed: "normal",
    disabled_visual_effects: [],
    selectable_style_ids: [],
    design_tokens: {
      theme: "bento",
      style_id: "bento",
      style_name: "Bento Studio",
      primary_color: "#2563EB",
      accent_color: "#10B981",
      background_color: "#0B0F19",
      surface_color: "#111827",
      text_color: "#F8FAFC",
      muted_color: "#94A3B8",
      muted_text_color: "#94A3B8",
      active_bg_color: "#2563EB",
      active_text_color: "#FFFFFF",
      font_heading: "Space Grotesk",
      font_body: "Inter",
      border_radius_px: 16,
      color_scheme: "dark",
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Portfolio Cloud & AI Architect",
          en: "Cloud & AI Architect Portfolio",
        },
        meta_description_i18n: {
          es: "Arquitectura $0/mes en GCP, Firestore Vector RAG, Gemini Decisions API y Astro + React.",
          en: "$0/month GCP serverless architecture, Firestore Vector RAG, Gemini Decisions API, and Astro + React.",
        },
        sections: [
          {
            section_id: "sec-projects",
            order: 0,
            title_i18n: {
              es: "Proyectos Destacados (Firestore 0 Tokens)",
              en: "Featured Projects (0-Token Firestore)",
            },
            layout_variant: "bento-grid",
            components: [
              {
                component_id: "comp-projects-grid",
                widget_id: "catalog-grid",
                component_kind: "FilterableCardGrid",
                engine_type: "DATABASE_ONLY",
                binding_id: "portfolio-binding-db",
                collection_name: "projects",
                props: {
                  title_es: "Catálogo de Proyectos",
                  title_en: "Project Catalog",
                },
                sandbox_iframe: null,
              },
            ],
          },
          {
            section_id: "sec-cv-rag",
            order: 1,
            title_i18n: {
              es: "Adaptador de CV a Oferta Laboral (RAG System 2)",
              en: "Tailored CV Generator (System 2 RAG)",
            },
            layout_variant: "interactive-island",
            components: [
              {
                component_id: "comp-cv-rag",
                widget_id: "rag-assistant",
                component_kind: "RagSynthesisBox",
                engine_type: "GENERATIVE_RAG",
                binding_id: "portfolio-binding-rag",
                collection_name: null,
                props: {
                  title_es: "Genera un CV adaptado a tu oferta",
                  title_en: "Generate a CV tailored to your job description",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    collections: [
      {
        collection_name: "projects",
        firestore_path_template: "sites/portfolio/collections/projects",
        purpose: "Zero-token filterable portfolio project cards",
        fields: [
          {
            name: "title",
            field_type: "string",
            filterable: true,
            sortable: true,
            required: true,
            description: "Project title",
          },
          {
            name: "tags",
            field_type: "string_array",
            filterable: true,
            sortable: false,
            required: true,
            description: "Tech stack tags",
          },
          {
            name: "summary",
            field_type: "string",
            filterable: false,
            sortable: false,
            required: true,
            description: "Concise summary",
          },
        ],
        zero_token_runtime: true,
      },
    ],
    rag_indexes: [
      {
        index_id: "portfolio-rag-primary",
        collection_name: "rag_chunks",
        embedding_model: "gemini-embedding-001",
        dimensions: 768,
        distance_measure: "COSINE",
        top_k_default: 4,
        source_ids: ["cv-pdf", "gh-repos"],
      },
    ],
    inference_bindings: [
      {
        binding_id: "portfolio-binding-db",
        widget_id: "catalog-grid",
        plane: "data_plane",
        engine_type: "DATABASE_ONLY",
        primary_provider: "firestore_native",
        model_name: "firestore-query-v1",
        model_tier: "low",
        reasoning_effort: "medium",
        use_vertex_ai: false,
        system_instructions: null,
        decision_questions: [],
        rag_collection: "projects",
        top_k: 4,
        temperature: 0.0,
        max_output_tokens: 0,
        rate_limit: { requests_per_minute: 60, requests_per_day: 2000, burst_limit: 20 },
        cache: { enabled: true, ttl_seconds: 300, hash_algorithm: "sha256" },
        fallback: {
          circuit_breaker_enabled: true,
          failure_threshold: 3,
          cooldown_seconds: 60,
          fallback_providers: [],
        },
      },
      {
        binding_id: "portfolio-binding-rag",
        widget_id: "rag-assistant",
        plane: "data_plane",
        engine_type: "GENERATIVE_RAG",
        primary_provider: "gemini_ai_studio",
        model_name: "gemini-4-hydrogen",
        model_tier: "low",
        reasoning_effort: "medium",
        use_vertex_ai: false,
        system_instructions:
          "Adapt the candidate's verified experience from RAG context to match the recruiter's job offer cleanly.",
        decision_questions: [],
        rag_collection: "rag_chunks",
        top_k: 4,
        temperature: 0.2,
        max_output_tokens: 1024,
        rate_limit: { requests_per_minute: 30, requests_per_day: 500, burst_limit: 10 },
        cache: { enabled: true, ttl_seconds: 3600, hash_algorithm: "sha256" },
        fallback: {
          circuit_breaker_enabled: true,
          failure_threshold: 3,
          cooldown_seconds: 60,
          fallback_providers: ["ollama_local"],
        },
      },
    ],
    media_catalogue: [],
    creation_connection_id: null,
    creation_connection_name: null,
    web_connection_id: null,
    web_connection_name: null,
    web_connection_ids: [],
    web_connection_names: [],
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    sources: [],
    i18n_dictionary: {
      es: { site_title: "Portfolio Cloud & AI Architect" },
      en: { site_title: "Cloud & AI Architect Portfolio" },
    },
    footer_config: null,
    export_config: {
      zip_export_enabled: true,
      cloudflare_pages_ready: true,
      github_pages_ready: true,
    },
    published_at: "2026-11-17T00:00:00Z",
  },
  "repo-landing": {
    spec_id: "spec-repo-landing-v1",
    site_id: "repo-landing",
    blueprint_id: "bp-repo-landing",
    version: 1,
    status: "published",
    subdomain: "repo-landing",
    custom_domain: null,
    deployment_target: "gcp_primary",
    is_root_portfolio: false,
    maintenance_mode: false,
    live_urls: [],
    supported_locales: ["es", "en"],
    default_locale: "es",
    show_theme_selector: true,
    visual_effects_speed: "normal",
    disabled_visual_effects: [],
    selectable_style_ids: [],
    design_tokens: {
      theme: "terminal",
      style_id: "terminal",
      style_name: "Terminal Phosphor",
      primary_color: "#22C55E",
      accent_color: "#10B981",
      background_color: "#09090B",
      surface_color: "#18181B",
      text_color: "#E4E4E7",
      muted_color: "#A1A1AA",
      muted_text_color: "#A1A1AA",
      active_bg_color: "#22C55E",
      active_text_color: "#09090B",
      font_heading: "JetBrains Mono",
      font_body: "JetBrains Mono",
      border_radius_px: 4,
      color_scheme: "dark",
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Landing Open Source · GitHub + CDN",
          en: "Open Source Landing · GitHub + CDN",
        },
        meta_description_i18n: {
          es: "Documentación técnica sincronizada vía GitHub API ETag y multimedia desde Cloud Storage CDN.",
          en: "Technical docs synchronized via GitHub API ETag with media delivered from Cloud Storage CDN.",
        },
        sections: [
          {
            section_id: "sec-modules",
            order: 0,
            title_i18n: {
              es: "Releases y Módulos del Repositorio",
              en: "Repository Releases & Modules",
            },
            layout_variant: "bento-grid",
            components: [
              {
                component_id: "comp-repo-grid",
                widget_id: "catalog-grid",
                component_kind: "FilterableCardGrid",
                engine_type: "DATABASE_ONLY",
                binding_id: "repo-binding-db",
                collection_name: "projects",
                props: {
                  title_es: "Artefactos y Releases",
                  title_en: "Artifacts & Releases",
                },
                sandbox_iframe: null,
              },
            ],
          },
          {
            section_id: "sec-sandbox",
            order: 1,
            title_i18n: {
              es: "Demo Interactiva en Sandbox Aislado",
              en: "Isolated Sandbox Interactive Demo",
            },
            layout_variant: "full-width",
            components: [
              {
                component_id: "comp-repo-sandbox",
                widget_id: "repo-sandbox",
                component_kind: "SandboxHtmlBlock",
                engine_type: "DATABASE_ONLY",
                binding_id: "repo-binding-db",
                collection_name: null,
                props: {
                  title_es: "Arquitectura Terminal",
                  title_en: "Terminal Architecture",
                },
                sandbox_iframe: {
                  enabled: true,
                  html_content:
                    '<div class="awb-card" style="padding:1rem;"><strong>$ uv run fastapi dev</strong><p style="margin:.5rem 0 0;">Zero-cost Cloud Run + Firestore Vector Search + Signed URLs V4 active.</p></div>',
                  sandbox_attributes: ["allow-scripts"],
                },
              },
            ],
          },
          {
            section_id: "sec-repo-rag",
            order: 2,
            title_i18n: {
              es: "Buscador Técnico sobre README y Releases",
              en: "Technical Q&A over README & Releases",
            },
            layout_variant: "interactive-island",
            components: [
              {
                component_id: "comp-repo-rag",
                widget_id: "rag-assistant",
                component_kind: "RagSynthesisBox",
                engine_type: "GENERATIVE_RAG",
                binding_id: "repo-binding-rag",
                collection_name: null,
                props: {
                  title_es: "Pregunta sobre el código fuente",
                  title_en: "Ask the repository documentation",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    collections: [
      {
        collection_name: "projects",
        firestore_path_template: "sites/repo-landing/collections/projects",
        purpose: "GitHub releases and repository highlights",
        fields: [],
        zero_token_runtime: true,
      },
    ],
    rag_indexes: [],
    inference_bindings: [
      {
        binding_id: "repo-binding-db",
        widget_id: "catalog-grid",
        plane: "data_plane",
        engine_type: "DATABASE_ONLY",
        primary_provider: "firestore_native",
        model_name: "firestore-query-v1",
        model_tier: "low",
        reasoning_effort: "medium",
        use_vertex_ai: false,
        system_instructions: null,
        decision_questions: [],
        rag_collection: "projects",
        top_k: 4,
        temperature: 0.0,
        max_output_tokens: 0,
        rate_limit: { requests_per_minute: 60, requests_per_day: 2000, burst_limit: 20 },
        cache: { enabled: true, ttl_seconds: 300, hash_algorithm: "sha256" },
        fallback: {
          circuit_breaker_enabled: true,
          failure_threshold: 3,
          cooldown_seconds: 60,
          fallback_providers: [],
        },
      },
      {
        binding_id: "repo-binding-rag",
        widget_id: "rag-assistant",
        plane: "data_plane",
        engine_type: "GENERATIVE_RAG",
        primary_provider: "gemini_ai_studio",
        model_name: "gemini-4-hydrogen",
        model_tier: "low",
        reasoning_effort: "medium",
        use_vertex_ai: false,
        system_instructions: null,
        decision_questions: [],
        rag_collection: "rag_chunks",
        top_k: 4,
        temperature: 0.2,
        max_output_tokens: 1024,
        rate_limit: { requests_per_minute: 30, requests_per_day: 500, burst_limit: 10 },
        cache: { enabled: true, ttl_seconds: 3600, hash_algorithm: "sha256" },
        fallback: {
          circuit_breaker_enabled: true,
          failure_threshold: 3,
          cooldown_seconds: 60,
          fallback_providers: ["ollama_local"],
        },
      },
    ],
    media_catalogue: [
      {
        asset_id: "asset-demo-img",
        gcs_object_path: "sites/repo-landing/architecture-preview.webp",
        cdn_url: "https://storage.googleapis.com/local-media-bucket/sites/repo-landing/architecture-preview.webp",
        mime_type: "image/webp",
        size_bytes: 184320,
        alt_text_es: "Vista previa de la arquitectura serverless en Cloud Run",
        alt_text_en: "Serverless architecture preview on Cloud Run",
      },
    ],
    creation_connection_id: null,
    creation_connection_name: null,
    web_connection_id: null,
    web_connection_name: null,
    web_connection_ids: [],
    web_connection_names: [],
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    sources: [],
    i18n_dictionary: {},
    footer_config: null,
    export_config: {
      zip_export_enabled: true,
      cloudflare_pages_ready: true,
      github_pages_ready: true,
    },
    published_at: "2026-11-17T00:00:00Z",
  },
  "laptop-comparator": {
    spec_id: "spec-laptop-comparator-v1",
    site_id: "laptop-comparator",
    blueprint_id: "bp-laptop-comparator",
    version: 1,
    status: "published",
    subdomain: "laptop-comparator",
    custom_domain: null,
    deployment_target: "gcp_primary",
    is_root_portfolio: false,
    maintenance_mode: false,
    live_urls: [],
    supported_locales: ["es", "en"],
    default_locale: "es",
    show_theme_selector: true,
    visual_effects_speed: "normal",
    disabled_visual_effects: [],
    selectable_style_ids: [],
    design_tokens: {
      theme: "brutalist",
      style_id: "brutalist",
      style_name: "Brutalist Poster",
      primary_color: "#B91C1C",
      accent_color: "#CA8A04",
      background_color: "#FFFBEB",
      surface_color: "#FEF3C7",
      text_color: "#111827",
      muted_color: "#374151",
      muted_text_color: "#374151",
      active_bg_color: "#111827",
      active_text_color: "#FFFBEB",
      font_heading: "Space Grotesk",
      font_body: "Inter",
      border_radius_px: 0,
      color_scheme: "light",
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Comparador de Portátiles · Semáforo System 1",
          en: "Laptop Comparator · System 1 Semaphore",
        },
        meta_description_i18n: {
          es: "Evaluación paralela con Gemini Decisions API / Clef / Jev a 0 tokens de salida.",
          en: "Parallel rubric evaluation powered by Gemini Decisions API / Clef / Jev at 0 output tokens.",
        },
        sections: [
          {
            section_id: "sec-decision",
            order: 0,
            title_i18n: {
              es: "Evaluador Semáforo Calibrado (0 Output Tokens)",
              en: "Calibrated Semaphore Evaluator (0 Output Tokens)",
            },
            layout_variant: "split-panel",
            components: [
              {
                component_id: "comp-semaphore",
                widget_id: "system1-evaluator",
                component_kind: "SemaphoreEvaluator",
                engine_type: "DECISION_MODEL",
                binding_id: "laptop-binding-decision",
                collection_name: null,
                props: {
                  title_es: "Analizar Especificaciones de Portátil",
                  title_en: "Evaluate Laptop Hardware Specs",
                  sample_input_es:
                    "Laptop Workstation: NVIDIA RTX 4070 8GB, 32GB DDR5 RAM, Ryzen 9, 1TB NVMe SSD, Pantalla OLED",
                  sample_input_en:
                    "Workstation Laptop: NVIDIA RTX 4070 8GB, 32GB DDR5 RAM, Ryzen 9, 1TB NVMe SSD, OLED Display",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    collections: [],
    rag_indexes: [],
    inference_bindings: [
      {
        binding_id: "laptop-binding-decision",
        widget_id: "system1-evaluator",
        plane: "data_plane",
        engine_type: "DECISION_MODEL",
        primary_provider: "gemini_decisions",
        model_name: "gemini-decision-1",
        model_tier: "low",
        reasoning_effort: "medium",
        use_vertex_ai: false,
        system_instructions: null,
        decision_questions: [
          {
            question_id: "is_ml_ready",
            type: "noul",
            instructions: "Is this laptop suitable for local AI/ML inference?",
            noul_true_description: "Dedicated NVIDIA RTX GPU and >=16GB RAM",
            noul_false_description: "Integrated GPU or <=8GB RAM",
          },
          {
            question_id: "overall_tier",
            type: "score",
            instructions: "Rate overall hardware capability against engineering rubric.",
            score_criteria: [
              "Weak / entry-level specs (Celeron, 8GB RAM)",
              "Medium / balanced developer ultrabook",
              "Strong / workstation GPU + 32GB RAM + NVMe",
            ],
          },
        ],
        rag_collection: null,
        top_k: 4,
        temperature: 0.0,
        max_output_tokens: 0,
        rate_limit: { requests_per_minute: 60, requests_per_day: 2000, burst_limit: 20 },
        cache: { enabled: true, ttl_seconds: 3600, hash_algorithm: "sha256" },
        fallback: {
          circuit_breaker_enabled: true,
          failure_threshold: 3,
          cooldown_seconds: 60,
          fallback_providers: ["cloudflare_clef", "jev_api", "calibrated_fallback"],
        },
      },
    ],
    creation_connection_id: null,
    creation_connection_name: null,
    web_connection_id: null,
    web_connection_name: null,
    web_connection_ids: [],
    web_connection_names: [],
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    sources: [],
    media_catalogue: [],
    i18n_dictionary: {},
    footer_config: null,
    export_config: {
      zip_export_enabled: true,
      cloudflare_pages_ready: true,
      github_pages_ready: true,
    },
    published_at: "2026-11-17T00:00:00Z",
  },
  "ai-news": {
    spec_id: "spec-ai-news-v1",
    site_id: "ai-news",
    blueprint_id: "bp-ai-news",
    version: 1,
    status: "published",
    subdomain: "ai-news",
    custom_domain: null,
    deployment_target: "gcp_primary",
    is_root_portfolio: false,
    maintenance_mode: false,
    live_urls: [],
    supported_locales: ["es", "en"],
    default_locale: "es",
    show_theme_selector: true,
    visual_effects_speed: "normal",
    disabled_visual_effects: [],
    selectable_style_ids: [],
    design_tokens: {
      theme: "minimal",
      style_id: "minimal",
      style_name: "Minimal Editorial",
      primary_color: "#18181B",
      accent_color: "#3B82F6",
      background_color: "#FFFFFF",
      surface_color: "#F4F4F5",
      text_color: "#09090B",
      muted_color: "#52525B",
      muted_text_color: "#52525B",
      active_bg_color: "#18181B",
      active_text_color: "#FFFFFF",
      font_heading: "Plus Jakarta Sans",
      font_body: "Inter",
      border_radius_px: 8,
      color_scheme: "light",
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Radar de Novedades IA · SHA-256",
          en: "AI News Radar · SHA-256",
        },
        meta_description_i18n: {
          es: "Noticias curadas con comprobación diaria ETag/SHA-256 sobre markdown.new a coste $0 por visita.",
          en: "Daily curated AI news via markdown.new ETag/SHA-256 deduplication at $0 per visit.",
        },
        sections: [
          {
            section_id: "sec-news",
            order: 0,
            title_i18n: {
              es: "Últimas Novedades Indexadas",
              en: "Latest Indexed Updates",
            },
            layout_variant: "bento-grid",
            components: [
              {
                component_id: "comp-news-grid",
                widget_id: "catalog-grid",
                component_kind: "FilterableCardGrid",
                engine_type: "DATABASE_ONLY",
                binding_id: "news-binding-db",
                collection_name: "news",
                props: {
                  title_es: "Feed de Noticias IA",
                  title_en: "AI News Feed",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    collections: [
      {
        collection_name: "news",
        firestore_path_template: "sites/ai-news/collections/news",
        purpose: "Zero-token daily AI digest populated by markdown.new + SHA-256",
        fields: [],
        zero_token_runtime: true,
      },
    ],
    rag_indexes: [],
    inference_bindings: [
      {
        binding_id: "news-binding-db",
        widget_id: "catalog-grid",
        plane: "data_plane",
        engine_type: "DATABASE_ONLY",
        primary_provider: "firestore_native",
        model_name: "firestore-query-v1",
        model_tier: "low",
        reasoning_effort: "medium",
        use_vertex_ai: false,
        system_instructions: null,
        decision_questions: [],
        rag_collection: "news",
        top_k: 4,
        temperature: 0.0,
        max_output_tokens: 0,
        rate_limit: { requests_per_minute: 60, requests_per_day: 2000, burst_limit: 20 },
        cache: { enabled: true, ttl_seconds: 300, hash_algorithm: "sha256" },
        fallback: {
          circuit_breaker_enabled: true,
          failure_threshold: 3,
          cooldown_seconds: 60,
          fallback_providers: [],
        },
      },
    ],
    creation_connection_id: null,
    creation_connection_name: null,
    web_connection_id: null,
    web_connection_name: null,
    web_connection_ids: [],
    web_connection_names: [],
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    sources: [],
    media_catalogue: [],
    i18n_dictionary: {},
    footer_config: null,
    export_config: {
      zip_export_enabled: true,
      cloudflare_pages_ready: true,
      github_pages_ready: true,
    },
    published_at: "2026-11-17T00:00:00Z",
  },
};

export const FALLBACK_COLLECTIONS: Record<
  string,
  Record<string, Record<string, unknown>[]>
> = {
  portfolio: {
    projects: [
      {
        id: "proj-serverless-web-engine",
        title: "AI Web & Portfolio Engine ($0/mo)",
        summary:
          "FastAPI + Firestore Vector Search + Gemini Decisions API + Astro & React islands.",
        tags: ["fastapi", "gcp", "astro", "firestore"],
        url: "https://github.com/example/gcp-agentic-web-builder",
      },
      {
        id: "proj-decisions-gateway",
        title: "Dual System-1 / System-2 Inference Gateway",
        summary:
          "Parallel calibrated scoring at 0 output tokens paired with Vector RAG synthesis.",
        tags: ["gemini", "clef", "python", "rag"],
        url: "https://github.com/example/dual-inference-gateway",
      },
      {
        id: "proj-signed-media-cdn",
        title: "Direct GCS V4 Signed URL Media Pipeline",
        summary:
          "Zero-backend-CPU direct browser uploads to Cloud Storage served via Cloudflare CDN.",
        tags: ["gcs", "cloudflare", "security"],
        url: "https://github.com/example/signed-url-pipeline",
      },
    ],
  },
  "repo-landing": {
    projects: [
      {
        id: "rel-v1-2",
        title: "v1.2.0 — Phase 2 ETag/SHA-256 Ingestion",
        summary:
          "GitHub API conditional sync, pure-Python PDF parser, and Astro multisite renderer.",
        tags: ["release", "github-api", "etag", "astro"],
        url: "https://github.com/example/gcp-agentic-web-builder/releases/tag/v1.2.0",
      },
    ],
  },
  "ai-news": {
    news: [
      {
        id: "news-decisions-api",
        title: "Gemini Decisions API (gemini-decision-1) Single-Pass Prefill",
        summary:
          "Evaluate up to 1,000 typed rubric questions with calibrated probabilities and 0 output tokens.",
        tags: ["gemini-decision-1", "system-1", "ai"],
        url: "https://ai.google.dev",
      },
      {
        id: "news-markdown-new",
        title: "Serverless Scraping via markdown.new + SHA-256 Chunk Hashing",
        summary:
          "Strip volatile ads and timestamps before recomputing only changed RAG vectors.",
        tags: ["rag", "sha256", "serverless"],
        url: "https://markdown.new",
      },
    ],
  },
};

export function resolveSiteMediaUrl(siteId: string, assetId: string): string {
  return `/api/sites/${encodeURIComponent(siteId)}/media/${encodeURIComponent(assetId)}`;
}

export function resolveMediaProxyUrl(
  siteId: string,
  assetOrId: MediaAssetRef | string,
): string {
  if (typeof assetOrId === "string") {
    const trimmed = assetOrId.trim();
    if (trimmed.startsWith("/api/sites/")) return trimmed;
    if (trimmed.startsWith("/api/v1/sites/")) {
      return `/api/sites/${trimmed.slice("/api/v1/sites/".length)}`;
    }
    if (
      trimmed.startsWith("https://") &&
      !trimmed.startsWith("https://storage.googleapis.com/")
    ) {
      return trimmed;
    }
    return resolveSiteMediaUrl(siteId, trimmed);
  }
  return resolveSiteMediaUrl(siteId, assetOrId.asset_id);
}

export class DataPlaneHttpError extends Error {
  readonly status: number;
  readonly code?: string;

  constructor(message: string, status: number, code?: string) {
    super(message);
    this.name = "DataPlaneHttpError";
    this.status = status;
    this.code = code;
  }
}

async function extractErrorDetails(
  resp: Response,
): Promise<{ message: string; code?: string }> {
  let rawText = "";
  try {
    rawText = await resp.text();
  } catch {
    rawText = "";
  }
  const lowered = rawText.toLowerCase();
  let message = "";
  let code: string | undefined;

  if (rawText.trim()) {
    try {
      const body = JSON.parse(rawText) as {
        detail?: string | { message?: string; error?: string };
        message?: string;
        error?: string;
      };
      if (typeof body.error === "string" && body.error.trim()) {
        code = body.error.trim();
      }
      if (typeof body.detail === "string" && body.detail.trim()) {
        message = body.detail.trim();
      } else if (
        body.detail &&
        typeof body.detail === "object" &&
        typeof body.detail.message === "string" &&
        body.detail.message.trim()
      ) {
        message = body.detail.message.trim();
        if (typeof body.detail.error === "string" && body.detail.error.trim()) {
          code = body.detail.error.trim();
        }
      } else if (typeof body.message === "string" && body.message.trim()) {
        message = body.message.trim();
      }
    } catch {
      // Non-JSON upstream error (e.g. Cloudflare HTML 504/502 page)
    }
  }

  if (
    resp.status === 504 ||
    code === "origin_timeout" ||
    code === "origin_gateway_timeout" ||
    lowered.includes("origin_gateway_timeout") ||
    lowered.includes("did not respond to cloudflare")
  ) {
    return {
      message:
        message || "Request timed out waiting for AI backend (HTTP 504). Please retry.",
      code: "origin_timeout",
    };
  }
  if (
    resp.status === 503 ||
    code === "provider_unavailable" ||
    lowered.includes("provider_unavailable")
  ) {
    return {
      message:
        message || "The AI provider is temporarily unavailable. Please try again shortly.",
      code: "provider_unavailable",
    };
  }
  return {
    message: message || `Data Plane HTTP ${resp.status}`,
    code,
  };
}

export function formatAIActionError(
  err: unknown,
  spec: Pick<SiteSpec, "i18n_dictionary"> | null,
  locale: LocaleCode,
): string {
  if (err instanceof DataPlaneHttpError) {
    if (err.code === "origin_timeout" || err.status === 504) {
      return t(spec, locale, "timeout_error");
    }
    if (err.code === "provider_unavailable" || err.status === 503) {
      return t(spec, locale, "provider_unavailable_error");
    }
    return err.message;
  }
  const msg = err instanceof Error ? err.message : String(err);
  const lowered = msg.toLowerCase();
  if (
    lowered.includes("504") ||
    lowered.includes("origin_timeout") ||
    lowered.includes("origin_gateway_timeout") ||
    lowered.includes("did not respond to cloudflare") ||
    lowered.includes("timed out")
  ) {
    return t(spec, locale, "timeout_error");
  }
  if (
    lowered.includes("503") ||
    lowered.includes("provider_unavailable") ||
    lowered.includes("temporarily unavailable")
  ) {
    return t(spec, locale, "provider_unavailable_error");
  }
  return msg;
}

export type AuthHeadersProvider = () => Promise<Record<string, string>>;

export interface VisitorAIActionStreamCallbacks {
  onStatus?: (phase: string, reset?: boolean) => void;
  onDelta?: (text: string) => void;
}

function parseSseFrame(rawFrame: string): {
  eventName: string;
  dataText: string;
  isCommentOnly: boolean;
} {
  let eventName = "message";
  const dataLines: string[] = [];
  let hasField = false;
  for (const line of rawFrame.split("\n")) {
    if (!line) continue;
    if (line.startsWith(":")) {
      continue;
    }
    hasField = true;
    if (line.startsWith("event:")) {
      eventName = line.slice(6).trim() || "message";
    } else if (line.startsWith("data:")) {
      dataLines.push(line.slice(5).trimStart());
    }
  }
  return {
    eventName,
    dataText: dataLines.join("\n"),
    isCommentOnly: !hasField,
  };
}

export class DataPlaneClient {
  private readonly baseUrl: string;
  private readonly allowFallback: boolean;
  private readonly fetchImpl: typeof fetch;
  private readonly authHeadersProvider?: AuthHeadersProvider;

  constructor(options?: {
    baseUrl?: string;
    allowFallback?: boolean;
    fetchImpl?: typeof fetch;
    authHeadersProvider?: AuthHeadersProvider;
  }) {
    this.baseUrl = (options?.baseUrl ?? "").replace(/\/+$/, "");
    this.allowFallback = options?.allowFallback ?? false;
    this.fetchImpl =
      options?.fetchImpl ?? ((input, init) => globalThis.fetch(input, init));
    this.authHeadersProvider = options?.authHeadersProvider;
  }

  private buildUrl(relativePath: string): string {
    const cleanRel = relativePath.startsWith("/")
      ? relativePath
      : `/${relativePath}`;
    if (!this.baseUrl) {
      return `/api${cleanRel}`;
    }
    if (this.baseUrl.endsWith("/api/v1") || this.baseUrl.endsWith("/api")) {
      return `${this.baseUrl}${cleanRel}`;
    }
    return `${this.baseUrl}/api/v1${cleanRel}`;
  }

  private async buildHeaders(
    extra?: Record<string, string>,
  ): Promise<Record<string, string>> {
    const base: Record<string, string> = {
      Accept: "application/json",
      ...extra,
    };
    if (this.authHeadersProvider) {
      const authHeaders = await this.authHeadersProvider();
      return { ...base, ...authHeaders };
    }
    return base;
  }

  async resolvePublicSite(query: {
    root?: boolean;
    subdomain?: string | null;
    siteId?: string | null;
  }): Promise<ResolveSiteResponse> {
    const params = new URLSearchParams();
    if (query.root) {
      params.set("root", "true");
    } else if (query.subdomain?.trim()) {
      params.set("subdomain", query.subdomain.trim().toLowerCase());
    } else if (query.siteId?.trim()) {
      params.set("site_id", query.siteId.trim().toLowerCase());
    } else {
      params.set("root", "true");
    }

    const unresolved = (reason: ResolveSiteResponse["reason"]): ResolveSiteResponse => ({
      found: false,
      maintenance_mode: true,
      is_root_portfolio: false,
      reason,
      site_id: query.siteId?.trim().toLowerCase() ?? null,
      subdomain: query.subdomain?.trim().toLowerCase() ?? null,
      site_title: null,
      site_spec: null,
    });

    const url = this.buildUrl(`/sites/resolve?${params.toString()}`);
    try {
      const headers = await this.buildHeaders();
      const resp = await this.fetchImpl(url, { headers });
      if (resp.ok) {
        return (await resp.json()) as ResolveSiteResponse;
      }
      if (!this.allowFallback) {
        return unresolved(resp.status === 404 ? "not_found" : "backend_unreachable");
      }
    } catch {
      if (!this.allowFallback) {
        return unresolved("backend_unreachable");
      }
    }

    const fallbackSpecs = Object.values(FALLBACK_SITE_SPECS);
    let match: SiteSpec | undefined;
    if (query.root) {
      match = fallbackSpecs.find((s) => s.is_root_portfolio);
    } else if (query.subdomain?.trim()) {
      const needle = query.subdomain.trim().toLowerCase();
      match = fallbackSpecs.find((s) => s.subdomain.toLowerCase() === needle);
    } else if (query.siteId?.trim()) {
      const needle = query.siteId.trim().toLowerCase();
      match = fallbackSpecs.find((s) => s.site_id.toLowerCase() === needle);
    }

    if (!match) {
      return {
        found: false,
        maintenance_mode: true,
        is_root_portfolio: false,
        reason: query.root ? "root_unassigned" : "not_found",
        site_id: query.siteId?.trim().toLowerCase() ?? null,
        subdomain: query.subdomain?.trim().toLowerCase() ?? null,
        site_title: null,
        site_spec: null,
      };
    }

    const title =
      match.i18n_dictionary[match.default_locale]?.site_title ?? match.subdomain;
    return {
      found: true,
      maintenance_mode: match.maintenance_mode,
      is_root_portfolio: match.is_root_portfolio,
      reason: match.maintenance_mode ? "maintenance" : "ok",
      site_id: match.site_id,
      subdomain: match.subdomain,
      site_title: title,
      site_spec: match.maintenance_mode ? null : match,
    };
  }

  async fetchSiteSpec(siteId: string): Promise<SiteSpec | null> {
    const url = this.buildUrl(`/sites/${encodeURIComponent(siteId)}/spec`);
    try {
      const headers = await this.buildHeaders();
      const resp = await this.fetchImpl(url, { headers });
      if (resp.ok) {
        return (await resp.json()) as SiteSpec;
      }
      if (!this.allowFallback) {
        return null;
      }
    } catch {
      if (!this.allowFallback) {
        return null;
      }
    }
    return this.allowFallback ? (FALLBACK_SITE_SPECS[siteId] ?? null) : null;
  }

  async fetchSiteCollection(
    siteId: string,
    collectionName: string,
    options?: {
      category?: string;
      tag?: string;
      limit?: number;
      throwOnError?: boolean;
    },
  ): Promise<CollectionQueryResponse> {
    const params = new URLSearchParams();
    if (options?.category) params.set("category", options.category);
    if (options?.tag) params.set("tag", options.tag);
    if (options?.limit) params.set("limit", String(options.limit));
    const qs = params.toString();
    const url = this.buildUrl(
      `/sites/${encodeURIComponent(siteId)}/collections/${encodeURIComponent(collectionName)}${qs ? `?${qs}` : ""}`,
    );

    const emptyCollection = (): CollectionQueryResponse => ({
      site_id: siteId,
      collection_name: collectionName,
      items: [],
      total: 0,
      tokens_consumed: 0,
    });

    try {
      const headers = await this.buildHeaders();
      const resp = await this.fetchImpl(url, { headers });
      if (resp.ok) {
        return (await resp.json()) as CollectionQueryResponse;
      }
      if (options?.throwOnError) {
        const details = await extractErrorDetails(resp);
        throw new DataPlaneHttpError(details.message, resp.status, details.code);
      }
      if (!this.allowFallback) {
        return emptyCollection();
      }
    } catch (err) {
      if (options?.throwOnError) {
        throw err instanceof Error ? err : new Error("Collection query failed.");
      }
      if (!this.allowFallback) {
        return emptyCollection();
      }
    }

    let items = [...(FALLBACK_COLLECTIONS[siteId]?.[collectionName] ?? [])];
    if (options?.category) {
      const catTarget = options.category.trim().toLowerCase();
      items = items.filter(
        (item) =>
          String(
            item.category ??
              (item.attributes &&
              typeof item.attributes === "object"
                ? (item.attributes as Record<string, unknown>).category
                : "") ??
              "",
          )
            .trim()
            .toLowerCase() === catTarget,
      );
    }
    if (options?.tag) {
      const target = options.tag.toLowerCase();
      items = items.filter((item) => {
        const tags = Array.isArray(item.tags) ? item.tags : [];
        return tags.some((tag) => String(tag).toLowerCase() === target);
      });
    }
    return {
      site_id: siteId,
      collection_name: collectionName,
      items: items.slice(0, options?.limit ?? 20),
      total: items.length,
      tokens_consumed: 0,
    };
  }

  async runVisitorAIAction(
    siteId: string,
    payload: VisitorAIActionRequest,
  ): Promise<VisitorAIActionResponse> {
    const url = this.buildUrl(`/sites/${encodeURIComponent(siteId)}/ai-action`);
    const headers = await this.buildHeaders({
      "Content-Type": "application/json",
    });
    const resp = await this.fetchImpl(url, {
      method: "POST",
      headers,
      body: JSON.stringify(payload),
    });
    if (resp.ok) {
      return (await resp.json()) as VisitorAIActionResponse;
    }
    const details = await extractErrorDetails(resp);
    throw new DataPlaneHttpError(details.message, resp.status, details.code);
  }

  async streamVisitorAIAction(
    siteId: string,
    payload: VisitorAIActionRequest,
    callbacks?: VisitorAIActionStreamCallbacks,
    signal?: AbortSignal,
  ): Promise<VisitorAIActionResponse> {
    const url = this.buildUrl(`/sites/${encodeURIComponent(siteId)}/ai-action`);
    const headers = await this.buildHeaders({
      Accept: "text/event-stream",
      "Content-Type": "application/json",
    });
    const resp = await this.fetchImpl(url, {
      method: "POST",
      headers,
      body: JSON.stringify(payload),
      signal,
    });
    if (!resp.ok) {
      const details = await extractErrorDetails(resp);
      throw new DataPlaneHttpError(details.message, resp.status, details.code);
    }
    const contentType = (resp.headers.get("content-type") ?? "").toLowerCase();
    if (contentType.includes("application/json") || !resp.body) {
      return (await resp.json()) as VisitorAIActionResponse;
    }

    const reader = resp.body.getReader();
    const decoder = new TextDecoder("utf-8");
    let buffer = "";
    let doneResult: VisitorAIActionResponse | null = null;

    const handleFrame = (rawFrame: string): void => {
      if (!rawFrame.trim()) return;
      const { eventName, dataText, isCommentOnly } = parseSseFrame(rawFrame);
      if (isCommentOnly || !dataText) return;
      if (eventName === "status") {
        try {
          const parsed = JSON.parse(dataText) as {
            phase?: unknown;
            reset?: unknown;
          };
          if (typeof parsed.phase === "string" && parsed.phase) {
            callbacks?.onStatus?.(parsed.phase, Boolean(parsed.reset));
          }
        } catch {
          // Ignore malformed status frame
        }
        return;
      }
      if (eventName === "delta") {
        try {
          const parsed = JSON.parse(dataText) as { text?: unknown };
          if (typeof parsed.text === "string" && parsed.text) {
            callbacks?.onDelta?.(parsed.text);
          }
        } catch {
          // Ignore malformed delta frame
        }
        return;
      }
      if (eventName === "done") {
        doneResult = JSON.parse(dataText) as VisitorAIActionResponse;
        return;
      }
      if (eventName === "error") {
        let errCode = "stream_error";
        let errMsg = "Streaming error";
        let statusCode = 500;
        try {
          const parsed = JSON.parse(dataText) as {
            error?: unknown;
            message?: unknown;
            status_code?: unknown;
          };
          if (typeof parsed.error === "string" && parsed.error.trim()) {
            errCode = parsed.error.trim();
          }
          if (typeof parsed.message === "string" && parsed.message.trim()) {
            errMsg = parsed.message.trim();
          }
          if (typeof parsed.status_code === "number" && Number.isFinite(parsed.status_code)) {
            statusCode = parsed.status_code;
          }
        } catch {
          errMsg = dataText;
        }
        throw new DataPlaneHttpError(errMsg, statusCode, errCode);
      }
    };

    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) {
          buffer += decoder.decode().replace(/\r\n/g, "\n");
          break;
        }
        buffer += decoder.decode(value, { stream: true }).replace(/\r\n/g, "\n");
        let sepIdx = buffer.indexOf("\n\n");
        while (sepIdx !== -1) {
          const rawFrame = buffer.slice(0, sepIdx);
          buffer = buffer.slice(sepIdx + 2);
          handleFrame(rawFrame);
          sepIdx = buffer.indexOf("\n\n");
        }
      }
      if (buffer.trim()) {
        handleFrame(buffer);
      }
    } finally {
      reader.releaseLock();
    }

    if (!doneResult) {
      throw new DataPlaneHttpError(
        "SSE stream closed before completion.",
        502,
        "incomplete_stream",
      );
    }
    return doneResult;
  }
}

const INTERNAL_AI_TELEMETRY_FIELDS = [
  "provider_used",
  "model_used",
  "cached",
  "latency_ms",
  "input_tokens",
  "output_tokens",
] as const;

export function sanitizePublicAIActionPayload<T>(payload: T): T {
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
    return payload;
  }
  const sanitized = { ...(payload as Record<string, unknown>) };
  for (const field of INTERNAL_AI_TELEMETRY_FIELDS) {
    delete sanitized[field];
  }
  return sanitized as T;
}

export async function sanitizePublicAIActionResponse(
  resp: Response,
): Promise<Response> {
  const contentType = resp.headers.get("content-type") ?? "";
  if (!resp.ok || !contentType.toLowerCase().includes("application/json")) {
    return resp;
  }
  const rawText = await resp.text();
  try {
    const parsed = JSON.parse(rawText) as unknown;
    const sanitized = sanitizePublicAIActionPayload(parsed);
    const headers = new Headers(resp.headers);
    headers.delete("content-length");
    headers.set("Content-Type", "application/json; charset=utf-8");
    return new Response(JSON.stringify(sanitized), {
      status: resp.status,
      statusText: resp.statusText,
      headers,
    });
  } catch {
    return new Response(rawText, {
      status: resp.status,
      statusText: resp.statusText,
      headers: resp.headers,
    });
  }
}

export function sanitizePublicAIActionSseStream(resp: Response): Response {
  const contentType = (resp.headers.get("content-type") ?? "").toLowerCase();
  if (!resp.ok || !resp.body || !contentType.includes("text/event-stream")) {
    return resp;
  }

  const encoder = new TextEncoder();
  const decoder = new TextDecoder("utf-8");
  let buffer = "";

  const processFrame = (rawFrame: string): string => {
    if (!rawFrame) return "";
    const { eventName, dataText, isCommentOnly } = parseSseFrame(rawFrame);
    if (!isCommentOnly && eventName === "done" && dataText) {
      try {
        const parsed = JSON.parse(dataText) as unknown;
        const sanitized = sanitizePublicAIActionPayload(parsed);
        return `event: done\ndata: ${JSON.stringify(sanitized)}\n\n`;
      } catch {
        return `${rawFrame}\n\n`;
      }
    }
    return `${rawFrame}\n\n`;
  };

  const transform = new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      buffer += decoder.decode(chunk, { stream: true }).replace(/\r\n/g, "\n");
      let sepIdx = buffer.indexOf("\n\n");
      while (sepIdx !== -1) {
        const rawFrame = buffer.slice(0, sepIdx);
        buffer = buffer.slice(sepIdx + 2);
        const out = processFrame(rawFrame);
        if (out) controller.enqueue(encoder.encode(out));
        sepIdx = buffer.indexOf("\n\n");
      }
    },
    flush(controller) {
      buffer += decoder.decode().replace(/\r\n/g, "\n");
      if (buffer.trim()) {
        const out = processFrame(buffer.replace(/\n+$/, ""));
        if (out) controller.enqueue(encoder.encode(out));
      }
    },
  });

  const headers = new Headers(resp.headers);
  headers.delete("content-length");
  headers.delete("content-encoding");
  headers.set("Content-Type", "text/event-stream; charset=utf-8");
  headers.set("Cache-Control", "no-cache, no-store");
  headers.set("X-Accel-Buffering", "no");

  return new Response(resp.body.pipeThrough(transform), {
    status: resp.status,
    statusText: resp.statusText,
    headers,
  });
}

export function sendVisitorEvent(
  siteId: string,
  payload: VisitorEventRequest,
): void {
  if (typeof window === "undefined" || !siteId.trim()) return;
  const endpoint = `/api/sites/${encodeURIComponent(siteId)}/events`;
  const body = JSON.stringify(payload);
  try {
    if (typeof navigator !== "undefined" && typeof navigator.sendBeacon === "function") {
      const blob = new Blob([body], { type: "application/json" });
      if (navigator.sendBeacon(endpoint, blob)) {
        return;
      }
    }
    void globalThis.fetch(endpoint, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body,
      keepalive: true,
    });
  } catch {
    // Non-blocking telemetry beacon
  }
}
