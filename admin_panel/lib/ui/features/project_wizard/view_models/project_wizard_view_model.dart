import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';

/// ViewModel for View 1 (`Crear Proyecto`): Project Creation, Auto-Detected Context Sources & GCS Signed URL Media Uploads.
class ProjectWizardViewModel extends ChangeNotifier {
  ProjectWizardViewModel({
    required AdminRepository repository,
  }) : _repository = repository {
    // Default template is 0. Vacío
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
  ModelTier _plannerModelTier = ModelTier.mid;
  ReasoningEffort _plannerEffort = ReasoningEffort.medium;
  String _plannerModelOverride = '';
  DecisionProvider _preferredDecisionProvider = DecisionProvider.geminiDecisions;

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

  String get selectedTemplateId => _selectedTemplateId;
  String get siteId => _siteId;
  String get subdomain => _subdomain;
  String get siteTitle => _siteTitle;
  String get goalPrompt => _goalPrompt;
  StyleTheme get preferredTheme => _preferredTheme;
  DeploymentTarget get deploymentTarget => _deploymentTarget;
  List<LocaleCode> get supportedLocales => List<LocaleCode>.unmodifiable(_supportedLocales);
  GenerativeProvider? get plannerProvider => _plannerProvider;
  ModelTier get plannerModelTier => _plannerModelTier;
  ReasoningEffort get plannerEffort => _plannerEffort;
  String get plannerModelOverride => _plannerModelOverride;
  DecisionProvider get preferredDecisionProvider => _preferredDecisionProvider;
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

  String get effectivePlannerProviderId {
    if (_plannerProvider != null) {
      return _plannerProvider!.value;
    }
    return _repository.cachedSettings.useVertexAi
        ? GenerativeProvider.vertexAi.value
        : GenerativeProvider.geminiAiStudio.value;
  }

  List<DiscoveredModelInfo> get plannerCatalog =>
      _repository.catalogForProvider(effectivePlannerProviderId);

  List<DiscoveredModelInfo> get decisionCatalog =>
      _repository.catalogForProvider(_preferredDecisionProvider.value);

  EndpointProbeResponse? get plannerProbeResult =>
      _repository.lastProbeFor(effectivePlannerProviderId);

  EndpointProbeResponse? get decisionProbeResult =>
      _repository.lastProbeFor(_preferredDecisionProvider.value);

  List<ReasoningEffort> get allowedEfforts => _repository.supportedEffortsFor(
        provider: effectivePlannerProviderId,
        modelName: _plannerModelOverride.trim().isEmpty ? null : _plannerModelOverride.trim(),
        modelTier: _plannerModelTier,
      );

  void applyTemplate(PrdSiteTemplate template) {
    final PlanSiteRequest req = template.request;
    _selectedTemplateId = template.id;
    _siteId = req.siteId;
    _subdomain = req.subdomain;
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
    _preferredDecisionProvider = req.preferredDecisionProvider;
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
      ..addAll(_siteId.isEmpty ? const <UploadedMediaRecord>[] : _repository.mediaForSite(_siteId));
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
        _deploymentTarget = _repository.cachedSettings.portfolioDeploymentTarget;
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
    final List<DiscoveredModelInfo> catalog = plannerCatalog;
    final List<String> catalogIds =
        catalog.map((DiscoveredModelInfo m) => m.modelId).toList();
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

  void setPlannerModelTier(ModelTier tier) {
    _plannerModelTier = tier;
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

  void setPreferredDecisionProvider(DecisionProvider provider) {
    _preferredDecisionProvider = provider;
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
          ? 'Motor System 1 ($providerKey) verificado: ${resp.message}'
          : 'Motor System 1 ($providerKey) no disponible: ${resp.message}';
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
      _errorMessage = 'Introduce o arrastra una URL, repositorio GitHub, PDF o texto Markdown.';
      notifyListeners();
      return;
    }
    final SourceType detectedType = PlanAndBuildUseCase.autoDetectContextSourceType(trimmed);
    addContextSource(
      sourceType: detectedType,
      uriOrRef: trimmed,
      title: title,
      rawContent: detectedType == SourceType.rawText ? trimmed : null,
    );
  }

  /// Processes one or more real files selected via the OS file picker or browser drag-and-drop.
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
        final String decoded = utf8.decode(file.bytes, allowMalformed: true).trim();
        addContextSource(
          sourceType: SourceType.rawText,
          uriOrRef: filename.isEmpty ? 'documento.md' : filename,
          title: filename.isEmpty ? 'Documento local' : filename,
          rawContent: decoded.isEmpty ? filename : decoded,
        );
      }
    }
  }

  /// Handles dropping or selecting a context file (PDF, Markdown, or Repo reference).
  Future<void> dropOrSelectContextFile({
    required String filename,
    String? contentPreview,
    Uint8List? bytes,
  }) async {
    final String lower = filename.trim().toLowerCase();
    if (lower.endsWith('.pdf')) {
      await uploadMediaFile(
        filename: filename,
        contentType: 'application/pdf',
        bytes: bytes,
      );
      return;
    }
    final String payload = contentPreview?.trim().isNotEmpty == true
        ? contentPreview!.trim()
        : filename.trim();
    final SourceType detectedType = PlanAndBuildUseCase.autoDetectContextSourceType(payload);
    addContextSource(
      sourceType: detectedType,
      uriOrRef: payload,
      title: filename,
      rawContent: detectedType == SourceType.rawText ? payload : null,
    );
  }

  void addContextSource({
    required SourceType sourceType,
    required String uriOrRef,
    String? title,
    String? rawContent,
  }) {
    final String trimmedUri = uriOrRef.trim();
    if (trimmedUri.isEmpty) {
      _errorMessage = 'La URL o referencia de la fuente no puede estar vacía.';
      notifyListeners();
      return;
    }
    _errorMessage = null;
    final String sourceId = 'src_${DateTime.now().millisecondsSinceEpoch}_${_sources.length}';
    final Map<String, String> metadata = <String, String>{
      'auto_detected': 'true',
    };
    if (rawContent != null && rawContent.trim().isNotEmpty) {
      metadata['content'] = rawContent.trim();
    }
    final String resolvedTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : (trimmedUri.length > 48 ? '${trimmedUri.substring(0, 48)}...' : trimmedUri);
    _sources.add(
      ContextSource(
        sourceId: sourceId,
        sourceType: sourceType,
        uriOrRef: trimmedUri,
        title: resolvedTitle,
        metadata: metadata,
      ),
    );
    _statusMessage = 'Fuente detectada automáticamente como ${sourceType.value} y añadida.';
    notifyListeners();
  }

  void removeContextSource(String sourceId) {
    _sources.removeWhere((ContextSource s) => s.sourceId == sourceId);
    _uploadedMedia.removeWhere((UploadedMediaRecord m) => m.asset.assetId == sourceId);
    notifyListeners();
  }

  /// Uploads multimedia/PDF directly to GCS using FastAPI V4 Signed URLs without text inputs.
  /// Multimedia files are automatically bound to the site's media catalogue so the AI renders them in the web.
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
      final String cleanFilename = filename.trim().isEmpty ? 'showcase-media.webp' : filename.trim();
      final String resolvedMime = (contentType != null && contentType.trim().isNotEmpty)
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
      final UploadedMediaRecord record = await _repository.uploadMediaViaSignedUrl(
        siteId: _siteId.isEmpty ? 'draft-site' : _siteId,
        filename: cleanFilename,
        contentType: resolvedMime,
        bytes: payload,
        altTextEs: altTextEs.isNotEmpty ? altTextEs : 'Contenido multimedia: $humanTitle',
        altTextEn: altTextEn.isNotEmpty ? altTextEn : 'Multimedia asset: $humanTitle',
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
            'render_in_web': resolvedMime == 'application/pdf' ? 'rag_context' : 'media_gallery_island',
          },
        ),
      );
      if (resolvedMime != 'application/pdf' &&
          !_manualSections.contains(PlannedSectionType.mediaGallery)) {
        _manualSections.add(PlannedSectionType.mediaGallery);
      }
      _statusMessage =
          'Multimedia subida vía Signed URL (${record.asset.mimeType}) e integrada para mostrarse en la web → ${record.asset.cdnUrl}';
      return record;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isUploadingMedia = false;
      notifyListeners();
    }
  }

  /// Invokes `/api/v1/admin/sites/plan` and returns the proposed [SiteBlueprint].
  Future<PlanSiteResponse?> generatePlan() async {
    _errorMessage = null;
    _statusMessage = null;
    if (_siteId.isEmpty || _subdomain.isEmpty || _siteTitle.trim().isEmpty || _goalPrompt.trim().isEmpty) {
      _errorMessage = 'Completa site_id, subdomain, título y objetivo antes de generar /plan.';
      notifyListeners();
      return null;
    }

    _isGeneratingPlan = true;
    notifyListeners();
    try {
      _clampPlannerEffort();
      final String? modelOverride =
          _plannerModelOverride.trim().isEmpty ? null : _plannerModelOverride.trim();
      final PlanSiteRequest request = PlanSiteRequest(
        siteId: _siteId,
        subdomain: _subdomain,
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
        preferredDecisionProvider: _preferredDecisionProvider,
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
