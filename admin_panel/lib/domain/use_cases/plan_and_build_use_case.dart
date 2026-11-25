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

  /// Adds a unified global context source and synchronizes RAG index source IDs.
  SiteBlueprint addGlobalSource(
    SiteBlueprint blueprint,
    ContextSource source,
  ) {
    final List<ContextSource> nextSources = <ContextSource>[
      ...blueprint.sources.where(
        (ContextSource existing) => existing.sourceId != source.sourceId,
      ),
      source,
    ];
    final List<String> nextIds =
        nextSources.map((ContextSource s) => s.sourceId).toList();
    final List<RagIndexConfig> nextRag = blueprint.ragIndexes
        .map((RagIndexConfig r) => r.copyWith(sourceIds: nextIds))
        .toList();
    return blueprint.copyWith(
      sources: nextSources,
      ragIndexes: nextRag,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Removes a unified global context source and synchronizes RAG index source IDs.
  SiteBlueprint removeGlobalSource(
    SiteBlueprint blueprint,
    String sourceId,
  ) {
    final List<ContextSource> nextSources = blueprint.sources
        .where((ContextSource s) => s.sourceId != sourceId)
        .toList();
    final List<String> nextIds =
        nextSources.map((ContextSource s) => s.sourceId).toList();
    final List<RagIndexConfig> nextRag = blueprint.ragIndexes
        .map((RagIndexConfig r) => r.copyWith(sourceIds: nextIds))
        .toList();
    return blueprint.copyWith(
      sources: nextSources,
      ragIndexes: nextRag,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Toggles whether a unified global source participates in ETag/SHA-256 sync.
  SiteBlueprint toggleGlobalSourceSync(
    SiteBlueprint blueprint,
    String sourceId,
    bool syncEnabled,
  ) {
    final List<ContextSource> nextSources = blueprint.sources
        .map(
          (ContextSource s) => s.sourceId == sourceId
              ? s.copyWith(syncEnabled: syncEnabled)
              : s,
        )
        .toList();
    return blueprint.copyWith(
      sources: nextSources,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  /// Toggles "Modo Documento LaTeX / CV" on a RAG widget and its inference binding.
  SiteBlueprint updateRagLatexMode(
    SiteBlueprint blueprint, {
    required String sectionId,
    required String widgetId,
    required bool enabled,
  }) {
    final RagMode nextMode =
        enabled ? RagMode.latexDocument : RagMode.markdownAssistant;
    String? targetBindingId;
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
      if (b.widgetId == widgetId || b.bindingId == targetBindingId) {
        return b.copyWith(
          latexPdfMode: enabled,
          ragMode: nextMode,
        );
      }
      return b;
    }).toList();

    return blueprint.copyWith(
      sections: nextSections,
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
}
