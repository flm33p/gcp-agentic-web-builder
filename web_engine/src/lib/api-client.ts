import type {
  CollectionQueryResponse,
  MediaAssetRef,
  ResolveSiteResponse,
  SiteSpec,
  VisitorAIActionRequest,
  VisitorAIActionResponse,
} from "../types/openapi.ts";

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
    design_tokens: {
      theme: "bento",
      style_id: "bento",
      style_name: "Bento Studio",
      primary_color: "#2563EB",
      accent_color: "#10B981",
      background_color: "#0B0F19",
      surface_color: "#111827",
      text_color: "#F8FAFC",
      muted_text_color: "#94A3B8",
      active_bg_color: "#2563EB",
      active_text_color: "#FFFFFF",
      font_heading: "Space Grotesk",
      font_body: "Inter",
      border_radius_px: 16,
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
          es: "Arquitectura serverless en GCP, búsqueda vectorial y aplicaciones web modernas.",
          en: "Serverless GCP architecture, vector retrieval, and modern web engineering.",
        },
        sections: [
          {
            section_id: "sec-projects",
            order: 0,
            title_i18n: {
              es: "Proyectos Destacados",
              en: "Featured Projects",
            },
            layout_variant: "bento-grid",
            html_template_es:
              '<section id="sec-projects" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><header class="max-w-3xl"><h2 class="text-2xl font-bold tracking-tight">Proyectos Destacados</h2><p class="mt-2 text-sm" style="color:var(--refero-muted)">Explora los proyectos publicados por categoría o palabra clave.</p></header><div class="mt-6" data-awb-slot="catalog"></div></section>',
            html_template_en:
              '<section id="sec-projects" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><header class="max-w-3xl"><h2 class="text-2xl font-bold tracking-tight">Featured Projects</h2><p class="mt-2 text-sm" style="color:var(--refero-muted)">Browse published projects by category or keyword.</p></header><div class="mt-6" data-awb-slot="catalog"></div></section>',
            slot_ids: ["catalog"],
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
              es: "Adaptador de CV en LaTeX y PDF",
              en: "Tailored CV Generator in LaTeX & PDF",
            },
            layout_variant: "interactive-island",
            html_template_es:
              '<section id="sec-cv-rag" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><header class="max-w-3xl"><h2 class="text-2xl font-bold tracking-tight">Adaptador de CV en LaTeX y PDF</h2><p class="mt-2 text-sm" style="color:var(--refero-muted)">Pega una oferta laboral para generar un documento LaTeX editable y compilarlo a PDF en tu navegador.</p></header><div class="mt-6" data-awb-slot="rag"></div></section>',
            html_template_en:
              '<section id="sec-cv-rag" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><header class="max-w-3xl"><h2 class="text-2xl font-bold tracking-tight">Tailored CV Generator in LaTeX & PDF</h2><p class="mt-2 text-sm" style="color:var(--refero-muted)">Paste a job description to generate an editable LaTeX document and compile it to PDF in your browser.</p></header><div class="mt-6" data-awb-slot="rag"></div></section>',
            slot_ids: ["rag"],
            components: [
              {
                component_id: "comp-cv-rag",
                widget_id: "rag-assistant",
                component_kind: "RagSynthesisBox",
                engine_type: "GENERATIVE_RAG",
                binding_id: "portfolio-binding-rag",
                collection_name: null,
                rag_mode: "latex_document",
                latex_pdf_mode: true,
                props: {
                  title_es: "Generar CV adaptado en LaTeX",
                  title_en: "Generate tailored LaTeX CV",
                  placeholder_es: "Pega la descripción de la oferta laboral...",
                  placeholder_en: "Paste the job description...",
                  submit_label_es: "Generar documento LaTeX",
                  submit_label_en: "Generate LaTeX document",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    sources: [],
    collections: [
      {
        collection_name: "projects",
        firestore_path_template: "sites/portfolio/collections/projects",
        purpose: "Filterable portfolio project cards",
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
          "Adapt the candidate's verified experience from context to match the recruiter's job offer cleanly.",
        decision_questions: [],
        rag_mode: "latex_document",
        latex_pdf_mode: true,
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
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    i18n_dictionary: {
      es: { site_title: "Portfolio Cloud & AI Architect" },
      en: { site_title: "Cloud & AI Architect Portfolio" },
    },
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
    design_tokens: {
      theme: "terminal",
      style_id: "terminal",
      style_name: "Terminal Phosphor",
      primary_color: "#22C55E",
      accent_color: "#10B981",
      background_color: "#09090B",
      surface_color: "#18181B",
      text_color: "#F4F4F5",
      muted_text_color: "#A1A1AA",
      active_bg_color: "#22C55E",
      active_text_color: "#09090B",
      font_heading: "JetBrains Mono",
      font_body: "JetBrains Mono",
      border_radius_px: 4,
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Landing Open Source · GitHub",
          en: "Open Source Landing · GitHub",
        },
        meta_description_i18n: {
          es: "Documentación técnica sincronizada y galería multimedia del proyecto.",
          en: "Synchronized technical documentation and project media showcase.",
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
            html_template_es:
              '<section id="sec-modules" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Releases y Módulos del Repositorio</h2><div class="mt-6" data-awb-slot="catalog"></div></section>',
            html_template_en:
              '<section id="sec-modules" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Repository Releases & Modules</h2><div class="mt-6" data-awb-slot="catalog"></div></section>',
            slot_ids: ["catalog"],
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
              es: "Demo Interactiva",
              en: "Interactive Demo",
            },
            layout_variant: "full-width",
            html_template_es:
              '<section id="sec-sandbox" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Demo Interactiva</h2><div class="mt-6" data-awb-slot="sandbox"></div></section>',
            html_template_en:
              '<section id="sec-sandbox" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Interactive Demo</h2><div class="mt-6" data-awb-slot="sandbox"></div></section>',
            slot_ids: ["sandbox"],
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
                    '<div class="refero-card" style="padding:1rem;"><strong>$ uv run fastapi dev</strong><p style="margin:.5rem 0 0;">Serverless API + Vector Search + Direct Media Delivery active.</p></div>',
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
            html_template_es:
              '<section id="sec-repo-rag" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Buscador Técnico sobre README y Releases</h2><div class="mt-6" data-awb-slot="rag"></div></section>',
            html_template_en:
              '<section id="sec-repo-rag" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Technical Q&A over README & Releases</h2><div class="mt-6" data-awb-slot="rag"></div></section>',
            slot_ids: ["rag"],
            components: [
              {
                component_id: "comp-repo-rag",
                widget_id: "rag-assistant",
                component_kind: "RagSynthesisBox",
                engine_type: "GENERATIVE_RAG",
                binding_id: "repo-binding-rag",
                collection_name: null,
                rag_mode: "markdown_assistant",
                latex_pdf_mode: false,
                props: {
                  title_es: "Pregunta sobre el código fuente",
                  title_en: "Ask the repository documentation",
                  placeholder_es: "Consulta sobre arquitectura, comandos o releases...",
                  placeholder_en: "Ask about architecture, CLI commands, or releases...",
                  submit_label_es: "Consultar documentación",
                  submit_label_en: "Query documentation",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    sources: [],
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
        rag_mode: "markdown_assistant",
        latex_pdf_mode: false,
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
        cdn_url: "/api/sites/repo-landing/media/asset-demo-img",
        mime_type: "image/webp",
        size_bytes: 184320,
        alt_text_es: "Vista previa de la arquitectura serverless",
        alt_text_en: "Serverless architecture preview",
      },
    ],
    creation_connection_id: null,
    creation_connection_name: null,
    web_connection_id: null,
    web_connection_name: null,
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    i18n_dictionary: {},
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
    design_tokens: {
      theme: "brutalist",
      style_id: "brutalist",
      style_name: "Brutalist Poster",
      primary_color: "#B91C1C",
      accent_color: "#CA8A04",
      background_color: "#FFFBEB",
      surface_color: "#FEF3C7",
      text_color: "#18181B",
      muted_text_color: "#3F3F46",
      active_bg_color: "#18181B",
      active_text_color: "#FEF08A",
      font_heading: "Space Grotesk",
      font_body: "Inter",
      border_radius_px: 0,
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Comparador de Portátiles",
          en: "Laptop Comparator",
        },
        meta_description_i18n: {
          es: "Evalúa y compara especificaciones técnicas de portátiles frente a una rúbrica objetiva.",
          en: "Evaluate and compare laptop hardware specs against an objective rubric.",
        },
        sections: [
          {
            section_id: "sec-decision",
            order: 0,
            title_i18n: {
              es: "Evaluador y Comparador de Equipos",
              en: "Hardware Evaluator & Comparator",
            },
            layout_variant: "split-panel",
            html_template_es:
              '<section id="sec-decision" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><header class="max-w-3xl"><h2 class="text-2xl font-bold">Evaluador y Comparador de Equipos</h2><p class="mt-2 text-sm" style="color:var(--refero-muted)">Introduce las características de uno o dos portátiles para obtener un veredicto por criterio.</p></header><div class="mt-6" data-awb-slot="decision"></div></section>',
            html_template_en:
              '<section id="sec-decision" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><header class="max-w-3xl"><h2 class="text-2xl font-bold">Hardware Evaluator & Comparator</h2><p class="mt-2 text-sm" style="color:var(--refero-muted)">Enter hardware details for one or two laptops to receive a structured criterion breakdown.</p></header><div class="mt-6" data-awb-slot="decision"></div></section>',
            slot_ids: ["decision"],
            components: [
              {
                component_id: "comp-semaphore",
                widget_id: "system1-evaluator",
                component_kind: "SemaphoreEvaluator",
                engine_type: "DECISION_MODEL",
                binding_id: "laptop-binding-decision",
                collection_name: null,
                evaluator_input_schema: {
                  fields: [
                    {
                      field_id: "model_specs",
                      field_type: "textarea",
                      label_es: "Ficha técnica del portátil",
                      label_en: "Laptop hardware specifications",
                      placeholder_es: "Ej. GPU RTX 4070 8GB, 32GB RAM DDR5, Ryzen 9, 1TB NVMe",
                      placeholder_en: "e.g. RTX 4070 8GB GPU, 32GB DDR5 RAM, Ryzen 9, 1TB NVMe",
                      required: true,
                      options: [],
                    },
                    {
                      field_id: "ram_gb",
                      field_type: "number",
                      label_es: "Memoria RAM",
                      label_en: "System RAM",
                      placeholder_es: "32",
                      placeholder_en: "32",
                      required: false,
                      options: [],
                      min_value: 4,
                      max_value: 256,
                      unit: "GB",
                    },
                  ],
                  supports_comparison: true,
                  comparison_label_a_es: "Portátil A",
                  comparison_label_a_en: "Laptop A",
                  comparison_label_b_es: "Portátil B",
                  comparison_label_b_en: "Laptop B",
                  example_input_es: "Workstation: NVIDIA RTX 4070 8GB, 32GB DDR5, Ryzen 9, 1TB NVMe, pantalla OLED",
                  example_input_en: "Workstation: NVIDIA RTX 4070 8GB, 32GB DDR5, Ryzen 9, 1TB NVMe, OLED display",
                  submit_label_es: "Evaluar configuración",
                  submit_label_en: "Evaluate configuration",
                },
                props: {
                  title_es: "Analizar Especificaciones de Portátil",
                  title_en: "Evaluate Laptop Hardware Specs",
                },
                sandbox_iframe: null,
              },
            ],
          },
        ],
      },
    ],
    sources: [],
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
            title_es: "Preparado para IA / ML local",
            title_en: "Local AI / ML Readiness",
            type: "noul",
            instructions: "Is this laptop suitable for local AI/ML inference?",
            noul_true_description: "Dedicated NVIDIA RTX GPU and >=16GB RAM",
            noul_false_description: "Integrated GPU or <=8GB RAM",
          },
          {
            question_id: "overall_tier",
            title_es: "Nivel global de rendimiento",
            title_en: "Overall Hardware Tier",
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
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    media_catalogue: [],
    i18n_dictionary: {},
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
    design_tokens: {
      theme: "minimal",
      style_id: "minimal",
      style_name: "Minimal Editorial",
      primary_color: "#18181B",
      accent_color: "#2563EB",
      background_color: "#FFFFFF",
      surface_color: "#F4F4F5",
      text_color: "#18181B",
      muted_text_color: "#52525B",
      active_bg_color: "#18181B",
      active_text_color: "#FFFFFF",
      font_heading: "Plus Jakarta Sans",
      font_body: "Inter",
      border_radius_px: 8,
    },
    available_styles: [],
    pages: [
      {
        page_id: "page-home",
        slug: "/",
        title_i18n: {
          es: "Radar de Novedades IA",
          en: "AI News Radar",
        },
        meta_description_i18n: {
          es: "Novedades curadas y actualizadas automáticamente desde fuentes seleccionadas.",
          en: "Curated updates synchronized automatically from selected sources.",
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
            html_template_es:
              '<section id="sec-news" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Últimas Novedades Indexadas</h2><div class="mt-6" data-awb-slot="catalog"></div></section>',
            html_template_en:
              '<section id="sec-news" class="py-8 px-6 rounded-[var(--refero-radius)] border" style="background:var(--refero-surface);color:var(--refero-text);border-color:var(--refero-border)"><h2 class="text-2xl font-bold">Latest Indexed Updates</h2><div class="mt-6" data-awb-slot="catalog"></div></section>',
            slot_ids: ["catalog"],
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
    sources: [],
    collections: [
      {
        collection_name: "news",
        firestore_path_template: "sites/ai-news/collections/news",
        purpose: "Daily AI digest populated from synced sources",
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
    decision_connection_id: null,
    decision_connection_name: null,
    guardrail_connection_id: null,
    guardrail_connection_name: null,
    visitor_rate_limit_per_min: 30,
    media_catalogue: [],
    i18n_dictionary: {},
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
        title: "AI Web & Portfolio Engine",
        summary:
          "FastAPI + Firestore Vector Search + Decision API + Astro & React islands.",
        tags: ["fastapi", "gcp", "astro", "firestore"],
        url: "https://github.com/example/gcp-agentic-web-builder",
      },
      {
        id: "proj-decisions-gateway",
        title: "Dual Inference Gateway",
        summary:
          "Parallel calibrated scoring paired with Vector RAG synthesis.",
        tags: ["gemini", "clef", "python", "rag"],
        url: "https://github.com/example/dual-inference-gateway",
      },
      {
        id: "proj-signed-media-cdn",
        title: "Direct GCS V4 Signed URL Media Pipeline",
        summary:
          "Direct browser uploads to Cloud Storage served via renewable proxy delivery.",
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
        title: "Decision Inference Single-Pass Prefill",
        summary:
          "Evaluate structured rubric questions with calibrated probabilities.",
        tags: ["decision-api", "system-1", "ai"],
        url: "https://ai.google.dev",
      },
      {
        id: "news-markdown-new",
        title: "Serverless Content Sync via SHA-256 Chunk Hashing",
        summary:
          "Strip volatile noise before recomputing only changed vector chunks.",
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

  const cdn = (assetOrId.cdn_url ?? "").trim();
  if (cdn.startsWith("/api/sites/")) {
    return cdn;
  }
  if (cdn.startsWith("/api/v1/sites/")) {
    return `/api/sites/${cdn.slice("/api/v1/sites/".length)}`;
  }
  if (
    cdn.startsWith("https://") &&
    !cdn.startsWith("https://storage.googleapis.com/")
  ) {
    return cdn;
  }
  return resolveSiteMediaUrl(siteId, assetOrId.asset_id);
}

export function resolveMediaCdnUrl(
  asset: MediaAssetRef,
  cdnBaseOrSiteId?: string,
): string {
  const cdn = (asset.cdn_url ?? "").trim();
  if (cdn.startsWith("/api/sites/")) {
    return cdn;
  }
  if (cdn.startsWith("/api/v1/sites/")) {
    return `/api/sites/${cdn.slice("/api/v1/sites/".length)}`;
  }
  if (
    cdn.startsWith("https://") &&
    !cdn.startsWith("https://storage.googleapis.com/")
  ) {
    return cdn;
  }
  if (cdnBaseOrSiteId && !cdnBaseOrSiteId.startsWith("http")) {
    return resolveSiteMediaUrl(cdnBaseOrSiteId, asset.asset_id);
  }
  if (cdn.startsWith("http")) {
    return cdn;
  }
  const base = (cdnBaseOrSiteId ?? "https://storage.googleapis.com").replace(/\/+$/, "");
  return `${base}/${asset.gcs_object_path.replace(/^\/+/, "")}`;
}

async function extractErrorMessage(resp: Response): Promise<string> {
  if (resp.status === 429) {
    return "Rate limit reached. Please wait a few seconds before trying again.";
  }
  if (resp.status === 503) {
    return "Service is temporarily paused or warming up.";
  }
  try {
    const rawText = await resp.text();
    if (!rawText.trim()) {
      return `Request failed with HTTP ${resp.status}.`;
    }
    try {
      const parsed = JSON.parse(rawText) as {
        detail?: unknown;
        message?: unknown;
        error?: unknown;
      };
      if (typeof parsed.detail === "string" && parsed.detail.trim()) {
        return parsed.detail.trim();
      }
      if (typeof parsed.message === "string" && parsed.message.trim()) {
        return parsed.message.trim();
      }
      if (typeof parsed.error === "string" && parsed.error.trim()) {
        return parsed.error.trim();
      }
    } catch {
      return rawText.slice(0, 300);
    }
    return rawText.slice(0, 300);
  } catch {
    return `Request failed with HTTP ${resp.status}.`;
  }
}

export class DataPlaneClient {
  private readonly baseUrl: string;
  private readonly allowFallback: boolean;
  private readonly fetchImpl: typeof fetch;
  private readonly authHeadersProvider?: () => Promise<Record<string, string>>;

  constructor(options?: {
    baseUrl?: string;
    allowFallback?: boolean;
    fetchImpl?: typeof fetch;
    authHeadersProvider?: () => Promise<Record<string, string>>;
  }) {
    const defaultBase =
      typeof window !== "undefined" ? "" : "http://localhost:8080";
    const rawBase =
      options?.baseUrl === undefined ? defaultBase : options.baseUrl;
    this.baseUrl = rawBase.trim().replace(/\/+$/, "");
    this.allowFallback = options?.allowFallback ?? !isProductionRuntime();
    this.fetchImpl = options?.fetchImpl ?? fetch;
    this.authHeadersProvider = options?.authHeadersProvider;
  }

  private buildUrl(dataPlanePath: string): string {
    const cleanPath = dataPlanePath.startsWith("/")
      ? dataPlanePath
      : `/${dataPlanePath}`;
    if (!this.baseUrl) {
      return `/api${cleanPath}`;
    }
    return `${this.baseUrl}/api/v1${cleanPath}`;
  }

  private async buildHeaders(
    extra?: Record<string, string>,
  ): Promise<Record<string, string>> {
    const authHeaders = this.authHeadersProvider
      ? await this.authHeadersProvider()
      : {};
    return {
      Accept: "application/json",
      ...authHeaders,
      ...(extra ?? {}),
    };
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

    const url = this.buildUrl(`/sites/resolve?${params.toString()}`);
    try {
      const headers = await this.buildHeaders();
      const resp = await this.fetchImpl(url, { headers });
      if (resp.ok) {
        return (await resp.json()) as ResolveSiteResponse;
      }
      if (!this.allowFallback) {
        return {
          found: false,
          maintenance_mode: true,
          is_root_portfolio: false,
          reason: resp.status === 404 ? "not_found" : "backend_unreachable",
          site_id: query.siteId?.trim().toLowerCase() ?? null,
          subdomain: query.subdomain?.trim().toLowerCase() ?? null,
          site_title: null,
          site_spec: null,
        };
      }
    } catch {
      if (!this.allowFallback) {
        return {
          found: false,
          maintenance_mode: true,
          is_root_portfolio: false,
          reason: "backend_unreachable",
          site_id: query.siteId?.trim().toLowerCase() ?? null,
          subdomain: query.subdomain?.trim().toLowerCase() ?? null,
          site_title: null,
          site_spec: null,
        };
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
    options?: { tag?: string; limit?: number; throwOnError?: boolean },
  ): Promise<CollectionQueryResponse> {
    const params = new URLSearchParams();
    if (options?.tag) params.set("tag", options.tag);
    if (options?.limit) params.set("limit", String(options.limit));
    const qs = params.toString();
    const url = this.buildUrl(
      `/sites/${encodeURIComponent(siteId)}/collections/${encodeURIComponent(collectionName)}${qs ? `?${qs}` : ""}`,
    );

    try {
      const headers = await this.buildHeaders();
      const resp = await this.fetchImpl(url, { headers });
      if (resp.ok) {
        return (await resp.json()) as CollectionQueryResponse;
      }
      if (options?.throwOnError) {
        const message = await extractErrorMessage(resp);
        throw new Error(message);
      }
      if (!this.allowFallback) {
        return {
          site_id: siteId,
          collection_name: collectionName,
          items: [],
          total: 0,
          tokens_consumed: 0,
        };
      }
    } catch (err) {
      if (options?.throwOnError) {
        throw err instanceof Error ? err : new Error("Collection query failed.");
      }
      if (!this.allowFallback) {
        return {
          site_id: siteId,
          collection_name: collectionName,
          items: [],
          total: 0,
          tokens_consumed: 0,
        };
      }
    }

    let items = [...(FALLBACK_COLLECTIONS[siteId]?.[collectionName] ?? [])];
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
    const errMsg = await extractErrorMessage(resp);
    throw new Error(errMsg);
  }
}
