import 'dart:convert';
import 'dart:typed_data';

import '../models/openapi_models.dart';
import '../services/admin_api_client.dart';
import '../services/auth_service.dart';

/// Uploaded asset descriptor linking a GCS Signed URL upload to a site's media catalogue.
class UploadedMediaRecord {
  const UploadedMediaRecord({
    required this.asset,
    required this.filename,
    required this.uploadedAt,
    required this.directGcsUpload,
  });

  final MediaAssetRef asset;
  final String filename;
  final DateTime uploadedAt;
  final bool directGcsUpload;
}

/// Single source of truth coordinating FastAPI REST calls and offline demo fallback.
class AdminRepository {
  AdminRepository({
    required AdminApiClient apiClient,
    required AuthService authService,
  })  : _apiClient = apiClient,
        _authService = authService;

  final AdminApiClient _apiClient;
  final AuthService _authService;

  final Map<String, SiteBlueprint> _cachedBlueprints = <String, SiteBlueprint>{};
  final Map<String, SiteSpec> _cachedSpecs = <String, SiteSpec>{};
  final Map<String, List<UploadedMediaRecord>> _siteMedia =
      <String, List<UploadedMediaRecord>>{};
  final List<SiteSummary> _demoSites = <SiteSummary>[
    SiteSummary(
      siteId: 'portfolio',
      subdomain: 'portfolio',
      siteTitle: 'Portfolio Cloud & AI Architect',
      status: SiteStatus.published,
      theme: StyleTheme.bento,
      lastSyncedAt: DateTime.utc(2026, 11, 17, 10, 30),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
    SiteSummary(
      siteId: 'repo-landing',
      subdomain: 'repo-landing',
      siteTitle: 'Landing Open Source · GitHub + CDN',
      status: SiteStatus.published,
      theme: StyleTheme.terminal,
      lastSyncedAt: DateTime.utc(2026, 11, 17, 11, 0),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
    SiteSummary(
      siteId: 'laptop-comparator',
      subdomain: 'laptop-comparator',
      siteTitle: 'Comparador IA de Portátiles · System 1',
      status: SiteStatus.published,
      theme: StyleTheme.minimal,
      lastSyncedAt: DateTime.utc(2026, 11, 17, 11, 15),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
    SiteSummary(
      siteId: 'ai-news',
      subdomain: 'ai-news',
      siteTitle: 'Radar de Novedades IA · SHA-256',
      status: SiteStatus.planned,
      theme: StyleTheme.brutalist,
      lastSyncedAt: null,
      publishedVersion: null,
      estimatedMonthlyCostUsd: 0.0,
    ),
  ];

  int _demoControlRequests = 14;
  int _demoDataRequests = 312;

  AdminSession _requireSession() {
    final AdminSession? session = _authService.session;
    if (session == null) {
      throw const AdminApiException(
        statusCode: 401,
        message: 'Debes iniciar sesión como Administrador antes de operar el Control Plane.',
        errorCode: 'unauthenticated_admin',
      );
    }
    return session;
  }

  List<UploadedMediaRecord> mediaForSite(String siteId) =>
      List<UploadedMediaRecord>.unmodifiable(_siteMedia[siteId] ?? const <UploadedMediaRecord>[]);

  SiteBlueprint? cachedBlueprintFor(String siteId) => _cachedBlueprints[siteId];

  Future<HealthResponse> getHealth() async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      return _buildDemoHealth();
    }
    return _apiClient.fetchHealth(session.backendBaseUrl);
  }

  Future<ListSitesResponse> listSites() async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      return ListSitesResponse(
        sites: List<SiteSummary>.unmodifiable(_demoSites),
        total: _demoSites.length,
      );
    }
    return _apiClient.listSites(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
    );
  }

  Future<PlanSiteResponse> planSite(PlanSiteRequest request) async {
    validateModelAndEffort(
      modelName: request.plannerModel,
      modelTier: request.plannerModelTier,
      reasoningEffort: request.plannerEffort,
    );
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoControlRequests += 1;
      final PlanSiteResponse demo = _buildDemoPlan(request);
      _cachedBlueprints[request.siteId] = demo.blueprint;
      _upsertDemoSummary(
        siteId: request.siteId,
        subdomain: request.subdomain,
        siteTitle: request.siteTitle,
        status: SiteStatus.planned,
        theme: request.preferredTheme,
      );
      return demo;
    }

    final PlanSiteResponse response = await _apiClient.planSite(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      request: request,
    );
    _cachedBlueprints[request.siteId] = response.blueprint;
    return response;
  }

  Future<BuildSiteResponse> buildSite(BuildSiteRequest request) async {
    for (final InferenceBinding binding in request.blueprint.inferenceBindings) {
      if (binding.engineType != InferenceEngineType.databaseOnly &&
          binding.engineType != InferenceEngineType.decisionModel) {
        validateModelAndEffort(
          modelName: binding.modelName,
          modelTier: binding.modelTier,
          reasoningEffort: binding.reasoningEffort,
        );
      }
    }

    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoControlRequests += 1;
      final BuildSiteResponse demo = _buildDemoSite(request);
      _cachedBlueprints[request.blueprint.siteId] = request.blueprint;
      _cachedSpecs[request.blueprint.siteId] = demo.siteSpec;
      _upsertDemoSummary(
        siteId: request.blueprint.siteId,
        subdomain: request.blueprint.subdomain,
        siteTitle: request.blueprint.siteTitle,
        status: demo.siteSpec.status,
        theme: demo.siteSpec.designTokens.theme,
        publishedVersion: demo.siteSpec.version,
        lastSyncedAt: DateTime.now().toUtc(),
      );
      return demo;
    }

    final BuildSiteResponse response = await _apiClient.buildSite(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      request: request,
    );
    _cachedBlueprints[request.blueprint.siteId] = request.blueprint;
    _cachedSpecs[request.blueprint.siteId] = response.siteSpec;
    return response;
  }

  Future<SyncSiteResponse> syncSite(
    String siteId, {
    bool force = false,
    List<String> sourceIds = const <String>[],
  }) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoControlRequests += 1;
      final DateTime now = DateTime.now().toUtc();
      return SyncSiteResponse(
        siteId: siteId,
        checkedSources: 3,
        updatedSources: force ? 2 : 1,
        skippedUnchanged: force ? 1 : 2,
        embeddingsRecomputed: force ? 6 : 2,
        syncedAt: now,
      );
    }

    return _apiClient.syncSite(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      siteId: siteId,
      request: SyncSiteRequest(force: force, sourceIds: sourceIds),
    );
  }

  /// Requests a GCS V4 Signed URL and performs a direct binary PUT without saturating Cloud Run.
  Future<UploadedMediaRecord> uploadMediaViaSignedUrl({
    required String siteId,
    required String filename,
    required String contentType,
    required Uint8List bytes,
    String altTextEs = '',
    String altTextEn = '',
    bool skipPutInDemo = false,
  }) async {
    final AdminSession session = _requireSession();
    if (bytes.isEmpty) {
      throw ArgumentError('El archivo multimedia no puede estar vacío.');
    }

    final SignedUrlRequest signedReq = SignedUrlRequest(
      siteId: siteId,
      files: <SignedUrlFileItem>[
        SignedUrlFileItem(
          filename: filename,
          contentType: contentType,
          sizeBytes: bytes.length,
        ),
      ],
    );

    SignedUrlUploadTarget target;
    bool directUploadExecuted = false;

    if (session.demoMode || skipPutInDemo) {
      final String assetId = 'asset_${DateTime.now().millisecondsSinceEpoch}';
      final String safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final String path = 'sites/$siteId/media/$assetId-$safeName';
      target = SignedUrlUploadTarget(
        assetId: assetId,
        filename: safeName,
        gcsObjectPath: path,
        uploadUrl:
            'https://storage.googleapis.com/local-media-bucket/$path?X-Goog-Algorithm=GOOG4-RSA-SHA256&X-Goog-Expires=900',
        publicCdnUrl: 'https://storage.googleapis.com/local-media-bucket/$path',
      );
    } else {
      final SignedUrlResponse signedResp = await _apiClient.generateSignedUrls(
        baseUrl: session.backendBaseUrl,
        bearerToken: session.bearerToken,
        oauthJwt: session.oauthJwt,
        request: signedReq,
      );
      target = signedResp.targets.first;
      await _apiClient.uploadBytesToSignedUrl(
        uploadUrl: target.uploadUrl,
        contentType: contentType,
        bytes: bytes,
      );
      directUploadExecuted = true;
    }

    final MediaAssetRef ref = MediaAssetRef(
      assetId: target.assetId,
      gcsObjectPath: target.gcsObjectPath,
      cdnUrl: target.publicCdnUrl,
      mimeType: contentType,
      sizeBytes: bytes.length,
      altTextEs: altTextEs,
      altTextEn: altTextEn,
    );
    final UploadedMediaRecord record = UploadedMediaRecord(
      asset: ref,
      filename: target.filename,
      uploadedAt: DateTime.now().toUtc(),
      directGcsUpload: directUploadExecuted,
    );
    _siteMedia.putIfAbsent(siteId, () => <UploadedMediaRecord>[]).add(record);
    return record;
  }

  Future<ChaosTriggerResponse> triggerChaos500({
    String reason = 'admin-panel-chaos-test',
    bool notifyTelegram = true,
  }) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      return ChaosTriggerResponse(
        triggered: true,
        reason: reason,
        timestamp: DateTime.now().toUtc(),
      );
    }
    return _apiClient.triggerChaos500(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      request: ChaosTriggerRequest(reason: reason, notifyTelegram: notifyTelegram),
    );
  }

  Future<SiteSpec> getPublishedSiteSpec(String siteId) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      return _cachedSpecs[siteId] ?? _buildDemoSiteSpecFromId(siteId);
    }
    final SiteSpec spec = await _apiClient.getPublishedSiteSpec(
      baseUrl: session.backendBaseUrl,
      siteId: siteId,
    );
    _cachedSpecs[siteId] = spec;
    return spec;
  }

  Future<Uint8List> exportSiteZip(String siteId) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final SiteSpec spec = _cachedSpecs[siteId] ?? _buildDemoSiteSpecFromId(siteId);
      final List<int> payload = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(spec.toJson()),
      );
      return Uint8List.fromList(payload);
    }
    return _apiClient.downloadSiteZip(
      baseUrl: session.backendBaseUrl,
      siteId: siteId,
    );
  }

  void _upsertDemoSummary({
    required String siteId,
    required String subdomain,
    required String siteTitle,
    required SiteStatus status,
    required StyleTheme theme,
    int? publishedVersion,
    DateTime? lastSyncedAt,
  }) {
    final int idx = _demoSites.indexWhere((SiteSummary s) => s.siteId == siteId);
    final SiteSummary summary = SiteSummary(
      siteId: siteId,
      subdomain: subdomain,
      siteTitle: siteTitle,
      status: status,
      theme: theme,
      publishedVersion: publishedVersion ?? (idx >= 0 ? _demoSites[idx].publishedVersion : null),
      lastSyncedAt: lastSyncedAt ?? (idx >= 0 ? _demoSites[idx].lastSyncedAt : null),
      estimatedMonthlyCostUsd: 0.0,
    );
    if (idx >= 0) {
      _demoSites[idx] = summary;
    } else {
      _demoSites.insert(0, summary);
    }
  }

  HealthResponse _buildDemoHealth() {
    return HealthResponse(
      status: 'ok',
      service: 'gcp-agentic-web-builder-backend',
      version: '0.1.0',
      environment: 'demo-offline',
      useVertexAi: false,
      providers: const <ProviderHealthStatus>[
        ProviderHealthStatus(
          providerId: 'gemini_decisions',
          systemTier: 'system_1',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        ProviderHealthStatus(
          providerId: 'cloudflare_clef',
          systemTier: 'system_1',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        ProviderHealthStatus(
          providerId: 'jev_api',
          systemTier: 'system_1',
          configured: false,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        ProviderHealthStatus(
          providerId: 'gemini_ai_studio',
          systemTier: 'system_2',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        ProviderHealthStatus(
          providerId: 'ollama_local',
          systemTier: 'system_2',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
      ],
      controlPlaneQuota: QuotaPlaneSnapshot(
        plane: InferencePlane.controlPlane,
        totalRequests: _demoControlRequests,
        cacheHits: 4,
        rateLimitedRequests: 0,
        totalInputTokens: 8420,
        totalOutputTokens: 1960,
      ),
      dataPlaneQuota: QuotaPlaneSnapshot(
        plane: InferencePlane.dataPlane,
        totalRequests: _demoDataRequests,
        cacheHits: 198,
        rateLimitedRequests: 3,
        totalInputTokens: 42150,
        totalOutputTokens: 6120,
      ),
      timestamp: DateTime.now().toUtc(),
    );
  }

  PlanSiteResponse _buildDemoPlan(PlanSiteRequest request) {
    final DateTime now = DateTime.now().toUtc();
    final bool isNews = request.sources.any((ContextSource s) => s.sourceType == SourceType.markdownUrl) &&
        request.goalPrompt.toLowerCase().contains('news');
    final String colName = isNews ? 'news' : 'projects';
    final String ragIndexId = '${request.siteId}-rag-primary';
    final String dbBindingId = '${request.siteId}-binding-db';
    final String decBindingId = '${request.siteId}-binding-decision';
    final String ragBindingId = '${request.siteId}-binding-rag';

    final String decModel = switch (request.preferredDecisionProvider) {
      DecisionProvider.geminiDecisions => 'gemini-decision-1',
      DecisionProvider.cloudflareClef => '@cf/clef/clef-flash',
      DecisionProvider.jevApi => 'jev-decision-v1',
      DecisionProvider.calibratedFallback => 'calibrated-rubric-fallback-v1',
    };
    final String genModel = request.plannerModel ??
        switch (request.plannerModelTier) {
          ModelTier.low => 'gemini-4-hydrogen',
          ModelTier.mid => 'gemini-4-argon',
          ModelTier.high => 'gemini-4-carbon',
        };

    final SiteBlueprint blueprint = SiteBlueprint(
      blueprintId: 'bp-${request.siteId}-demo',
      siteId: request.siteId,
      subdomain: request.subdomain,
      siteTitle: request.siteTitle,
      siteDescription: request.goalPrompt,
      recommendedTheme: request.preferredTheme,
      supportedLocales: request.supportedLocales,
      defaultLocale: request.supportedLocales.first,
      sources: request.sources,
      collections: <FirestoreCollectionSchema>[
        FirestoreCollectionSchema(
          collectionName: colName,
          firestorePathTemplate: 'sites/${request.siteId}/collections/$colName',
          purpose: 'Zero-token filterable item catalog served directly from Firestore.',
          fields: const <CollectionFieldSpec>[
            CollectionFieldSpec(
              name: 'title',
              fieldType: CollectionFieldType.string,
              filterable: true,
              sortable: true,
              description: 'Primary item headline',
            ),
            CollectionFieldSpec(
              name: 'tags',
              fieldType: CollectionFieldType.stringArray,
              filterable: true,
              description: 'Filterable technology or category tags',
            ),
            CollectionFieldSpec(
              name: 'summary',
              fieldType: CollectionFieldType.string,
              description: 'Concise bilingual description',
            ),
          ],
        ),
      ],
      ragIndexes: <RagIndexConfig>[
        RagIndexConfig(
          indexId: ragIndexId,
          collectionName: 'rag_chunks',
          sourceIds: request.sources.map((ContextSource s) => s.sourceId).toList(),
        ),
      ],
      sections: <SectionBlueprint>[
        SectionBlueprint(
          sectionId: 'sec-catalog',
          order: 0,
          titleEs: 'Catálogo Estructurado',
          titleEn: 'Structured Catalog',
          layoutVariant: 'bento-grid',
          storageStrategy: StorageStrategy.firestoreCollection,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'catalog-grid',
              widgetType: 'FilterableCardGrid',
              titleEs: 'Tarjetas Filtrables',
              titleEn: 'Filterable Cards',
              storageStrategy: StorageStrategy.firestoreCollection,
              engineType: InferenceEngineType.databaseOnly,
              bindingId: dbBindingId,
              collectionName: colName,
              rationale: 'Structured items filtered at 0 AI tokens directly via Firestore.',
            ),
          ],
        ),
        SectionBlueprint(
          sectionId: 'sec-decision',
          order: 1,
          titleEs: 'Evaluador Instantáneo (System 1)',
          titleEn: 'Instant Evaluator (System 1)',
          layoutVariant: 'split-panel',
          storageStrategy: StorageStrategy.staticCdn,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'system1-evaluator',
              widgetType: 'SemaphoreEvaluator',
              titleEs: 'Semáforo Calibrado',
              titleEn: 'Calibrated Semaphore',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.decisionModel,
              bindingId: decBindingId,
              rationale:
                  'Uses single-pass Decision Model (${request.preferredDecisionProvider.value}) with 0 output tokens.',
            ),
          ],
        ),
        SectionBlueprint(
          sectionId: 'sec-rag',
          order: 2,
          titleEs: 'Asistente Documental RAG (System 2)',
          titleEn: 'Document RAG Assistant (System 2)',
          layoutVariant: 'interactive-island',
          storageStrategy: StorageStrategy.firestoreVectorRag,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'rag-assistant',
              widgetType: 'RagSynthesisBox',
              titleEs: 'Síntesis Adaptada',
              titleEn: 'Tailored Synthesis',
              storageStrategy: StorageStrategy.firestoreVectorRag,
              engineType: InferenceEngineType.generativeRag,
              bindingId: ragBindingId,
              ragIndexId: ragIndexId,
              rationale: 'Synthesizes personalized output grounded in Firestore Vector Search.',
            ),
          ],
        ),
      ],
      inferenceBindings: <InferenceBinding>[
        InferenceBinding(
          bindingId: dbBindingId,
          widgetId: 'catalog-grid',
          engineType: InferenceEngineType.databaseOnly,
          primaryProvider: PrimaryProviderConstants.firestoreNative,
          modelName: 'firestore-query-v1',
          ragCollection: colName,
        ),
        InferenceBinding(
          bindingId: decBindingId,
          widgetId: 'system1-evaluator',
          engineType: InferenceEngineType.decisionModel,
          primaryProvider: request.preferredDecisionProvider.value,
          modelName: decModel,
          decisionQuestions: const <DecisionQuestionSpec>[
            DecisionQuestionSpec(
              questionId: 'overall_fit',
              type: DecisionQuestionType.score,
              instructions: 'Rate the evaluated item quality/fit against the user rubric.',
              scoreCriteria: <String>[
                'Weak / below baseline criteria',
                'Medium / balanced trade-offs',
                'Strong / exceeds baseline criteria',
              ],
            ),
          ],
        ),
        InferenceBinding(
          bindingId: ragBindingId,
          widgetId: 'rag-assistant',
          engineType: InferenceEngineType.generativeRag,
          primaryProvider:
              (request.plannerProvider ?? GenerativeProvider.geminiAiStudio).value,
          modelName: genModel,
          modelTier: request.plannerModelTier,
          reasoningEffort: request.plannerEffort,
          allowVisitorByok: true,
          ragCollection: 'rag_chunks',
        ),
      ],
      plannerRationale:
          'Arquitectura híbrida \$0/mes para "${request.siteTitle}": colección Firestore "$colName" a 0 tokens, System 1 (${request.preferredDecisionProvider.value}) a 0 output tokens y System 2 ($genModel) sobre Firestore Vector Search.',
      createdAt: now,
      updatedAt: now,
    );

    return PlanSiteResponse(
      blueprint: blueprint,
      plannerProviderUsed: request.plannerProvider ?? GenerativeProvider.geminiAiStudio,
      latencyMs: 64.2,
    );
  }

  BuildSiteResponse _buildDemoSite(BuildSiteRequest request) {
    final SiteBlueprint bp = request.blueprint;
    final List<PageSectionSpec> sections = bp.sections.map((SectionBlueprint sec) {
      return PageSectionSpec(
        sectionId: sec.sectionId,
        order: sec.order,
        titleI18n: <String, String>{'es': sec.titleEs, 'en': sec.titleEn},
        layoutVariant: sec.layoutVariant,
        components: sec.widgets.map((WidgetBlueprint w) {
          return ComponentSpec(
            componentId: 'comp-${w.widgetId}',
            widgetId: w.widgetId,
            componentKind: w.widgetType,
            engineType: w.engineType,
            bindingId: w.bindingId,
            collectionName: w.collectionName,
            props: <String, dynamic>{
              'title_es': w.titleEs,
              'title_en': w.titleEn,
            },
          );
        }).toList(),
      );
    }).toList();

    final List<MediaAssetRef> media = (_siteMedia[bp.siteId] ?? const <UploadedMediaRecord>[])
        .map((UploadedMediaRecord r) => r.asset)
        .toList();

    final SiteSpec spec = SiteSpec(
      specId: 'spec-${bp.siteId}-v1',
      siteId: bp.siteId,
      blueprintId: bp.blueprintId,
      subdomain: bp.subdomain,
      customDomain: request.customDomain,
      status: request.publishImmediately ? SiteStatus.published : SiteStatus.planned,
      supportedLocales: bp.supportedLocales,
      defaultLocale: bp.defaultLocale,
      designTokens: DesignTokens(theme: bp.recommendedTheme),
      pages: <PageSpec>[
        PageSpec(
          pageId: 'page-home',
          slug: '/',
          titleI18n: <String, String>{'es': bp.siteTitle, 'en': bp.siteTitle},
          metaDescriptionI18n: <String, String>{
            'es': bp.siteDescription,
            'en': bp.siteDescription,
          },
          sections: sections,
        ),
      ],
      collections: bp.collections,
      ragIndexes: bp.ragIndexes,
      inferenceBindings: bp.inferenceBindings,
      mediaCatalogue: media,
      i18nDictionary: <String, Map<String, String>>{
        'es': <String, String>{'site_title': bp.siteTitle},
        'en': <String, String>{'site_title': bp.siteTitle},
      },
      publishedAt: DateTime.now().toUtc(),
    );

    return BuildSiteResponse(
      siteSpec: spec,
      collectionsProvisioned: bp.collections.map((FirestoreCollectionSchema c) => c.collectionName).toList(),
      ragIndexesConfigured: bp.ragIndexes.map((RagIndexConfig r) => r.indexId).toList(),
      telegramNotified: true,
    );
  }

  SiteSpec _buildDemoSiteSpecFromId(String siteId) {
    final SiteSummary found = _demoSites.firstWhere(
      (SiteSummary s) => s.siteId == siteId,
      orElse: () => _demoSites.first,
    );
    return SiteSpec(
      specId: 'spec-${found.siteId}-v1',
      siteId: found.siteId,
      blueprintId: 'bp-${found.siteId}',
      subdomain: found.subdomain,
      status: found.status,
      designTokens: DesignTokens(theme: found.theme),
      publishedAt: DateTime.now().toUtc(),
    );
  }
}
