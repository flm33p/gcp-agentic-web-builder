import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../data/services/admin_api_client.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';

/// Language configuration modes for the unified 1-step site editor.
enum StudioLanguageMode {
  spanishOnly,
  englishOnly,
  bilingual,
}

/// ViewModel for the unified 1-step Studio (`Crear Proyecto`):
/// 4 configurable blocks + repeatable Special Sections + Draft/No-AI Apply + live SSE Agentic Harness.
class ProjectWizardViewModel extends ChangeNotifier {
  ProjectWizardViewModel({
    required AdminRepository repository,
  }) : _repository = repository {
    _repository.settingsVersion.addListener(_onRepositorySettingsChanged);
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
  }

  final AdminRepository _repository;

  String _blueprintId = 'bp-${DateTime.now().millisecondsSinceEpoch}';
  bool _siteIdLocked = false;
  bool _hasPublishedSite = false;

  // Block 1: Identity, Topology & General Prompt + References
  String _selectedTemplateId = 'empty';
  String _siteId = '';
  String _siteTitle = '';
  String _generalInstructions = '';
  DeploymentTarget _deploymentTarget = DeploymentTarget.gcpPrimary;
  final List<ContextSource> _sources = <ContextSource>[];
  final List<UploadedMediaRecord> _uploadedMedia = <UploadedMediaRecord>[];

  // Block 2: Design Tokens & Languages
  StyleTheme _preferredTheme = StyleTheme.bento;
  DesignTokens _designTokens = const DesignTokens(theme: StyleTheme.bento);
  String _customDesignMd = '';
  bool _isImportingDesignMd = false;
  final List<LocaleCode> _supportedLocales = <LocaleCode>[
    LocaleCode.es,
    LocaleCode.en,
  ];
  LocaleCode _defaultLocale = LocaleCode.es;

  // Block 3: Named Connections, Rate Limit & Harness Budgets
  String? _creationConnectionId;
  String? _webConnectionId;
  String? _decisionConnectionId;
  String? _guardrailConnectionId;
  int _visitorRateLimitPerMin = 30;
  ReasoningEffort? _plannerEffort;
  ReasoningEffort? _ragEffort;
  HarnessBudgetLimits _harnessLimits = const HarnessBudgetLimits();

  // Block 4: Repeatable Special Sections (0..N)
  final List<SpecialSectionSpec> _specialSections = <SpecialSectionSpec>[];

  // Execution & Console State
  bool _isUploadingMedia = false;
  bool _isSavingDraft = false;
  bool _isApplyingConfigNoAi = false;
  bool _isRunningHarness = false;
  bool _isProbingPlanner = false;
  bool _isProbingDecision = false;
  bool _requiresAiRegenerationPrompt = false;

  String? _activeRunId;
  HarnessRunStatus? _runStatus;
  int _currentStep = 0;
  int _totalSteps = 7;
  int _inputTokens = 0;
  int _outputTokens = 0;
  int? _resumableFromStep;
  final List<HarnessTraceEvent> _traceEvents = <HarnessTraceEvent>[];
  StreamSubscription<HarnessTraceEvent>? _runSub;

  String? _statusMessage;
  String? _errorMessage;
  SiteSpec? _lastPublishedSpec;

  @override
  void dispose() {
    _runSub?.cancel();
    _repository.settingsVersion.removeListener(_onRepositorySettingsChanged);
    super.dispose();
  }

  void _onRepositorySettingsChanged() {
    _reconcileSelectedConnections();
    notifyListeners();
  }

  Future<void> refreshReadiness() async {
    try {
      await _repository.getAdminSettings();
    } catch (_) {
      // Keep cached connections when offline.
    }
    _reconcileSelectedConnections();
    notifyListeners();
  }

  void _reconcileSelectedConnections() {
    _creationConnectionId =
        _resolveOrPick(_creationConnectionId, creationConnections);
    _webConnectionId = _resolveOrPick(_webConnectionId, webConnections);
    _decisionConnectionId =
        _resolveOrPick(_decisionConnectionId, decisionConnections);
    _reconcileOptionalGuardrail();
    _clampPlannerEffort();
    _clampRagEffort();
  }

  void _reconcileOptionalGuardrail() {
    if (_guardrailConnectionId == null) {
      return;
    }
    final bool exists = decisionConnections.any(
      (InferenceConnectionItem c) => c.connectionId == _guardrailConnectionId,
    );
    if (!exists) {
      _guardrailConnectionId = null;
    }
  }

  String? _resolveOrPick(String? currentId, List<InferenceConnectionItem> list) {
    if (currentId != null &&
        list.any((InferenceConnectionItem c) => c.connectionId == currentId)) {
      return currentId;
    }
    final InferenceConnectionItem? configured = list
        .where((InferenceConnectionItem c) => c.configured)
        .cast<InferenceConnectionItem?>()
        .firstWhere((InferenceConnectionItem? _) => true, orElse: () => null);
    return configured?.connectionId ??
        (list.isEmpty ? null : list.first.connectionId);
  }

  // Getters
  String get blueprintId => _blueprintId;
  bool get siteIdLocked => _siteIdLocked;
  bool get hasPublishedSite => _hasPublishedSite;
  String get selectedTemplateId => _selectedTemplateId;
  String get siteId => _siteId;
  String get subdomain => _siteId;
  String get siteTitle => _siteTitle;
  String get generalInstructions => _generalInstructions;
  String get goalPrompt => _generalInstructions;
  DeploymentTarget get deploymentTarget => _deploymentTarget;
  StyleTheme get preferredTheme => _preferredTheme;
  DesignTokens get designTokens => _designTokens;
  String get customDesignMd => _customDesignMd;
  bool get isImportingDesignMd => _isImportingDesignMd;
  List<LocaleCode> get supportedLocales =>
      List<LocaleCode>.unmodifiable(_supportedLocales);
  LocaleCode get defaultLocale => _defaultLocale;

  StudioLanguageMode get languageMode {
    if (_supportedLocales.length == 1) {
      return _supportedLocales.first == LocaleCode.en
          ? StudioLanguageMode.englishOnly
          : StudioLanguageMode.spanishOnly;
    }
    return StudioLanguageMode.bilingual;
  }

  List<InferenceConnectionItem> get creationConnections =>
      _repository.connectionsForRole(ConnectionRole.creation);
  List<InferenceConnectionItem> get webConnections =>
      _repository.connectionsForRole(ConnectionRole.web);
  List<InferenceConnectionItem> get decisionConnections =>
      _repository.connectionsForRole(ConnectionRole.decision);

  String? get creationConnectionId => _creationConnectionId;
  String? get webConnectionId => _webConnectionId;
  String? get decisionConnectionId => _decisionConnectionId;
  String? get guardrailConnectionId => _guardrailConnectionId;
  int get visitorRateLimitPerMin => _visitorRateLimitPerMin;
  ReasoningEffort? get plannerEffort => _plannerEffort;
  ReasoningEffort? get ragEffort => _ragEffort;
  HarnessBudgetLimits get harnessLimits => _harnessLimits;

  List<ContextSource> get sources => List<ContextSource>.unmodifiable(_sources);
  List<UploadedMediaRecord> get uploadedMedia =>
      List<UploadedMediaRecord>.unmodifiable(_uploadedMedia);
  List<SpecialSectionSpec> get specialSections =>
      List<SpecialSectionSpec>.unmodifiable(_specialSections);

  bool get isUploadingMedia => _isUploadingMedia;
  bool get isSavingDraft => _isSavingDraft;
  bool get isApplyingConfigNoAi => _isApplyingConfigNoAi;
  bool get isRunningHarness => _isRunningHarness;
  bool get isGeneratingPlan => _isRunningHarness;
  bool get isProbingPlanner => _isProbingPlanner;
  bool get isProbingDecision => _isProbingDecision;
  bool get requiresAiRegenerationPrompt => _requiresAiRegenerationPrompt;

  String? get activeRunId => _activeRunId;
  HarnessRunStatus? get runStatus => _runStatus;
  int get currentStep => _currentStep;
  int get totalSteps => _totalSteps;
  int get inputTokens => _inputTokens;
  int get outputTokens => _outputTokens;
  int? get resumableFromStep => _resumableFromStep;
  List<HarnessTraceEvent> get traceEvents =>
      List<HarnessTraceEvent>.unmodifiable(_traceEvents);

  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  SiteSpec? get lastPublishedSpec => _lastPublishedSpec;

  InferenceConnectionItem? get selectedCreationConnection =>
      _repository.connectionById(_creationConnectionId);
  InferenceConnectionItem? get selectedWebConnection =>
      _repository.connectionById(_webConnectionId);
  InferenceConnectionItem? get selectedDecisionConnection =>
      _repository.connectionById(_decisionConnectionId);

  List<ReasoningEffort> get allowedEfforts {
    final InferenceConnectionItem? conn = selectedCreationConnection;
    if (conn == null) {
      return const <ReasoningEffort>[];
    }
    return _repository.supportedEffortsFor(
      provider: conn.provider,
      modelName: conn.modelName,
      modelTier: ModelTier.high,
    );
  }

  List<ReasoningEffort> get allowedRagEfforts {
    final InferenceConnectionItem? conn = selectedWebConnection;
    if (conn == null) {
      return const <ReasoningEffort>[];
    }
    return _repository.supportedEffortsFor(
      provider: conn.provider,
      modelName: conn.modelName,
      modelTier: ModelTier.low,
    );
  }

  bool get isValidDnsSiteId =>
      RegExp(r'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$').hasMatch(_siteId);

  List<String> get missingConfigPrerequisites {
    final List<String> missing = <String>[];
    final InferenceConnectionItem? creation = selectedCreationConnection;
    if (creation == null) {
      missing.add('Motor de Creación');
    } else if (!creation.configured) {
      missing.add('Creación (${creation.name}) sin clave');
    }
    final bool needsRag = _specialSections.any(
      (SpecialSectionSpec s) => s.kind == SpecialSectionKind.rag,
    );
    if (needsRag) {
      final InferenceConnectionItem? web = selectedWebConnection;
      if (web == null || !web.configured) {
        missing.add('Motor de Webs / RAG');
      }
    }
    final bool needsDecision = _specialSections.any(
      (SpecialSectionSpec s) =>
          s.kind == SpecialSectionKind.evaluator ||
          (s.kind == SpecialSectionKind.rag &&
              (s.ragConfig?.guardrailSystem1Enabled ?? false)),
    );
    if (needsDecision) {
      final InferenceConnectionItem? dec = selectedDecisionConnection;
      if (dec == null || !dec.configured) {
        missing.add('Motor de Decisiones');
      }
    }
    return missing;
  }

  bool get isBlockedByConfig => missingConfigPrerequisites.isNotEmpty;

  String get publicBaseDomain =>
      _repository.cachedReadiness.publicBaseDomain ?? 'flm33p.com';

  String get previewPublicUrl {
    final String slug = _siteId.trim().isEmpty ? 'mi-sitio' : _siteId.trim();
    if (_deploymentTarget == DeploymentTarget.gcpPrimary) {
      return 'web_engine /sites/$slug';
    }
    return 'https://$slug.$publicBaseDomain';
  }

  void dismissRegenerationPrompt() {
    _requiresAiRegenerationPrompt = false;
    notifyListeners();
  }

  void clearConsole() {
    _traceEvents.clear();
    _runStatus = null;
    _currentStep = 0;
    _inputTokens = 0;
    _outputTokens = 0;
    _resumableFromStep = null;
    notifyListeners();
  }

  void resetForNewProject() {
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
    _statusMessage = 'Nuevo proyecto en blanco listo.';
    notifyListeners();
  }

  void applyTemplate(PrdSiteTemplate template) {
    final PlanSiteRequest req = template.request;
    _selectedTemplateId = template.id;
    _blueprintId =
        template.id == 'empty' ? 'bp-draft-${DateTime.now().millisecondsSinceEpoch}' : 'bp-${template.id}';
    _siteIdLocked = false;
    _hasPublishedSite = false;
    _siteId = req.siteId;
    _siteTitle = req.siteTitle;
    _generalInstructions = req.goalPrompt;
    _preferredTheme = req.preferredTheme;
    _designTokens = DesignTokens(theme: req.preferredTheme);
    _customDesignMd = '';
    _deploymentTarget = req.deploymentTarget;
    _supportedLocales
      ..clear()
      ..addAll(req.supportedLocales.isEmpty
          ? const <LocaleCode>[LocaleCode.es, LocaleCode.en]
          : req.supportedLocales);
    _defaultLocale = _supportedLocales.first;
    _sources
      ..clear()
      ..addAll(req.sources);
    _uploadedMedia.clear();
    _specialSections
      ..clear()
      ..addAll(PlanAndBuildUseCase.specialSectionsForTemplate(template.id));
    if (req.visitorRateLimitPerMin != null) {
      _visitorRateLimitPerMin = req.visitorRateLimitPerMin!;
    }
    _traceEvents.clear();
    _runStatus = null;
    _lastPublishedSpec = null;
    _requiresAiRegenerationPrompt = false;
    _reconcileSelectedConnections();
    _errorMessage = null;
    _statusMessage = template.id == 'empty'
        ? null
        : 'Plantilla "${template.label}" cargada en el editor.';
    notifyListeners();
  }

  Future<void> loadBlueprintForEditing(
    SiteBlueprint bp, {
    String? resumeRunId,
    int? resumeStep,
    bool? hasPublishedSite,
  }) async {
    _blueprintId = bp.blueprintId;
    _siteIdLocked = bp.siteIdLocked;
    _hasPublishedSite =
        hasPublishedSite ?? (bp.siteIdLocked || bp.status == SiteStatus.published);
    _selectedTemplateId = 'custom';
    _siteId = bp.siteId;
    _siteTitle = bp.siteTitle;
    _generalInstructions =
        bp.generalInstructions.isNotEmpty ? bp.generalInstructions : bp.siteDescription;
    _deploymentTarget = bp.deploymentTarget;
    _preferredTheme = bp.recommendedTheme;
    _designTokens = bp.designTokens;
    _customDesignMd = bp.customDesignMd ?? bp.designTokens.customDesignMd ?? '';
    _supportedLocales
      ..clear()
      ..addAll(bp.supportedLocales.isEmpty
          ? const <LocaleCode>[LocaleCode.es, LocaleCode.en]
          : bp.supportedLocales);
    _defaultLocale = _supportedLocales.contains(bp.defaultLocale)
        ? bp.defaultLocale
        : _supportedLocales.first;
    _creationConnectionId = bp.creationConnectionId;
    _webConnectionId = bp.webConnectionId;
    _decisionConnectionId = bp.decisionConnectionId;
    _guardrailConnectionId = bp.guardrailConnectionId;
    _visitorRateLimitPerMin = bp.visitorRateLimitPerMin;
    _harnessLimits = bp.harnessLimits;

    _sources
      ..clear()
      ..addAll(bp.generalReferenceSources.isNotEmpty
          ? bp.generalReferenceSources
          : bp.sources);
    _uploadedMedia.clear();

    _specialSections.clear();
    if (bp.specialSections.isNotEmpty) {
      _specialSections.addAll(bp.specialSections);
    } else if (bp.sections.isNotEmpty) {
      for (final SectionBlueprint s in bp.sections) {
        if (!s.enabled) {
          continue;
        }
        final String title = s.titleEs.isNotEmpty ? s.titleEs : s.titleEn;
        if (s.sectionType == PlannedSectionType.catalogDb ||
            s.sectionType == PlannedSectionType.mediaGallery) {
          _specialSections.add(
            SpecialSectionSpec(
              sectionId: s.sectionId,
              kind: SpecialSectionKind.catalog,
              title: title,
              instructions: s.purposeInstructions,
              referenceSources: s.referenceSources,
              catalogConfig: CatalogSectionConfig(
                mode: CatalogMode.aiAuto,
                collectionName: s.sectionId.replaceAll('-', '_'),
              ),
            ),
          );
        } else if (s.sectionType == PlannedSectionType.decisionEvaluator) {
          _specialSections.add(
            SpecialSectionSpec(
              sectionId: s.sectionId,
              kind: SpecialSectionKind.evaluator,
              title: title,
              instructions: s.purposeInstructions,
              referenceSources: s.referenceSources,
              evaluatorConfig: EvaluatorSectionConfig(
                decisionsPrompt: s.purposeInstructions,
              ),
            ),
          );
        } else if (s.sectionType == PlannedSectionType.ragAssistant) {
          _specialSections.add(
            SpecialSectionSpec(
              sectionId: s.sectionId,
              kind: SpecialSectionKind.rag,
              title: title,
              instructions: s.purposeInstructions,
              referenceSources: s.referenceSources,
              ragConfig: RagSectionConfig(
                ragIndexId: 'rag_${s.sectionId}',
                taskGuardrailInstructions: s.purposeInstructions,
                guardrailSystem1Enabled: true,
              ),
            ),
          );
        }
      }
    }

    _activeRunId = resumeRunId ?? bp.lastRunId;
    _runStatus = bp.lastRunStatus;
    _errorMessage = bp.lastRunError;
    _resumableFromStep = resumeStep;
    _traceEvents.clear();
    _reconcileSelectedConnections();
    _statusMessage = 'Proyecto "${bp.siteTitle}" (${bp.blueprintId}) abierto en el estudio.';
    notifyListeners();

    if (_activeRunId != null && _activeRunId!.isNotEmpty) {
      try {
        final HarnessRunRecord run =
            await _repository.getHarnessRun(_activeRunId!);
        _traceEvents
          ..clear()
          ..addAll(run.events);
        _runStatus = run.status;
        _currentStep = run.currentStep;
        _totalSteps = run.totalStepsEstimate;
        _inputTokens = run.totalInputTokens;
        _outputTokens = run.totalOutputTokens;
        _resumableFromStep = resumeStep ?? run.resumableFromStep;
        notifyListeners();
      } catch (_) {
        // Run trace optional when archived.
      }
    }
  }

  void updateProjectMetadata({
    String? siteId,
    String? siteTitle,
    String? generalInstructions,
  }) {
    if (siteId != null && !_siteIdLocked) {
      _siteId = siteId.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]'), '');
    }
    if (siteTitle != null) {
      _siteTitle = siteTitle;
    }
    if (generalInstructions != null) {
      _generalInstructions = generalInstructions;
    }
    notifyListeners();
  }

  void setDeploymentTarget(DeploymentTarget target) {
    _deploymentTarget = target;
    notifyListeners();
  }

  void setTheme(StyleTheme theme) {
    _preferredTheme = theme;
    _designTokens = _designTokens.copyWith(theme: theme);
    notifyListeners();
  }

  Future<void> importDesignMd(String rawMarkdown) async {
    _customDesignMd = rawMarkdown;
    if (rawMarkdown.trim().isEmpty) {
      _designTokens = DesignTokens(theme: _preferredTheme);
      _statusMessage = 'Tokens personalizados limpiados; preset ${_preferredTheme.value} activo.';
      notifyListeners();
      return;
    }
    _isImportingDesignMd = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final ParseDesignMdResponse resp = await _repository.parseDesignMd(
        rawMarkdown: rawMarkdown,
        baseTheme: _preferredTheme,
      );
      _designTokens = resp.designTokens;
      _statusMessage =
          'DESIGN.md aplicado (0 tokens IA · ${resp.extractedVarsCount} tokens extraídos).';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isImportingDesignMd = false;
      notifyListeners();
    }
  }

  void setLanguageMode(StudioLanguageMode mode) {
    _supportedLocales.clear();
    switch (mode) {
      case StudioLanguageMode.spanishOnly:
        _supportedLocales.add(LocaleCode.es);
        _defaultLocale = LocaleCode.es;
      case StudioLanguageMode.englishOnly:
        _supportedLocales.add(LocaleCode.en);
        _defaultLocale = LocaleCode.en;
      case StudioLanguageMode.bilingual:
        _supportedLocales.addAll(const <LocaleCode>[LocaleCode.es, LocaleCode.en]);
    }
    notifyListeners();
  }

  void setDefaultLocale(LocaleCode locale) {
    if (_supportedLocales.contains(locale)) {
      _defaultLocale = locale;
      notifyListeners();
    }
  }

  void setCreationConnection(String? connectionId) {
    _creationConnectionId = connectionId;
    _plannerEffort = selectedCreationConnection?.reasoningEffort;
    _clampPlannerEffort();
    notifyListeners();
  }

  void setWebConnection(String? connectionId) {
    _webConnectionId = connectionId;
    _ragEffort = selectedWebConnection?.reasoningEffort;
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

  void updateHarnessLimits({
    int? maxSteps,
    int? maxTotalTokens,
    int? maxDurationSeconds,
    int? maxRepairAttempts,
  }) {
    _harnessLimits = _harnessLimits.copyWith(
      maxSteps: maxSteps,
      maxTotalTokens: maxTotalTokens,
      maxDurationSeconds: maxDurationSeconds,
      maxRepairAttempts: maxRepairAttempts,
    );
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

  // --- General References Upload / Sources ---
  Future<void> pickAndUploadGeneralFiles(
    Future<List<PickedLocalFile>> Function() picker,
  ) async {
    final List<PickedLocalFile> files = await picker();
    if (files.isEmpty) {
      return;
    }
    for (final PickedLocalFile file in files) {
      final ContextSource? src = await _uploadOrInlineFile(file);
      if (src != null) {
        _sources.add(src);
      }
    }
    notifyListeners();
  }

  Future<ContextSource?> _uploadOrInlineFile(PickedLocalFile file) async {
    final String filename = file.name.trim();
    final String lower = filename.toLowerCase();
    final String mime = file.mimeType.trim().isNotEmpty
        ? file.mimeType.trim()
        : PlanAndBuildUseCase.inferMediaMimeType(filename);
    final bool isBinaryOrMedia = lower.endsWith('.pdf') ||
        mime.startsWith('image/') ||
        mime.startsWith('video/') ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov');

    if (isBinaryOrMedia) {
      _isUploadingMedia = true;
      notifyListeners();
      try {
        final String targetSite = _siteId.isNotEmpty ? _siteId : 'draft-site';
        final UploadedMediaRecord record =
            await _repository.uploadMediaViaSignedUrl(
          siteId: targetSite,
          blueprintId: _blueprintId,
          isDraft: true,
          filename: filename.isEmpty ? 'upload.bin' : filename,
          contentType: mime,
          bytes: file.bytes,
        );
        _uploadedMedia.add(record);
        return ContextSource(
          sourceId: record.asset.assetId,
          sourceType: lower.endsWith('.pdf')
              ? SourceType.pdfDocument
              : SourceType.mediaAsset,
          uriOrRef: record.asset.cdnUrl,
          title: filename,
          metadata: <String, String>{
            'mime_type': record.asset.mimeType,
            'gcs_object_path': record.asset.gcsObjectPath,
            'cdn_url': record.asset.cdnUrl,
            'size_bytes': record.asset.sizeBytes.toString(),
          },
        );
      } catch (err) {
        _errorMessage = err.toString();
        return null;
      } finally {
        _isUploadingMedia = false;
        notifyListeners();
      }
    }

    final String decoded = utf8.decode(file.bytes, allowMalformed: true).trim();
    return ContextSource(
      sourceId: 'src_${DateTime.now().millisecondsSinceEpoch}_${_sources.length}',
      sourceType: SourceType.rawText,
      uriOrRef: filename.isEmpty ? 'nota.md' : filename,
      title: filename.isEmpty ? 'Documento' : filename,
      metadata: <String, String>{
        'mime_type': mime,
        'content': decoded.isEmpty ? filename : decoded,
      },
    );
  }

  void addGeneralSource({
    required SourceType sourceType,
    required String uriOrRef,
    String? title,
    String? rawContent,
  }) {
    final String trimmed = uriOrRef.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _sources.add(
      ContextSource(
        sourceId: 'src_${DateTime.now().millisecondsSinceEpoch}_${_sources.length}',
        sourceType: sourceType,
        uriOrRef: trimmed,
        title: (title != null && title.trim().isNotEmpty) ? title.trim() : trimmed,
        metadata: rawContent != null && rawContent.trim().isNotEmpty
            ? <String, String>{'content': rawContent.trim()}
            : const <String, String>{},
      ),
    );
    notifyListeners();
  }

  void removeGeneralSource(String sourceId) {
    _sources.removeWhere((ContextSource s) => s.sourceId == sourceId);
    _uploadedMedia
        .removeWhere((UploadedMediaRecord r) => r.asset.assetId == sourceId);
    notifyListeners();
  }

  // --- Block 4: Repeatable Special Sections CRUD ---
  void addSpecialSection(SpecialSectionKind kind) {
    final int seq = _specialSections.length + 1;
    final String idBase = switch (kind) {
      SpecialSectionKind.catalog => 'cat',
      SpecialSectionKind.evaluator => 'eval',
      SpecialSectionKind.rag => 'rag',
      SpecialSectionKind.syncSources => 'sync',
    };
    String sectionId = '$idBase-$seq';
    while (_specialSections.any((SpecialSectionSpec s) => s.sectionId == sectionId)) {
      sectionId = '$idBase-$seq-${DateTime.now().millisecondsSinceEpoch % 1000}';
    }

    final SpecialSectionSpec spec = switch (kind) {
      SpecialSectionKind.catalog => SpecialSectionSpec(
          sectionId: sectionId,
          kind: SpecialSectionKind.catalog,
          title: 'Catálogo $seq',
          instructions: 'Organiza ítems con imágenes o vídeos en tarjetas filtrables.',
          catalogConfig: CatalogSectionConfig(
            mode: CatalogMode.aiAuto,
            collectionName: sectionId.replaceAll('-', '_'),
          ),
        ),
      SpecialSectionKind.evaluator => SpecialSectionSpec(
          sectionId: sectionId,
          kind: SpecialSectionKind.evaluator,
          title: 'Evaluador System 1 ($seq)',
          instructions: 'Criterios y documentos de referencia para el evaluador.',
          evaluatorConfig: const EvaluatorSectionConfig(
            decisionsPrompt: 'Evalúa criterios individuales y calcula un score global ponderado.',
            criteria: <EvaluatorCriterionSpec>[
              EvaluatorCriterionSpec(
                weight: 1.0,
                question: DecisionQuestionSpec(
                  questionId: 'overall_fit',
                  type: DecisionQuestionType.score,
                  label: 'Encaje Global',
                  instructions: 'Puntúa la adecuación general frente a la rúbrica.',
                  scoreCriteria: <String>['Bajo', 'Medio', 'Alto'],
                ),
              ),
            ],
          ),
        ),
      SpecialSectionKind.rag => SpecialSectionSpec(
          sectionId: sectionId,
          kind: SpecialSectionKind.rag,
          title: 'Asistente RAG $seq',
          instructions: 'Responde exclusivamente usando la documentación aislada de esta sección.',
          ragConfig: RagSectionConfig(
            ragIndexId: 'rag_${sectionId.replaceAll('-', '_')}',
            taskGuardrailInstructions:
                'Responder únicamente a consultas directamente relacionadas con esta sección.',
            guardrailSystem1Enabled: true,
            guardrailFailurePolicy: GuardrailFailurePolicy.failOpen,
          ),
        ),
      SpecialSectionKind.syncSources => SpecialSectionSpec(
          sectionId: sectionId,
          kind: SpecialSectionKind.syncSources,
          title: 'Fuentes Sincronizables $seq',
          instructions: 'Monitoriza URLs externas / repos y aplica parches incrementales.',
          syncConfig: const SyncSourcesSectionConfig(
            syncInterval: SyncInterval.v24h,
            maxPatchesPerDay: 3,
          ),
        ),
    };
    _specialSections.add(spec);
    notifyListeners();
  }

  void removeSpecialSection(String sectionId) {
    _specialSections.removeWhere((SpecialSectionSpec s) => s.sectionId == sectionId);
    notifyListeners();
  }

  void moveSpecialSection(int index, int delta) {
    final int target = index + delta;
    if (index < 0 ||
        index >= _specialSections.length ||
        target < 0 ||
        target >= _specialSections.length) {
      return;
    }
    final SpecialSectionSpec item = _specialSections.removeAt(index);
    _specialSections.insert(target, item);
    notifyListeners();
  }

  void updateSpecialSection(SpecialSectionSpec updated) {
    final int idx = _specialSections.indexWhere(
      (SpecialSectionSpec s) => s.sectionId == updated.sectionId,
    );
    if (idx < 0) {
      return;
    }
    _specialSections[idx] = updated;
    notifyListeners();
  }

  Future<void> uploadFilesForSection(
    String sectionId,
    Future<List<PickedLocalFile>> Function() picker, {
    bool asCatalogMedia = false,
  }) async {
    final int idx = _specialSections.indexWhere(
      (SpecialSectionSpec s) => s.sectionId == sectionId,
    );
    if (idx < 0) {
      return;
    }
    final List<PickedLocalFile> files = await picker();
    if (files.isEmpty) {
      return;
    }
    final List<ContextSource> uploaded = <ContextSource>[];
    for (final PickedLocalFile f in files) {
      final ContextSource? src = await _uploadOrInlineFile(f);
      if (src != null) {
        uploaded.add(src);
      }
    }
    if (uploaded.isEmpty) {
      return;
    }
    final SpecialSectionSpec cur = _specialSections[idx];
    if (asCatalogMedia && cur.kind == SpecialSectionKind.catalog) {
      final CatalogSectionConfig cfg =
          cur.catalogConfig ?? const CatalogSectionConfig(mode: CatalogMode.aiAuto);
      _specialSections[idx] = cur.copyWith(
        catalogConfig: cfg.copyWith(
          mediaSources: <ContextSource>[...cfg.mediaSources, ...uploaded],
        ),
      );
    } else {
      _specialSections[idx] = cur.copyWith(
        referenceSources: <ContextSource>[...cur.referenceSources, ...uploaded],
      );
    }
    notifyListeners();
  }

  void addSyncUrlToSection(String sectionId, String rawUrl) {
    final String url = rawUrl.trim();
    if (url.isEmpty) {
      return;
    }
    final int idx = _specialSections.indexWhere(
      (SpecialSectionSpec s) => s.sectionId == sectionId,
    );
    if (idx < 0) {
      return;
    }
    final SpecialSectionSpec cur = _specialSections[idx];
    if (cur.kind != SpecialSectionKind.syncSources) {
      return;
    }
    final SyncSourcesSectionConfig cfg =
        cur.syncConfig ?? const SyncSourcesSectionConfig();
    final SourceType detected = PlanAndBuildUseCase.autoDetectContextSourceType(url);
    final ContextSource src = ContextSource(
      sourceId: 'sync_${DateTime.now().millisecondsSinceEpoch}_${cfg.sourceUrls.length}',
      sourceType: detected == SourceType.githubRepo
          ? SourceType.githubRepo
          : SourceType.markdownUrl,
      uriOrRef: url,
      title: url,
    );
    _specialSections[idx] = cur.copyWith(
      syncConfig: cfg.copyWith(
        sourceUrls: <ContextSource>[...cfg.sourceUrls, src],
      ),
    );
    notifyListeners();
  }

  void removeSyncUrlFromSection(String sectionId, String sourceId) {
    final int idx = _specialSections.indexWhere(
      (SpecialSectionSpec s) => s.sectionId == sectionId,
    );
    if (idx < 0) {
      return;
    }
    final SpecialSectionSpec cur = _specialSections[idx];
    final SyncSourcesSectionConfig? cfg = cur.syncConfig;
    if (cfg == null) {
      return;
    }
    _specialSections[idx] = cur.copyWith(
      syncConfig: cfg.copyWith(
        sourceUrls: cfg.sourceUrls
            .where((ContextSource s) => s.sourceId != sourceId)
            .toList(),
      ),
    );
    notifyListeners();
  }

  // --- Probes ---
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
          modelName: conn.modelName,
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
          testPrompt: runSmokeTest ? 'Ping Decision Model.' : null,
        ),
      );
      _statusMessage = resp.reachable
          ? 'Motor System 1 "${conn.name}" verificado (${resp.latencyMs.toStringAsFixed(0)} ms).'
          : 'No se pudo alcanzar "${conn.name}": ${resp.message}';
      return resp;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isProbingDecision = false;
      notifyListeners();
    }
  }

  // --- Blueprint Builder & Bottom Bar Actions ---
  SiteBlueprint buildCurrentBlueprintDraft() {
    final DateTime now = DateTime.now().toUtc();
    final String safeSiteId =
        _siteId.trim().isEmpty ? 'mi-proyecto' : _siteId.trim().toLowerCase();
    final String safeTitle =
        _siteTitle.trim().isEmpty ? safeSiteId : _siteTitle.trim();
    final InferenceConnectionItem? creation = selectedCreationConnection;
    final InferenceConnectionItem? web = selectedWebConnection;
    final InferenceConnectionItem? dec = selectedDecisionConnection;

    return SiteBlueprint(
      blueprintId: _blueprintId,
      siteId: safeSiteId,
      subdomain: safeSiteId,
      siteTitle: safeTitle,
      siteDescription: _generalInstructions.trim().isNotEmpty
          ? _generalInstructions.trim().split('\n').first
          : safeTitle,
      siteIdLocked: _siteIdLocked,
      generalInstructions: _generalInstructions.trim(),
      generalReferenceSources: List<ContextSource>.from(_sources),
      sources: List<ContextSource>.from(_sources),
      recommendedTheme: _preferredTheme,
      designTokens: _designTokens.copyWith(theme: _preferredTheme),
      customDesignMd: _customDesignMd.trim().isEmpty ? null : _customDesignMd,
      deploymentTarget: _deploymentTarget,
      supportedLocales: List<LocaleCode>.from(_supportedLocales),
      defaultLocale: _defaultLocale,
      specialSections: List<SpecialSectionSpec>.from(_specialSections),
      creationConnectionId: creation?.connectionId,
      creationConnectionName: creation?.name,
      webConnectionId: web?.connectionId,
      webConnectionName: web?.name,
      decisionConnectionId: dec?.connectionId,
      decisionConnectionName: dec?.name,
      guardrailConnectionId: _guardrailConnectionId,
      visitorRateLimitPerMin: _visitorRateLimitPerMin,
      harnessLimits: _harnessLimits,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<SiteBlueprint?> saveDraft() async {
    if (!isValidDnsSiteId) {
      _errorMessage =
          'El Sitio ID (subdominio) debe tener solo minúsculas, dígitos y guiones.';
      notifyListeners();
      return null;
    }
    _isSavingDraft = true;
    _errorMessage = null;
    _requiresAiRegenerationPrompt = false;
    notifyListeners();
    try {
      final SiteBlueprint saved = await _repository.saveDraft(
        buildCurrentBlueprintDraft(),
      );
      _blueprintId = saved.blueprintId;
      _statusMessage =
          'Borrador "${saved.blueprintId}" guardado en Firestore (0 tokens IA).';
      return saved;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isSavingDraft = false;
      notifyListeners();
    }
  }

  Future<ApplyConfigNoAiResponse?> applyConfigNoAi() async {
    if (!isValidDnsSiteId) {
      _errorMessage = 'Indica un Sitio ID válido.';
      notifyListeners();
      return null;
    }
    _isApplyingConfigNoAi = true;
    _errorMessage = null;
    _requiresAiRegenerationPrompt = false;
    notifyListeners();
    try {
      final ApplyConfigNoAiResponse resp = await _repository.applyConfigNoAi(
        ApplyConfigNoAiRequest(blueprint: buildCurrentBlueprintDraft()),
      );
      _lastPublishedSpec = resp.siteSpec;
      _siteIdLocked = true;
      _hasPublishedSite = true;
      _statusMessage =
          'Configuración aplicada sin IA → versión v${resp.version} (0 tokens).';
      return resp;
    } catch (err) {
      if (err is AdminApiException &&
          err.errorCode == 'requires_ai_regeneration') {
        _requiresAiRegenerationPrompt = true;
        _errorMessage =
            'Has cambiado instrucciones, idiomas o secciones que requieren "Generar y Publicar con IA".';
      } else {
        _errorMessage = err.toString();
      }
      return null;
    } finally {
      _isApplyingConfigNoAi = false;
      notifyListeners();
    }
  }

  Future<void> cancelActiveRun() async {
    final String? runId = _activeRunId;
    if (runId == null || runId.isEmpty) {
      return;
    }
    try {
      await _repository.cancelHarnessRun(runId);
      _statusMessage = 'Cancelación solicitada para ejecución $runId...';
      notifyListeners();
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
    }
  }

  Future<SiteSpec?> runHarness({
    String? resumeFromRunId,
    int? resumeFromStep,
    VoidCallback? onSitePublished,
  }) async {
    _errorMessage = null;
    _requiresAiRegenerationPrompt = false;

    if (isBlockedByConfig) {
      _errorMessage =
          'Configura primero tus conexiones: ${missingConfigPrerequisites.join(' · ')}.';
      notifyListeners();
      return null;
    }
    if (!isValidDnsSiteId || _siteTitle.trim().isEmpty) {
      _errorMessage = 'Completa Sitio ID (subdominio válido) y Título del Sitio.';
      notifyListeners();
      return null;
    }

    await _runSub?.cancel();
    _isRunningHarness = true;
    _runStatus = HarnessRunStatus.running;
    _currentStep = resumeFromStep ?? 1;
    _totalSteps = _harnessLimits.maxSteps.clamp(1, 7);
    if (resumeFromRunId == null) {
      _traceEvents.clear();
      _inputTokens = 0;
      _outputTokens = 0;
    }
    notifyListeners();

    final Completer<SiteSpec?> completer = Completer<SiteSpec?>();
    final HarnessExecuteRequest req = HarnessExecuteRequest(
      blueprint: buildCurrentBlueprintDraft(),
      resumeFromRunId: resumeFromRunId,
      resumeFromStep: resumeFromStep,
    );

    _runSub = _repository.streamHarnessRun(req).listen(
      (HarnessTraceEvent event) {
        if (event.runId.isNotEmpty) {
          _activeRunId = event.runId;
        }
        _currentStep = event.stepIndex > 0 ? event.stepIndex : _currentStep;
        _inputTokens += event.inputTokens;
        _outputTokens += event.outputTokens;
        _traceEvents.add(event);

        if (event.kind == HarnessEventKind.error) {
          _runStatus = HarnessRunStatus.failed;
          _errorMessage = event.message;
          final Object? rs = event.details['resumable_from_step'];
          if (rs is int) {
            _resumableFromStep = rs;
          }
        } else if (event.kind == HarnessEventKind.warning &&
            event.details['status'] == 'cancelled') {
          _runStatus = HarnessRunStatus.cancelled;
          _errorMessage = event.message;
        } else if (event.kind == HarnessEventKind.runCompleted) {
          _runStatus = HarnessRunStatus.completed;
          _siteIdLocked = true;
          _hasPublishedSite = true;
          _resumableFromStep = null;
          _statusMessage = event.message;
          final Object? rawSpec = event.details['site_spec'];
          if (rawSpec is Map) {
            _lastPublishedSpec =
                SiteSpec.fromJson(Map<String, dynamic>.from(rawSpec));
          }
          onSitePublished?.call();
        }
        notifyListeners();
      },
      onError: (Object err) {
        _isRunningHarness = false;
        _runStatus = HarnessRunStatus.failed;
        _errorMessage = err.toString();
        notifyListeners();
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
      onDone: () {
        _isRunningHarness = false;
        if (_runStatus == HarnessRunStatus.running) {
          _runStatus = HarnessRunStatus.interrupted;
        }
        notifyListeners();
        if (!completer.isCompleted) {
          completer.complete(_lastPublishedSpec);
        }
      },
      cancelOnError: false,
    );

    return completer.future;
  }
}
