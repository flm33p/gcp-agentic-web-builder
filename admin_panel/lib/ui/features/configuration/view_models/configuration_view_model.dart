import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';

/// Metadata describing each secret managed by the Control Plane AES-256-GCM Vault.
class SecretKeyMetadata {
  const SecretKeyMetadata({
    required this.key,
    required this.title,
    required this.description,
    required this.placeholder,
  });

  final SecretProviderKey key;
  final String title;
  final String description;
  final String placeholder;

  static const List<SecretKeyMetadata> catalog = <SecretKeyMetadata>[
    SecretKeyMetadata(
      key: SecretProviderKey.geminiApiKey,
      title: 'Google Gemini API Key (AI Studio & Decisions API)',
      description:
          'Usada por Inferencia para Creación, Inferencia de RAG (Gemini) y Motor de Decisión (gemini-decision-1) cuando USE_VERTEX_AI=false.',
      placeholder: 'AIzaSy...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.cloudflareAccountId,
      title: 'Cloudflare Account ID',
      description:
          'Identificador de cuenta para Pages, Workers AI (@cf/clef/clef-flash) y enrutamiento wildcard.',
      placeholder: 'cf_acct_...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.cloudflareApiToken,
      title: 'Cloudflare API Token',
      description:
          'Token con permisos de Cloudflare Pages, Workers AI y balanceo Multi-Cloud.',
      placeholder: 'cf_token_...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.byokApiKey,
      title: 'BYOK API Key (OpenAI / OpenRouter / Groq Compatible)',
      description:
          'Clave para endpoints compatibles OpenAI en Inferencia para Creación o RAG.',
      placeholder: 'sk-proj-...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.jevApiKey,
      title: 'Jev API Key (Motor de Decisión)',
      description: 'Clave para evaluaciones calibradas vía Jev Decision API.',
      placeholder: 'jev_live_...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.githubToken,
      title: 'GitHub Token (Ingesta Repositorios)',
      description:
          'Evita límites anónimos al sincronizar READMEs, estructura y releases vía ETag.',
      placeholder: 'ghp_...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.telegramBotToken,
      title: 'Telegram Bot Token (Auditoría MCP & Alertas)',
      description:
          'Dispara alertas operativas de seguridad en publicaciones, MCP y Chaos 500.',
      placeholder: '123456:ABC-DEF...',
    ),
    SecretKeyMetadata(
      key: SecretProviderKey.telegramChatId,
      title: 'Telegram Chat ID',
      description:
          'Canal o chat de destino del administrador para notificaciones.',
      placeholder: '-100123456789',
    ),
  ];

  static SecretKeyMetadata byKey(SecretProviderKey key) {
    return catalog.firstWhere((SecretKeyMetadata m) => m.key == key);
  }
}

/// ViewModel managing the 5-block Configuration & single Firestore AES-256-GCM Secret Vault.
class ConfigurationViewModel extends ChangeNotifier {
  ConfigurationViewModel({required AdminRepository repository})
      : _repository = repository {
    _applySettings(_repository.cachedSettings);
    readiness = _repository.cachedReadiness;
  }

  final AdminRepository _repository;

  bool isLoading = false;
  String? errorMessage;
  String? statusBanner;
  int lastPurgedExpiredCount = 0;

  late List<GenerativeProvider> enabledGenerativeProviders;
  late List<DecisionProvider> enabledDecisionProviders;
  late GenerativeProvider defaultCreationProvider;
  late String defaultCreationModel;
  late ReasoningEffort defaultCreationEffort;
  late GenerativeProvider defaultRagProvider;
  late String defaultRagModel;
  late ReasoningEffort defaultRagEffort;
  late DecisionProvider defaultDecisionProvider;
  late String defaultDecisionModel;
  late bool useVertexAi;
  late int dataPlaneRateLimitPerMin;
  late String ollamaBaseUrl;
  late String ollamaDefaultModel;
  late String byokOpenaiBaseUrl;
  late String byokDefaultModel;
  late String jevApiUrl;

  late CapabilityReadiness readiness;
  List<SecretStatusItem> secrets = <SecretStatusItem>[];
  final Set<String> probingProviders = <String>{};
  final Map<String, EndpointProbeResponse> probeResults =
      <String, EndpointProbeResponse>{};

  EndpointProbeResponse? probeResultFor(String provider) =>
      probeResults[provider] ?? _repository.lastProbeFor(provider);

  List<DiscoveredModelInfo> catalogFor(String provider) =>
      _repository.catalogForProvider(provider);

  ModelTier _inferTier(String modelName) {
    final String lower = modelName.trim().toLowerCase();
    if (lower.contains('carbon')) {
      return ModelTier.high;
    }
    if (lower.contains('argon')) {
      return ModelTier.mid;
    }
    return ModelTier.low;
  }

  List<ReasoningEffort> supportedEffortsFor({
    required String provider,
    String? modelName,
  }) {
    final String effectiveModel = modelName ??
        (provider == GenerativeProvider.ollamaLocal.value
            ? ollamaDefaultModel
            : provider == GenerativeProvider.byokOpenaiCompatible.value
                ? byokDefaultModel
                : defaultCreationModel);
    return _repository.supportedEffortsFor(
      provider: provider,
      modelName: effectiveModel,
      modelTier: _inferTier(effectiveModel),
    );
  }

  void _applySettings(AdminSettingsPayload settings) {
    enabledGenerativeProviders =
        List<GenerativeProvider>.from(settings.enabledGenerativeProviders);
    enabledDecisionProviders =
        List<DecisionProvider>.from(settings.enabledDecisionProviders);
    defaultCreationProvider = settings.defaultCreationProvider;
    defaultCreationModel = settings.defaultCreationModel;
    defaultCreationEffort = settings.defaultCreationEffort;
    defaultRagProvider = settings.defaultRagProvider;
    defaultRagModel = settings.defaultRagModel;
    defaultRagEffort = settings.defaultRagEffort;
    defaultDecisionProvider = settings.defaultDecisionProvider;
    defaultDecisionModel = settings.defaultDecisionModel;
    useVertexAi = settings.useVertexAi;
    dataPlaneRateLimitPerMin = settings.dataPlaneRateLimitPerMin;
    ollamaBaseUrl = settings.ollamaBaseUrl;
    ollamaDefaultModel = settings.ollamaDefaultModel;
    byokOpenaiBaseUrl = settings.byokOpenaiBaseUrl;
    byokDefaultModel = settings.byokDefaultModel;
    jevApiUrl = settings.jevApiUrl;
  }

  SecretStatusItem statusFor(SecretProviderKey key) {
    return secrets.firstWhere(
      (SecretStatusItem s) => s.secretKey == key,
      orElse: () => SecretStatusItem(
        secretKey: key,
        label: key.value,
        configured: false,
        storageTarget: SecretStorageTarget.firestoreAes256Gcm,
        maskedValue: '',
        fingerprintSha256: '',
        expired: false,
      ),
    );
  }

  Future<void> loadSettings() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final AdminSettingsResponse resp = await _repository.getAdminSettings();
      _applySettings(resp.settings);
      secrets = resp.secrets;
      readiness = resp.readiness;
      lastPurgedExpiredCount = resp.purgedExpiredKeys.length;
      if (resp.purgedExpiredKeys.isNotEmpty) {
        statusBanner =
            'Se han purgado automáticamente ${resp.purgedExpiredKeys.length} API key(s) caducadas: ${resp.purgedExpiredKeys.map((SecretProviderKey k) => k.value).join(", ")}.';
      }
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveSettings() async {
    if (enabledGenerativeProviders.isEmpty) {
      errorMessage =
          'Debes mantener al menos un proveedor de Inferencia (Creación / RAG) habilitado.';
      notifyListeners();
      return;
    }
    if (enabledDecisionProviders.isEmpty) {
      errorMessage =
          'Debes mantener al menos un proveedor de Motor de Decisión habilitado.';
      notifyListeners();
      return;
    }

    isLoading = true;
    errorMessage = null;
    statusBanner = null;
    notifyListeners();
    try {
      final AdminSettingsPayload payload = AdminSettingsPayload(
        defaultSecretStorage: SecretStorageTarget.firestoreAes256Gcm,
        enabledGenerativeProviders: enabledGenerativeProviders,
        enabledDecisionProviders: enabledDecisionProviders,
        defaultCreationProvider: defaultCreationProvider,
        defaultCreationModel: defaultCreationModel.trim(),
        defaultCreationEffort: defaultCreationEffort,
        defaultRagProvider: defaultRagProvider,
        defaultRagModel: defaultRagModel.trim(),
        defaultRagEffort: defaultRagEffort,
        defaultDecisionProvider: defaultDecisionProvider,
        defaultDecisionModel: defaultDecisionModel.trim(),
        useVertexAi: useVertexAi,
        demoPanelIsolatedNetwork: true,
        dataPlaneRateLimitPerMin: dataPlaneRateLimitPerMin,
        ollamaBaseUrl: ollamaBaseUrl.trim(),
        ollamaDefaultModel: ollamaDefaultModel.trim(),
        byokOpenaiBaseUrl: byokOpenaiBaseUrl.trim(),
        byokDefaultModel: byokDefaultModel.trim(),
        jevApiUrl: jevApiUrl.trim(),
      );
      final AdminSettingsResponse resp =
          await _repository.updateAdminSettings(payload);
      _applySettings(resp.settings);
      secrets = resp.secrets;
      readiness = resp.readiness;
      lastPurgedExpiredCount = resp.purgedExpiredKeys.length;
      statusBanner = 'Configuración guardada y capacidades sincronizadas.';
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> upsertSecret({
    required SecretProviderKey secretKey,
    required String rawSecretValue,
    DateTime? expiresAt,
  }) async {
    final String trimmed = rawSecretValue.trim();
    if (trimmed.length < 4) {
      errorMessage = 'La API key introducida debe tener al menos 4 caracteres.';
      notifyListeners();
      return false;
    }

    isLoading = true;
    errorMessage = null;
    statusBanner = null;
    notifyListeners();
    try {
      final AdminSettingsResponse resp = await _repository.upsertSecret(
        UpsertSecretRequest(
          secretKey: secretKey,
          secretValue: trimmed,
          storageTarget: SecretStorageTarget.firestoreAes256Gcm,
          expiresAt: expiresAt,
        ),
      );
      _applySettings(resp.settings);
      secrets = resp.secrets;
      readiness = resp.readiness;
      lastPurgedExpiredCount = resp.purgedExpiredKeys.length;
      final SecretStatusItem updated = statusFor(secretKey);
      statusBanner =
          'Clave ${secretKey.value} cifrada con AES-256-GCM en Firestore (${updated.maskedValue}).';
      return true;
    } catch (e) {
      errorMessage = e.toString();
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteSecret(SecretProviderKey secretKey) async {
    isLoading = true;
    errorMessage = null;
    statusBanner = null;
    notifyListeners();
    try {
      final AdminSettingsResponse resp =
          await _repository.deleteSecret(secretKey);
      _applySettings(resp.settings);
      secrets = resp.secrets;
      readiness = resp.readiness;
      lastPurgedExpiredCount = resp.purgedExpiredKeys.length;
      statusBanner =
          'Clave ${secretKey.value} eliminada permanentemente de la bóveda.';
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void toggleGenerativeProvider(GenerativeProvider provider, bool enabled) {
    final List<GenerativeProvider> next =
        List<GenerativeProvider>.from(enabledGenerativeProviders);
    if (enabled && !next.contains(provider)) {
      next.add(provider);
    } else if (!enabled && next.length > 1) {
      next.remove(provider);
    }
    enabledGenerativeProviders = next;
    notifyListeners();
  }

  void toggleDecisionProvider(DecisionProvider provider, bool enabled) {
    final List<DecisionProvider> next =
        List<DecisionProvider>.from(enabledDecisionProviders);
    if (enabled && !next.contains(provider)) {
      next.add(provider);
    } else if (!enabled && next.length > 1) {
      next.remove(provider);
    }
    enabledDecisionProviders = next;
    notifyListeners();
  }

  void setDefaultCreationProvider(GenerativeProvider provider) {
    defaultCreationProvider = provider;
    final List<String> catalogIds = catalogFor(provider.value)
        .map((DiscoveredModelInfo m) => m.modelId)
        .toList();
    if (catalogIds.isNotEmpty && !catalogIds.contains(defaultCreationModel)) {
      defaultCreationModel = catalogIds.first;
    }
    final List<ReasoningEffort> allowed = supportedEffortsFor(
      provider: provider.value,
      modelName: defaultCreationModel,
    );
    if (!allowed.contains(defaultCreationEffort)) {
      defaultCreationEffort = allowed.contains(ReasoningEffort.high)
          ? ReasoningEffort.high
          : (allowed.contains(ReasoningEffort.medium)
              ? ReasoningEffort.medium
              : allowed.first);
    }
    notifyListeners();
  }

  void setDefaultCreationModel(String model) {
    defaultCreationModel = model;
    final List<ReasoningEffort> allowed = supportedEffortsFor(
      provider: defaultCreationProvider.value,
      modelName: model,
    );
    if (!allowed.contains(defaultCreationEffort)) {
      defaultCreationEffort = allowed.contains(ReasoningEffort.medium)
          ? ReasoningEffort.medium
          : allowed.first;
    }
    notifyListeners();
  }

  void setDefaultCreationEffort(ReasoningEffort effort) {
    defaultCreationEffort = effort;
    notifyListeners();
  }

  void setDefaultRagProvider(GenerativeProvider provider) {
    defaultRagProvider = provider;
    final List<String> catalogIds = catalogFor(provider.value)
        .map((DiscoveredModelInfo m) => m.modelId)
        .toList();
    if (catalogIds.isNotEmpty && !catalogIds.contains(defaultRagModel)) {
      defaultRagModel = catalogIds.first;
    }
    final List<ReasoningEffort> allowed = supportedEffortsFor(
      provider: provider.value,
      modelName: defaultRagModel,
    );
    if (!allowed.contains(defaultRagEffort)) {
      defaultRagEffort = allowed.contains(ReasoningEffort.medium)
          ? ReasoningEffort.medium
          : allowed.first;
    }
    notifyListeners();
  }

  void setDefaultRagModel(String model) {
    defaultRagModel = model;
    final List<ReasoningEffort> allowed = supportedEffortsFor(
      provider: defaultRagProvider.value,
      modelName: model,
    );
    if (!allowed.contains(defaultRagEffort)) {
      defaultRagEffort = allowed.contains(ReasoningEffort.medium)
          ? ReasoningEffort.medium
          : allowed.first;
    }
    notifyListeners();
  }

  void setDefaultRagEffort(ReasoningEffort effort) {
    defaultRagEffort = effort;
    notifyListeners();
  }

  void setDefaultDecisionProvider(DecisionProvider provider) {
    defaultDecisionProvider = provider;
    final List<String> catalogIds = catalogFor(provider.value)
        .map((DiscoveredModelInfo m) => m.modelId)
        .toList();
    if (catalogIds.isNotEmpty && !catalogIds.contains(defaultDecisionModel)) {
      defaultDecisionModel = catalogIds.first;
    }
    notifyListeners();
  }

  void setDefaultDecisionModel(String model) {
    defaultDecisionModel = model;
    notifyListeners();
  }

  void setOllamaDefaultModel(String value) {
    ollamaDefaultModel = value;
    notifyListeners();
  }

  void setByokDefaultModel(String value) {
    byokDefaultModel = value;
    notifyListeners();
  }

  void setUseVertexAi(bool value) {
    useVertexAi = value;
    notifyListeners();
  }

  void setDataPlaneRateLimit(int value) {
    dataPlaneRateLimitPerMin = value.clamp(1, 600);
    notifyListeners();
  }

  Future<EndpointProbeResponse?> probeEndpoint({
    required String provider,
    String? endpointUrl,
    String? modelName,
    ReasoningEffort? reasoningEffort,
    String? testPrompt,
  }) async {
    final String key = provider.trim().toLowerCase();
    probingProviders.add(key);
    errorMessage = null;
    notifyListeners();
    try {
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: key,
          endpointUrl:
              endpointUrl?.trim().isEmpty ?? true ? null : endpointUrl!.trim(),
          modelName:
              modelName?.trim().isEmpty ?? true ? null : modelName!.trim(),
          reasoningEffort: reasoningEffort,
          testPrompt:
              testPrompt?.trim().isEmpty ?? true ? null : testPrompt!.trim(),
        ),
      );
      probeResults[key] = resp;
      if (resp.reachable && resp.models.isNotEmpty) {
        final List<String> modelIds =
            resp.models.map((DiscoveredModelInfo m) => m.modelId).toList();
        if (key == 'ollama_local' &&
            !modelIds.contains(ollamaDefaultModel.trim())) {
          ollamaDefaultModel = modelIds.first;
        } else if (key == 'byok_openai_compatible' &&
            !modelIds.contains(byokDefaultModel.trim())) {
          byokDefaultModel = modelIds.first;
        }
      }
      statusBanner = resp.reachable
          ? 'Endpoint $key OK (${resp.latencyMs.toStringAsFixed(0)} ms): ${resp.message}'
          : 'Endpoint $key no accesible: ${resp.message}';
      return resp;
    } catch (e) {
      errorMessage = e.toString();
      return null;
    } finally {
      probingProviders.remove(key);
      notifyListeners();
    }
  }
}
