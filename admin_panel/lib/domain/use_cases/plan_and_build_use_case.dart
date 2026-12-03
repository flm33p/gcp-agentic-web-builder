import '../../data/models/openapi_models.dart';

const String _laptopRubricMarkdown = '''# Rúbrica de evaluación de portátiles

Evalúa cada portátil según su perfil de uso y sus componentes (**Low / Mid / High**), contrástalo con los precios de referencia de ofertas en España y emite un veredicto directo: **Chollo**, **Buena compra**, **Precio justo** o **Descartar**.

## 1. Componentes
- **Procesador:** Low (N-series, i3, Ryzen 3) | Mid (Ryzen 5, Core 5 / Ultra 5) | High (Ryzen 7/9, Core Ultra 7/9, Apple M3/M4+).
- **GPU:** Integrada (UHD -> Low, Radeon 660M/Intel Graphics -> Mid, Radeon 780M/880M/Arc -> High) o Dedicada (RTX 2050/3050/4050 -> Low, RTX 5050/4060/5060 -> Mid, RTX 5070+ -> High).
- **RAM y Almacenamiento:** Low (8 GB / 256 GB) | Mid (16 GB / 512 GB) | High (32 GB o ampliable / 1 TB+).
- **Pantalla:** Low (TN / <1080p / sin especificar) | Mid (IPS FHD/WUXGA 60Hz) | High (OLED o 2K/WQXGA 100% sRGB >=120Hz).
- **Batería / Autonomía:** Low (<45 Wh o CPU tragona) | Mid (50-65 Wh equilibrada) | High (>65 Wh + CPU eficiente).
- **Extras:** Low (plástico básico, sin retroiluminado) | Mid (retroiluminado, biometría, carga USB-C) | High (chasis metálico, USB4/Thunderbolt, Wi-Fi 6E/7).

## 2. Referencia España
- Ofimática: 500-600 € | Eficiencia/Arc/780M: 540-660 € | Gaming entrada/media: 700-950 € | Gaming media-alta: 1.150-1.250 €.

## 3. Alertas y costes ocultos
- Sin cargador (+~30 €) | Sin SO / FreeDOS | 8 GB de RAM soldados | Pantalla TN o sin especificar (>450-500 €).''';

const String _flagshipDesignMd = '''# AI Systems & Product Studio Design System
- --awb-primary: #111111
- --awb-accent: #2563EB
- --awb-bg: #FFFFFF
- --awb-surface: #F5F5F5
- --awb-text: #111111
- --awb-muted: #52525B
- --awb-border: rgba(17, 17, 17, 0.10)
- --awb-radius: 20px
- --awb-font-heading: Plus Jakarta Sans
- --awb-font-body: Inter''';

/// Pre-configured blueprint seed matching one of the 5 showcase websites.
class PrdSiteTemplate {
  const PrdSiteTemplate({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.request,
  });

  final String id;
  final String label;
  final String subtitle;
  final PlanSiteRequest request;
}

/// Domain logic for PRD project templates and interactive /plan blueprint edits.
class PlanAndBuildUseCase {
  const PlanAndBuildUseCase();

  /// Empty default template ("0. Vacío") plus the 4 PRD showcase websites.
  static const List<PrdSiteTemplate> prdTemplates = <PrdSiteTemplate>[
    PrdSiteTemplate(
      id: 'empty',
      label: '0. Vacío',
      subtitle:
          'Proyecto en blanco: define tu objetivo, arrastra fuentes o multimedia y la IA recomendará el plan.',
      request: PlanSiteRequest(
        siteId: '',
        subdomain: null,
        siteTitle: '',
        goalPrompt: '',
        preferredTheme: StyleTheme.bento,
        deploymentTarget: DeploymentTarget.gcpPrimary,
        plannerModelTier: ModelTier.low,
        sources: <ContextSource>[],
        requestedSections: <PlannedSectionType>[],
      ),
    ),
    PrdSiteTemplate(
      id: 'portfolio',
      label: '1. Portfolio Profesional + CV RAG',
      subtitle:
          'Load Balancer GCP + Cloudflare · Colección projects (0 tokens) + Gemini RAG CV PDF.',
      request: PlanSiteRequest(
        siteId: 'portfolio',
        subdomain: 'portfolio',
        siteTitle: 'Portfolio Cloud & AI Architect',
        goalPrompt:
            'Portfolio técnico \$0/mes con balanceador entre GCP y Cloudflare, colección projects filtrable en Firestore (0 tokens) y generador de CV en PDF adaptado mediante búsqueda vectorial RAG.',
        preferredTheme: StyleTheme.bento,
        deploymentTarget: DeploymentTarget.hybridLoadBalanced,
        plannerModelTier: ModelTier.low,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'gh-portfolio',
            sourceType: SourceType.githubRepo,
            uriOrRef: 'https://github.com/flm33p/gcp-agentic-web-builder',
            title: 'Repositorio Principal',
          ),
          ContextSource(
            sourceId: 'cv-linkedin',
            sourceType: SourceType.pdfDocument,
            uriOrRef: 'gs://local-media-bucket/sites/portfolio/cv-linkedin.pdf',
            title: 'CV / Exportación LinkedIn PDF',
          ),
        ],
      ),
    ),
    PrdSiteTemplate(
      id: 'repo-landing',
      label: '2. Landing Page de Repo GitHub',
      subtitle:
          'Ingesta README/releases GitHub + galería de vídeos e imágenes en Cloud Storage CDN.',
      request: PlanSiteRequest(
        siteId: 'repo-landing',
        subdomain: null,
        siteTitle: 'Landing Open Source · GitHub + CDN',
        goalPrompt:
            'Landing page técnica para repositorio Open Source con sincronización de releases, galería multimedia de vídeos e imágenes desde GCS CDN y asistente RAG de documentación.',
        preferredTheme: StyleTheme.terminal,
        deploymentTarget: DeploymentTarget.gcpPrimary,
        plannerModelTier: ModelTier.low,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'gh-repo-main',
            sourceType: SourceType.githubRepo,
            uriOrRef: 'https://github.com/flm33p/gcp-agentic-web-builder',
            title: 'GitHub Repository',
          ),
        ],
      ),
    ),
    PrdSiteTemplate(
      id: 'laptop-comparator',
      label: '3. Comparador de Portátiles (Decisión)',
      subtitle:
          'Semáforo calibrado Fuerte/Medio/Flojo con gemini-decision-1 / Clef / Jev a 0 output tokens.',
      request: PlanSiteRequest(
        siteId: 'laptop-comparator',
        subdomain: null,
        siteTitle: 'Comparador IA de Portátiles · Semáforo Decisión',
        goalPrompt:
            'Comparador de hardware para portátiles usando modelos de decisión (gemini-decision-1 / Clef / Jev) con evaluación paralela y semáforo calibrado.',
        preferredTheme: StyleTheme.minimal,
        deploymentTarget: DeploymentTarget.gcpPrimary,
        plannerModelTier: ModelTier.low,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'laptop-rubric',
            sourceType: SourceType.rawText,
            uriOrRef: 'inline://laptop-evaluation-rubric',
            title: 'Rúbrica Técnica España: Componentes, Precios y Alertas',
            metadata: <String, String>{
              'content': _laptopRubricMarkdown,
            },
          ),
        ],
      ),
    ),
    PrdSiteTemplate(
      id: 'ai-news',
      label: '4. Portal de Novedades IA (SHA-256)',
      subtitle:
          'Extractor markdown.new diario + detector delta ETag/SHA-256 en colección news.',
      request: PlanSiteRequest(
        siteId: 'ai-news',
        subdomain: null,
        siteTitle: 'Radar de Novedades IA · SHA-256',
        goalPrompt:
            'Portal automatizado de novedades IA (news) usando markdown.new con detección de cambios ETag + SHA-256 sin recalcular embeddings sin cambios.',
        preferredTheme: StyleTheme.brutalist,
        deploymentTarget: DeploymentTarget.gcpPrimary,
        plannerModelTier: ModelTier.low,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'ai-feed-gemini',
            sourceType: SourceType.markdownUrl,
            uriOrRef: 'https://ai.google.dev/gemini-api/docs/changelog',
            title: 'Gemini API Changelog',
          ),
          ContextSource(
            sourceId: 'ai-feed-cf',
            sourceType: SourceType.markdownUrl,
            uriOrRef: 'https://blog.cloudflare.com/tag/ai/',
            title: 'Cloudflare AI Blog',
          ),
        ],
      ),
    ),
    PrdSiteTemplate(
      id: 'ai-flagship-studio',
      label: '5. AI Systems & Product Studio (Full-Power)',
      subtitle:
          'Todas las capacidades al máximo: estética editorial tipo modern editorial, Catálogo, Evaluador A/B + Web, 2 RAGs (Chat + PDF LaTeX), SyncSources y Sandbox.',
      request: PlanSiteRequest(
        siteId: 'ai-flagship-studio',
        subdomain: 'studio-showcase',
        siteTitle: 'AI Systems & Product Studio',
        goalPrompt:
            'Web flagship bilingüe de estética editorial ultra-limpia inspirada en modern editorial: navbar sticky, Hero tipográfico con botones pill y vitrina .awb-showcase-stage, Bento asimétrico 1+2 (.awb-bento-1-2) con diagrama SVG de arquitectura, bloque sandbox_iframe interactivo (frameless: true, height_px: 340) simulando coste \$0/mes y latencia System 1 vs System 2, cuadrícula de prompts copiables (.awb-prompt-grid con data-awb-copy), acordeón FAQ (<details>) y footer oscuro. Integra las 5 secciones especiales (Catálogo de Blueprints, Evaluador A/B con enlaces web, Copiloto RAG con búsqueda, Generador RFC LaTeX→PDF WASM y Radar SyncSources).',
        preferredTheme: StyleTheme.showcase,
        styleId: 'showcase',
        showThemeSelector: true,
        deploymentTarget: DeploymentTarget.hybridLoadBalanced,
        plannerModelTier: ModelTier.high,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'flagship-repo',
            sourceType: SourceType.githubRepo,
            uriOrRef: 'https://github.com/flm33p/gcp-agentic-web-builder',
            title: 'Repositorio Arquitectura Engine',
          ),
          ContextSource(
            sourceId: 'flagship-notes',
            sourceType: SourceType.rawText,
            uriOrRef: 'inline://flagship-studio-brief',
            title: 'Manifiesto de Producto & Arquitectura Dual',
            metadata: <String, String>{
              'content':
                  'Plataforma serverless \$0/mes en GCP Cloud Run + Firestore Vector Search + Cloudflare Edge. Inferencia Dual: System 1 (0 output tokens, evaluación paralela en 50-200ms) + System 2 (RAG aislado y generación LaTeX compilada en cliente vía WASM).',
            },
          ),
        ],
      ),
    ),
  ];

  /// Automatically detects [SourceType] from a filename, URL, or raw text snippet.
  static SourceType autoDetectContextSourceType(String input) {
    final String trimmed = input.trim();
    final String lower = trimmed.toLowerCase();
    if (lower.contains('github.com/') ||
        RegExp(r'^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$').hasMatch(trimmed)) {
      return SourceType.githubRepo;
    }
    if (lower.endsWith('.pdf') || lower.contains('.pdf?')) {
      return SourceType.pdfDocument;
    }
    if (lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg')) {
      return SourceType.mediaAsset;
    }
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('markdown.new/')) {
      return SourceType.markdownUrl;
    }
    return SourceType.rawText;
  }

  static List<String> selectableStyleIdsForTemplate(String templateId) {
    if (templateId == 'ai-flagship-studio') {
      return const <String>['showcase', 'obsidian', 'terminal', 'editorial'];
    }
    return const <String>[];
  }

  static String customDesignMdForTemplate(String templateId) {
    if (templateId == 'ai-flagship-studio') {
      return _flagshipDesignMd;
    }
    return '';
  }

  static List<CatalogItem> catalogItemsForTemplate(String templateId) {
    if (templateId != 'ai-flagship-studio') {
      return const <CatalogItem>[];
    }
    return const <CatalogItem>[
      CatalogItem(
        itemId: 'blueprint-dual-inference',
        collectionName: 'ai_blueprints',
        title: 'Arquitectura Dual System 1 + System 2',
        category: 'Arquitectura',
        summary:
            'Aislamiento estricto entre plano de control y plano de datos con escala a cero a \$0/mes.',
        description:
            'Patrón base del motor AI Web & Portfolio Engine: separa el enrutado rápido System 1 (0 tokens de salida) de la síntesis generativa System 2 sobre Cloud Run con min_instance_count=0 y Firestore.',
        url: 'https://github.com/flm33p/gcp-agentic-web-builder',
        tags: <String>['system-1', 'system-2', 'serverless'],
        manuallyEdited: true,
        translations: <String, dynamic>{
          'en': <String, dynamic>{
            'title': 'Dual Inference System 1 + System 2 Architecture',
            'category': 'Architecture',
            'summary':
                'Strict Control Plane vs Data Plane isolation running serverless at \$0/month.',
            'description':
                'Core blueprint of the AI Web & Portfolio Engine: isolates fast System 1 routing (0 output tokens) from System 2 generative synthesis on Cloud Run scale-to-zero and Firestore.',
          },
        },
      ),
      CatalogItem(
        itemId: 'blueprint-decisions-api',
        collectionName: 'ai_blueprints',
        title: 'Evaluador Calibrado Gemini Decisions & Clef',
        category: 'Inferencia',
        summary:
            'Rúbricas paralelas noul/choice/score en ~50-200 ms con comparador A/B ponderado y 0 tokens de salida.',
        description:
            'Motor System 1 con soporte para Gemini Decisions API, Cloudflare Workers AI (@cf/cloudflare/clef-flash) y Ollama System One, incluyendo alertas de riesgo y veredicto ponderado en el Data Plane.',
        url: 'https://github.com/flm33p/gcp-agentic-web-builder',
        tags: <String>['gemini-decisions', 'clef', '0-output-tokens'],
        manuallyEdited: true,
        translations: <String, dynamic>{
          'en': <String, dynamic>{
            'title': 'Calibrated Evaluator (Gemini Decisions & Clef)',
            'category': 'Inference',
            'summary':
                'Parallel noul/choice/score rubrics in ~50-200 ms with weighted A/B scoring and 0 output tokens.',
            'description':
                'System 1 engine supporting Gemini Decisions API, Cloudflare Workers AI (@cf/cloudflare/clef-flash), and Ollama System One, featuring risk alerts and weighted Data Plane verdicts.',
          },
        },
      ),
      CatalogItem(
        itemId: 'blueprint-isolated-rag',
        collectionName: 'ai_blueprints',
        title: 'RAG Aislado por Sección + PDF LaTeX WASM',
        category: 'RAG & Documentos',
        summary:
            'Búsqueda vectorial nativa en Firestore filtrada por section_id y compilación LaTeX→PDF en cliente.',
        description:
            'Combina índices vectoriales aislados en Firestore (:runQuery findNearest) con enriquecimiento web seguro (markdown.new + búsqueda) y generación de dosieres/RFC compilados a PDF en navegador vía WASM.',
        url: 'https://github.com/flm33p/gcp-agentic-web-builder',
        tags: <String>['firestore-vector', 'rag', 'latex-wasm'],
        manuallyEdited: true,
        translations: <String, dynamic>{
          'en': <String, dynamic>{
            'title': 'Section-Isolated RAG + LaTeX WASM PDF',
            'category': 'RAG & Docs',
            'summary':
                'Native Firestore vector search scoped by section_id with client-side LaTeX→PDF WASM export.',
            'description':
                'Combines section-isolated Firestore vector indexes (:runQuery findNearest) with safe live web context enrichment and RFC/dossier generation compiled to PDF directly in the browser via WASM.',
          },
        },
      ),
      CatalogItem(
        itemId: 'blueprint-zero-bearer-oidc',
        collectionName: 'ai_blueprints',
        title: 'Seguridad Zero-Bearer OIDC + Passkeys WebAuthn',
        category: 'Seguridad',
        summary:
            'Cloud Run cerrado tras IAM OIDC, bóveda AES-256-GCM y passkeys Ed25519 sin tokens estáticos.',
        description:
            'Autenticación Zero-Bearer para studio. mediante WebAuthn/Passkeys y proxy same-origin, saneamiento HTML5 con nh3, CSS con scope estricto y protección anti-SSRF en fetch de enlaces.',
        url: 'https://github.com/flm33p/gcp-agentic-web-builder',
        tags: <String>['oidc', 'webauthn', 'nh3-csp'],
        manuallyEdited: true,
        translations: <String, dynamic>{
          'en': <String, dynamic>{
            'title': 'Zero-Bearer OIDC Security + WebAuthn Passkeys',
            'category': 'Security',
            'summary':
                'Private Cloud Run via IAM OIDC, AES-256-GCM secret vault, and Ed25519 passkeys with zero static tokens.',
            'description':
                'Zero-Bearer studio authentication powered by WebAuthn passkeys and a same-origin proxy, paired with Rust nh3 HTML5 sanitization, strict scoped CSS, and anti-SSRF URL validation.',
          },
        },
      ),
      CatalogItem(
        itemId: 'blueprint-cloudflare-edge',
        collectionName: 'ai_blueprints',
        title: 'Enrutamiento Wildcard Cloudflare Worker + Astro SSR',
        category: 'Edge & CDN',
        summary:
            'Multitenancy dinámico *.<dominio> con islas React, caché en borde y firma V4 para multimedia.',
        description:
            'Worker de Cloudflare que enruta subdominios hacia Astro SSR en Cloud Run con X-Forwarded-Host, políticas Cache-Control stale-while-revalidate y redirección 302 Signed GET hacia GCS.',
        url: 'https://github.com/flm33p/gcp-agentic-web-builder',
        tags: <String>['cloudflare-workers', 'astro-ssr', 'scale-to-zero'],
        manuallyEdited: true,
        translations: <String, dynamic>{
          'en': <String, dynamic>{
            'title': 'Cloudflare Worker Wildcard Routing + Astro SSR',
            'category': 'Edge & CDN',
            'summary':
                'Dynamic *.<domain> multitenancy with React islands, edge caching, and V4 Signed GET media delivery.',
            'description':
                'Cloudflare Worker routing arbitrary subdomains to Astro SSR on Cloud Run with X-Forwarded-Host, stale-while-revalidate Cache-Control headers, and 302 V4 Signed GET GCS media URLs.',
          },
        },
      ),
      CatalogItem(
        itemId: 'blueprint-devsecops-chaos',
        collectionName: 'ai_blueprints',
        title: 'Pipeline DevSecOps WIF + Chaos Locust',
        category: 'DevSecOps',
        summary:
            'Auditoría automática con Gitleaks, Ruff, Bandit, Trivy y pruebas de resiliencia con Locust + Telegram.',
        description:
            'Flujo CI/CD keyless mediante Workload Identity Federation (OIDC), escaneo IaC de Terraform/Dockerfiles, límite HTTP 429 en Data Plane, circuit-breaker y alertas operativas vía Pub/Sub → Telegram.',
        url: 'https://github.com/flm33p/gcp-agentic-web-builder',
        tags: <String>['gitleaks', 'trivy', 'locust'],
        manuallyEdited: true,
        translations: <String, dynamic>{
          'en': <String, dynamic>{
            'title': 'DevSecOps WIF Pipeline + Chaos Locust',
            'category': 'DevSecOps',
            'summary':
                'Automated Gitleaks, Ruff, Bandit, and Trivy scanning alongside Locust chaos resilience & Telegram alerts.',
            'description':
                'Keyless CI/CD via Workload Identity Federation (OIDC), Terraform/Dockerfile scanning, Data Plane HTTP 429 rate-limiting, circuit-breaker failover, and Pub/Sub → Telegram incident alerts.',
          },
        },
      ),
    ];
  }

  static List<EvaluatorCriterionSpec> _laptopRubricCriteria() =>
      const <EvaluatorCriterionSpec>[
        EvaluatorCriterionSpec(
          weight: 1.5,
          question: DecisionQuestionSpec(
            questionId: 'procesador',
            type: DecisionQuestionType.score,
            criterionRole: DecisionCriterionRole.component,
            label: 'Procesador',
            titleEs: 'Procesador (CPU)',
            titleEn: 'Processor (CPU)',
            weight: 1.5,
            instructions:
                'Clasificar CPU según gama: Low (N-series, i3, Ryzen 3 o antiguas), Mid (Ryzen 5 series 100/200/7000/8000/AI 300, Core 5/Ultra 5), High (Ryzen 7/9 7840HS/200/AI 300+, Core Ultra 7/9, Apple M3/M4+).',
            scoreCriteria: <String>[
              'Low · Gama entrada / antigua',
              'Mid · Gama media equilibrada',
              'High · Alto rendimiento',
            ],
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 1.5,
          question: DecisionQuestionSpec(
            questionId: 'gpu',
            type: DecisionQuestionType.score,
            criterionRole: DecisionCriterionRole.component,
            label: 'GPU',
            titleEs: 'Gráfica (GPU)',
            titleEn: 'Graphics (GPU)',
            weight: 1.5,
            instructions:
                'Si no es gaming (integrada): Low (Intel UHD básica), Mid (Radeon 660M/820M, Intel Graphics), High (Radeon 780M/880M/890M, Intel Arc Core Ultra). Si es gaming (dedicada): Low (RTX 2050/3050/4050 o TGP bajo), Mid (RTX 5050/4060/5060), High (RTX 5070+).',
            scoreCriteria: <String>[
              'Low · Básica o TGP bajo',
              'Mid · Solvente / punto dulce',
              'High · Top integrada o RTX 5070+',
            ],
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 1.2,
          question: DecisionQuestionSpec(
            questionId: 'ram_almacenamiento',
            type: DecisionQuestionType.score,
            criterionRole: DecisionCriterionRole.component,
            label: 'RAM y SSD',
            titleEs: 'RAM y Almacenamiento',
            titleEn: 'RAM & Storage',
            weight: 1.2,
            instructions:
                'Low: 8 GB RAM o 256 GB SSD. Mid: 16 GB RAM y 512 GB SSD. High: 32 GB RAM (o 16 GB ampliables) y 1 TB SSD.',
            scoreCriteria: <String>[
              'Low · 8 GB / 256 GB',
              'Mid · 16 GB / 512 GB',
              'High · 32 GB+ / 1 TB+',
            ],
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 1.3,
          question: DecisionQuestionSpec(
            questionId: 'pantalla',
            type: DecisionQuestionType.score,
            criterionRole: DecisionCriterionRole.component,
            label: 'Pantalla',
            titleEs: 'Pantalla / Panel',
            titleEn: 'Display Panel',
            weight: 1.3,
            instructions:
                'Low: TN, <1080p o panel sin especificar. Mid: IPS FHD/WUXGA 60Hz (o 144Hz básico). High: OLED, 2K/WQXGA o IPS 100% sRGB >300 nits y/o 120-165Hz.',
            scoreCriteria: <String>[
              'Low · TN / sin especificar',
              'Mid · IPS FHD estándar',
              'High · OLED / 2K 100% sRGB',
            ],
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 1.0,
          question: DecisionQuestionSpec(
            questionId: 'bateria',
            type: DecisionQuestionType.score,
            criterionRole: DecisionCriterionRole.component,
            label: 'Batería',
            titleEs: 'Batería / Autonomía',
            titleEn: 'Battery Life',
            weight: 1.0,
            instructions:
                'Cruzar Wh con eficiencia de CPU: Low (<45 Wh o CPU H/HS/HX tragona), Mid (50-65 Wh equilibrada), High (>65 Wh con CPU Ultra 200V/Ryzen AI/Apple Silicon).',
            scoreCriteria: <String>[
              'Low · <45 Wh o alto consumo',
              'Mid · 50-65 Wh equilibrada',
              'High · >65 Wh alta eficiencia',
            ],
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 0.8,
          question: DecisionQuestionSpec(
            questionId: 'extras',
            type: DecisionQuestionType.score,
            criterionRole: DecisionCriterionRole.component,
            label: 'Extras',
            titleEs: 'Extras y Conectividad',
            titleEn: 'Build & Ports',
            weight: 0.8,
            instructions:
                'Low: plástico endeble, sin retroiluminación ni biometría. Mid: teclado retroiluminado, huella/IR, carga USB-C. High: chasis metálico, USB4/Thunderbolt, Wi-Fi 6E/7.',
            scoreCriteria: <String>[
              'Low · Construcción básica',
              'Mid · Retroiluminado + USB-C',
              'High · Chasis metal + USB4',
            ],
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 0.0,
          question: DecisionQuestionSpec(
            questionId: 'alerta_sin_cargador',
            type: DecisionQuestionType.noul,
            criterionRole: DecisionCriterionRole.alert,
            label: 'Sin cargador (+30 €)',
            titleEs: 'Incluye sobrecoste por ir sin cargador (~30 €)',
            titleEn: 'Missing charger (~30 € extra cost)',
            weight: 0.0,
            instructions: 'Comprobar si el portátil o anuncio indica que viene sin cargador.',
            noulTrueDescription: 'Alerta: no incluye cargador (+30 € reales)',
            noulFalseDescription: 'Cargador incluido',
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 0.0,
          question: DecisionQuestionSpec(
            questionId: 'alerta_sin_so',
            type: DecisionQuestionType.noul,
            criterionRole: DecisionCriterionRole.alert,
            label: 'Sin SO / FreeDOS',
            titleEs: 'Viene sin Windows (FreeDOS / Sin SO)',
            titleEn: 'No OS / FreeDOS',
            weight: 0.0,
            instructions: 'Comprobar si carece de sistema operativo Windows preinstalado.',
            noulTrueDescription: 'Sin SO / FreeDOS (requiere instalación)',
            noulFalseDescription: 'Incluye sistema operativo',
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 0.0,
          question: DecisionQuestionSpec(
            questionId: 'alerta_8gb_soldados',
            type: DecisionQuestionType.noul,
            criterionRole: DecisionCriterionRole.alert,
            label: '8 GB RAM soldados',
            titleEs: 'Alerta grave: 8 GB de RAM soldados',
            titleEn: 'Critical alert: 8 GB soldered RAM',
            weight: 0.0,
            instructions: 'Penalizar si solo tiene 8 GB de RAM soldados LPDDR5/no ampliables.',
            noulTrueDescription: 'Alerta grave: 8 GB soldados no ampliables',
            noulFalseDescription: 'RAM suficiente o ampliable',
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 0.0,
          question: DecisionQuestionSpec(
            questionId: 'alerta_pantalla_tn',
            type: DecisionQuestionType.noul,
            criterionRole: DecisionCriterionRole.alert,
            label: 'Pantalla TN / sin especificar',
            titleEs: 'Alerta: panel TN o sin especificar (>450 €)',
            titleEn: 'Alert: TN or unspecified panel',
            weight: 0.0,
            instructions: 'Detectar panel TN o ausencia de especificación de panel por encima de 450-500 €.',
            noulTrueDescription: 'Punto débil grave de pantalla',
            noulFalseDescription: 'Panel IPS/OLED verificado',
          ),
        ),
        EvaluatorCriterionSpec(
          weight: 0.0,
          question: DecisionQuestionSpec(
            questionId: 'veredicto_compra',
            type: DecisionQuestionType.choice,
            criterionRole: DecisionCriterionRole.verdict,
            label: 'Veredicto España',
            titleEs: 'Veredicto precio / calidad',
            titleEn: 'Value Verdict',
            weight: 0.0,
            instructions:
                'Contrastar componentes + alertas con franjas de ofertas en España (Ofimática 500-600€, Eficiencia 540-660€, Gaming 700-950€ / 1150-1250€).',
            choiceCriteria: <String, String>{
              'chollo': 'Chollo — Supera lo esperado o baja del mínimo sin fallos graves',
              'buena_compra': 'Buena compra — Cumple o mejora el estándar con buen equilibrio',
              'precio_justo': 'Precio justo — Correcto pero con mejores alternativas en oferta',
              'descartar': 'Descartar — Caro para lo que ofrece o arrastra alerta grave',
            },
          ),
        ),
      ];

  /// Default repeatable v3 SpecialSectionSpec list for a showcase template.
  static List<SpecialSectionSpec> specialSectionsForTemplate(String templateId) {
    return switch (templateId) {
      'portfolio' => const <SpecialSectionSpec>[
          SpecialSectionSpec(
            sectionId: 'cat-projects',
            kind: SpecialSectionKind.catalog,
            title: 'Proyectos Cloud & IA',
            instructions: 'Agrupa proyectos por tags y arquitectura serverless.',
            catalogConfig: CatalogSectionConfig(
              mode: CatalogMode.aiAuto,
              collectionName: 'projects',
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'rag-cv',
            kind: SpecialSectionKind.rag,
            title: 'Asistente IA del CV',
            instructions: 'Responde sobre experiencia técnica, arquitectura GCP y proyectos.',
            ragConfig: RagSectionConfig(
              ragIndexId: 'rag_cv',
              taskGuardrailInstructions:
                  'Responder únicamente sobre perfil profesional, experiencia Cloud/IA y proyectos publicados.',
              guardrailSystem1Enabled: true,
              guardrailFailurePolicy: GuardrailFailurePolicy.failOpen,
            ),
          ),
        ],
      'repo-landing' => const <SpecialSectionSpec>[
          SpecialSectionSpec(
            sectionId: 'cat-modules',
            kind: SpecialSectionKind.catalog,
            title: 'Arquitectura y Releases',
            instructions: 'Lista módulos clave, capacidades y versiones del repositorio.',
            catalogConfig: CatalogSectionConfig(
              mode: CatalogMode.aiAuto,
              collectionName: 'repo_modules',
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'rag-docs',
            kind: SpecialSectionKind.rag,
            title: 'Asistente de Documentación',
            instructions: 'Responde dudas técnicas basándose en el README e hitos del repo.',
            ragConfig: RagSectionConfig(
              ragIndexId: 'rag_repo_docs',
              taskGuardrailInstructions:
                  'Responder únicamente sobre instalación, arquitectura y uso del repositorio.',
              guardrailSystem1Enabled: true,
              guardrailFailurePolicy: GuardrailFailurePolicy.failOpen,
            ),
          ),
        ],
      'ai-news' => const <SpecialSectionSpec>[
          SpecialSectionSpec(
            sectionId: 'sync-feeds',
            kind: SpecialSectionKind.syncSources,
            title: 'Fuentes IA Diarias',
            instructions: 'Resúmenes incrementales con parche quirúrgico al detectar novedades.',
            syncConfig: SyncSourcesSectionConfig(
              syncInterval: SyncInterval.v24h,
              maxPatchesPerDay: 3,
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'cat-news',
            kind: SpecialSectionKind.catalog,
            title: 'Boletín de Noticias IA',
            instructions: 'Clasifica novedades y lanzamientos por categoría.',
            catalogConfig: CatalogSectionConfig(
              mode: CatalogMode.aiAuto,
              collectionName: 'ai_news',
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'rag-news',
            kind: SpecialSectionKind.rag,
            title: 'Preguntas sobre Novedades',
            instructions: 'Sintetiza contexto recuperado de las fuentes ingesta.',
            ragConfig: RagSectionConfig(
              ragIndexId: 'rag_news',
              taskGuardrailInstructions:
                  'Responder únicamente sobre novedades de IA indexadas en esta sección.',
              guardrailSystem1Enabled: true,
              guardrailFailurePolicy: GuardrailFailurePolicy.failOpen,
            ),
          ),
        ],
      'laptop-comparator' => <SpecialSectionSpec>[
          const SpecialSectionSpec(
            sectionId: 'cat-laptops',
            kind: SpecialSectionKind.catalog,
            title: 'Portátiles Analizados',
            instructions: 'Catálogo filtrable por perfil, GPU, RAM y rango de precio.',
            catalogConfig: CatalogSectionConfig(
              mode: CatalogMode.aiAuto,
              collectionName: 'laptop_models',
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'eval-laptops',
            kind: SpecialSectionKind.evaluator,
            title: 'Evaluador de Portátiles (Rúbrica España)',
            instructions:
                'Analiza un enlace de tienda o modelo de portátil valorando CPU, GPU, RAM/SSD, Pantalla, Batería y Extras (Low/Mid/High), detectando alertas y emitiendo veredicto.',
            evaluatorConfig: EvaluatorSectionConfig(
              decisionsPrompt:
                  'Valorar cada componente (Low/Mid/High), detectar alertas ocultas y emitir veredicto Chollo / Buena compra / Precio justo / Descartar.',
              rubricMarkdown: _laptopRubricMarkdown,
              criteria: _laptopRubricCriteria(),
              supportsComparison: true,
              sampleInputEs:
                  'Lenovo LOQ 15 · Ryzen 7 7435HS, RTX 4060 8GB, 16GB RAM, 1TB SSD, 15.6" FHD 144Hz 100% sRGB, FreeDOS — 879 €',
              sampleInputEn:
                  'Lenovo LOQ 15 · Ryzen 7 7435HS, RTX 4060 8GB, 16GB RAM, 1TB SSD, 15.6" FHD 144Hz 100% sRGB, FreeDOS — 879 €',
              webContextConfig: const WebContextSubmodulesConfig(
                enableUrlFetch: true,
                enableWebSearch: true,
                completenessCheckEnabled: true,
              ),
              evaluatorInputSchema: const EvaluatorInputSchema(
                supportsComparison: true,
                comparisonLabelAEs: 'Portátil A',
                comparisonLabelAEn: 'Laptop A',
                comparisonLabelBEs: 'Portátil B',
                comparisonLabelBEn: 'Laptop B',
                submitLabelEs: 'Analizar portátil',
                submitLabelEn: 'Analyze laptop',
                exampleInputEs:
                    'Lenovo IdeaPad Slim 5 · Core Ultra 5 225H, Intel Arc, 16GB RAM, 512GB SSD, 14" WUXGA IPS 300 nits, 60Wh, Windows 11 — 629 €',
                exampleInputEn:
                    'Lenovo IdeaPad Slim 5 · Core Ultra 5 225H, Intel Arc, 16GB RAM, 512GB SSD, 14" WUXGA IPS 300 nits, 60Wh, Windows 11 — 629 €',
                fields: <EvaluatorInputField>[
                  EvaluatorInputField(
                    fieldId: 'item_or_url',
                    fieldType: EvaluatorInputFieldType.textarea,
                    labelEs: 'Enlace de tienda, modelo o especificaciones',
                    labelEn: 'Store link, model name, or specs',
                    placeholderEs:
                        'Pega URL https://... (ej. PcComponentes/Amazon) o escribe modelo y specs...',
                    placeholderEn:
                        'Paste https://... product link or type model & specs...',
                    required: true,
                  ),
                  EvaluatorInputField(
                    fieldId: 'price_eur',
                    fieldType: EvaluatorInputFieldType.number,
                    labelEs: 'Precio de la oferta',
                    labelEn: 'Offer price',
                    placeholderEs: '799',
                    placeholderEn: '799',
                    unit: '€',
                    minValue: 100,
                    maxValue: 6000,
                  ),
                  EvaluatorInputField(
                    fieldId: 'usage_profile',
                    fieldType: EvaluatorInputFieldType.select,
                    labelEs: 'Perfil de uso',
                    labelEn: 'Usage profile',
                    options: <String>[
                      'Ofimática / Estudios',
                      'Ofimática + Eficiencia / Edición ligera',
                      'Gaming / IA local',
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      'ai-flagship-studio' => const <SpecialSectionSpec>[
          SpecialSectionSpec(
            sectionId: 'cat-blueprints',
            kind: SpecialSectionKind.catalog,
            title: 'Vitrina de Sistemas & Blueprints',
            instructions:
                'Catálogo de arquitecturas, módulos e integraciones con filtros por categoría y etiquetas.',
            catalogConfig: CatalogSectionConfig(
              mode: CatalogMode.aiAuto,
              collectionName: 'ai_blueprints',
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'eval-architecture',
            kind: SpecialSectionKind.evaluator,
            title: 'Evaluador A/B de Stack & Producto',
            instructions:
                'Evalúa un enlace o propuesta técnica en coste, latencia, escalabilidad a cero y seguridad, permitiendo comparar Opción A vs Opción B.',
            evaluatorConfig: EvaluatorSectionConfig(
              decisionsPrompt:
                  'Evaluar viabilidad serverless \$0/mes, latencia, seguridad y madurez de un producto o stack web.',
              rubricMarkdown:
                  'Evalúa cada arquitectura en: Coste Free Tier (Low/Mid/High), Latencia y Cold Start (Low/Mid/High), Seguridad y Aislamiento (Low/Mid/High), Alerta de Lock-in o Coste oculto (noul) y Veredicto (Listo para producción / Prototipo sólido / Revisar costes / Descartar).',
              supportsComparison: true,
              webContextConfig: WebContextSubmodulesConfig(
                enableUrlFetch: true,
                enableWebSearch: true,
                completenessCheckEnabled: true,
              ),
              criteria: <EvaluatorCriterionSpec>[
                EvaluatorCriterionSpec(
                  weight: 1.4,
                  question: DecisionQuestionSpec(
                    questionId: 'coste_free_tier',
                    type: DecisionQuestionType.score,
                    criterionRole: DecisionCriterionRole.component,
                    label: 'Coste \$0/mes',
                    titleEs: 'Eficiencia de Coste (\$0/mes)',
                    titleEn: 'Cost Efficiency (\$0/mo)',
                    weight: 1.4,
                    instructions: 'Evaluar si escala a cero y evita BBDD/VMs siempre activas.',
                    scoreCriteria: <String>[
                      'Low · Coste fijo alto',
                      'Mid · Parcialmente serverless',
                      'High · 100% escala a cero',
                    ],
                  ),
                ),
                EvaluatorCriterionSpec(
                  weight: 1.2,
                  question: DecisionQuestionSpec(
                    questionId: 'latencia_edge',
                    type: DecisionQuestionType.score,
                    criterionRole: DecisionCriterionRole.component,
                    label: 'Latencia & Edge',
                    titleEs: 'Velocidad y Caché Edge',
                    titleEn: 'Speed & Edge Caching',
                    weight: 1.2,
                    instructions: 'Valorar SSR ligero, caché TTL y uso de System 1.',
                    scoreCriteria: <String>[
                      'Low · Lento / pesado',
                      'Mid · Estándar',
                      'High · Ultra rápido <200ms',
                    ],
                  ),
                ),
                EvaluatorCriterionSpec(
                  weight: 1.3,
                  question: DecisionQuestionSpec(
                    questionId: 'seguridad_aislamiento',
                    type: DecisionQuestionType.score,
                    criterionRole: DecisionCriterionRole.component,
                    label: 'Seguridad',
                    titleEs: 'Seguridad y Aislamiento',
                    titleEn: 'Security & Isolation',
                    weight: 1.3,
                    instructions: 'Valorar OIDC, saneamiento HTML/CSS y separación Control/Data Plane.',
                    scoreCriteria: <String>[
                      'Low · Riesgos expuestos',
                      'Mid · Protección básica',
                      'High · Zero-Bearer + CSP',
                    ],
                  ),
                ),
                EvaluatorCriterionSpec(
                  weight: 0.0,
                  question: DecisionQuestionSpec(
                    questionId: 'alerta_coste_oculto',
                    type: DecisionQuestionType.noul,
                    criterionRole: DecisionCriterionRole.alert,
                    label: 'Coste oculto / Dependencia pesada',
                    titleEs: 'Alerta de sobrecoste o runtime pesado',
                    titleEn: 'Hidden cost or heavy runtime alert',
                    weight: 0.0,
                    instructions: 'Detectar Cloud SQL, Chromium en backend o ausencia de límites de cuota.',
                    noulTrueDescription: 'Contiene componente de alto coste o riesgo',
                    noulFalseDescription: 'Sin sobrecostes detectados',
                  ),
                ),
                EvaluatorCriterionSpec(
                  weight: 0.0,
                  question: DecisionQuestionSpec(
                    questionId: 'veredicto_arquitectura',
                    type: DecisionQuestionType.choice,
                    criterionRole: DecisionCriterionRole.verdict,
                    label: 'Veredicto Técnico',
                    titleEs: 'Veredicto de Arquitectura',
                    titleEn: 'Architecture Verdict',
                    weight: 0.0,
                    instructions: 'Clasificar madurez general de la propuesta.',
                    choiceCriteria: <String, String>{
                      'prod_ready': 'Listo para Producción',
                      'solid_mvp': 'Prototipo Sólido',
                      'needs_tuning': 'Revisar Costes / Seguridad',
                    },
                  ),
                ),
              ],
              evaluatorInputSchema: EvaluatorInputSchema(
                supportsComparison: true,
                comparisonLabelAEs: 'Arquitectura A',
                comparisonLabelAEn: 'Architecture A',
                comparisonLabelBEs: 'Arquitectura B',
                comparisonLabelBEn: 'Architecture B',
                submitLabelEs: 'Evaluar arquitectura',
                submitLabelEn: 'Evaluate stack',
                exampleInputEs:
                    'Astro SSR + React Islands en Cloud Run (scale-to-zero) + Firestore Vector Search + Cloudflare Edge cache + Gemini Decisions System 1',
                exampleInputEn:
                    'Astro SSR + React Islands on Cloud Run (scale-to-zero) + Firestore Vector Search + Cloudflare Edge cache + Gemini Decisions System 1',
                fields: <EvaluatorInputField>[
                  EvaluatorInputField(
                    fieldId: 'item_or_url',
                    fieldType: EvaluatorInputFieldType.textarea,
                    labelEs: 'Enlace del proyecto o descripción del stack',
                    labelEn: 'Project URL or stack description',
                    placeholderEs:
                        'Pega https://... o describe tu arquitectura, BBDD y despliegue...',
                    placeholderEn:
                        'Paste https://... or describe your architecture, DB, and hosting...',
                    required: true,
                  ),
                  EvaluatorInputField(
                    fieldId: 'target_budget',
                    fieldType: EvaluatorInputFieldType.select,
                    labelEs: 'Objetivo de presupuesto',
                    labelEn: 'Budget target',
                    options: <String>[
                      '\$0/mes Free Tier',
                      'Bajo consumo (<20€/mes)',
                      'Escala empresarial',
                    ],
                  ),
                ],
              ),
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'rag-copilot',
            kind: SpecialSectionKind.rag,
            title: 'Copiloto Técnico RAG + Web',
            instructions:
                'Responde preguntas sobre la plataforma, patrones UI y documentación conectada.',
            ragConfig: RagSectionConfig(
              ragIndexId: 'rag_flagship_copilot',
              taskGuardrailInstructions:
                  'Responder únicamente sobre arquitectura cloud, diseño UI/UX del producto, capacidades del motor web y enlaces técnicos consultados.',
              guardrailSystem1Enabled: true,
              guardrailFailurePolicy: GuardrailFailurePolicy.failOpen,
              webContextConfig: WebContextSubmodulesConfig(
                enableUrlFetch: true,
                enableWebSearch: true,
                completenessCheckEnabled: true,
              ),
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'rag-rfc-pdf',
            kind: SpecialSectionKind.rag,
            title: 'Generador de Dossier / RFC en PDF (LaTeX WASM)',
            instructions:
                'Redacta un documento técnico LaTeX profesional a partir de un brief para compilarlo a PDF directamente en el navegador.',
            ragConfig: RagSectionConfig(
              ragIndexId: 'rag_flagship_rfc',
              ragMode: RagMode.latexDocument,
              latexPdfMode: true,
              taskGuardrailInstructions:
                  'Generar únicamente documentos técnicos, propuestas o RFCs en LaTeX basados en el contexto del estudio.',
              guardrailSystem1Enabled: true,
              guardrailFailurePolicy: GuardrailFailurePolicy.failOpen,
            ),
          ),
          SpecialSectionSpec(
            sectionId: 'sync-releases',
            kind: SpecialSectionKind.syncSources,
            title: 'Radar Vivo de Releases & Changelog',
            instructions:
                'Muestra actualizaciones recientes detectadas mediante ETag + SHA-256 con parcheo quirúrgico automático.',
            syncConfig: SyncSourcesSectionConfig(
              syncInterval: SyncInterval.v24h,
              maxPatchesPerDay: 3,
              sourceUrls: <ContextSource>[
                ContextSource(
                  sourceId: 'flagship-sync-gemini',
                  sourceType: SourceType.markdownUrl,
                  uriOrRef: 'https://ai.google.dev/gemini-api/docs/changelog',
                  title: 'Gemini API Changelog',
                ),
              ],
            ),
          ),
        ],
      _ => const <SpecialSectionSpec>[],
    };
  }

  /// Infers MIME type from a filename (multimedia, PDF, or text reference).
  static String inferMediaMimeType(String filename) {
    final String lower = filename.trim().toLowerCase();
    if (lower.endsWith('.mp4')) {
      return 'video/mp4';
    }
    if (lower.endsWith('.webm')) {
      return 'video/webm';
    }
    if (lower.endsWith('.mov')) {
      return 'video/quicktime';
    }
    if (lower.endsWith('.png')) {
      return 'image/png';
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.pdf')) {
      return 'application/pdf';
    }
    if (lower.endsWith('.csv')) {
      return 'text/csv';
    }
    if (lower.endsWith('.json')) {
      return 'application/json';
    }
    if (lower.endsWith('.md') || lower.endsWith('.markdown')) {
      return 'text/markdown';
    }
    if (lower.endsWith('.txt')) {
      return 'text/plain';
    }
    return 'image/webp';
  }

  /// Maps a provider + tier choice to its default configured model identifier.
  String defaultModelForProvider({
    required String providerId,
    ModelTier tier = ModelTier.low,
  }) {
    if (providerId == PrimaryProviderConstants.firestoreNative) {
      return 'firestore-query-v1';
    }
    if (providerId == DecisionProvider.geminiDecisions.value) {
      return 'gemini-decision-1';
    }
    if (providerId == DecisionProvider.cloudflareClef.value) {
      return '@cf/clef/clef-flash';
    }
    if (providerId == DecisionProvider.jevApi.value) {
      return 'jev-decision-v1';
    }
    if (providerId == DecisionProvider.calibratedFallback.value) {
      return 'calibrated-rubric-fallback-v1';
    }
    if (providerId == GenerativeProvider.ollamaLocal.value) {
      return 'gemma3:4b';
    }
    if (providerId == GenerativeProvider.byokOpenaiCompatible.value) {
      return 'gpt-6-luna';
    }
    return switch (tier) {
      ModelTier.low => 'gemini-4-hydrogen',
      ModelTier.mid => 'gemini-4-argon',
      ModelTier.high => 'gemini-4-carbon',
    };
  }

  /// Toggles whether a planned section is enabled in the final SiteSpec build.
  SiteBlueprint toggleSectionEnabled(
    SiteBlueprint blueprint,
    String sectionId,
    bool enabled,
  ) {
    final List<SectionBlueprint> updatedSections =
        blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      return sec.copyWith(enabled: enabled);
    }).toList();
    return blueprint.copyWith(
      sections: updatedSections,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Updates the editable functional purpose text of a section and its widgets.
  SiteBlueprint updateSectionPurpose(
    SiteBlueprint blueprint,
    String sectionId,
    String purposeInstructions,
  ) {
    final List<SectionBlueprint> updatedSections =
        blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      final List<WidgetBlueprint> updatedWidgets = sec.widgets
          .map(
            (WidgetBlueprint w) =>
                w.copyWith(purposeInstructions: purposeInstructions),
          )
          .toList();
      return sec.copyWith(
        purposeInstructions: purposeInstructions,
        widgets: updatedWidgets,
      );
    }).toList();
    return blueprint.copyWith(
      sections: updatedSections,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Attaches a reference file (PDF/MD/TXT/CSV/JSON) to a section and its widgets.
  SiteBlueprint addSectionReferenceSource(
    SiteBlueprint blueprint,
    String sectionId,
    ContextSource source,
  ) {
    final List<SectionBlueprint> updatedSections =
        blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      final List<ContextSource> nextSources = <ContextSource>[
        ...sec.referenceSources,
        source,
      ];
      final List<WidgetBlueprint> nextWidgets = sec.widgets
          .map(
            (WidgetBlueprint w) => w.copyWith(
              referenceSources: <ContextSource>[...w.referenceSources, source],
            ),
          )
          .toList();
      return sec.copyWith(
        referenceSources: nextSources,
        widgets: nextWidgets,
      );
    }).toList();
    return blueprint.copyWith(
      sections: updatedSections,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Removes a reference file from a section and its child widgets.
  SiteBlueprint removeSectionReferenceSource(
    SiteBlueprint blueprint,
    String sectionId,
    String sourceId,
  ) {
    final List<SectionBlueprint> updatedSections =
        blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      final List<ContextSource> nextSources = sec.referenceSources
          .where((ContextSource s) => s.sourceId != sourceId)
          .toList();
      final List<WidgetBlueprint> nextWidgets = sec.widgets
          .map(
            (WidgetBlueprint w) => w.copyWith(
              referenceSources: w.referenceSources
                  .where((ContextSource s) => s.sourceId != sourceId)
                  .toList(),
            ),
          )
          .toList();
      return sec.copyWith(
        referenceSources: nextSources,
        widgets: nextWidgets,
      );
    }).toList();
    return blueprint.copyWith(
      sections: updatedSections,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Adds a section of [sectionType] to the blueprint if not already present, or enables it.
  SiteBlueprint addOrEnableSectionByType(
    SiteBlueprint blueprint,
    PlannedSectionType sectionType,
  ) {
    final int existingIdx = blueprint.sections
        .indexWhere((SectionBlueprint s) => s.sectionType == sectionType);
    if (existingIdx >= 0) {
      final SectionBlueprint existing = blueprint.sections[existingIdx];
      return toggleSectionEnabled(blueprint, existing.sectionId, true);
    }

    final int nextOrder = blueprint.sections.length;
    final String colName = blueprint.collections.isNotEmpty
        ? blueprint.collections.first.collectionName
        : 'projects';
    final String ragIdx = blueprint.ragIndexes.isNotEmpty
        ? blueprint.ragIndexes.first.indexId
        : '${blueprint.siteId}-rag-primary';

    late final SectionBlueprint newSection;
    late final InferenceBinding newBinding;

    switch (sectionType) {
      case PlannedSectionType.catalogDb:
        final String bId = '${blueprint.siteId}-binding-db-$nextOrder';
        const String purpose =
            'Mostrar tarjetas filtrables por etiquetas y métricas directamente desde Firestore a 0 tokens.';
        newBinding = InferenceBinding(
          bindingId: bId,
          widgetId: 'catalog-grid-$nextOrder',
          engineType: InferenceEngineType.databaseOnly,
          primaryProvider: PrimaryProviderConstants.firestoreNative,
          modelName: 'firestore-query-v1',
          ragCollection: colName,
        );
        newSection = SectionBlueprint(
          sectionId: 'sec-catalog-$nextOrder',
          sectionType: PlannedSectionType.catalogDb,
          order: nextOrder,
          titleEs: 'Catálogo Estructurado (0 Tokens)',
          titleEn: 'Structured Catalog (0 Tokens)',
          layoutVariant: 'bento-grid',
          storageStrategy: StorageStrategy.firestoreCollection,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: false,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'catalog-grid-$nextOrder',
              widgetType: 'FilterableCardGrid',
              titleEs: 'Tarjetas Filtrables',
              titleEn: 'Filterable Cards',
              storageStrategy: StorageStrategy.firestoreCollection,
              engineType: InferenceEngineType.databaseOnly,
              bindingId: bId,
              collectionName: colName,
              purposeInstructions: purpose,
              rationale: 'Consulta directa a Firestore sin consumir tokens de IA.',
            ),
          ],
        );
      case PlannedSectionType.decisionEvaluator:
        final String bId = '${blueprint.siteId}-binding-decision-$nextOrder';
        const String purpose =
            'Evaluar elementos frente a la rúbrica indicada con semáforo calibrado y probabilidades en una sola pasada.';
        newBinding = InferenceBinding(
          bindingId: bId,
          widgetId: 'system1-evaluator-$nextOrder',
          engineType: InferenceEngineType.decisionModel,
          primaryProvider: DecisionProvider.geminiDecisions.value,
          modelName: 'gemini-decision-1',
          decisionQuestions: const <DecisionQuestionSpec>[
            DecisionQuestionSpec(
              questionId: 'overall_fit',
              type: DecisionQuestionType.score,
              instructions: 'Evaluate item fit against the rubric.',
              scoreCriteria: <String>['Weak', 'Medium', 'Strong'],
            ),
          ],
        );
        newSection = SectionBlueprint(
          sectionId: 'sec-decision-$nextOrder',
          sectionType: PlannedSectionType.decisionEvaluator,
          order: nextOrder,
          titleEs: 'Evaluador Instantáneo',
          titleEn: 'Instant Evaluator',
          layoutVariant: 'split-panel',
          storageStrategy: StorageStrategy.staticCdn,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: false,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'system1-evaluator-$nextOrder',
              widgetType: 'SemaphoreEvaluator',
              titleEs: 'Semáforo Calibrado',
              titleEn: 'Calibrated Semaphore',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.decisionModel,
              bindingId: bId,
              purposeInstructions: purpose,
              rationale:
                  'Evaluación calibrada por Motor de Decisión en una sola pasada a 0 tokens de salida.',
            ),
          ],
        );
      case PlannedSectionType.ragAssistant:
        final String bId = '${blueprint.siteId}-binding-rag-$nextOrder';
        const String purpose =
            'Responder dudas o adaptar propuestas de texto basándose en los documentos indexados en Firestore Vector Search.';
        newBinding = InferenceBinding(
          bindingId: bId,
          widgetId: 'rag-assistant-$nextOrder',
          engineType: InferenceEngineType.generativeRag,
          primaryProvider: GenerativeProvider.geminiAiStudio.value,
          modelName: 'gemini-4-hydrogen',
          ragCollection: 'rag_chunks',
        );
        newSection = SectionBlueprint(
          sectionId: 'sec-rag-$nextOrder',
          sectionType: PlannedSectionType.ragAssistant,
          order: nextOrder,
          titleEs: 'Asistente Documental RAG',
          titleEn: 'Document RAG Assistant',
          layoutVariant: 'interactive-island',
          storageStrategy: StorageStrategy.firestoreVectorRag,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: false,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'rag-assistant-$nextOrder',
              widgetType: 'RagSynthesisBox',
              titleEs: 'Síntesis Adaptada',
              titleEn: 'Tailored Synthesis',
              storageStrategy: StorageStrategy.firestoreVectorRag,
              engineType: InferenceEngineType.generativeRag,
              bindingId: bId,
              ragIndexId: ragIdx,
              purposeInstructions: purpose,
              rationale:
                  'Síntesis generativa con Motor de RAG conectado a búsqueda vectorial en Firestore.',
            ),
          ],
        );
      case PlannedSectionType.mediaGallery:
        final String bId = '${blueprint.siteId}-binding-media-$nextOrder';
        const String purpose =
            'Mostrar las imágenes y vídeos subidos mediante Signed URLs desde Cloud Storage CDN.';
        newBinding = InferenceBinding(
          bindingId: bId,
          widgetId: 'media-showcase-$nextOrder',
          engineType: InferenceEngineType.databaseOnly,
          primaryProvider: PrimaryProviderConstants.firestoreNative,
          modelName: 'firestore-query-v1',
        );
        newSection = SectionBlueprint(
          sectionId: 'sec-media-$nextOrder',
          sectionType: PlannedSectionType.mediaGallery,
          order: nextOrder,
          titleEs: 'Galería Multimedia & Demos CDN',
          titleEn: 'Multimedia Gallery & CDN Demos',
          layoutVariant: 'media-showcase',
          storageStrategy: StorageStrategy.staticCdn,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: false,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'media-showcase-$nextOrder',
              widgetType: 'MediaGalleryIsland',
              titleEs: 'Imágenes y Vídeos del Proyecto',
              titleEn: 'Project Images & Videos',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.databaseOnly,
              bindingId: bId,
              purposeInstructions: purpose,
              rationale:
                  'Muestra los vídeos e imágenes subidos a GCS mediante Signed URLs.',
            ),
          ],
        );
      case PlannedSectionType.sandboxHtml:
        final String bId = '${blueprint.siteId}-binding-sandbox-$nextOrder';
        const String purpose =
            'Generar un widget HTML/CSS/JS autocontenido dentro de un iframe aislado con CSP estricta.';
        newBinding = InferenceBinding(
          bindingId: bId,
          widgetId: 'sandbox-block-$nextOrder',
          engineType: InferenceEngineType.databaseOnly,
          primaryProvider: PrimaryProviderConstants.firestoreNative,
          modelName: 'firestore-query-v1',
        );
        newSection = SectionBlueprint(
          sectionId: 'sec-sandbox-$nextOrder',
          sectionType: PlannedSectionType.sandboxHtml,
          order: nextOrder,
          titleEs: 'Bloque Interactivo Sandbox HTML',
          titleEn: 'Interactive Sandbox HTML Block',
          layoutVariant: 'full-width',
          storageStrategy: StorageStrategy.staticCdn,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: false,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'sandbox-block-$nextOrder',
              widgetType: 'SandboxIframeBlock',
              titleEs: 'Widget HTML Aislado',
              titleEn: 'Isolated HTML Widget',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.databaseOnly,
              bindingId: bId,
              purposeInstructions: purpose,
              rationale:
                  'Renderiza HTML libre generado en /build dentro de un iframe aislado con CSP estricta.',
            ),
          ],
        );
    }

    return blueprint.copyWith(
      sections: <SectionBlueprint>[...blueprint.sections, newSection],
      inferenceBindings: <InferenceBinding>[
        ...blueprint.inferenceBindings,
        newBinding,
      ],
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Removes a synthesized decision question from a binding.
  SiteBlueprint removeDecisionQuestion(
    SiteBlueprint blueprint,
    InferenceBinding binding,
    String questionId,
  ) {
    final List<DecisionQuestionSpec> nextQuestions = binding.decisionQuestions
        .where((DecisionQuestionSpec q) => q.questionId != questionId)
        .toList();
    return updateInferenceBinding(
      blueprint,
      binding.copyWith(decisionQuestions: nextQuestions),
    );
  }

  /// Updates a widget's execution engine and updates its corresponding [InferenceBinding].
  SiteBlueprint updateWidgetEngine(
    SiteBlueprint blueprint,
    String widgetId,
    InferenceEngineType engineType,
  ) {
    final StorageStrategy recommendedStorage = switch (engineType) {
      InferenceEngineType.databaseOnly => StorageStrategy.firestoreCollection,
      InferenceEngineType.decisionModel => StorageStrategy.staticCdn,
      InferenceEngineType.generativeRag => StorageStrategy.firestoreVectorRag,
      InferenceEngineType.scheduledExtractor =>
        StorageStrategy.firestoreCollection,
    };

    String? targetBindingId;
    final List<SectionBlueprint> updatedSections =
        blueprint.sections.map((SectionBlueprint sec) {
      final List<WidgetBlueprint> updatedWidgets =
          sec.widgets.map((WidgetBlueprint w) {
        if (w.widgetId != widgetId) {
          return w;
        }
        targetBindingId = w.bindingId;
        return w.copyWith(
          engineType: engineType,
          storageStrategy: recommendedStorage,
        );
      }).toList();
      return sec.copyWith(widgets: updatedWidgets);
    }).toList();

    final String defaultProvider = switch (engineType) {
      InferenceEngineType.databaseOnly =>
        PrimaryProviderConstants.firestoreNative,
      InferenceEngineType.decisionModel =>
        DecisionProvider.geminiDecisions.value,
      InferenceEngineType.generativeRag =>
        GenerativeProvider.geminiAiStudio.value,
      InferenceEngineType.scheduledExtractor =>
        GenerativeProvider.geminiAiStudio.value,
    };

    final List<InferenceBinding> updatedBindings =
        blueprint.inferenceBindings.map((InferenceBinding b) {
      if (b.widgetId != widgetId && b.bindingId != targetBindingId) {
        return b;
      }
      final String nextModel = defaultModelForProvider(
        providerId: defaultProvider,
        tier: b.modelTier,
      );
      final List<ReasoningEffort> allowed = allowedEffortsForModel(
        modelName: nextModel,
        modelTier: b.modelTier,
        provider: defaultProvider,
      );
      final ReasoningEffort? nextEffort = allowed.isEmpty
          ? null
          : (engineType == InferenceEngineType.decisionModel
              ? (allowed.contains(ReasoningEffort.low)
                  ? ReasoningEffort.low
                  : allowed.first)
              : (allowed.contains(ReasoningEffort.medium)
                  ? ReasoningEffort.medium
                  : allowed.first));
      return b.copyWith(
        engineType: engineType,
        primaryProvider: defaultProvider,
        modelName: nextModel,
        reasoningEffort: nextEffort,
      );
    }).toList();

    return blueprint.copyWith(
      sections: updatedSections,
      inferenceBindings: updatedBindings,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Replaces an [InferenceBinding] after ensuring model/effort rules match backend Pydantic validators.
  SiteBlueprint updateInferenceBinding(
    SiteBlueprint blueprint,
    InferenceBinding updated,
  ) {
    InferenceBinding sanitized = updated;
    if (sanitized.engineType != InferenceEngineType.databaseOnly) {
      final List<ReasoningEffort> allowed = allowedEffortsForModel(
        modelName: sanitized.modelName,
        modelTier: sanitized.modelTier,
        provider: sanitized.primaryProvider,
      );
      if (allowed.isEmpty) {
        sanitized = sanitized.copyWith(reasoningEffort: null);
      } else if (sanitized.reasoningEffort != null &&
          !allowed.contains(sanitized.reasoningEffort)) {
        sanitized = sanitized.copyWith(reasoningEffort: null);
      }
      if (sanitized.engineType != InferenceEngineType.decisionModel &&
          sanitized.reasoningEffort != null) {
        validateModelAndEffort(
          modelName: sanitized.modelName,
          modelTier: sanitized.modelTier,
          reasoningEffort: sanitized.reasoningEffort,
          provider: sanitized.primaryProvider,
        );
      }
    }

    final List<InferenceBinding> updatedBindings =
        blueprint.inferenceBindings.map((InferenceBinding b) {
      return b.bindingId == sanitized.bindingId ? sanitized : b;
    }).toList();

    return blueprint.copyWith(
      inferenceBindings: updatedBindings,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Adds a new dynamic Firestore collection schema to the blueprint.
  SiteBlueprint addCollection(
    SiteBlueprint blueprint,
    FirestoreCollectionSchema collection,
  ) {
    final List<FirestoreCollectionSchema> next =
        List<FirestoreCollectionSchema>.from(blueprint.collections)
          ..add(collection);
    return blueprint.copyWith(
      collections: next,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Removes a dynamic Firestore collection schema by name.
  SiteBlueprint removeCollection(
    SiteBlueprint blueprint,
    String collectionName,
  ) {
    final List<FirestoreCollectionSchema> next = blueprint.collections
        .where((FirestoreCollectionSchema c) =>
            c.collectionName != collectionName)
        .toList();
    return blueprint.copyWith(
      collections: next,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Toggles "Modo Documento LaTeX / CV" across repeatable RAG sections, widgets, and bindings.
  SiteBlueprint updateRagLatexMode(
    SiteBlueprint blueprint, {
    required String sectionId,
    required String widgetId,
    required bool enabled,
  }) {
    final RagMode nextMode =
        enabled ? RagMode.latexDocument : RagMode.markdownAssistant;
    String? targetBindingId;

    final List<SpecialSectionSpec> nextSpecial =
        blueprint.specialSections.map((SpecialSectionSpec sec) {
      if (sec.sectionId != sectionId || sec.ragConfig == null) {
        return sec;
      }
      return sec.copyWith(
        ragConfig: sec.ragConfig!.copyWith(
          ragMode: nextMode,
          latexPdfMode: enabled,
        ),
      );
    }).toList();

    final List<SectionBlueprint> nextSections =
        blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      final List<WidgetBlueprint> nextWidgets =
          sec.widgets.map((WidgetBlueprint w) {
        if (w.widgetId != widgetId) {
          return w;
        }
        targetBindingId = w.bindingId;
        return w.copyWith(
          latexPdfMode: enabled,
          ragMode: nextMode,
        );
      }).toList();
      return sec.copyWith(widgets: nextWidgets);
    }).toList();

    final List<InferenceBinding> nextBindings =
        blueprint.inferenceBindings.map((InferenceBinding b) {
      if (b.widgetId == widgetId ||
          b.bindingId == targetBindingId ||
          b.sectionId == sectionId) {
        return b.copyWith(
          latexPdfMode: enabled,
          ragMode: nextMode,
        );
      }
      return b;
    }).toList();

    return blueprint.copyWith(
      specialSections: nextSpecial,
      sections: nextSections,
      inferenceBindings: nextBindings,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Toggles A/B comparison support on an Evaluator special section & binding.
  SiteBlueprint updateEvaluatorComparisonMode(
    SiteBlueprint blueprint, {
    required String sectionId,
    required bool supportsComparison,
  }) {
    final List<SpecialSectionSpec> nextSpecial =
        blueprint.specialSections.map((SpecialSectionSpec sec) {
      if (sec.sectionId != sectionId || sec.evaluatorConfig == null) {
        return sec;
      }
      return sec.copyWith(
        evaluatorConfig: sec.evaluatorConfig!.copyWith(
          supportsComparison: supportsComparison,
        ),
      );
    }).toList();

    final List<InferenceBinding> nextBindings =
        blueprint.inferenceBindings.map((InferenceBinding b) {
      if (b.sectionId != sectionId ||
          b.engineType != InferenceEngineType.decisionModel) {
        return b;
      }
      final EvaluatorInputSchema baseSchema =
          b.evaluatorInputSchema ?? const EvaluatorInputSchema();
      return b.copyWith(
        evaluatorInputSchema:
            baseSchema.copyWith(supportsComparison: supportsComparison),
      );
    }).toList();

    return blueprint.copyWith(
      specialSections: nextSpecial,
      inferenceBindings: nextBindings,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Inserts or replaces an individual catalog item inside a [SiteBlueprint].
  SiteBlueprint upsertCatalogItem(
    SiteBlueprint blueprint,
    CatalogItem item,
  ) {
    final List<CatalogItem> nextItems = <CatalogItem>[
      ...blueprint.catalogItems
          .where((CatalogItem existing) => existing.itemId != item.itemId),
      item,
    ];
    return blueprint.copyWith(
      catalogItems: nextItems,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Deletes an individual catalog item from a [SiteBlueprint].
  SiteBlueprint deleteCatalogItem(
    SiteBlueprint blueprint,
    String itemId,
  ) {
    final List<CatalogItem> nextItems = blueprint.catalogItems
        .where((CatalogItem existing) => existing.itemId != itemId)
        .toList();
    return blueprint.copyWith(
      catalogItems: nextItems,
      updatedAt: DateTime.now().toUtc(),
    );
  }
}
