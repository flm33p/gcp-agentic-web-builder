import 'dart:convert';

import 'package:flutter/foundation.dart';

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
        _authService = authService {
    _seedDemoPlans();
  }

  final AdminApiClient _apiClient;
  final AuthService _authService;

  final ValueNotifier<int> settingsVersion = ValueNotifier<int>(0);
  final Map<String, SiteBlueprint> _cachedBlueprints = <String, SiteBlueprint>{};
  final Map<String, SiteBlueprint> _demoPlans = <String, SiteBlueprint>{};
  final Map<String, SiteSpec> _cachedSpecs = <String, SiteSpec>{};
  final Map<String, List<UploadedMediaRecord>> _siteMedia =
      <String, List<UploadedMediaRecord>>{};
  int _demoCopyCounter = 0;

  final List<SiteSummary> _demoSites = <SiteSummary>[
    SiteSummary(
      siteId: 'portfolio',
      blueprintId: 'bp-portfolio-demo',
      subdomain: 'portfolio',
      siteTitle: 'Portfolio Cloud & AI Architect',
      status: SiteStatus.published,
      theme: StyleTheme.bento,
      deploymentTarget: DeploymentTarget.hybridLoadBalanced,
      isRootPortfolio: true,
      maintenanceMode: false,
      liveUrls: const <String>[
        'https://flm33p.com',
        'https://www.flm33p.com',
        'https://awb-web-engine-demo.run.app/sites/portfolio',
      ],
      lastSyncedAt: DateTime.utc(2026, 11, 17, 10, 30),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
    SiteSummary(
      siteId: 'repo-landing',
      blueprintId: 'bp-repo-landing-demo',
      subdomain: 'repo-landing',
      siteTitle: 'Landing Open Source · GitHub + CDN',
      status: SiteStatus.published,
      theme: StyleTheme.terminal,
      deploymentTarget: DeploymentTarget.gcpPrimary,
      isRootPortfolio: false,
      maintenanceMode: false,
      liveUrls: const <String>[
        'https://awb-web-engine-demo.run.app/sites/repo-landing',
      ],
      lastSyncedAt: DateTime.utc(2026, 11, 17, 11, 0),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
    SiteSummary(
      siteId: 'laptop-comparator',
      blueprintId: 'bp-laptop-comparator-demo',
      subdomain: 'laptop-comparator',
      siteTitle: 'Comparador IA de Portátiles · Decisión',
      status: SiteStatus.published,
      theme: StyleTheme.minimal,
      deploymentTarget: DeploymentTarget.gcpPrimary,
      isRootPortfolio: false,
      maintenanceMode: false,
      liveUrls: const <String>[
        'https://awb-web-engine-demo.run.app/sites/laptop-comparator',
      ],
      lastSyncedAt: DateTime.utc(2026, 11, 17, 11, 15),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
    SiteSummary(
      siteId: 'ai-news',
      blueprintId: 'bp-ai-news-demo',
      subdomain: 'ai-news',
      siteTitle: 'Radar de Novedades IA · SHA-256',
      status: SiteStatus.published,
      theme: StyleTheme.brutalist,
      deploymentTarget: DeploymentTarget.gcpPrimary,
      isRootPortfolio: false,
      maintenanceMode: true,
      liveUrls: const <String>[
        'https://awb-web-engine-demo.run.app/sites/ai-news',
      ],
      lastSyncedAt: DateTime.utc(2026, 11, 17, 11, 30),
      publishedVersion: 1,
      estimatedMonthlyCostUsd: 0.0,
    ),
  ];

  AdminSettingsPayload _demoSettings = const AdminSettingsPayload(
    defaultSecretStorage: SecretStorageTarget.firestoreAes256Gcm,
    enabledGenerativeProviders: <GenerativeProvider>[
      GenerativeProvider.geminiAiStudio,
      GenerativeProvider.vertexAi,
      GenerativeProvider.ollamaLocal,
      GenerativeProvider.byokOpenaiCompatible,
    ],
    enabledDecisionProviders: <DecisionProvider>[
      DecisionProvider.geminiDecisions,
      DecisionProvider.cloudflareClef,
      DecisionProvider.jevApi,
      DecisionProvider.ollamaLocal,
      DecisionProvider.calibratedFallback,
    ],
    defaultCreationProvider: GenerativeProvider.geminiAiStudio,
    defaultCreationModel: 'gemini-4-hydrogen',
    defaultCreationEffort: ReasoningEffort.high,
    defaultRagProvider: GenerativeProvider.geminiAiStudio,
    defaultRagModel: 'gemini-4-hydrogen',
    defaultRagEffort: ReasoningEffort.medium,
    defaultDecisionProvider: DecisionProvider.geminiDecisions,
    defaultDecisionModel: 'gemini-decision-1',
    useVertexAi: false,
    demoPanelIsolatedNetwork: true,
    dataPlaneRateLimitPerMin: 30,
    ollamaBaseUrl: 'http://localhost:11434',
    ollamaDefaultModel: 'gemma3:4b',
    byokOpenaiBaseUrl: 'https://api.openai.com/v1/chat/completions',
    byokDefaultModel: 'gpt-6-luna',
    jevApiUrl: 'https://api.jev.ai/v1/decide',
  );

  final Map<SecretProviderKey, SecretStatusItem> _demoSecrets =
      <SecretProviderKey, SecretStatusItem>{};
  List<SecretStatusItem> _cachedSecrets = const <SecretStatusItem>[];
  CapabilityReadiness _cachedReadiness = const CapabilityReadiness(
    publicBaseDomain: 'flm33p.com',
  );
  bool _hasLoadedSettings = false;
  final Map<String, EndpointProbeResponse> _probeCache =
      <String, EndpointProbeResponse>{};

  int _demoControlRequests = 14;
  final int _demoDataRequests = 312;

  AdminSettingsPayload get cachedSettings => _demoSettings;
  List<SecretStatusItem> get cachedSecrets =>
      List<SecretStatusItem>.unmodifiable(_cachedSecrets);
  CapabilityReadiness get cachedReadiness => _cachedReadiness;
  bool get hasLoadedSettings => _hasLoadedSettings;
  bool get isDemoSession => _authService.session?.demoMode ?? false;

  bool isSecretConfigured(SecretProviderKey key) {
    for (final SecretStatusItem item in _cachedSecrets) {
      if (item.secretKey == key) {
        return item.configured && !item.expired;
      }
    }
    final SecretStatusItem? demoItem = _demoSecrets[key];
    return demoItem != null && demoItem.configured && !demoItem.expired;
  }

  void _seedDemoPlans() {
    for (final SiteSummary site in _demoSites) {
      final PlanSiteResponse planResp = _buildDemoPlan(
        PlanSiteRequest(
          siteId: site.siteId,
          subdomain: site.subdomain,
          siteTitle: site.siteTitle,
          goalPrompt: 'Arquitectura inicial para ${site.siteTitle}.',
          preferredTheme: site.theme,
          deploymentTarget: site.deploymentTarget,
        ),
        fixedBlueprintId: site.blueprintId ?? 'bp-${site.siteId}-demo',
      );
      _demoPlans[planResp.blueprint.blueprintId] = planResp.blueprint;
      _cachedBlueprints[site.siteId] = planResp.blueprint;
    }
  }

  EndpointProbeResponse? lastProbeFor(String provider) =>
      _probeCache[provider.trim().toLowerCase()];

  /// Returns discovered models for [provider] from the latest endpoint probe,
  /// or realistic endpoint-tailored defaults with per-model allowed efforts.
  List<DiscoveredModelInfo> catalogForProvider(String provider) {
    final String key = provider.trim().toLowerCase();
    final EndpointProbeResponse? cached = _probeCache[key];
    if (cached != null && cached.models.isNotEmpty) {
      return cached.models;
    }
    return _defaultCatalogForProvider(key, _demoSettings);
  }

  /// Resolves allowed [ReasoningEffort] values for a specific endpoint + model.
  List<ReasoningEffort> supportedEffortsFor({
    required String provider,
    String? modelName,
    ModelTier modelTier = ModelTier.low,
  }) {
    final List<DiscoveredModelInfo> catalog = catalogForProvider(provider);
    if (modelName != null && modelName.trim().isNotEmpty) {
      for (final DiscoveredModelInfo info in catalog) {
        if (info.modelId == modelName.trim() &&
            info.supportedEfforts.isNotEmpty) {
          return info.supportedEfforts;
        }
      }
    }
    return allowedEffortsForModel(
      modelName: modelName,
      modelTier: modelTier,
      provider: provider,
    );
  }

  Future<EndpointProbeResponse> probeEndpoint(EndpointProbeRequest request) async {
    final AdminSession session = _requireSession();
    final String key = request.provider.trim().toLowerCase();
    if (session.demoMode) {
      final EndpointProbeResponse demoResp = _buildDemoProbeResponse(request);
      _probeCache[key] = demoResp;
      return demoResp;
    }
    final EndpointProbeResponse resp = await _apiClient.probeEndpoint(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      request: request,
    );
    _probeCache[key] = resp;
    return resp;
  }

  static List<DiscoveredModelInfo> _defaultCatalogForProvider(
    String providerKey,
    AdminSettingsPayload settings,
  ) {
    switch (providerKey) {
      case 'ollama_local':
        final Set<String> ids = <String>{
          settings.ollamaDefaultModel,
          'gemma3:4b',
          'qwen3:8b',
          'deepseek-r1:7b',
          'llama3.2:3b',
        }..removeWhere((String s) => s.trim().isEmpty);
        return ids.map((String id) {
          final List<ReasoningEffort> eff = allowedEffortsForModel(
            modelName: id,
            provider: 'ollama_local',
          );
          return DiscoveredModelInfo(
            modelId: id,
            displayName: id,
            supportsGenerative: true,
            supportsDecision: true,
            supportedEfforts: eff,
            defaultEffort: eff.contains(ReasoningEffort.medium)
                ? ReasoningEffort.medium
                : eff.first,
          );
        }).toList();
      case 'byok_openai_compatible':
        final String urlLower = settings.byokOpenaiBaseUrl.toLowerCase();
        final List<String> candidates = <String>[
          settings.byokDefaultModel,
          if (urlLower.contains('openrouter.ai')) ...<String>[
            'openai/gpt-5-mini',
            'anthropic/claude-3.7-sonnet',
            'deepseek/deepseek-r1',
          ] else if (urlLower.contains('groq.com')) ...<String>[
            'llama-3.3-70b-versatile',
            'deepseek-r1-distill-llama-70b',
          ] else ...<String>[
            'gpt-6-luna',
            'gpt-4o-mini',
            'o3-mini',
          ],
        ];
        final Set<String> unique = <String>{...candidates}
          ..removeWhere((String s) => s.trim().isEmpty);
        return unique.map((String id) {
          final List<ReasoningEffort> eff = allowedEffortsForModel(
            modelName: id,
            provider: 'byok_openai_compatible',
          );
          return DiscoveredModelInfo(
            modelId: id,
            displayName: id,
            supportsGenerative: true,
            supportsDecision: false,
            supportedEfforts: eff,
            defaultEffort: eff.contains(ReasoningEffort.medium)
                ? ReasoningEffort.medium
                : eff.first,
          );
        }).toList();
      case 'gemini_decisions':
        return <DiscoveredModelInfo>[
          const DiscoveredModelInfo(
            modelId: 'gemini-decision-1',
            displayName: 'gemini-decision-1 (Decisión · 0 Output Tokens)',
            supportsGenerative: false,
            supportsDecision: true,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.minimal,
              ReasoningEffort.low,
            ],
            defaultEffort: ReasoningEffort.low,
          ),
        ];
      case 'cloudflare_clef':
        return <DiscoveredModelInfo>[
          const DiscoveredModelInfo(
            modelId: '@cf/clef/clef-flash',
            displayName: '@cf/clef/clef-flash (Workers AI Decisión)',
            supportsGenerative: false,
            supportsDecision: true,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.minimal,
              ReasoningEffort.low,
            ],
            defaultEffort: ReasoningEffort.low,
          ),
        ];
      case 'jev_api':
        return <DiscoveredModelInfo>[
          const DiscoveredModelInfo(
            modelId: 'jev-decision-v1',
            displayName: 'jev-decision-v1 (Jev Decisión)',
            supportsGenerative: false,
            supportsDecision: true,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.minimal,
              ReasoningEffort.low,
            ],
            defaultEffort: ReasoningEffort.low,
          ),
        ];
      case 'calibrated_fallback':
        return <DiscoveredModelInfo>[
          const DiscoveredModelInfo(
            modelId: 'calibrated-rubric-heuristic-v1',
            displayName: 'calibrated-rubric-heuristic-v1 (Heurístico Local 0 Tokens)',
            supportsGenerative: false,
            supportsDecision: true,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.minimal,
              ReasoningEffort.low,
            ],
            defaultEffort: ReasoningEffort.minimal,
          ),
        ];
      default:
        return const <DiscoveredModelInfo>[
          DiscoveredModelInfo(
            modelId: 'gemini-4-hydrogen',
            displayName: 'gemini-4-hydrogen (Tier low)',
            supportsGenerative: true,
            supportsDecision: false,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.minimal,
              ReasoningEffort.low,
              ReasoningEffort.medium,
              ReasoningEffort.high,
              ReasoningEffort.xhigh,
            ],
            defaultEffort: ReasoningEffort.high,
          ),
          DiscoveredModelInfo(
            modelId: 'gemini-4-argon',
            displayName: 'gemini-4-argon (Tier mid)',
            supportsGenerative: true,
            supportsDecision: false,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.low,
              ReasoningEffort.medium,
              ReasoningEffort.high,
            ],
            defaultEffort: ReasoningEffort.medium,
          ),
          DiscoveredModelInfo(
            modelId: 'gemini-4-carbon',
            displayName: 'gemini-4-carbon (Tier high)',
            supportsGenerative: true,
            supportsDecision: false,
            supportedEfforts: <ReasoningEffort>[
              ReasoningEffort.low,
              ReasoningEffort.medium,
              ReasoningEffort.high,
            ],
            defaultEffort: ReasoningEffort.high,
          ),
        ];
    }
  }

  EndpointProbeResponse _buildDemoProbeResponse(EndpointProbeRequest request) {
    final String key = request.provider.trim().toLowerCase();
    final AdminSettingsPayload effective = _demoSettings.copyWith(
      ollamaBaseUrl:
          key == 'ollama_local' && (request.endpointUrl?.isNotEmpty ?? false)
              ? request.endpointUrl!.trim()
              : null,
      byokOpenaiBaseUrl: key == 'byok_openai_compatible' &&
              (request.endpointUrl?.isNotEmpty ?? false)
          ? request.endpointUrl!.trim()
          : null,
      jevApiUrl: key == 'jev_api' && (request.endpointUrl?.isNotEmpty ?? false)
          ? request.endpointUrl!.trim()
          : null,
    );
    final List<DiscoveredModelInfo> catalog =
        _defaultCatalogForProvider(key, effective);
    final String endpointUrl = switch (key) {
      'ollama_local' => effective.ollamaBaseUrl,
      'byok_openai_compatible' => effective.byokOpenaiBaseUrl,
      'jev_api' => effective.jevApiUrl,
      'cloudflare_clef' =>
        'https://api.cloudflare.com/client/v4/accounts/<id>/ai/models/search',
      'calibrated_fallback' => 'local://calibrated-rubric-heuristic-v1',
      'vertex_ai' => 'https://us-central1-aiplatform.googleapis.com',
      _ => 'https://generativelanguage.googleapis.com/v1beta/models',
    };
    final bool validUrl = key == 'calibrated_fallback' ||
        key == 'gemini_ai_studio' ||
        key == 'gemini_decisions' ||
        key == 'vertex_ai' ||
        key == 'cloudflare_clef' ||
        endpointUrl.startsWith('http://') ||
        endpointUrl.startsWith('https://');
    final String chosenModel = request.modelName ??
        (catalog.isNotEmpty ? catalog.first.modelId : 'unknown-model');
    final String? smokeOutput =
        (request.testPrompt != null && request.testPrompt!.trim().isNotEmpty)
            ? (key == 'calibrated_fallback'
                ? 'calibrated_fallback -> semaphore=strong, score=0.86, output_tokens=0 (Demo)'
                : '[$chosenModel @ ${request.reasoningEffort?.value ?? "medium"}] Respuesta OK desde $endpointUrl (Demo)')
            : null;

    return EndpointProbeResponse(
      provider: key,
      endpointUrl: endpointUrl,
      reachable: validUrl,
      configured: validUrl,
      statusCode: validUrl ? 200 : 400,
      latencyMs: key == 'calibrated_fallback' ? 0.2 : 18.4,
      message: validUrl
          ? 'Endpoint verificado (Demo) · ${catalog.length} modelo(s) disponible(s).'
          : 'URL inválida: debe comenzar con http:// o https://.',
      smokeTestOutput: smokeOutput,
      models: validUrl ? catalog : const <DiscoveredModelInfo>[],
    );
  }

  AdminSession _requireSession() {
    final AdminSession? session = _authService.session;
    if (session == null) {
      throw const AdminApiException(
        statusCode: 401,
        message:
            'Debes iniciar sesión como Administrador antes de operar el Control Plane.',
        errorCode: 'unauthenticated_admin',
      );
    }
    return session;
  }

  List<UploadedMediaRecord> mediaForSite(String siteId) =>
      List<UploadedMediaRecord>.unmodifiable(
          _siteMedia[siteId] ?? const <UploadedMediaRecord>[]);

  SiteBlueprint? cachedBlueprintFor(String siteId) => _cachedBlueprints[siteId];

  static String maskSecretValue(String rawValue) {
    final String cleaned = rawValue.trim();
    if (cleaned.length <= 8) {
      return '*' * (cleaned.length < 4 ? 4 : cleaned.length);
    }
    return '${cleaned.substring(0, 3)}••••••••${cleaned.substring(cleaned.length - 4)}';
  }

  static String _computeDemoFingerprint(String rawValue) {
    final List<int> bytes = utf8.encode(rawValue.trim());
    int hash1 = 0x811c9dc5;
    int hash2 = 0x01000193;
    for (final int b in bytes) {
      hash1 = ((hash1 ^ b) * 0x01000193) & 0xffffffff;
      hash2 = ((hash2 + b) * 0x85ebca6b) & 0xffffffff;
    }
    return 'sha256:${hash1.toRadixString(16).padLeft(8, '0')}${hash2.toRadixString(16).padLeft(4, '0')}';
  }

  List<SecretProviderKey> _purgeExpiredDemoSecrets() {
    final DateTime now = DateTime.now().toUtc();
    final List<SecretProviderKey> expired = <SecretProviderKey>[];
    for (final MapEntry<SecretProviderKey, SecretStatusItem> entry
        in _demoSecrets.entries) {
      final DateTime? expiresAt = entry.value.expiresAt;
      if (expiresAt != null && !expiresAt.toUtc().isAfter(now)) {
        expired.add(entry.key);
      }
    }
    for (final SecretProviderKey key in expired) {
      _demoSecrets.remove(key);
    }
    return expired;
  }

  List<SecretStatusItem> _buildDemoSecretStatuses() {
    return SecretProviderKey.values.map((SecretProviderKey key) {
      return _demoSecrets[key] ??
          SecretStatusItem(
            secretKey: key,
            label: key.value,
            configured: false,
            storageTarget: SecretStorageTarget.firestoreAes256Gcm,
            maskedValue: '',
            fingerprintSha256: '',
            expired: false,
          );
    }).toList();
  }

  CapabilityReadiness _buildDemoReadiness() {
    final bool hasByok = _demoSecrets.containsKey(SecretProviderKey.byokApiKey);
    final bool hasJev = _demoSecrets.containsKey(SecretProviderKey.jevApiKey);
    final bool hasGithub = _demoSecrets.containsKey(SecretProviderKey.githubToken);
    final bool hasTelegram =
        _demoSecrets.containsKey(SecretProviderKey.telegramBotToken) &&
            _demoSecrets.containsKey(SecretProviderKey.telegramChatId);

    final bool creationReady =
        _demoSettings.defaultCreationProvider !=
                GenerativeProvider.byokOpenaiCompatible ||
            hasByok;
    final List<String> creationMissing = creationReady
        ? const <String>[]
        : const <String>['BYOK_API_KEY'];

    final bool ragReady = _demoSettings.defaultRagProvider !=
            GenerativeProvider.byokOpenaiCompatible ||
        hasByok;
    final List<String> ragMissing =
        ragReady ? const <String>[] : const <String>['BYOK_API_KEY'];

    final bool decisionReady =
        _demoSettings.defaultDecisionProvider != DecisionProvider.jevApi ||
            hasJev;
    final List<String> decisionMissing =
        decisionReady ? const <String>[] : const <String>['JEV_API_KEY'];

    return CapabilityReadiness(
      creationReady: creationReady,
      creationProvider: _demoSettings.defaultCreationProvider,
      creationModel: _demoSettings.defaultCreationModel,
      creationMissing: creationMissing,
      ragReady: ragReady,
      ragProvider: _demoSettings.defaultRagProvider,
      ragModel: _demoSettings.defaultRagModel,
      ragMissing: ragMissing,
      decisionReady: decisionReady,
      decisionProvider: _demoSettings.defaultDecisionProvider,
      decisionModel: _demoSettings.defaultDecisionModel,
      decisionMissing: decisionMissing,
      cloudflareReady: true,
      cloudflareMissing: const <String>[],
      githubReady: hasGithub,
      telegramReady: hasTelegram,
      publicBaseDomain: 'flm33p.com',
      webEnginePublicUrl: 'https://awb-web-engine-demo.run.app',
    );
  }

  void _syncSettingsCache(AdminSettingsResponse response) {
    _demoSettings = response.settings;
    _cachedSecrets = response.secrets;
    _cachedReadiness = response.readiness;
    _hasLoadedSettings = true;
    settingsVersion.value += 1;
  }

  Future<AdminSettingsResponse> getAdminSettings() async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final List<SecretProviderKey> purged = _purgeExpiredDemoSecrets();
      final AdminSettingsResponse resp = AdminSettingsResponse(
        settings: _demoSettings,
        secrets: _buildDemoSecretStatuses(),
        readiness: _buildDemoReadiness(),
        purgedExpiredKeys: purged,
        updatedAt: DateTime.now().toUtc(),
      );
      _syncSettingsCache(resp);
      return resp;
    }
    final AdminSettingsResponse response = await _apiClient.getAdminSettings(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
    );
    _syncSettingsCache(response);
    return response;
  }

  Future<AdminSettingsResponse> updateAdminSettings(
    AdminSettingsPayload payload,
  ) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoSettings = payload.copyWith(
        defaultSecretStorage: SecretStorageTarget.firestoreAes256Gcm,
        demoPanelIsolatedNetwork: true,
      );
      final List<SecretProviderKey> purged = _purgeExpiredDemoSecrets();
      final AdminSettingsResponse resp = AdminSettingsResponse(
        settings: _demoSettings,
        secrets: _buildDemoSecretStatuses(),
        readiness: _buildDemoReadiness(),
        purgedExpiredKeys: purged,
        updatedAt: DateTime.now().toUtc(),
      );
      _syncSettingsCache(resp);
      return resp;
    }
    final AdminSettingsResponse response = await _apiClient.updateAdminSettings(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      payload: payload,
    );
    _syncSettingsCache(response);
    return response;
  }

  Future<AdminSettingsResponse> upsertSecret(UpsertSecretRequest request) async {
    final String cleaned = request.secretValue.trim();
    if (cleaned.length < 4) {
      throw ArgumentError('La API key debe tener al menos 4 caracteres.');
    }
    final DateTime now = DateTime.now().toUtc();
    if (request.expiresAt != null && !request.expiresAt!.toUtc().isAfter(now)) {
      throw ArgumentError(
          'La fecha de expiración (expires_at) debe estar en el futuro.');
    }
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final List<SecretProviderKey> purged = _purgeExpiredDemoSecrets();
      final SecretStatusItem status = SecretStatusItem(
        secretKey: request.secretKey,
        label: request.secretKey.value,
        configured: true,
        storageTarget: SecretStorageTarget.firestoreAes256Gcm,
        maskedValue: maskSecretValue(cleaned),
        fingerprintSha256: _computeDemoFingerprint(cleaned),
        updatedAt: now,
        expiresAt: request.expiresAt?.toUtc(),
        expired: false,
      );
      _demoSecrets[request.secretKey] = status;
      final AdminSettingsResponse resp = AdminSettingsResponse(
        settings: _demoSettings,
        secrets: _buildDemoSecretStatuses(),
        readiness: _buildDemoReadiness(),
        purgedExpiredKeys: purged,
        updatedAt: now,
      );
      _syncSettingsCache(resp);
      return resp;
    }
    final AdminSettingsResponse resp = await _apiClient.upsertSecret(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      request: request.copyWith(
        storageTarget: SecretStorageTarget.firestoreAes256Gcm,
      ),
    );
    _syncSettingsCache(resp);
    return resp;
  }

  Future<AdminSettingsResponse> deleteSecret(SecretProviderKey secretKey) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoSecrets.remove(secretKey);
      final List<SecretProviderKey> purged = _purgeExpiredDemoSecrets();
      final AdminSettingsResponse resp = AdminSettingsResponse(
        settings: _demoSettings,
        secrets: _buildDemoSecretStatuses(),
        readiness: _buildDemoReadiness(),
        purgedExpiredKeys: purged,
        updatedAt: DateTime.now().toUtc(),
      );
      _syncSettingsCache(resp);
      return resp;
    }
    final AdminSettingsResponse resp = await _apiClient.deleteSecret(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      secretKey: secretKey,
    );
    _syncSettingsCache(resp);
    return resp;
  }

  Future<HealthResponse> getHealth() async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      return _buildDemoHealth();
    }
    return _apiClient.fetchHealth(session.backendBaseUrl);
  }

  Future<ListSitesResponse> listSites({bool publishedOnly = false}) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final List<SiteSummary> items = publishedOnly
          ? _demoSites
              .where((SiteSummary s) => s.status == SiteStatus.published)
              .toList()
          : List<SiteSummary>.unmodifiable(_demoSites);
      return ListSitesResponse(sites: items, total: items.length);
    }
    return _apiClient.listSites(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      publishedOnly: publishedOnly,
    );
  }

  Future<ListPlansResponse> listPlans() async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final List<SiteBlueprint> ordered = _demoPlans.values.toList()
        ..sort((SiteBlueprint a, SiteBlueprint b) =>
            b.updatedAt.compareTo(a.updatedAt));
      final List<PlanSummary> summaries = ordered.map((SiteBlueprint bp) {
        final bool hasPublished = _demoSites.any(
          (SiteSummary s) =>
              s.siteId == bp.siteId && s.status == SiteStatus.published,
        );
        return PlanSummary(
          blueprintId: bp.blueprintId,
          siteId: bp.siteId,
          subdomain: bp.subdomain,
          siteTitle: bp.siteTitle,
          recommendedTheme: bp.recommendedTheme,
          deploymentTarget: bp.deploymentTarget,
          sectionsCount: bp.sections.length,
          sourcesCount: bp.sources.length,
          hasPublishedSite: hasPublished,
          createdAt: bp.createdAt,
          updatedAt: bp.updatedAt,
        );
      }).toList();
      return ListPlansResponse(plans: summaries, total: summaries.length);
    }
    return _apiClient.listPlans(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
    );
  }

  Future<SiteBlueprint> getPlan(String blueprintId) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final SiteBlueprint? found = _demoPlans[blueprintId];
      if (found == null) {
        throw AdminApiException(
          statusCode: 404,
          message: "Plan '$blueprintId' no encontrado.",
          errorCode: 'resource_not_found',
        );
      }
      _cachedBlueprints[found.siteId] = found;
      return found;
    }
    final SiteBlueprint bp = await _apiClient.getPlan(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      blueprintId: blueprintId,
    );
    _cachedBlueprints[bp.siteId] = bp;
    return bp;
  }

  Future<SiteBlueprint> getPlanForSite(
    String siteId, {
    String? blueprintId,
  }) async {
    if (blueprintId != null && blueprintId.trim().isNotEmpty) {
      return getPlan(blueprintId.trim());
    }
    final ListPlansResponse plansResp = await listPlans();
    for (final PlanSummary summary in plansResp.plans) {
      if (summary.siteId == siteId) {
        return getPlan(summary.blueprintId);
      }
    }
    final SiteBlueprint? cached = _cachedBlueprints[siteId];
    if (cached != null) {
      return cached;
    }
    throw AdminApiException(
      statusCode: 404,
      message: "No hay un plan guardado asociado al sitio '$siteId'.",
      errorCode: 'resource_not_found',
    );
  }

  Future<SiteBlueprint> updatePlan(
    String blueprintId,
    SiteBlueprint blueprint,
  ) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final SiteBlueprint existing = await getPlan(blueprintId);
      final SiteBlueprint updated = blueprint.copyWith(
        blueprintId: blueprintId,
        createdAt: existing.createdAt,
        updatedAt: DateTime.now().toUtc(),
      );
      _demoPlans[blueprintId] = updated;
      _cachedBlueprints[updated.siteId] = updated;
      return updated;
    }
    final SiteBlueprint saved = await _apiClient.updatePlan(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      blueprintId: blueprintId,
      blueprint: blueprint,
    );
    _cachedBlueprints[saved.siteId] = saved;
    return saved;
  }

  Future<DeleteResourceResponse> deletePlan(String blueprintId) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final SiteBlueprint? removed = _demoPlans.remove(blueprintId);
      if (removed == null) {
        throw AdminApiException(
          statusCode: 404,
          message: "Plan '$blueprintId' no encontrado.",
          errorCode: 'resource_not_found',
        );
      }
      if (_cachedBlueprints[removed.siteId]?.blueprintId == blueprintId) {
        _cachedBlueprints.remove(removed.siteId);
      }
      return DeleteResourceResponse(
        deleted: true,
        resourceId: blueprintId,
        resourceType: 'plan',
        message: "Plan '$blueprintId' eliminado.",
      );
    }
    return _apiClient.deletePlan(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      blueprintId: blueprintId,
    );
  }

  Future<SiteBlueprint> duplicatePlan(
    String blueprintId, {
    DuplicatePlanRequest? request,
  }) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final SiteBlueprint src = await getPlan(blueprintId);
      _demoCopyCounter += 1;
      final DateTime now = DateTime.now().toUtc();
      final String newSiteId =
          request?.newSiteId ?? '${src.siteId}-copy-$_demoCopyCounter';
      final String newSubdomain =
          request?.newSubdomain ?? '${src.subdomain}-copy-$_demoCopyCounter';
      final String newTitle =
          request?.newSiteTitle ?? '${src.siteTitle} (Copia)';
      final String newBpId = 'bp-$newSiteId-demo';

      final Map<String, String> bindingMap = <String, String>{};
      final List<InferenceBinding> nextBindings =
          src.inferenceBindings.map((InferenceBinding b) {
        final String mapped = b.bindingId.contains(src.siteId)
            ? b.bindingId.replaceFirst(src.siteId, newSiteId)
            : '$newSiteId-${b.bindingId}';
        bindingMap[b.bindingId] = mapped;
        return b.copyWith(bindingId: mapped);
      }).toList();

      final List<RagIndexConfig> nextRag =
          src.ragIndexes.map((RagIndexConfig r) {
        final String mapped = r.indexId.contains(src.siteId)
            ? r.indexId.replaceFirst(src.siteId, newSiteId)
            : '$newSiteId-${r.indexId}';
        return r.copyWith(indexId: mapped);
      }).toList();

      final List<SectionBlueprint> nextSections =
          src.sections.map((SectionBlueprint s) {
        return s.copyWith(
          widgets: s.widgets
              .map(
                (WidgetBlueprint w) => w.copyWith(
                  bindingId: bindingMap[w.bindingId] ?? w.bindingId,
                ),
              )
              .toList(),
        );
      }).toList();

      final SiteBlueprint cloned = src.copyWith(
        blueprintId: newBpId,
        siteId: newSiteId,
        subdomain: newSubdomain,
        siteTitle: newTitle,
        ragIndexes: nextRag,
        sections: nextSections,
        inferenceBindings: nextBindings,
        createdAt: now,
        updatedAt: now,
      );
      _demoPlans[newBpId] = cloned;
      _cachedBlueprints[newSiteId] = cloned;
      return cloned;
    }
    final SiteBlueprint cloned = await _apiClient.duplicatePlan(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      blueprintId: blueprintId,
      request: request,
    );
    _cachedBlueprints[cloned.siteId] = cloned;
    return cloned;
  }

  Future<SiteStateUpdateResponse> updateSiteState(
    String siteId,
    UpdateSiteStateRequest request,
  ) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final int idx =
          _demoSites.indexWhere((SiteSummary s) => s.siteId == siteId);
      if (idx < 0) {
        throw AdminApiException(
          statusCode: 404,
          message: "Sitio '$siteId' no encontrado.",
          errorCode: 'resource_not_found',
        );
      }

      String? previousRootSiteId;
      final SiteSummary target = _demoSites[idx];
      final bool nextMaintenance =
          request.maintenanceMode ?? target.maintenanceMode;
      final bool nextRoot = request.isRootPortfolio ?? target.isRootPortfolio;
      final DeploymentTarget nextTarget = request.isRootPortfolio == true
          ? DeploymentTarget.hybridLoadBalanced
          : target.deploymentTarget;

      if (request.isRootPortfolio == true) {
        for (int i = 0; i < _demoSites.length; i++) {
          final SiteSummary other = _demoSites[i];
          if (other.siteId != siteId && other.isRootPortfolio) {
            previousRootSiteId = other.siteId;
            final List<String> demotedUrls = _computeDemoLiveUrls(
              siteId: other.siteId,
              subdomain: other.subdomain,
              deploymentTarget: other.deploymentTarget,
              isRootPortfolio: false,
            );
            _demoSites[i] = other.copyWith(
              isRootPortfolio: false,
              liveUrls: demotedUrls,
            );
            final SiteSpec? otherSpec = _cachedSpecs[other.siteId];
            if (otherSpec != null) {
              _cachedSpecs[other.siteId] = otherSpec.copyWith(
                isRootPortfolio: false,
                liveUrls: demotedUrls,
              );
            }
          }
        }
        final SiteBlueprint? bp = _cachedBlueprints[siteId];
        if (bp != null &&
            bp.deploymentTarget != DeploymentTarget.hybridLoadBalanced) {
          final SiteBlueprint updatedBp = bp.copyWith(
            deploymentTarget: DeploymentTarget.hybridLoadBalanced,
            updatedAt: DateTime.now().toUtc(),
          );
          _cachedBlueprints[siteId] = updatedBp;
          _demoPlans[updatedBp.blueprintId] = updatedBp;
        }
      }

      final List<String> updatedUrls = _computeDemoLiveUrls(
        siteId: target.siteId,
        subdomain: target.subdomain,
        deploymentTarget: nextTarget,
        isRootPortfolio: nextRoot,
      );
      final SiteSummary updatedSummary = target.copyWith(
        isRootPortfolio: nextRoot,
        maintenanceMode: nextMaintenance,
        deploymentTarget: nextTarget,
        liveUrls: updatedUrls,
      );
      _demoSites[idx] = updatedSummary;

      final SiteSpec baseSpec =
          _cachedSpecs[siteId] ?? _buildDemoSiteSpecFromId(siteId);
      final SiteSpec updatedSpec = baseSpec.copyWith(
        isRootPortfolio: nextRoot,
        maintenanceMode: nextMaintenance,
        deploymentTarget: nextTarget,
        liveUrls: updatedUrls,
        exportConfig: baseSpec.exportConfig.copyWith(deploymentTarget: nextTarget),
      );
      _cachedSpecs[siteId] = updatedSpec;

      return SiteStateUpdateResponse(
        siteSpec: updatedSpec,
        summary: updatedSummary,
        previousRootSiteId: previousRootSiteId,
        cloudflareRepublished: nextRoot ||
            nextTarget == DeploymentTarget.hybridLoadBalanced ||
            nextTarget == DeploymentTarget.cloudflareEdge,
      );
    }

    final SiteStateUpdateResponse resp = await _apiClient.updateSiteState(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      siteId: siteId,
      request: request,
    );
    _cachedSpecs[siteId] = resp.siteSpec;
    return resp;
  }

  Future<DeleteResourceResponse> deleteSite(String siteId) async {
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      final int idx =
          _demoSites.indexWhere((SiteSummary s) => s.siteId == siteId);
      if (idx < 0) {
        throw AdminApiException(
          statusCode: 404,
          message: "Sitio '$siteId' no encontrado.",
          errorCode: 'resource_not_found',
        );
      }
      _demoSites.removeAt(idx);
      _cachedSpecs.remove(siteId);
      return DeleteResourceResponse(
        deleted: true,
        resourceId: siteId,
        resourceType: 'site',
        message: "Sitio '$siteId' eliminado.",
      );
    }
    final DeleteResourceResponse resp = await _apiClient.deleteSite(
      baseUrl: session.backendBaseUrl,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
      siteId: siteId,
    );
    _cachedSpecs.remove(siteId);
    return resp;
  }

  Future<PlanSiteResponse> planSite(PlanSiteRequest request) async {
    validateModelAndEffort(
      modelName: request.plannerModel,
      modelTier: request.plannerModelTier,
      reasoningEffort: request.plannerEffort,
      provider: request.plannerProvider?.value,
    );
    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoControlRequests += 1;
      final PlanSiteResponse demo = _buildDemoPlan(request);
      _cachedBlueprints[request.siteId] = demo.blueprint;
      _demoPlans[demo.blueprint.blueprintId] = demo.blueprint;
      _upsertDemoSummary(
        siteId: request.siteId,
        blueprintId: demo.blueprint.blueprintId,
        subdomain: demo.blueprint.subdomain,
        siteTitle: request.siteTitle,
        status: SiteStatus.planned,
        theme: request.preferredTheme,
        deploymentTarget: request.deploymentTarget,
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
    for (final InferenceBinding binding
        in request.blueprint.inferenceBindings) {
      if (binding.engineType != InferenceEngineType.databaseOnly &&
          binding.engineType != InferenceEngineType.decisionModel) {
        validateModelAndEffort(
          modelName: binding.modelName,
          modelTier: binding.modelTier,
          reasoningEffort: binding.reasoningEffort,
          provider: binding.primaryProvider,
        );
      }
    }

    final AdminSession session = _requireSession();
    if (session.demoMode) {
      _demoControlRequests += 1;
      final BuildSiteResponse demo = _buildDemoSite(request);
      _cachedBlueprints[request.blueprint.siteId] = request.blueprint;
      _demoPlans[request.blueprint.blueprintId] = request.blueprint;
      _cachedSpecs[request.blueprint.siteId] = demo.siteSpec;
      _upsertDemoSummary(
        siteId: request.blueprint.siteId,
        blueprintId: request.blueprint.blueprintId,
        subdomain: request.blueprint.subdomain,
        siteTitle: request.blueprint.siteTitle,
        status: demo.siteSpec.status,
        theme: demo.siteSpec.designTokens.theme,
        deploymentTarget: demo.siteSpec.deploymentTarget,
        isRootPortfolio: demo.siteSpec.isRootPortfolio,
        maintenanceMode: demo.siteSpec.maintenanceMode,
        liveUrls: demo.siteSpec.liveUrls,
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
      final String safeName =
          filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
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
      final bool isLocalPlaceholderBucket = target.uploadUrl.startsWith(
        'https://storage.googleapis.com/local-media-bucket/',
      );
      if (isLocalPlaceholderBucket) {
        try {
          await _apiClient.uploadBytesToSignedUrl(
            uploadUrl: target.uploadUrl,
            contentType: contentType,
            bytes: bytes,
          );
          directUploadExecuted = true;
        } catch (_) {
          // Placeholder `local-media-bucket` does not exist on GCS before Phase 4 Terraform.
          directUploadExecuted = false;
        }
      } else {
        await _apiClient.uploadBytesToSignedUrl(
          uploadUrl: target.uploadUrl,
          contentType: contentType,
          bytes: bytes,
        );
        directUploadExecuted = true;
      }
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
      request:
          ChaosTriggerRequest(reason: reason, notifyTelegram: notifyTelegram),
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
      final SiteSpec spec =
          _cachedSpecs[siteId] ?? _buildDemoSiteSpecFromId(siteId);
      final List<int> payload = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(spec.toJson()),
      );
      return Uint8List.fromList(payload);
    }
    return _apiClient.downloadSiteZip(
      baseUrl: session.backendBaseUrl,
      siteId: siteId,
      bearerToken: session.bearerToken,
      oauthJwt: session.oauthJwt,
    );
  }

  List<String> _computeDemoLiveUrls({
    required String siteId,
    required String subdomain,
    required DeploymentTarget deploymentTarget,
    required bool isRootPortfolio,
    String? customDomain,
  }) {
    final String baseDomain = _cachedReadiness.publicBaseDomain ?? 'flm33p.com';
    final String webEngineUrl =
        _cachedReadiness.webEnginePublicUrl ?? 'https://awb-web-engine-demo.run.app';
    final List<String> urls = <String>[];
    if (isRootPortfolio) {
      urls.add('https://$baseDomain');
      urls.add('https://www.$baseDomain');
      if (customDomain != null && customDomain.trim().isNotEmpty) {
        urls.add('https://${customDomain.trim().toLowerCase()}');
      }
      urls.add('$webEngineUrl/sites/$siteId');
    } else if (deploymentTarget == DeploymentTarget.cloudflareEdge ||
        deploymentTarget == DeploymentTarget.hybridLoadBalanced) {
      urls.add('https://$subdomain.$baseDomain');
      if (customDomain != null && customDomain.trim().isNotEmpty) {
        urls.add('https://${customDomain.trim().toLowerCase()}');
      }
      if (deploymentTarget == DeploymentTarget.hybridLoadBalanced) {
        urls.add('$webEngineUrl/sites/$siteId');
      }
    } else {
      urls.add('$webEngineUrl/sites/$siteId');
      if (customDomain != null && customDomain.trim().isNotEmpty) {
        urls.add('https://${customDomain.trim().toLowerCase()}');
      }
    }
    return urls.toSet().toList();
  }

  void _upsertDemoSummary({
    required String siteId,
    String? blueprintId,
    required String subdomain,
    required String siteTitle,
    required SiteStatus status,
    required StyleTheme theme,
    DeploymentTarget? deploymentTarget,
    bool? isRootPortfolio,
    bool? maintenanceMode,
    List<String>? liveUrls,
    int? publishedVersion,
    DateTime? lastSyncedAt,
  }) {
    final int idx = _demoSites.indexWhere((SiteSummary s) => s.siteId == siteId);
    final DeploymentTarget effectiveTarget = deploymentTarget ??
        (idx >= 0 ? _demoSites[idx].deploymentTarget : DeploymentTarget.gcpPrimary);
    final bool effectiveRoot =
        isRootPortfolio ?? (idx >= 0 ? _demoSites[idx].isRootPortfolio : false);
    final bool effectiveMaint =
        maintenanceMode ?? (idx >= 0 ? _demoSites[idx].maintenanceMode : false);
    final List<String> effectiveUrls = liveUrls ??
        _computeDemoLiveUrls(
          siteId: siteId,
          subdomain: subdomain,
          deploymentTarget: effectiveTarget,
          isRootPortfolio: effectiveRoot,
        );

    final SiteSummary summary = SiteSummary(
      siteId: siteId,
      blueprintId: blueprintId ?? (idx >= 0 ? _demoSites[idx].blueprintId : null),
      subdomain: subdomain,
      siteTitle: siteTitle,
      status: status,
      theme: theme,
      deploymentTarget: effectiveTarget,
      isRootPortfolio: effectiveRoot,
      maintenanceMode: effectiveMaint,
      liveUrls: effectiveUrls,
      publishedVersion:
          publishedVersion ?? (idx >= 0 ? _demoSites[idx].publishedVersion : null),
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
    _purgeExpiredDemoSecrets();
    return HealthResponse(
      status: 'ok',
      service: 'gcp-agentic-web-builder-backend',
      version: '0.1.0',
      environment: 'demo-offline',
      useVertexAi: _demoSettings.useVertexAi,
      providers: <ProviderHealthStatus>[
        const ProviderHealthStatus(
          providerId: 'gemini_decisions',
          systemTier: 'decision',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        const ProviderHealthStatus(
          providerId: 'cloudflare_clef',
          systemTier: 'decision',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        ProviderHealthStatus(
          providerId: 'jev_api',
          systemTier: 'decision',
          configured: _demoSecrets.containsKey(SecretProviderKey.jevApiKey),
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        const ProviderHealthStatus(
          providerId: 'gemini_ai_studio',
          systemTier: 'generative',
          configured: true,
          circuitOpen: false,
          consecutiveFailures: 0,
        ),
        const ProviderHealthStatus(
          providerId: 'ollama_local',
          systemTier: 'generative',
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

  List<PlannedSectionType> _detectRecommendedSections(PlanSiteRequest request) {
    if (request.requestedSections.isNotEmpty) {
      final List<PlannedSectionType> deduped = <PlannedSectionType>[];
      for (final PlannedSectionType s in request.requestedSections) {
        if (!deduped.contains(s)) {
          deduped.add(s);
        }
      }
      final bool hasMedia = request.sources.any(
            (ContextSource s) => s.sourceType == SourceType.mediaAsset,
          ) ||
          (_siteMedia[request.siteId]?.isNotEmpty ?? false);
      if (hasMedia && !deduped.contains(PlannedSectionType.mediaGallery)) {
        deduped.add(PlannedSectionType.mediaGallery);
      }
      return deduped;
    }

    final String goalLower = request.goalPrompt.toLowerCase();
    final bool hasMedia = request.sources.any(
          (ContextSource s) => s.sourceType == SourceType.mediaAsset,
        ) ||
        (_siteMedia[request.siteId]?.isNotEmpty ?? false);

    final List<PlannedSectionType> sections = <PlannedSectionType>[
      PlannedSectionType.catalogDb,
      PlannedSectionType.decisionEvaluator,
      PlannedSectionType.ragAssistant,
    ];
    if (hasMedia ||
        goalLower.contains('video') ||
        goalLower.contains('galer') ||
        goalLower.contains('imagen') ||
        goalLower.contains('media')) {
      sections.add(PlannedSectionType.mediaGallery);
    }
    if (goalLower.contains('sandbox') || goalLower.contains('iframe')) {
      sections.add(PlannedSectionType.sandboxHtml);
    }
    return sections;
  }

  PlanSiteResponse _buildDemoPlan(
    PlanSiteRequest request, {
    String? fixedBlueprintId,
  }) {
    final DateTime now = DateTime.now().toUtc();
    final bool isNews =
        request.sources.any((ContextSource s) => s.sourceType == SourceType.markdownUrl) &&
            request.goalPrompt.toLowerCase().contains('news');
    final String colName = isNews ? 'news' : 'projects';
    final String ragIndexId = '${request.siteId}-rag-primary';
    final String dbBindingId = '${request.siteId}-binding-db';
    final String decBindingId = '${request.siteId}-binding-decision';
    final String ragBindingId = '${request.siteId}-binding-rag';
    final String effectiveSubdomain =
        (request.subdomain != null && request.subdomain!.trim().isNotEmpty)
            ? request.subdomain!.trim().toLowerCase()
            : request.siteId
                .toLowerCase()
                .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
                .replaceAll(RegExp(r'^-+|-+$'), '');

    final String decModel = request.decisionModel ??
        switch (request.preferredDecisionProvider) {
          DecisionProvider.geminiDecisions => 'gemini-decision-1',
          DecisionProvider.cloudflareClef => '@cf/clef/clef-flash',
          DecisionProvider.jevApi => 'jev-decision-v1',
          DecisionProvider.ollamaLocal => _demoSettings.ollamaDefaultModel,
          DecisionProvider.calibratedFallback => 'calibrated-rubric-fallback-v1',
        };
    final GenerativeProvider ragProv =
        request.ragProvider ?? _demoSettings.defaultRagProvider;
    final String ragModel = request.ragModel ?? _demoSettings.defaultRagModel;
    final ReasoningEffort ragEffort =
        request.ragEffort ?? _demoSettings.defaultRagEffort;

    final List<PlannedSectionType> activeTypes = _detectRecommendedSections(request);
    final List<SectionBlueprint> sections = <SectionBlueprint>[];
    int orderIdx = 0;

    if (activeTypes.contains(PlannedSectionType.catalogDb)) {
      const String purpose =
          'Presentar elementos clave estructurados y filtrables por etiquetas directamente desde Firestore a 0 tokens.';
      sections.add(
        SectionBlueprint(
          sectionId: 'sec-catalog',
          sectionType: PlannedSectionType.catalogDb,
          order: orderIdx++,
          titleEs: 'Catálogo Estructurado',
          titleEn: 'Structured Catalog',
          layoutVariant: 'bento-grid',
          storageStrategy: StorageStrategy.firestoreCollection,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: true,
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
              purposeInstructions: purpose,
              rationale:
                  'Structured items filtered at 0 AI tokens directly via Firestore.',
            ),
          ],
        ),
      );
    }

    if (activeTypes.contains(PlannedSectionType.decisionEvaluator)) {
      const String purpose =
          'Evaluar entradas del visitante frente a criterios calibrados con semáforo y probabilidades en una sola pasada.';
      sections.add(
        SectionBlueprint(
          sectionId: 'sec-decision',
          sectionType: PlannedSectionType.decisionEvaluator,
          order: orderIdx++,
          titleEs: 'Evaluador Instantáneo',
          titleEn: 'Instant Evaluator',
          layoutVariant: 'split-panel',
          storageStrategy: StorageStrategy.staticCdn,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: true,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'system1-evaluator',
              widgetType: 'SemaphoreEvaluator',
              titleEs: 'Semáforo Calibrado',
              titleEn: 'Calibrated Semaphore',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.decisionModel,
              bindingId: decBindingId,
              purposeInstructions: purpose,
              rationale:
                  'Uses single-pass Decision Engine (${request.preferredDecisionProvider.value}) with 0 output tokens.',
            ),
          ],
        ),
      );
    }

    if (activeTypes.contains(PlannedSectionType.ragAssistant)) {
      const String purpose =
          'Responder preguntas y sintetizar contenido adaptado basándose en los documentos indexados en Firestore Vector Search.';
      sections.add(
        SectionBlueprint(
          sectionId: 'sec-rag',
          sectionType: PlannedSectionType.ragAssistant,
          order: orderIdx++,
          titleEs: 'Asistente Documental RAG',
          titleEn: 'Document RAG Assistant',
          layoutVariant: 'interactive-island',
          storageStrategy: StorageStrategy.firestoreVectorRag,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: true,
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
              purposeInstructions: purpose,
              rationale:
                  'Synthesizes personalized output grounded in Firestore Vector Search.',
            ),
          ],
        ),
      );
    }

    if (activeTypes.contains(PlannedSectionType.mediaGallery)) {
      const String purpose =
          'Mostrar imágenes y demos en vídeo subidos a Cloud Storage CDN sin coste de tokens.';
      sections.add(
        SectionBlueprint(
          sectionId: 'sec-media',
          sectionType: PlannedSectionType.mediaGallery,
          order: orderIdx++,
          titleEs: 'Galería Multimedia Interactiva (CDN 0-Tokens)',
          titleEn: 'Interactive Media Gallery (0-Token CDN)',
          layoutVariant: 'bento-grid',
          storageStrategy: StorageStrategy.staticCdn,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: true,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'media-gallery-widget',
              widgetType: 'MediaGalleryIsland',
              titleEs: 'Showcase Visual y Demos en Vídeo',
              titleEn: 'Visual Showcase & Video Demos',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.databaseOnly,
              bindingId: dbBindingId,
              purposeInstructions: purpose,
              rationale:
                  'Renders uploaded images/videos from Cloud Storage CDN at 0 tokens.',
            ),
          ],
        ),
      );
    }

    if (activeTypes.contains(PlannedSectionType.sandboxHtml)) {
      const String purpose =
          'Renderizar un bloque HTML/JS interactivo generado en /build dentro de un iframe con CSP estricta.';
      sections.add(
        SectionBlueprint(
          sectionId: 'sec-sandbox',
          sectionType: PlannedSectionType.sandboxHtml,
          order: orderIdx++,
          titleEs: 'Laboratorio Interactivo (Sandbox Aislado)',
          titleEn: 'Interactive Lab (Isolated Sandbox)',
          layoutVariant: 'interactive-island',
          storageStrategy: StorageStrategy.staticCdn,
          purposeInstructions: purpose,
          enabled: true,
          recommendedByAi: true,
          widgets: <WidgetBlueprint>[
            WidgetBlueprint(
              widgetId: 'sandbox-embed-widget',
              widgetType: 'SandboxIframeBlock',
              titleEs: 'Experimento Web Embebido',
              titleEn: 'Embedded Web Experiment',
              storageStrategy: StorageStrategy.staticCdn,
              engineType: InferenceEngineType.databaseOnly,
              bindingId: dbBindingId,
              purposeInstructions: purpose,
              rationale:
                  'Strict CSP sandboxed iframe for interactive demos at 0 tokens.',
            ),
          ],
        ),
      );
    }

    final SiteBlueprint blueprint = SiteBlueprint(
      blueprintId: fixedBlueprintId ?? 'bp-${request.siteId}-demo',
      siteId: request.siteId,
      subdomain: effectiveSubdomain.isEmpty ? 'site' : effectiveSubdomain,
      siteTitle: request.siteTitle,
      siteDescription: request.goalPrompt,
      recommendedTheme: request.preferredTheme,
      deploymentTarget: request.deploymentTarget,
      supportedLocales: request.supportedLocales,
      defaultLocale: request.supportedLocales.first,
      sources: request.sources,
      collections: <FirestoreCollectionSchema>[
        FirestoreCollectionSchema(
          collectionName: colName,
          firestorePathTemplate: 'sites/${request.siteId}/collections/$colName',
          purpose:
              'Zero-token filterable item catalog served directly from Firestore.',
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
          sourceIds:
              request.sources.map((ContextSource s) => s.sourceId).toList(),
        ),
      ],
      sections: sections,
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
              instructions:
                  'Rate the evaluated item quality/fit against the user rubric.',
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
          primaryProvider: ragProv.value,
          modelName: ragModel,
          modelTier: request.plannerModelTier,
          reasoningEffort: ragEffort,
          ragCollection: 'rag_chunks',
        ),
      ],
      plannerRationale:
          'Arquitectura híbrida \$0/mes para "${request.siteTitle}": colección Firestore "$colName" a 0 tokens, Motor de Decisión (${request.preferredDecisionProvider.value}) a 0 output tokens y Motor de RAG ($ragModel) sobre Firestore Vector Search (${request.deploymentTarget.value}).',
      createdAt: now,
      updatedAt: now,
    );

    return PlanSiteResponse(
      blueprint: blueprint,
      plannerProviderUsed:
          request.plannerProvider ?? _demoSettings.defaultCreationProvider,
      latencyMs: 64.2,
    );
  }

  BuildSiteResponse _buildDemoSite(BuildSiteRequest request) {
    final SiteBlueprint bp = request.blueprint;
    final SiteSummary? existing = _demoSites.cast<SiteSummary?>().firstWhere(
          (SiteSummary? s) => s?.siteId == bp.siteId,
          orElse: () => null,
        );
    final bool keepRoot = existing?.isRootPortfolio ?? false;
    final bool keepMaint = existing?.maintenanceMode ?? false;

    final List<PageSectionSpec> sections = bp.sections
        .where((SectionBlueprint sec) => sec.enabled)
        .map((SectionBlueprint sec) {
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
              if (w.purposeInstructions.isNotEmpty)
                'purpose_instructions': w.purposeInstructions,
            },
          );
        }).toList(),
      );
    }).toList();

    final Map<String, MediaAssetRef> mediaById = <String, MediaAssetRef>{};
    for (final UploadedMediaRecord r
        in _siteMedia[bp.siteId] ?? const <UploadedMediaRecord>[]) {
      mediaById[r.asset.assetId] = r.asset;
    }
    for (final ContextSource src in bp.sources) {
      if (src.sourceType == SourceType.mediaAsset &&
          !mediaById.containsKey(src.sourceId)) {
        final String mime =
            (src.metadata['mime_type'] ?? 'image/webp').toString();
        final int size =
            int.tryParse((src.metadata['size_bytes'] ?? '1024').toString()) ??
                1024;
        final String gcsPath = (src.metadata['gcs_object_path'] ??
                'sites/${bp.siteId}/media/${src.sourceId}-${src.title}')
            .toString();
        mediaById[src.sourceId] = MediaAssetRef(
          assetId: src.sourceId,
          gcsObjectPath: gcsPath,
          cdnUrl: src.uriOrRef,
          mimeType: mime,
          sizeBytes: size > 0 ? size : 1024,
          altTextEs: src.title ?? src.sourceId,
          altTextEn: src.title ?? src.sourceId,
        );
      }
    }

    final List<String> liveUrls = _computeDemoLiveUrls(
      siteId: bp.siteId,
      subdomain: bp.subdomain,
      deploymentTarget: bp.deploymentTarget,
      isRootPortfolio: keepRoot,
      customDomain: request.customDomain,
    );

    final SiteSpec spec = SiteSpec(
      specId: 'spec-${bp.siteId}-v1',
      siteId: bp.siteId,
      blueprintId: bp.blueprintId,
      subdomain: bp.subdomain,
      customDomain: request.customDomain,
      status:
          request.publishImmediately ? SiteStatus.published : SiteStatus.planned,
      deploymentTarget: bp.deploymentTarget,
      isRootPortfolio: keepRoot,
      maintenanceMode: keepMaint,
      liveUrls: liveUrls,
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
      mediaCatalogue: mediaById.values.toList(),
      exportConfig: ExportConfig(deploymentTarget: bp.deploymentTarget),
      i18nDictionary: <String, Map<String, String>>{
        'es': <String, String>{'site_title': bp.siteTitle},
        'en': <String, String>{'site_title': bp.siteTitle},
      },
      publishedAt: DateTime.now().toUtc(),
    );

    return BuildSiteResponse(
      siteSpec: spec,
      collectionsProvisioned: bp.collections
          .map((FirestoreCollectionSchema c) => c.collectionName)
          .toList(),
      ragIndexesConfigured:
          bp.ragIndexes.map((RagIndexConfig r) => r.indexId).toList(),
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
      blueprintId: found.blueprintId ?? 'bp-${found.siteId}-demo',
      subdomain: found.subdomain,
      status: found.status,
      deploymentTarget: found.deploymentTarget,
      isRootPortfolio: found.isRootPortfolio,
      maintenanceMode: found.maintenanceMode,
      liveUrls: found.liveUrls,
      designTokens: DesignTokens(theme: found.theme),
      exportConfig: ExportConfig(deploymentTarget: found.deploymentTarget),
      publishedAt: DateTime.now().toUtc(),
    );
  }
}
