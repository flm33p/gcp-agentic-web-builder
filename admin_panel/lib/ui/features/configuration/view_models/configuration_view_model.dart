import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../core/utils/passkey_bridge.dart';
import '../../../core/widgets/admin_widgets.dart';

/// Feedback sections inside ConfigurationView.
enum ConfigFeedbackSection {
  header,
  creation,
  web,
  decision,
  integrations,
  limits,
  legalObservability,
  passkeys,
}

/// Supported provider options strictly scoped per inference section.
class RoleProviderOption {
  const RoleProviderOption({
    required this.id,
    required this.label,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String subtitle;
}

/// ViewModel managing the 4-section Configuration UX:
/// 1) Inferencia para Creación, 2) Inferencia para Webs,
/// 3) Inferencia para Decisiones, 4) Integraciones Opcionales (GitHub & Telegram).
class ConfigurationViewModel extends ChangeNotifier {
  ConfigurationViewModel({required AdminRepository repository})
      : _repository = repository {
    settings = _repository.cachedSettings;
    connections = List<InferenceConnectionItem>.from(
      _repository.cachedConnections,
    );
    secrets = List<SecretStatusItem>.from(_repository.cachedSecrets);
    readiness = _repository.cachedReadiness;
  }

  final AdminRepository _repository;

  bool isLoading = false;
  bool isProbing = false;
  String? errorMessage;
  String? statusBanner;
  int lastPurgedExpiredCount = 0;

  final Map<ConfigFeedbackSection, BlockFeedback> _sectionFeedback =
      <ConfigFeedbackSection, BlockFeedback>{};

  BlockFeedback? feedbackFor(ConfigFeedbackSection section) =>
      _sectionFeedback[section];

  static ConfigFeedbackSection sectionForRole(ConnectionRole role) {
    return switch (role) {
      ConnectionRole.creation => ConfigFeedbackSection.creation,
      ConnectionRole.web => ConfigFeedbackSection.web,
      ConnectionRole.decision => ConfigFeedbackSection.decision,
    };
  }

  void clearSectionFeedback(ConfigFeedbackSection section) {
    final BlockFeedback? removed = _sectionFeedback.remove(section);
    if (removed != null) {
      if (removed.severity == FeedbackSeverity.error &&
          errorMessage == removed.message) {
        errorMessage = null;
      } else if (removed.severity != FeedbackSeverity.error &&
          statusBanner == removed.message) {
        statusBanner = null;
      }
      notifyListeners();
    }
  }

  void _setFeedback(
    ConfigFeedbackSection section,
    String message,
    FeedbackSeverity severity,
  ) {
    _sectionFeedback[section] = BlockFeedback(
      message: message,
      severity: severity,
    );
    if (severity == FeedbackSeverity.error) {
      errorMessage = message;
      statusBanner = null;
    } else {
      statusBanner = message;
      errorMessage = null;
    }
  }

  void _clearFeedback(ConfigFeedbackSection section) {
    _sectionFeedback.remove(section);
    errorMessage = null;
    statusBanner = null;
  }

  AdminSettingsPayload settings = const AdminSettingsPayload();
  List<InferenceConnectionItem> connections = <InferenceConnectionItem>[];
  List<SecretStatusItem> secrets = <SecretStatusItem>[];
  List<PasskeyItem> passkeys = <PasskeyItem>[];
  bool isManagingPasskey = false;
  bool get passkeySupported => isPasskeySupported;
  CapabilityReadiness readiness = const CapabilityReadiness();

  static const List<RoleProviderOption> generativeProviderOptions =
      <RoleProviderOption>[
    RoleProviderOption(
      id: 'gemini_ai_studio',
      label: 'Gemini AI Studio',
      subtitle: 'API Key directa de Google AI Studio (Free Tier o pago)',
    ),
    RoleProviderOption(
      id: 'vertex_ai',
      label: 'Vertex AI',
      subtitle: 'GCP IAM / Metadata Token con Project ID y región',
    ),
    RoleProviderOption(
      id: 'ollama_local',
      label: 'Ollama',
      subtitle: 'Servidor Ollama propio (URL HTTP/HTTPS y modelos locales)',
    ),
    RoleProviderOption(
      id: 'byok_openai_compatible',
      label: 'OpenAI-Compatible (BYOK)',
      subtitle: 'OpenAI, OpenRouter, Groq o cualquier proxy /v1 unificado',
    ),
  ];

  static const List<RoleProviderOption> decisionProviderOptions =
      <RoleProviderOption>[
    RoleProviderOption(
      id: 'gemini_decisions',
      label: 'Gemini Decisions (AI Studio)',
      subtitle: 'Evaluación en 1 pasada (0 output tokens)',
    ),
    RoleProviderOption(
      id: 'ollama_local',
      label: 'Ollama',
      subtitle: 'Evaluación determinista JSON sobre tu servidor Ollama',
    ),
    RoleProviderOption(
      id: 'cloudflare_clef',
      label: 'Cloudflare Workers AI (Clef)',
      subtitle: 'Requiere Account ID + API Token exclusivos de Cloudflare',
    ),
    RoleProviderOption(
      id: 'jev_api',
      label: 'Jev Decision API',
      subtitle: 'Endpoint Jev de clasificación/rúbrica calibrada',
    ),
    RoleProviderOption(
      id: 'calibrated_fallback',
      label: 'Heurístico Calibrado (Local · 0 tokens)',
      subtitle: 'Motor local determinista sin claves externas',
    ),
  ];

  static List<RoleProviderOption> providersForRole(ConnectionRole role) {
    return role == ConnectionRole.decision
        ? decisionProviderOptions
        : generativeProviderOptions;
  }

  List<InferenceConnectionItem> connectionsFor(ConnectionRole role) {
    return connections
        .where((InferenceConnectionItem item) => item.role == role)
        .toList();
  }

  SecretStatusItem statusFor(SecretProviderKey key) {
    return secrets.firstWhere(
      (SecretStatusItem s) => s.secretKey == key,
      orElse: () => SecretStatusItem(
        secretKey: key,
        label: key.value,
        configured: false,
        storageTarget: SecretStorageTarget.firestoreAes256Gcm,
        fingerprintSha256: '',
        expired: false,
      ),
    );
  }

  bool get githubConfigured {
    final SecretStatusItem st = statusFor(SecretProviderKey.githubToken);
    return st.configured && !st.expired;
  }

  bool get telegramBotConfigured {
    final SecretStatusItem st = statusFor(SecretProviderKey.telegramBotToken);
    return st.configured && !st.expired;
  }

  bool get telegramChatConfigured {
    final SecretStatusItem st = statusFor(SecretProviderKey.telegramChatId);
    return st.configured && !st.expired;
  }

  bool get telegramConfigured =>
      telegramBotConfigured && telegramChatConfigured;

  List<ReasoningEffort> supportedEffortsFor({
    required String provider,
    String? modelName,
    List<DiscoveredModelInfo> probedModels = const <DiscoveredModelInfo>[],
  }) {
    final String cleanModel = (modelName ?? '').trim();
    if (cleanModel.isNotEmpty) {
      for (final DiscoveredModelInfo info in probedModels) {
        if (info.modelId == cleanModel) {
          return info.supportedEfforts;
        }
      }
    }
    return allowedEffortsForModel(
      modelName: cleanModel.isEmpty ? null : cleanModel,
      provider: provider,
    );
  }

  void _applyResponse(AdminSettingsResponse resp) {
    settings = resp.settings;
    connections = List<InferenceConnectionItem>.from(resp.connections);
    secrets = List<SecretStatusItem>.from(resp.secrets);
    readiness = resp.readiness;
    lastPurgedExpiredCount = resp.purgedExpiredKeys.length;
  }

  Future<void> loadSettings() async {
    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.header);
    notifyListeners();
    try {
      final AdminSettingsResponse resp = await _repository.getAdminSettings();
      _applyResponse(resp);
      await loadPasskeys();
      if (resp.purgedExpiredKeys.isNotEmpty) {
        _setFeedback(
          ConfigFeedbackSection.header,
          'Se purgaron ${resp.purgedExpiredKeys.length} credenciales caducadas de la bóveda.',
          FeedbackSeverity.warning,
        );
      }
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.header,
        e.toString(),
        FeedbackSeverity.error,
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> createConnection(UpsertConnectionRequest request) async {
    final ConfigFeedbackSection target = sectionForRole(request.role);
    isLoading = true;
    _clearFeedback(target);
    notifyListeners();
    try {
      final AdminSettingsResponse resp =
          await _repository.createConnection(request);
      _applyResponse(resp);
      _setFeedback(
        target,
        'Conexión "${request.name.trim()}" cifrada (AES-256-GCM) en ${AdminRepository.roleDisplayName(request.role)}.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(target, e.toString(), FeedbackSeverity.error);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> updateConnection(
    String connectionId,
    UpsertConnectionRequest request,
  ) async {
    final ConfigFeedbackSection target = sectionForRole(request.role);
    isLoading = true;
    _clearFeedback(target);
    notifyListeners();
    try {
      final AdminSettingsResponse resp =
          await _repository.updateConnection(connectionId, request);
      _applyResponse(resp);
      _setFeedback(
        target,
        'Conexión "${request.name.trim()}" actualizada y cifrada.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(target, e.toString(), FeedbackSeverity.error);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteConnection(InferenceConnectionItem conn) async {
    final ConfigFeedbackSection target = sectionForRole(conn.role);
    isLoading = true;
    _clearFeedback(target);
    notifyListeners();
    try {
      final AdminSettingsResponse resp =
          await _repository.deleteConnection(conn.connectionId);
      _applyResponse(resp);
      _setFeedback(
        target,
        'Conexión "${conn.name}" eliminada permanentemente de la bóveda.',
        FeedbackSeverity.success,
      );
    } catch (e) {
      _setFeedback(target, e.toString(), FeedbackSeverity.error);
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<EndpointProbeResponse?> probeConnection({
    required String provider,
    ConnectionRole? role,
    String? connectionId,
    String? endpointUrl,
    String? apiKeyOverride,
    String? cloudflareAccountId,
    String? modelName,
    ReasoningEffort? reasoningEffort,
    String? testPrompt,
  }) async {
    final ConfigFeedbackSection target =
        role != null ? sectionForRole(role) : ConfigFeedbackSection.header;
    isProbing = true;
    notifyListeners();
    try {
      return await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: provider.trim().toLowerCase(),
          connectionId: connectionId,
          endpointUrl:
              endpointUrl?.trim().isEmpty ?? true ? null : endpointUrl!.trim(),
          apiKeyOverride: apiKeyOverride?.trim().isEmpty ?? true
              ? null
              : apiKeyOverride!.trim(),
          cloudflareAccountId: cloudflareAccountId?.trim().isEmpty ?? true
              ? null
              : cloudflareAccountId!.trim(),
          modelName:
              modelName?.trim().isEmpty ?? true ? null : modelName!.trim(),
          reasoningEffort: reasoningEffort,
          testPrompt:
              testPrompt?.trim().isEmpty ?? true ? null : testPrompt!.trim(),
        ),
      );
    } catch (e) {
      _setFeedback(target, e.toString(), FeedbackSeverity.error);
      return null;
    } finally {
      isProbing = false;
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
      _setFeedback(
        ConfigFeedbackSection.integrations,
        'El valor introducido debe tener al menos 4 caracteres.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }
    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.integrations);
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
      _applyResponse(resp);
      _setFeedback(
        ConfigFeedbackSection.integrations,
        'Credencial ${secretKey.value} cifrada con AES-256-GCM en Firestore.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.integrations,
        e.toString(),
        FeedbackSeverity.error,
      );
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteSecret(SecretProviderKey secretKey) async {
    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.integrations);
    notifyListeners();
    try {
      final AdminSettingsResponse resp =
          await _repository.deleteSecret(secretKey);
      _applyResponse(resp);
      _setFeedback(
        ConfigFeedbackSection.integrations,
        'Credencial ${secretKey.value} eliminada de la bóveda.',
        FeedbackSeverity.success,
      );
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.integrations,
        e.toString(),
        FeedbackSeverity.error,
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> upsertTelegram({
    required String botToken,
    required String chatId,
    DateTime? expiresAt,
  }) async {
    final String cleanToken = botToken.trim();
    final String cleanChat = chatId.trim();
    if (cleanToken.isEmpty && cleanChat.isEmpty) {
      _setFeedback(
        ConfigFeedbackSection.integrations,
        'Introduce el Bot Token y/o el Chat ID de Telegram antes de guardar.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }
    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.integrations);
    notifyListeners();
    try {
      final AdminSettingsResponse resp = await _repository.upsertTelegram(
        UpsertTelegramRequest(
          botToken: cleanToken.isEmpty ? null : cleanToken,
          chatId: cleanChat.isEmpty ? null : cleanChat,
          expiresAt: expiresAt,
        ),
      );
      _applyResponse(resp);
      _setFeedback(
        ConfigFeedbackSection.integrations,
        'Integración de Telegram guardada y cifrada con AES-256-GCM.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.integrations,
        e.toString(),
        FeedbackSeverity.error,
      );
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteTelegram() async {
    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.integrations);
    notifyListeners();
    try {
      final AdminSettingsResponse resp = await _repository.deleteTelegram();
      _applyResponse(resp);
      _setFeedback(
        ConfigFeedbackSection.integrations,
        'Integración de Telegram eliminada permanentemente.',
        FeedbackSeverity.success,
      );
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.integrations,
        e.toString(),
        FeedbackSeverity.error,
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> saveRuntimeLimits({
    required int harnessMaxTotalTokens,
    required int? harnessMaxOutputTokens,
    required int harnessMaxDurationSeconds,
    required int harnessStreamSliceMaxSeconds,
    required int harnessMaxRepairAttempts,
    required double requestTimeoutSeconds,
    required double streamInactivityTimeoutSeconds,
  }) async {
    String? validationError;
    if (harnessMaxTotalTokens < 4000 || harnessMaxTotalTokens > 2000000) {
      validationError =
          'El presupuesto máximo de tokens debe estar entre 4.000 y 2.000.000.';
    } else if (harnessMaxOutputTokens != null &&
        (harnessMaxOutputTokens < 1024 || harnessMaxOutputTokens > 65536)) {
      validationError =
          'El límite de salida por llamada debe ser vacío (Auto) o estar entre 1.024 y 65.536.';
    } else if (harnessMaxDurationSeconds < 30 ||
        harnessMaxDurationSeconds > 3600) {
      validationError =
          'La duración máxima del Harness debe estar entre 30 s y 3.600 s.';
    } else if (harnessStreamSliceMaxSeconds < 60 ||
        harnessStreamSliceMaxSeconds > 1500) {
      validationError =
          'La ventana de tramo SSE (auto-resume) debe estar entre 60 s y 1.500 s.';
    } else if (harnessMaxRepairAttempts < 0 || harnessMaxRepairAttempts > 5) {
      validationError =
          'Los intentos máximos de reparación deben estar entre 0 y 5.';
    } else if (requestTimeoutSeconds < 5.0 || requestTimeoutSeconds > 600.0) {
      validationError =
          'El timeout HTTP general debe estar entre 5 s y 600 s.';
    } else if (streamInactivityTimeoutSeconds < 15.0 ||
        streamInactivityTimeoutSeconds > 900.0) {
      validationError =
          'El timeout de inactividad en streaming debe estar entre 15 s y 900 s.';
    }

    if (validationError != null) {
      _setFeedback(
        ConfigFeedbackSection.limits,
        validationError,
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }

    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.limits);
    notifyListeners();
    try {
      final AdminSettingsPayload updatedPayload = settings.copyWith(
        harnessMaxTotalTokens: harnessMaxTotalTokens,
        harnessMaxOutputTokens: harnessMaxOutputTokens,
        harnessMaxDurationSeconds: harnessMaxDurationSeconds,
        harnessStreamSliceMaxSeconds: harnessStreamSliceMaxSeconds,
        harnessMaxRepairAttempts: harnessMaxRepairAttempts,
        requestTimeoutSeconds: requestTimeoutSeconds,
        controlPlaneStreamInactivityTimeoutSeconds:
            streamInactivityTimeoutSeconds,
      );
      final AdminSettingsResponse resp =
          await _repository.updateAdminSettings(updatedPayload);
      _applyResponse(resp);
      _setFeedback(
        ConfigFeedbackSection.limits,
        'Límites de tokens y tiempos guardados en Firestore y aplicados en vivo.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.limits,
        e.toString(),
        FeedbackSeverity.error,
      );
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> saveLegalAndObservability({
    required String legalOwnerName,
    required String legalContactEmail,
    required String grafanaDashboardUrl,
    required String gcpLogsExplorerUrl,
  }) async {
    final String owner = legalOwnerName.trim();
    final String email = legalContactEmail.trim();
    final String grafana = grafanaDashboardUrl.trim();
    final String gcpLogs = gcpLogsExplorerUrl.trim();

    if (grafana.isNotEmpty &&
        !grafana.startsWith('https://') &&
        !grafana.startsWith('http://')) {
      _setFeedback(
        ConfigFeedbackSection.legalObservability,
        'La URL de Grafana debe empezar por https:// o http://.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }
    if (gcpLogs.isNotEmpty &&
        !gcpLogs.startsWith('https://') &&
        !gcpLogs.startsWith('http://')) {
      _setFeedback(
        ConfigFeedbackSection.legalObservability,
        'La URL de GCP Cloud Logging debe empezar por https:// o http://.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }

    isLoading = true;
    _clearFeedback(ConfigFeedbackSection.legalObservability);
    notifyListeners();
    try {
      final AdminSettingsPayload updatedPayload = settings.copyWith(
        legalOwnerName: owner,
        legalContactEmail: email,
        grafanaDashboardUrl: grafana,
        gcpLogsExplorerUrl: gcpLogs,
      );
      final AdminSettingsResponse resp =
          await _repository.updateAdminSettings(updatedPayload);
      _applyResponse(resp);
      _setFeedback(
        ConfigFeedbackSection.legalObservability,
        'Aviso legal y enlaces de observabilidad guardados en Firestore.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.legalObservability,
        e.toString(),
        FeedbackSeverity.error,
      );
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadPasskeys() async {
    try {
      final ListPasskeysResponse resp = await _repository.listPasskeys();
      passkeys = List<PasskeyItem>.from(resp.passkeys);
    } catch (_) {
      // Keep existing passkey list if endpoint is unavailable on offline mocks.
    }
  }

  Future<bool> registerPasskey({String label = ''}) async {
    if (!isPasskeySupported) {
      _setFeedback(
        ConfigFeedbackSection.passkeys,
        'Este navegador no admite WebAuthn / Passkeys.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }
    isManagingPasskey = true;
    _clearFeedback(ConfigFeedbackSection.passkeys);
    notifyListeners();
    try {
      final String cleanLabel = label.trim();
      final PasskeyRegisterOptionsResponse options =
          await _repository.createPasskeyRegisterOptions(label: cleanLabel);
      final Map<String, dynamic> created =
          jsonDecode(await createPasskey(jsonEncode(options.toJson())))
              as Map<String, dynamic>;
      final List<String> transports =
          (created['transports'] as List<dynamic>? ?? <dynamic>[])
              .map((dynamic e) => e.toString())
              .toList();
      await _repository.verifyPasskeyRegistration(
        PasskeyRegisterVerifyRequest(
          challengeId: options.challengeId,
          label: cleanLabel,
          id: (created['id'] as String? ?? '').trim(),
          clientDataJson:
              (created['client_data_json'] as String? ?? '').trim(),
          attestationObject:
              (created['attestation_object'] as String? ?? '').trim(),
          transports: transports,
        ),
      );
      await loadPasskeys();
      _setFeedback(
        ConfigFeedbackSection.passkeys,
        'Passkey registrada. Ya puedes usarla en la pantalla de acceso.',
        FeedbackSeverity.success,
      );
      return true;
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.passkeys,
        'No se pudo registrar la passkey: $e',
        FeedbackSeverity.error,
      );
      return false;
    } finally {
      isManagingPasskey = false;
      notifyListeners();
    }
  }

  Future<void> deletePasskey(String passkeyId) async {
    isManagingPasskey = true;
    _clearFeedback(ConfigFeedbackSection.passkeys);
    notifyListeners();
    try {
      await _repository.deletePasskey(passkeyId);
      await loadPasskeys();
      _setFeedback(
        ConfigFeedbackSection.passkeys,
        'Passkey revocada.',
        FeedbackSeverity.success,
      );
    } catch (e) {
      _setFeedback(
        ConfigFeedbackSection.passkeys,
        'No se pudo revocar la passkey: $e',
        FeedbackSeverity.error,
      );
    } finally {
      isManagingPasskey = false;
      notifyListeners();
    }
  }
}
