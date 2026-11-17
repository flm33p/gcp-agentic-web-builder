import '../../data/models/openapi_models.dart';

/// Pre-configured blueprint seed matching one of the 4 PRD showcase websites.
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

  /// The 4 showcase sites described in `docs/PRD_MASTER.md` Section 1.2 & 7.
  static const List<PrdSiteTemplate> prdTemplates = <PrdSiteTemplate>[
    PrdSiteTemplate(
      id: 'portfolio',
      label: '1. Portfolio Profesional + CV RAG',
      subtitle: 'Colección projects (0 tokens) + Gemini RAG para adaptar CV en PDF (ES/EN).',
      request: PlanSiteRequest(
        siteId: 'portfolio',
        subdomain: 'portfolio',
        siteTitle: 'Portfolio Cloud & AI Architect',
        goalPrompt:
            'Portfolio técnico \$0/mes con colección projects filtrable en Firestore (0 tokens) y generador de CV en PDF adaptado mediante búsqueda vectorial RAG.',
        preferredTheme: StyleTheme.bento,
        plannerModelTier: ModelTier.low,
        plannerEffort: ReasoningEffort.high,
        preferredDecisionProvider: DecisionProvider.geminiDecisions,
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
      subtitle: 'Ingesta README/releases GitHub + galería de vídeos e imágenes en Cloud Storage CDN.',
      request: PlanSiteRequest(
        siteId: 'repo-landing',
        subdomain: 'repo-landing',
        siteTitle: 'Landing Open Source · GitHub + CDN',
        goalPrompt:
            'Landing page técnica para repositorio Open Source con sincronización de releases, galería multimedia desde GCS CDN y asistente RAG de documentación.',
        preferredTheme: StyleTheme.terminal,
        plannerModelTier: ModelTier.low,
        plannerEffort: ReasoningEffort.medium,
        preferredDecisionProvider: DecisionProvider.geminiDecisions,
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
      label: '3. Comparador de Portátiles (System 1)',
      subtitle: 'Semáforo calibrado Fuerte/Medio/Flojo con gemini-decision-1 / Clef / Jev a 0 output tokens.',
      request: PlanSiteRequest(
        siteId: 'laptop-comparator',
        subdomain: 'laptop-comparator',
        siteTitle: 'Comparador IA de Portátiles · Semáforo System 1',
        goalPrompt:
            'Comparador de hardware para portátiles usando modelos de decisión System 1 (gemini-decision-1 / Clef / Jev) con evaluación paralela y semáforo calibrado.',
        preferredTheme: StyleTheme.minimal,
        plannerModelTier: ModelTier.low,
        plannerEffort: ReasoningEffort.high,
        preferredDecisionProvider: DecisionProvider.geminiDecisions,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'laptop-rubric',
            sourceType: SourceType.rawText,
            uriOrRef: 'inline://laptop-evaluation-rubric',
            title: 'Rúbrica Técnica CPU / RAM / GPU / Batería',
            metadata: <String, String>{
              'content':
                  'Strong: RTX 4070+, 32GB+ RAM, OLED/120Hz. Medium: 16GB RAM, integrated/entry dGPU. Weak: <=8GB RAM, HDD, Celeron.',
            },
          ),
        ],
      ),
    ),
    PrdSiteTemplate(
      id: 'ai-news',
      label: '4. Portal de Novedades IA (SHA-256)',
      subtitle: 'Extractor markdown.new diario + detector delta ETag/SHA-256 en colección news.',
      request: PlanSiteRequest(
        siteId: 'ai-news',
        subdomain: 'ai-news',
        siteTitle: 'Radar de Novedades IA · SHA-256',
        goalPrompt:
            'Portal automatizado de novedades IA (news) usando markdown.new con detección de cambios ETag + SHA-256 sin recalcular embeddings sin cambios.',
        preferredTheme: StyleTheme.brutalist,
        plannerModelTier: ModelTier.low,
        plannerEffort: ReasoningEffort.low,
        preferredDecisionProvider: DecisionProvider.cloudflareClef,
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
  ];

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

  /// Updates section storage strategy and keeps child widgets aligned if needed.
  SiteBlueprint updateSectionStorageStrategy(
    SiteBlueprint blueprint,
    String sectionId,
    StorageStrategy strategy,
  ) {
    final List<SectionBlueprint> updatedSections = blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      return sec.copyWith(storageStrategy: strategy);
    }).toList();
    return blueprint.copyWith(
      sections: updatedSections,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Toggles sandboxed iframe permission for a planned section.
  SiteBlueprint updateSectionSandboxHtml(
    SiteBlueprint blueprint,
    String sectionId,
    bool allowed,
  ) {
    final List<SectionBlueprint> updatedSections = blueprint.sections.map((SectionBlueprint sec) {
      if (sec.sectionId != sectionId) {
        return sec;
      }
      return sec.copyWith(sandboxHtmlAllowed: allowed);
    }).toList();
    return blueprint.copyWith(
      sections: updatedSections,
      updatedAt: DateTime.now().toUtc(),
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
      InferenceEngineType.scheduledExtractor => StorageStrategy.firestoreCollection,
    };

    String? targetBindingId;
    final List<SectionBlueprint> updatedSections = blueprint.sections.map((SectionBlueprint sec) {
      final List<WidgetBlueprint> updatedWidgets = sec.widgets.map((WidgetBlueprint w) {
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
      InferenceEngineType.databaseOnly => PrimaryProviderConstants.firestoreNative,
      InferenceEngineType.decisionModel => DecisionProvider.geminiDecisions.value,
      InferenceEngineType.generativeRag => GenerativeProvider.geminiAiStudio.value,
      InferenceEngineType.scheduledExtractor => GenerativeProvider.geminiAiStudio.value,
    };

    final List<InferenceBinding> updatedBindings =
        blueprint.inferenceBindings.map((InferenceBinding b) {
      if (b.widgetId != widgetId && b.bindingId != targetBindingId) {
        return b;
      }
      return b.copyWith(
        engineType: engineType,
        primaryProvider: defaultProvider,
        modelName: defaultModelForProvider(
          providerId: defaultProvider,
          tier: b.modelTier,
        ),
        reasoningEffort: ReasoningEffort.medium,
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
    if (sanitized.engineType != InferenceEngineType.databaseOnly &&
        sanitized.engineType != InferenceEngineType.decisionModel) {
      final List<ReasoningEffort> allowed = allowedEffortsForModel(
        modelName: sanitized.modelName,
        modelTier: sanitized.modelTier,
      );
      if (!allowed.contains(sanitized.reasoningEffort)) {
        sanitized = sanitized.copyWith(reasoningEffort: ReasoningEffort.high);
      }
      validateModelAndEffort(
        modelName: sanitized.modelName,
        modelTier: sanitized.modelTier,
        reasoningEffort: sanitized.reasoningEffort,
      );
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
        List<FirestoreCollectionSchema>.from(blueprint.collections)..add(collection);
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
        .where((FirestoreCollectionSchema c) => c.collectionName != collectionName)
        .toList();
    return blueprint.copyWith(
      collections: next,
      updatedAt: DateTime.now().toUtc(),
    );
  }
}
