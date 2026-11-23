import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';

/// ViewModel for View 1 (`Crear Proyecto`): Smart capability blocking, conditional subdomain,
/// 3 separated inference engines (Creation, RAG, Decision), and Signed URL media uploads.
class ProjectWizardViewModel extends ChangeNotifier {
  ProjectWizardViewModel({
    required AdminRepository repository,
  }) : _repository = repository {
    _repository.settingsVersion.addListener(_onRepositorySettingsChanged);
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
  }

  final AdminRepository _repository;

  String _selectedTemplateId = 'empty';
  String _siteId = '';
  String _subdomain = '';
  String _siteTitle = '';
  String _goalPrompt = '';
  StyleTheme _preferredTheme = StyleTheme.minimal;
  DeploymentTarget _deploymentTarget = DeploymentTarget.gcpPrimary;
  final List<LocaleCode> _supportedLocales = <LocaleCode>[
    LocaleCode.es,
    LocaleCode.en,
  ];
  GenerativeProvider? _plannerProvider;
  ModelTier _plannerModelTier = ModelTier.low;
  ReasoningEffort _plannerEffort = ReasoningEffort.high;
  String _plannerModelOverride = '';

  GenerativeProvider? _ragProvider;
  String _ragModelOverride = '';
  ReasoningEffort _ragEffort = ReasoningEffort.medium;

  DecisionProvider _preferredDecisionProvider = DecisionProvider.geminiDecisions;
  String _decisionModelOverride = '';

  bool _autoDetectSections = true;
  final List<PlannedSectionType> _manualSections = <PlannedSectionType>[
    PlannedSectionType.catalogDb,
    PlannedSectionType.decisionEvaluator,
    PlannedSectionType.ragAssistant,
  ];

  final List<ContextSource> _sources = <ContextSource>[];
  final List<UploadedMediaRecord> _uploadedMedia = <UploadedMediaRecord>[];

  bool _isUploadingMedia = false;
  bool _isGeneratingPlan = false;
  bool _isProbingPlanner = false;
  bool _isProbingDecision = false;
  String? _statusMessage;
  String? _errorMessage;
  PlanSiteResponse? _lastPlanResponse;

  @override
  void dispose() {
    _repository.settingsVersion.removeListener(_onRepositorySettingsChanged);
    super.dispose();
  }

  void _onRepositorySettingsChanged() {
    notifyListeners();
  }

  Future<void> refreshReadiness() async {
    try {
      await _repository.getAdminSettings();
    } catch (_) {
      // Keep current cached readiness if backend is unreachable during pre-fetch.
    }
    notifyListeners();
  }

  String get selectedTemplateId => _selectedTemplateId;
  String get siteId => _siteId;
  String get subdomain => _subdomain;
  String get siteTitle => _siteTitle;
  String get goalPrompt => _goalPrompt;
  StyleTheme get preferredTheme => _preferredTheme;
  DeploymentTarget get deploymentTarget => _deploymentTarget;
  List<LocaleCode> get supportedLocales =>
      List<LocaleCode>.unmodifiable(_supportedLocales);
  GenerativeProvider? get plannerProvider => _plannerProvider;
  ModelTier get plannerModelTier => _plannerModelTier;
  ReasoningEffort get plannerEffort => _plannerEffort;
  String get plannerModelOverride => _plannerModelOverride;
  GenerativeProvider? get ragProvider => _ragProvider;
  String get ragModelOverride => _ragModelOverride;
  ReasoningEffort get ragEffort => _ragEffort;
  DecisionProvider get preferredDecisionProvider => _preferredDecisionProvider;
  String get decisionModelOverride => _decisionModelOverride;
  bool get autoDetectSections => _autoDetectSections;
  List<PlannedSectionType> get manualSections =>
      List<PlannedSectionType>.unmodifiable(_manualSections);
  List<ContextSource> get sources => List<ContextSource>.unmodifiable(_sources);
  List<UploadedMediaRecord> get uploadedMedia =>
      List<UploadedMediaRecord>.unmodifiable(_uploadedMedia);
  bool get isUploadingMedia => _isUploadingMedia;
  bool get isGeneratingPlan => _isGeneratingPlan;
  bool get isProbingPlanner => _isProbingPlanner;
  bool get isProbingDecision => _isProbingDecision;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  PlanSiteResponse? get lastPlanResponse => _lastPlanResponse;

  List<GenerativeProvider> get availableGenerativeProviders =>
      _repository.cachedSettings.enabledGenerativeProviders;

  List<DecisionProvider> get availableDecisionProviders =>
      _repository.cachedSettings.enabledDecisionProviders;

  bool get requiresSubdomain =>
      _deploymentTarget == DeploymentTarget.cloudflareEdge ||
      _deploymentTarget == DeploymentTarget.hybridLoadBalanced;

  String get publicBaseDomain =>
      _repository.cachedReadiness.publicBaseDomain ?? 'flm33p.com';

  GenerativeProvider get effectiveCreationProvider =>
      _plannerProvider ?? _repository.cachedSettings.defaultCreationProvider;

  String get effectivePlannerProviderId => effectiveCreationProvider.value;

  GenerativeProvider get effectiveRagProvider =>
      _ragProvider ?? _repository.cachedSettings.defaultRagProvider;

  String get effectiveRagProviderId => effectiveRagProvider.value;

  List<DiscoveredModelInfo> get plannerCatalog =>
      _repository.catalogForProvider(effectivePlannerProviderId);

  List<DiscoveredModelInfo> get ragCatalog =>
      _repository.catalogForProvider(effectiveRagProviderId);

  List<DiscoveredModelInfo> get decisionCatalog =>
      _repository.catalogForProvider(_preferredDecisionProvider.value);

  EndpointProbeResponse? get plannerProbeResult =>
      _repository.lastProbeFor(effectivePlannerProviderId);

  EndpointProbeResponse? get decisionProbeResult =>
      _repository.lastProbeFor(_preferredDecisionProvider.value);

  List<ReasoningEffort> get allowedEfforts => _repository.supportedEffortsFor(
        provider: effectivePlannerProviderId,
        modelName: _plannerModelOverride.trim().isEmpty
            ? null
            : _plannerModelOverride.trim(),
        modelTier: _plannerModelTier,
      );

  List<ReasoningEffort> get allowedRagEfforts =>
      _repository.supportedEffortsFor(
        provider: effectiveRagProviderId,
        modelName: _ragModelOverride.trim().isEmpty
            ? _repository.cachedSettings.defaultRagModel
            : _ragModelOverride.trim(),
      );

  static bool _isValidHttpUrl(String raw) {
    final Uri? parsed = Uri.tryParse(raw.trim());
    return parsed != null &&
        (parsed.isScheme('http') || parsed.isScheme('https')) &&
        parsed.host.isNotEmpty;
  }

  bool _isGenerativeReady(GenerativeProvider provider, {required bool isCreation}) {
    if (_repository.isDemoSession) {
      if (provider == GenerativeProvider.byokOpenaiCompatible) {
        return _repository.isSecretConfigured(SecretProviderKey.byokApiKey) &&
            _isValidHttpUrl(_repository.cachedSettings.byokOpenaiBaseUrl);
      }
      return true;
    }

    final CapabilityReadiness r = _repository.cachedReadiness;
    if (isCreation && provider == r.creationProvider && r.creationReady) {
      return true;
    }
    if (!isCreation && provider == r.ragProvider && r.ragReady) {
      return true;
    }

    return switch (provider) {
      GenerativeProvider.geminiAiStudio =>
        _repository.isSecretConfigured(SecretProviderKey.geminiApiKey),
      GenerativeProvider.vertexAi => _repository.cachedSettings.useVertexAi,
      GenerativeProvider.ollamaLocal =>
        _isValidHttpUrl(_repository.cachedSettings.ollamaBaseUrl),
      GenerativeProvider.byokOpenaiCompatible =>
        _repository.isSecretConfigured(SecretProviderKey.byokApiKey) &&
            _isValidHttpUrl(_repository.cachedSettings.byokOpenaiBaseUrl),
    };
  }

  bool _isCloudflareReady() {
    if (_repository.isDemoSession) {
      return true;
    }
    return _repository.cachedReadiness.cloudflareReady ||
        (_repository.isSecretConfigured(SecretProviderKey.cloudflareAccountId) &&
            _repository.isSecretConfigured(SecretProviderKey.cloudflareApiToken));
  }

  bool _isDecisionReady(DecisionProvider provider) {
    if (_repository.isDemoSession) {
      if (provider == DecisionProvider.jevApi) {
        return _repository.isSecretConfigured(SecretProviderKey.jevApiKey) &&
            _isValidHttpUrl(_repository.cachedSettings.jevApiUrl);
      }
      return true;
    }

    final CapabilityReadiness r = _repository.cachedReadiness;
    if (provider == r.decisionProvider && r.decisionReady) {
      return true;
    }

    return switch (provider) {
      DecisionProvider.geminiDecisions =>
        _repository.isSecretConfigured(SecretProviderKey.geminiApiKey),
      DecisionProvider.cloudflareClef => _isCloudflareReady(),
      DecisionProvider.jevApi =>
        _repository.isSecretConfigured(SecretProviderKey.jevApiKey) &&
            _isValidHttpUrl(_repository.cachedSettings.jevApiUrl),
      DecisionProvider.ollamaLocal =>
        _isValidHttpUrl(_repository.cachedSettings.ollamaBaseUrl),
      DecisionProvider.calibratedFallback => true,
    };
  }

  /// Smart capability blocking evaluating Creation, Cloudflare, RAG, and Decision readiness.
  List<String> get missingConfigPrerequisites {
    final List<String> missing = <String>[];
    if (!_isGenerativeReady(effectiveCreationProvider, isCreation: true)) {
      missing.add(
        'Inferencia para Creación (${effectiveCreationProvider.value}) sin API key o endpoint válido',
      );
    }
    if (requiresSubdomain && !_isCloudflareReady()) {
      missing.add(
        'Cloudflare Account ID / API Token requerido para ${_deploymentTarget.value}',
      );
    }
    final bool ragExplicit =
        !_autoDetectSections && _manualSections.contains(PlannedSectionType.ragAssistant);
    if (ragExplicit && !_isGenerativeReady(effectiveRagProvider, isCreation: false)) {
      missing.add(
        'Inferencia de RAG (${effectiveRagProvider.value}) sin configurar',
      );
    }
    final bool decExplicit = !_autoDetectSections &&
        _manualSections.contains(PlannedSectionType.decisionEvaluator);
    if (decExplicit && !_isDecisionReady(_preferredDecisionProvider)) {
      missing.add(
        'Motor de Decisión (${_preferredDecisionProvider.value}) sin configurar',
      );
    }
    return missing;
  }

  bool get isBlockedByConfig => missingConfigPrerequisites.isNotEmpty;

  bool get isMissingRequiredSubdomain =>
      requiresSubdomain && _subdomain.trim().isEmpty;

  bool get canGeneratePlan => !isBlockedByConfig && !_isGeneratingPlan;

  void applyTemplate(PrdSiteTemplate template) {
    final PlanSiteRequest req = template.request;
    _selectedTemplateId = template.id;
    _siteId = req.siteId;
    _subdomain = req.subdomain ?? '';
    _siteTitle = req.siteTitle;
    _goalPrompt = req.goalPrompt;
    _preferredTheme = req.preferredTheme;
    _deploymentTarget = req.deploymentTarget;
    _supportedLocales
      ..clear()
      ..addAll(req.supportedLocales);
    _plannerProvider = req.plannerProvider;
    _plannerModelTier = req.plannerModelTier;
    _plannerEffort = req.plannerEffort;
    _plannerModelOverride = req.plannerModel ?? '';
    _ragProvider = req.ragProvider;
    _ragModelOverride = req.ragModel ?? '';
    _ragEffort = req.ragEffort ?? _repository.cachedSettings.defaultRagEffort;
    _preferredDecisionProvider = req.preferredDecisionProvider;
    _decisionModelOverride = req.decisionModel ?? '';
    if (req.requestedSections.isNotEmpty) {
      _autoDetectSections = false;
      _manualSections
        ..clear()
        ..addAll(req.requestedSections);
    } else {
      _autoDetectSections = true;
    }
    _sources
      ..clear()
      ..addAll(req.sources);
    _uploadedMedia
      ..clear()
      ..addAll(
        _siteId.isEmpty
            ? const <UploadedMediaRecord>[]
            : _repository.mediaForSite(_siteId),
      );
    _statusMessage = 'Plantilla "${template.label}" cargada.';
    _errorMessage = null;
    notifyListeners();
  }

  void updateProjectMetadata({
    String? siteId,
    String? subdomain,
    String? siteTitle,
    String? goalPrompt,
  }) {
    if (siteId != null) {
      _siteId = siteId.trim();
      if (_siteId == 'portfolio') {
        _deploymentTarget = DeploymentTarget.hybridLoadBalanced;
      }
    }
    if (subdomain != null) {
      _subdomain = subdomain.trim().toLowerCase();
    }
    if (siteTitle != null) {
      _siteTitle = siteTitle;
    }
    if (goalPrompt != null) {
      _goalPrompt = goalPrompt;
    }
    notifyListeners();
  }

  void setTheme(StyleTheme theme) {
    _preferredTheme = theme;
    notifyListeners();
  }

  void setDeploymentTarget(DeploymentTarget target) {
    _deploymentTarget = target;
    if (requiresSubdomain && _subdomain.trim().isEmpty && _siteId.trim().isNotEmpty) {
      _subdomain = _siteId
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
    }
    notifyListeners();
  }

  void setAutoDetectSections(bool value) {
    _autoDetectSections = value;
    notifyListeners();
  }

  void toggleManualSection(PlannedSectionType sectionType, bool selected) {
    if (selected && !_manualSections.contains(sectionType)) {
      _manualSections.add(sectionType);
    } else if (!selected && _manualSections.length > 1) {
      _manualSections.remove(sectionType);
    }
    notifyListeners();
  }

  void toggleLocale(LocaleCode locale) {
    if (_supportedLocales.contains(locale)) {
      if (_supportedLocales.length > 1) {
        _supportedLocales.remove(locale);
      }
    } else {
      _supportedLocales.add(locale);
    }
    notifyListeners();
  }

  void setPlannerProvider(GenerativeProvider? provider) {
    _plannerProvider = provider;
    final List<String> catalogIds =
        plannerCatalog.map((DiscoveredModelInfo m) => m.modelId).toList();
    if (_plannerModelOverride.trim().isNotEmpty &&
        !catalogIds.contains(_plannerModelOverride.trim())) {
      _plannerModelOverride = catalogIds.isNotEmpty ? catalogIds.first : '';
    } else if (_plannerModelOverride.trim().isEmpty &&
        (provider == GenerativeProvider.ollamaLocal ||
            provider == GenerativeProvider.byokOpenaiCompatible) &&
        catalogIds.isNotEmpty) {
      _plannerModelOverride = catalogIds.first;
    }
    _clampPlannerEffort();
    notifyListeners();
  }

  void setPlannerEffort(ReasoningEffort effort) {
    _plannerEffort = effort;
    notifyListeners();
  }

  void setPlannerModelOverride(String modelName) {
    _plannerModelOverride = modelName;
    final String lower = modelName.trim().toLowerCase();
    if (lower.contains('argon')) {
      _plannerModelTier = ModelTier.mid;
    } else if (lower.contains('carbon')) {
      _plannerModelTier = ModelTier.high;
    } else if (lower.contains('hydrogen')) {
      _plannerModelTier = ModelTier.low;
    }
    _clampPlannerEffort();
    notifyListeners();
  }

  void _clampPlannerEffort() {
    final List<ReasoningEffort> allowed = allowedEfforts;
    if (!allowed.contains(_plannerEffort)) {
      _plannerEffort = allowed.contains(ReasoningEffort.high)
          ? ReasoningEffort.high
          : (allowed.contains(ReasoningEffort.medium)
              ? ReasoningEffort.medium
              : allowed.first);
    }
  }

  void setRagProvider(GenerativeProvider? provider) {
    _ragProvider = provider;
    final List<String> ids =
        ragCatalog.map((DiscoveredModelInfo m) => m.modelId).toList();
    if (_ragModelOverride.trim().isNotEmpty && !ids.contains(_ragModelOverride.trim())) {
      _ragModelOverride = ids.isNotEmpty ? ids.first : '';
    }
    final List<ReasoningEffort> allowed = allowedRagEfforts;
    if (!allowed.contains(_ragEffort)) {
      _ragEffort = allowed.contains(ReasoningEffort.medium)
          ? ReasoningEffort.medium
          : allowed.first;
    }
    notifyListeners();
  }

  void setRagModelOverride(String modelName) {
    _ragModelOverride = modelName;
    final List<ReasoningEffort> allowed = allowedRagEfforts;
    if (!allowed.contains(_ragEffort)) {
      _ragEffort = allowed.contains(ReasoningEffort.medium)
          ? ReasoningEffort.medium
          : allowed.first;
    }
    notifyListeners();
  }

  void setRagEffort(ReasoningEffort effort) {
    _ragEffort = effort;
    notifyListeners();
  }

  void setPreferredDecisionProvider(DecisionProvider provider) {
    _preferredDecisionProvider = provider;
    final List<String> ids =
        decisionCatalog.map((DiscoveredModelInfo m) => m.modelId).toList();
    if (_decisionModelOverride.trim().isNotEmpty &&
        !ids.contains(_decisionModelOverride.trim())) {
      _decisionModelOverride = ids.isNotEmpty ? ids.first : '';
    }
    notifyListeners();
  }

  Future<EndpointProbeResponse?> probePlannerEndpoint({
    bool runSmokeTest = false,
  }) async {
    _isProbingPlanner = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final AdminSettingsPayload settings = _repository.cachedSettings;
      final String providerKey = effectivePlannerProviderId;
      final String? urlOverride = switch (providerKey) {
        'ollama_local' => settings.ollamaBaseUrl,
        'byok_openai_compatible' => settings.byokOpenaiBaseUrl,
        _ => null,
      };
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: providerKey,
          endpointUrl: urlOverride,
          modelName: _plannerModelOverride.trim().isEmpty
              ? null
              : _plannerModelOverride.trim(),
          reasoningEffort: _plannerEffort,
          testPrompt: runSmokeTest ? 'Responde OK en una palabra.' : null,
        ),
      );
      if (resp.reachable && resp.models.isNotEmpty) {
        final List<String> ids =
            resp.models.map((DiscoveredModelInfo m) => m.modelId).toList();
        if (_plannerModelOverride.trim().isEmpty ||
            !ids.contains(_plannerModelOverride.trim())) {
          _plannerModelOverride = ids.first;
        }
        _clampPlannerEffort();
      }
      _statusMessage = resp.reachable
          ? 'Endpoint $providerKey verificado: ${resp.models.length} modelo(s) cargado(s).'
          : 'No se pudo alcanzar $providerKey: ${resp.message}';
      return resp;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isProbingPlanner = false;
      notifyListeners();
    }
  }

  Future<EndpointProbeResponse?> probeDecisionEndpoint({
    bool runSmokeTest = false,
  }) async {
    _isProbingDecision = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final AdminSettingsPayload settings = _repository.cachedSettings;
      final String providerKey = _preferredDecisionProvider.value;
      final String? urlOverride = switch (providerKey) {
        'ollama_local' => settings.ollamaBaseUrl,
        'jev_api' => settings.jevApiUrl,
        _ => null,
      };
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: providerKey,
          endpointUrl: urlOverride,
          testPrompt: runSmokeTest ? 'Rubrica test' : null,
        ),
      );
      _statusMessage = resp.reachable
          ? 'Motor de Decisión ($providerKey) verificado: ${resp.message}'
          : 'Motor de Decisión ($providerKey) no disponible: ${resp.message}';
      return resp;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isProbingDecision = false;
      notifyListeners();
    }
  }

  /// Automatically detects the [SourceType] from a raw string or file and adds it to [_sources].
  void addAutoDetectedSource(String rawInput, {String? title}) {
    final String trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      _errorMessage =
          'Introduce o arrastra una URL, repositorio GitHub, PDF o texto Markdown.';
      notifyListeners();
      return;
    }
    final SourceType detectedType =
        PlanAndBuildUseCase.autoDetectContextSourceType(trimmed);
    addContextSource(
      sourceType: detectedType,
      uriOrRef: trimmed,
      title: title,
      rawContent: detectedType == SourceType.rawText ? trimmed : null,
    );
  }

  /// Processes real files selected via the OS file picker or browser drag-and-drop.
  Future<void> ingestLocalFiles(List<PickedLocalFile> files) async {
    if (files.isEmpty) {
      return;
    }
    for (final PickedLocalFile file in files) {
      final String filename = file.name.trim();
      final String lower = filename.toLowerCase();
      final String mime = file.mimeType.trim().toLowerCase();

      final bool isPdf = lower.endsWith('.pdf') || mime == 'application/pdf';
      final bool isMedia = mime.startsWith('image/') ||
          mime.startsWith('video/') ||
          lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif') ||
          lower.endsWith('.svg') ||
          lower.endsWith('.mp4') ||
          lower.endsWith('.webm') ||
          lower.endsWith('.mov');

      if (isPdf) {
        await uploadMediaFile(
          filename: filename,
          contentType: 'application/pdf',
          bytes: file.bytes,
        );
      } else if (isMedia) {
        final String resolvedMime = mime.isNotEmpty
            ? mime
            : PlanAndBuildUseCase.inferMediaMimeType(filename);
        await uploadMediaFile(
          filename: filename,
          contentType: resolvedMime,
          bytes: file.bytes,
        );
      } else {
        final String decoded =
            utf8.decode(file.bytes, allowMalformed: true).trim();
        final String resolvedMime = mime.isNotEmpty
            ? mime
            : PlanAndBuildUseCase.inferMediaMimeType(filename);
        addContextSource(
          sourceType: SourceType.rawText,
          uriOrRef: filename.isEmpty ? 'documento.md' : filename,
          title: filename.isEmpty ? 'Documento local' : filename,
          rawContent: decoded.isEmpty ? filename : decoded,
          extraMetadata: <String, String>{
            'filename': filename,
            'mime_type': resolvedMime,
          },
        );
      }
    }
  }

  void addContextSource({
    required SourceType sourceType,
    required String uriOrRef,
    String? title,
    String? rawContent,
    Map<String, String> extraMetadata = const <String, String>{},
  }) {
    final String trimmedUri = uriOrRef.trim();
    if (trimmedUri.isEmpty) {
      _errorMessage = 'La URL o referencia de la fuente no puede estar vacía.';
      notifyListeners();
      return;
    }
    _errorMessage = null;
    final String sourceId =
        'src_${DateTime.now().millisecondsSinceEpoch}_${_sources.length}';
    final Map<String, String> metadata = <String, String>{
      'auto_detected': 'true',
      ...extraMetadata,
    };
    if (rawContent != null && rawContent.trim().isNotEmpty) {
      metadata['content'] = rawContent.trim();
    }
    final String resolvedTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : (trimmedUri.length > 48
            ? '${trimmedUri.substring(0, 48)}...'
            : trimmedUri);
    _sources.add(
      ContextSource(
        sourceId: sourceId,
        sourceType: sourceType,
        uriOrRef: trimmedUri,
        title: resolvedTitle,
        metadata: metadata,
      ),
    );
    _statusMessage =
        'Fuente detectada automáticamente como ${sourceType.value} y añadida.';
    notifyListeners();
  }

  void removeContextSource(String sourceId) {
    _sources.removeWhere((ContextSource s) => s.sourceId == sourceId);
    _uploadedMedia
        .removeWhere((UploadedMediaRecord m) => m.asset.assetId == sourceId);
    notifyListeners();
  }

  /// Uploads multimedia/PDF directly to GCS using FastAPI V4 Signed URLs.
  Future<UploadedMediaRecord?> uploadMediaFile({
    required String filename,
    String? contentType,
    Uint8List? bytes,
    String altTextEs = '',
    String altTextEn = '',
  }) async {
    _isUploadingMedia = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();

    try {
      final String cleanFilename =
          filename.trim().isEmpty ? 'showcase-media.webp' : filename.trim();
      final String resolvedMime =
          (contentType != null && contentType.trim().isNotEmpty)
              ? contentType.trim()
              : PlanAndBuildUseCase.inferMediaMimeType(cleanFilename);
      final Uint8List payload = bytes ??
          Uint8List.fromList(
            utf8.encode(
              'SignedUrlMediaPayload::$cleanFilename::$resolvedMime::${DateTime.now().toIso8601String()}',
            ),
          );
      final String humanTitle = cleanFilename
          .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
          .replaceAll(RegExp(r'[-_]+'), ' ');
      final UploadedMediaRecord record =
          await _repository.uploadMediaViaSignedUrl(
        siteId: _siteId.isEmpty ? 'draft-site' : _siteId,
        filename: cleanFilename,
        contentType: resolvedMime,
        bytes: payload,
        altTextEs:
            altTextEs.isNotEmpty ? altTextEs : 'Contenido multimedia: $humanTitle',
        altTextEn:
            altTextEn.isNotEmpty ? altTextEn : 'Multimedia asset: $humanTitle',
      );
      _uploadedMedia.add(record);
      _sources.add(
        ContextSource(
          sourceId: record.asset.assetId,
          sourceType: resolvedMime == 'application/pdf'
              ? SourceType.pdfDocument
              : SourceType.mediaAsset,
          uriOrRef: record.asset.cdnUrl,
          title: record.filename,
          metadata: <String, String>{
            'gcs_object_path': record.asset.gcsObjectPath,
            'mime_type': record.asset.mimeType,
            'size_bytes': record.asset.sizeBytes.toString(),
            if (resolvedMime == 'application/pdf' && bytes != null)
              'pdf_base64': base64Encode(bytes),
            'render_in_web': resolvedMime == 'application/pdf'
                ? 'rag_context'
                : 'media_gallery_island',
          },
        ),
      );
      if (resolvedMime != 'application/pdf' &&
          !_manualSections.contains(PlannedSectionType.mediaGallery)) {
        _manualSections.add(PlannedSectionType.mediaGallery);
      }
      _statusMessage =
          'Archivo subido vía Signed URL (${record.asset.mimeType}) → ${record.asset.cdnUrl}';
      return record;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isUploadingMedia = false;
      notifyListeners();
    }
  }

  /// Invokes `/api/v1/admin/sites/plan` after checking smart capability and subdomain prerequisites.
  Future<PlanSiteResponse?> generatePlan() async {
    _errorMessage = null;
    _statusMessage = null;

    if (isBlockedByConfig) {
      _errorMessage =
          'Configura primero los prerequisitos obligatorios: ${missingConfigPrerequisites.join(" · ")}.';
      notifyListeners();
      return null;
    }
    if (_siteId.isEmpty ||
        _siteTitle.trim().isEmpty ||
        _goalPrompt.trim().isEmpty) {
      _errorMessage =
          'Completa site_id, título y objetivo antes de generar el plan.';
      notifyListeners();
      return null;
    }
    if (isMissingRequiredSubdomain) {
      _errorMessage =
          'Indica un subdominio válido para la topología ${_deploymentTarget.value}.';
      notifyListeners();
      return null;
    }

    _isGeneratingPlan = true;
    notifyListeners();
    try {
      _clampPlannerEffort();
      final String? modelOverride =
          _plannerModelOverride.trim().isEmpty ? null : _plannerModelOverride.trim();
      final String? ragModel =
          _ragModelOverride.trim().isEmpty ? null : _ragModelOverride.trim();
      final String? decModel =
          _decisionModelOverride.trim().isEmpty ? null : _decisionModelOverride.trim();

      final PlanSiteRequest request = PlanSiteRequest(
        siteId: _siteId,
        subdomain: requiresSubdomain ? _subdomain.trim().toLowerCase() : null,
        siteTitle: _siteTitle.trim(),
        goalPrompt: _goalPrompt.trim(),
        preferredTheme: _preferredTheme,
        deploymentTarget: _deploymentTarget,
        supportedLocales: List<LocaleCode>.from(_supportedLocales),
        sources: List<ContextSource>.from(_sources),
        requestedSections: _autoDetectSections
            ? const <PlannedSectionType>[]
            : List<PlannedSectionType>.from(_manualSections),
        plannerProvider: _plannerProvider,
        plannerModelTier: _plannerModelTier,
        plannerEffort: _plannerEffort,
        plannerModel: modelOverride,
        ragProvider: _ragProvider,
        ragModel: ragModel,
        ragEffort: _ragProvider != null || ragModel != null ? _ragEffort : null,
        preferredDecisionProvider: _preferredDecisionProvider,
        decisionModel: decModel,
      );
      final PlanSiteResponse response = await _repository.planSite(request);
      _lastPlanResponse = response;
      _statusMessage =
          'Blueprint ${response.blueprint.blueprintId} generado en ${response.latencyMs.toStringAsFixed(1)} ms (${response.plannerProviderUsed.value}).';
      return response;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isGeneratingPlan = false;
      notifyListeners();
    }
  }
}
