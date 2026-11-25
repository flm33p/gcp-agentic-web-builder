import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';

/// ViewModel for View 1 (`Crear Proyecto`): Connection selection by unique name
/// (Creación, Webs, Decisiones), per-site security (Rate Limit + Guardrail System 1),
/// auto-detected sources/media via Signed URLs, and /plan execution.
class ProjectWizardViewModel extends ChangeNotifier {
  ProjectWizardViewModel({
    required AdminRepository repository,
  }) : _repository = repository {
    _repository.settingsVersion.addListener(_onRepositorySettingsChanged);
    _repository.stylesVersion.addListener(_onRepositoryStylesChanged);
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
  }

  final AdminRepository _repository;

  String _selectedTemplateId = 'empty';
  String _siteId = '';
  String _subdomain = '';
  String _siteTitle = '';
  String _goalPrompt = '';
  StyleTheme _preferredTheme = StyleTheme.minimal;
  String? _selectedStyleId = 'minimal';
  bool _showThemeSelector = true;
  DeploymentTarget _deploymentTarget = DeploymentTarget.gcpPrimary;
  final List<LocaleCode> _supportedLocales = <LocaleCode>[
    LocaleCode.es,
    LocaleCode.en,
  ];

  String? _creationConnectionId;
  String? _webConnectionId;
  String? _decisionConnectionId;
  String? _guardrailConnectionId;
  int _visitorRateLimitPerMin = 30;

  ReasoningEffort? _plannerEffort;
  String _plannerModelOverride = '';
  ModelTier _plannerModelTier = ModelTier.low;
  ReasoningEffort? _ragEffort;
  String _ragModelOverride = '';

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
    _repository.stylesVersion.removeListener(_onRepositoryStylesChanged);
    super.dispose();
  }

  void _onRepositoryStylesChanged() {
    notifyListeners();
  }

  void _onRepositorySettingsChanged() {
    _reconcileSelectedConnections();
    notifyListeners();
  }

  Future<void> refreshReadiness() async {
    try {
      await _repository.getAdminSettings();
    } catch (_) {
      // Keep cached connections if backend is unreachable during pre-fetch.
    }
    try {
      await _repository.listStyles();
    } catch (_) {
      // Keep cached built-in styles if backend is unreachable.
    }
    _reconcileSelectedConnections();
    notifyListeners();
  }

  void _reconcileSelectedConnections() {
    _creationConnectionId = _resolveOrPick(
      _creationConnectionId,
      creationConnections,
    );
    _webConnectionId = _resolveOrPick(_webConnectionId, webConnections);
    _decisionConnectionId = _resolveOrPick(
      _decisionConnectionId,
      decisionConnections,
    );
    if (_guardrailConnectionId != null &&
        !decisionConnections.any(
          (InferenceConnectionItem c) =>
              c.connectionId == _guardrailConnectionId,
        )) {
      _guardrailConnectionId = null;
    }
    _clampPlannerEffort();
    _clampRagEffort();
  }

  static String? _resolveOrPick(
    String? currentId,
    List<InferenceConnectionItem> list,
  ) {
    if (list.isEmpty) {
      return null;
    }
    if (currentId != null &&
        list.any((InferenceConnectionItem c) => c.connectionId == currentId)) {
      return currentId;
    }
    for (final InferenceConnectionItem item in list) {
      if (item.configured) {
        return item.connectionId;
      }
    }
    return list.first.connectionId;
  }

  String get selectedTemplateId => _selectedTemplateId;
  String get siteId => _siteId;
  String get subdomain => _subdomain;
  String get siteTitle => _siteTitle;
  String get goalPrompt => _goalPrompt;
  StyleTheme get preferredTheme => _preferredTheme;
  String? get selectedStyleId => _selectedStyleId;
  bool get showThemeSelector => _showThemeSelector;
  List<CustomStyleTheme> get availableStyles => _repository.cachedStyles;
  DeploymentTarget get deploymentTarget => _deploymentTarget;
  List<LocaleCode> get supportedLocales =>
      List<LocaleCode>.unmodifiable(_supportedLocales);

  List<InferenceConnectionItem> get creationConnections =>
      _repository.connectionsForRole(ConnectionRole.creation);
  List<InferenceConnectionItem> get webConnections =>
      _repository.connectionsForRole(ConnectionRole.web);
  List<InferenceConnectionItem> get decisionConnections =>
      _repository.connectionsForRole(ConnectionRole.decision);

  InferenceConnectionItem? get selectedCreationConnection {
    final String? id = _resolveOrPick(_creationConnectionId, creationConnections);
    return _repository.connectionById(id);
  }

  InferenceConnectionItem? get selectedWebConnection {
    final String? id = _resolveOrPick(_webConnectionId, webConnections);
    return _repository.connectionById(id);
  }

  InferenceConnectionItem? get selectedDecisionConnection {
    final String? id = _resolveOrPick(_decisionConnectionId, decisionConnections);
    return _repository.connectionById(id);
  }

  String? get guardrailConnectionId => _guardrailConnectionId;
  InferenceConnectionItem? get selectedGuardrailConnection =>
      _repository.connectionById(_guardrailConnectionId);
  int get visitorRateLimitPerMin => _visitorRateLimitPerMin;

  ReasoningEffort? get plannerEffort => _plannerEffort;
  String get plannerModelOverride => _plannerModelOverride;
  ModelTier get plannerModelTier => _plannerModelTier;
  ReasoningEffort? get ragEffort => _ragEffort;
  String get ragModelOverride => _ragModelOverride;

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

  bool get requiresSubdomain =>
      _deploymentTarget == DeploymentTarget.hybridLoadBalanced;

  String get publicBaseDomain =>
      _repository.cachedReadiness.publicBaseDomain ?? 'flm33p.com';

  String get effectivePlannerProviderId =>
      selectedCreationConnection?.provider ?? 'unconfigured';

  String get effectiveCreationModel => _plannerModelOverride.trim().isNotEmpty
      ? _plannerModelOverride.trim()
      : (selectedCreationConnection?.modelName ?? '');

  String get effectiveRagModel => _ragModelOverride.trim().isNotEmpty
      ? _ragModelOverride.trim()
      : (selectedWebConnection?.modelName ?? '');

  EndpointProbeResponse? get plannerProbeResult =>
      selectedCreationConnection == null
          ? null
          : _repository.lastProbeFor(selectedCreationConnection!.provider);

  EndpointProbeResponse? get decisionProbeResult =>
      selectedDecisionConnection == null
          ? null
          : _repository.lastProbeFor(selectedDecisionConnection!.provider);

  List<ReasoningEffort> get allowedEfforts {
    final InferenceConnectionItem? conn = selectedCreationConnection;
    if (conn == null) {
      return const <ReasoningEffort>[];
    }
    return _repository.supportedEffortsFor(
      provider: conn.provider,
      modelName: effectiveCreationModel,
      modelTier: _plannerModelTier,
    );
  }

  List<ReasoningEffort> get allowedRagEfforts {
    final InferenceConnectionItem? conn = selectedWebConnection;
    if (conn == null) {
      return const <ReasoningEffort>[];
    }
    return _repository.supportedEffortsFor(
      provider: conn.provider,
      modelName: effectiveRagModel,
    );
  }

  /// Smart capability blocking evaluating saved connections per role (zero Cloudflare credential blocks).
  List<String> get missingConfigPrerequisites {
    final List<String> missing = <String>[];
    final InferenceConnectionItem? creation = selectedCreationConnection;
    if (creation == null || !creation.configured) {
      missing.add(
        'Añade al menos una conexión lista en Configuración → 1. Inferencia para Creación',
      );
    }
    final bool ragExplicit = !_autoDetectSections &&
        _manualSections.contains(PlannedSectionType.ragAssistant);
    if (ragExplicit) {
      final InferenceConnectionItem? web = selectedWebConnection;
      if (web == null || !web.configured) {
        missing.add(
          'El Asistente RAG requiere una conexión en Configuración → 2. Inferencia para Webs',
        );
      }
    }
    final bool decExplicit = !_autoDetectSections &&
        _manualSections.contains(PlannedSectionType.decisionEvaluator);
    if (decExplicit) {
      final InferenceConnectionItem? dec = selectedDecisionConnection;
      if (dec == null || !dec.configured) {
        missing.add(
          'El Evaluador requiere una conexión en Configuración → 3. Inferencia para Decisiones',
        );
      }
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
    _selectedStyleId = req.styleId ?? req.preferredTheme.value;
    _showThemeSelector = req.showThemeSelector;
    _deploymentTarget = req.deploymentTarget;
    _supportedLocales
      ..clear()
      ..addAll(req.supportedLocales);
    _plannerModelTier = req.plannerModelTier;
    _plannerModelOverride = req.plannerModel ?? '';
    _ragModelOverride = req.ragModel ?? '';
    _visitorRateLimitPerMin = req.visitorRateLimitPerMin ?? 30;
    _reconcileSelectedConnections();
    _plannerEffort = req.plannerEffort ?? selectedCreationConnection?.reasoningEffort;
    _ragEffort = req.ragEffort ?? selectedWebConnection?.reasoningEffort;
    _clampPlannerEffort();
    _clampRagEffort();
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
    _selectedStyleId = theme.value;
    notifyListeners();
  }

  void selectCustomStyle(CustomStyleTheme style) {
    _preferredTheme = style.basePreset;
    _selectedStyleId = style.styleId;
    notifyListeners();
  }

  void setShowThemeSelector(bool value) {
    _showThemeSelector = value;
    notifyListeners();
  }

  Future<CustomStyleTheme?> createCustomStyle(CreateStyleRequest request) async {
    _errorMessage = null;
    try {
      final CustomStyleTheme created = await _repository.createStyle(request);
      _preferredTheme = created.basePreset;
      _selectedStyleId = created.styleId;
      _statusMessage = 'Estilo personalizado "${created.name}" guardado (WCAG AA).';
      notifyListeners();
      return created;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<GenerateStyleResponse?> generateCustomStyleWithAi(
    GenerateStyleRequest request,
  ) async {
    _errorMessage = null;
    try {
      return await _repository.generateStyleWithAi(request);
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteCustomStyle(String styleId) async {
    _errorMessage = null;
    try {
      await _repository.deleteStyle(styleId);
      if (_selectedStyleId == styleId) {
        _selectedStyleId = _preferredTheme.value;
      }
      _statusMessage = 'Estilo "$styleId" eliminado.';
      notifyListeners();
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
    }
  }

  void toggleSourceSync(String sourceId, bool syncEnabled) {
    for (int i = 0; i < _sources.length; i++) {
      if (_sources[i].sourceId == sourceId) {
        _sources[i] = _sources[i].copyWith(syncEnabled: syncEnabled);
      }
    }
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

  void setCreationConnection(String? connectionId) {
    _creationConnectionId = connectionId;
    _plannerModelOverride = '';
    final InferenceConnectionItem? conn = selectedCreationConnection;
    _plannerEffort = conn?.reasoningEffort;
    _clampPlannerEffort();
    notifyListeners();
  }

  void setWebConnection(String? connectionId) {
    _webConnectionId = connectionId;
    _ragModelOverride = '';
    final InferenceConnectionItem? conn = selectedWebConnection;
    _ragEffort = conn?.reasoningEffort;
    _clampRagEffort();
    notifyListeners();
  }

  void setDecisionConnection(String? connectionId) {
    _decisionConnectionId = connectionId;
    notifyListeners();
  }

  void setGuardrailConnection(String? connectionId) {
    _guardrailConnectionId =
        connectionId == null || connectionId.trim().isEmpty
            ? null
            : connectionId.trim();
    notifyListeners();
  }

  void setVisitorRateLimitPerMin(int limit) {
    _visitorRateLimitPerMin = limit.clamp(1, 600);
    notifyListeners();
  }

  void setPlannerEffort(ReasoningEffort? effort) {
    _plannerEffort = effort;
    notifyListeners();
  }

  void setRagEffort(ReasoningEffort? effort) {
    _ragEffort = effort;
    notifyListeners();
  }

  void _clampPlannerEffort() {
    final List<ReasoningEffort> allowed = allowedEfforts;
    if (allowed.isEmpty) {
      _plannerEffort = null;
    } else if (_plannerEffort != null && !allowed.contains(_plannerEffort)) {
      _plannerEffort = null;
    }
  }

  void _clampRagEffort() {
    final List<ReasoningEffort> allowed = allowedRagEfforts;
    if (allowed.isEmpty) {
      _ragEffort = null;
    } else if (_ragEffort != null && !allowed.contains(_ragEffort)) {
      _ragEffort = null;
    }
  }

  Future<EndpointProbeResponse?> probePlannerEndpoint({
    bool runSmokeTest = false,
  }) async {
    final InferenceConnectionItem? conn = selectedCreationConnection;
    if (conn == null) {
      _errorMessage = 'Selecciona primero una conexión de Creación.';
      notifyListeners();
      return null;
    }
    _isProbingPlanner = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: conn.provider,
          connectionId: conn.connectionId,
          endpointUrl: conn.endpointUrl,
          modelName: effectiveCreationModel,
          reasoningEffort: _plannerEffort,
          testPrompt: runSmokeTest ? 'Responde OK en una palabra.' : null,
        ),
      );
      _statusMessage = resp.reachable
          ? 'Conexión "${conn.name}" verificada (${resp.latencyMs.toStringAsFixed(0)} ms).'
          : 'No se pudo alcanzar "${conn.name}": ${resp.message}';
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
    final InferenceConnectionItem? conn = selectedDecisionConnection;
    if (conn == null) {
      _errorMessage = 'Selecciona primero una conexión de Decisión.';
      notifyListeners();
      return null;
    }
    _isProbingDecision = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: conn.provider,
          connectionId: conn.connectionId,
          endpointUrl: conn.endpointUrl,
          modelName: conn.modelName,
          testPrompt: runSmokeTest ? 'Rubrica test' : null,
        ),
      );
      _statusMessage = resp.reachable
          ? 'Conexión Decisión "${conn.name}" verificada (${resp.latencyMs.toStringAsFixed(0)} ms).'
          : 'Conexión Decisión "${conn.name}" no disponible: ${resp.message}';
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

  /// Invokes `/api/v1/admin/sites/plan` using named connections and per-site security controls.
  Future<PlanSiteResponse?> generatePlan() async {
    _errorMessage = null;
    _statusMessage = null;

    if (isBlockedByConfig) {
      _errorMessage =
          'Configura primero tus conexiones obligatorias: ${missingConfigPrerequisites.join(" · ")}.';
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
      _clampRagEffort();
      final InferenceConnectionItem? creation = selectedCreationConnection;
      final InferenceConnectionItem? web = selectedWebConnection;
      final InferenceConnectionItem? dec = selectedDecisionConnection;

      final PlanSiteRequest request = PlanSiteRequest(
        siteId: _siteId,
        subdomain: requiresSubdomain ? _subdomain.trim().toLowerCase() : null,
        siteTitle: _siteTitle.trim(),
        goalPrompt: _goalPrompt.trim(),
        preferredTheme: _preferredTheme,
        styleId: _selectedStyleId,
        showThemeSelector: _showThemeSelector,
        deploymentTarget: _deploymentTarget,
        supportedLocales: List<LocaleCode>.from(_supportedLocales),
        sources: List<ContextSource>.from(_sources),
        requestedSections: _autoDetectSections
            ? const <PlannedSectionType>[]
            : List<PlannedSectionType>.from(_manualSections),
        creationConnectionId: creation?.connectionId,
        plannerProvider: creation == null
            ? null
            : GenerativeProvider.fromJson(creation.provider),
        plannerModelTier: _plannerModelTier,
        plannerEffort: allowedEfforts.isEmpty ? null : _plannerEffort,
        plannerModel: effectiveCreationModel.isEmpty
            ? null
            : effectiveCreationModel,
        webConnectionId: web?.connectionId,
        ragProvider:
            web == null ? null : GenerativeProvider.fromJson(web.provider),
        ragModel: effectiveRagModel.isEmpty ? null : effectiveRagModel,
        ragEffort: allowedRagEfforts.isEmpty ? null : _ragEffort,
        decisionConnectionId: dec?.connectionId,
        preferredDecisionProvider: dec == null
            ? null
            : DecisionProvider.fromJson(dec.provider),
        decisionModel: dec?.modelName,
        guardrailConnectionId: _guardrailConnectionId,
        visitorRateLimitPerMin: _visitorRateLimitPerMin,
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
