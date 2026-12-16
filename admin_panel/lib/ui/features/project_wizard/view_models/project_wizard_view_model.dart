import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../data/services/admin_api_client.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/widgets/admin_widgets.dart';

/// Language configuration modes for the unified 1-step site editor.
enum StudioLanguageMode {
  spanishOnly,
  englishOnly,
  bilingual,
}

/// Target UI block for contextual feedback banners inside ProjectWizardView.
enum WizardFeedbackBlock {
  header,
  block1Identity,
  block2Design,
  block3Connections,
  block4SpecialSections,
  actions,
}

/// ViewModel for the unified 1-step Studio (`Crear Proyecto`):
/// 4 configurable blocks + repeatable Special Sections + Draft/No-AI Apply + live SSE Agentic Harness.
class ProjectWizardViewModel extends ChangeNotifier {
  ProjectWizardViewModel({
    required AdminRepository repository,
  }) : _repository = repository {
    _harnessLimits = _defaultLimitsFromSettings(_repository.cachedSettings);
    _repository.settingsVersion.addListener(_onRepositorySettingsChanged);
    _repository.stylesVersion.addListener(_onRepositoryStylesChanged);
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
  }

  static HarnessBudgetLimits _defaultLimitsFromSettings(
    AdminSettingsPayload s,
  ) {
    return HarnessBudgetLimits(
      maxTotalTokens: s.harnessMaxTotalTokens,
      maxDurationSeconds: s.harnessMaxDurationSeconds,
      maxRepairAttempts: s.harnessMaxRepairAttempts,
      maxOutputTokensPerCall: s.harnessMaxOutputTokens,
      streamSliceMaxSeconds: s.harnessStreamSliceMaxSeconds,
    );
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
  String _iterationInstructions = '';
  DeploymentTarget _deploymentTarget = DeploymentTarget.gcpPrimary;
  final List<ContextSource> _sources = <ContextSource>[];
  final List<UploadedMediaRecord> _uploadedMedia = <UploadedMediaRecord>[];
  final List<MultimodalAttachment> _ephemeralReferenceImages =
      <MultimodalAttachment>[];

  // Block 2: Design Tokens & Languages
  StyleTheme _preferredTheme = StyleTheme.bento;
  String? _styleId = StyleTheme.bento.value;
  bool _showThemeSelector = true;
  List<String> _selectableStyleIds = <String>[];
  VisualEffectsMode _visualEffectsMode = VisualEffectsMode.auto;
  List<String> _enabledVisualEffects = <String>[];
  List<VisualEffectDescriptor> _visualEffectsCatalog =
      List<VisualEffectDescriptor>.from(
    AdminRepository.demoVisualEffectsCatalog,
  );
  String _visualEffectsPreviewBaseUrl = '';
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
  final List<String?> _webConnectionSlots = <String?>[null];
  String? _decisionConnectionId;
  String? _guardrailConnectionId;
  int _visitorRateLimitPerMin = 30;
  ReasoningEffort? _plannerEffort;
  ReasoningEffort? _ragEffort;
  HarnessBudgetLimits _harnessLimits = const HarnessBudgetLimits();
  bool _hasCustomHarnessLimits = false;

  // Block 4: Repeatable Special Sections (0..N) & Draft Catalog Items
  final List<SpecialSectionSpec> _specialSections = <SpecialSectionSpec>[];
  List<CatalogItem> _catalogItems = <CatalogItem>[];
  int _catalogItemSeq = 0;
  bool _isGeneratingCatalogBatch = false;

  // Execution & Console State
  bool _isUploadingMedia = false;
  bool _isSavingDraft = false;
  bool _isApplyingConfigNoAi = false;
  bool _isLoadingPublishedSpec = false;
  bool _isRunningHarness = false;
  bool _isProbingPlanner = false;
  bool _isProbingWeb = false;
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

  Timer? _elapsedTimer;
  DateTime? _runStartedAt;
  int _elapsedSeconds = 0;
  String? _liveStreamPhase;
  String? _liveStreamWidgetId;
  String? _liveStreamModel;
  int _liveStreamOutputTokens = 0;
  int _liveStreamThinkingTokens = 0;
  double _liveStreamTokPerSec = 0.0;

  final Map<WizardFeedbackBlock, BlockFeedback> _blockFeedback =
      <WizardFeedbackBlock, BlockFeedback>{};
  final Set<String> _compilingRubricSections = <String>{};
  String? _statusMessage;
  String? _errorMessage;
  String? _runErrorMessage;
  SiteSpec? _lastPublishedSpec;

  @override
  void dispose() {
    _stopElapsedTimer();
    _runSub?.cancel();
    _repository.settingsVersion.removeListener(_onRepositorySettingsChanged);
    _repository.stylesVersion.removeListener(_onRepositoryStylesChanged);
    super.dispose();
  }

  void _startElapsedTimer() {
    _stopElapsedTimer();
    _runStartedAt = DateTime.now();
    _elapsedSeconds = 0;
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final DateTime? started = _runStartedAt;
      if (started == null || !_isRunningHarness) {
        return;
      }
      final int secs = DateTime.now().difference(started).inSeconds;
      if (secs != _elapsedSeconds) {
        _elapsedSeconds = secs;
        notifyListeners();
      }
    });
  }

  void _stopElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  void _resetLiveTelemetry() {
    _liveStreamPhase = null;
    _liveStreamWidgetId = null;
    _liveStreamModel = null;
    _liveStreamOutputTokens = 0;
    _liveStreamThinkingTokens = 0;
    _liveStreamTokPerSec = 0.0;
  }

  BlockFeedback? feedbackFor(WizardFeedbackBlock block) => _blockFeedback[block];

  void clearBlockFeedback(WizardFeedbackBlock block) {
    final BlockFeedback? removed = _blockFeedback.remove(block);
    if (removed != null) {
      if (removed.severity == FeedbackSeverity.error &&
          _errorMessage == removed.message) {
        _errorMessage = null;
      } else if (removed.severity != FeedbackSeverity.error &&
          _statusMessage == removed.message) {
        _statusMessage = null;
      }
      notifyListeners();
    }
  }

  void _setFeedback(
    WizardFeedbackBlock block,
    String message,
    FeedbackSeverity severity,
  ) {
    _blockFeedback[block] = BlockFeedback(
      message: message,
      severity: severity,
    );
    if (severity == FeedbackSeverity.error) {
      _errorMessage = message;
    } else {
      _statusMessage = message;
      _errorMessage = null;
    }
  }

  void _clearFeedback(WizardFeedbackBlock block) {
    _blockFeedback.remove(block);
    _errorMessage = null;
  }

  void _onRepositorySettingsChanged() {
    _reconcileSelectedConnections();
    if (!_hasCustomHarnessLimits && !_isRunningHarness) {
      _harnessLimits = _defaultLimitsFromSettings(_repository.cachedSettings);
    }
    notifyListeners();
  }

  void _onRepositoryStylesChanged() {
    notifyListeners();
  }

  Future<void> refreshReadiness() async {
    try {
      await _repository.getAdminSettings();
    } catch (_) {
      // Keep cached connections when offline.
    }
    try {
      final VisualEffectsCatalogResponse fxResp =
          await _repository.getVisualEffectsCatalog();
      if (fxResp.effects.isNotEmpty) {
        _visualEffectsCatalog = fxResp.effects;
      }
      if (fxResp.previewBaseUrl.isNotEmpty) {
        _visualEffectsPreviewBaseUrl = fxResp.previewBaseUrl;
      }
    } catch (_) {
      // Keep built-in demo catalog fallback.
    }
    _reconcileSelectedConnections();
    notifyListeners();
  }

  void _reconcileSelectedConnections() {
    _creationConnectionId =
        _resolveOrPick(_creationConnectionId, creationConnections);
    final Set<String> validWebIds = webConnections
        .map((InferenceConnectionItem c) => c.connectionId)
        .toSet();
    final List<String?> nextSlots = <String?>[];
    for (final String? slot in _webConnectionSlots) {
      if (slot == null) {
        if (nextSlots.isNotEmpty) {
          nextSlots.add(null);
        }
        continue;
      }
      if (validWebIds.contains(slot) && !nextSlots.contains(slot)) {
        nextSlots.add(slot);
      }
    }
    if (nextSlots.isEmpty) {
      nextSlots.add(_resolveOrPick(_webConnectionId, webConnections));
    } else if (nextSlots.first == null) {
      nextSlots[0] = _resolveOrPick(_webConnectionId, webConnections);
    }
    _webConnectionSlots
      ..clear()
      ..addAll(nextSlots.take(3));
    _webConnectionId = webConnectionId;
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
  String get iterationInstructions => _iterationInstructions;
  String get goalPrompt => _generalInstructions;
  DeploymentTarget get deploymentTarget => _deploymentTarget;
  StyleTheme get preferredTheme => _preferredTheme;
  String? get selectedStyleId => _styleId;
  bool get showThemeSelector => _showThemeSelector;
  List<String> get selectableStyleIds =>
      List<String>.unmodifiable(_selectableStyleIds);
  VisualEffectsMode get visualEffectsMode => _visualEffectsMode;
  List<String> get enabledVisualEffects =>
      List<String>.unmodifiable(_enabledVisualEffects);
  List<VisualEffectDescriptor> get visualEffectsCatalog =>
      List<VisualEffectDescriptor>.unmodifiable(_visualEffectsCatalog);
  String get visualEffectsPreviewBaseUrl {
    if (_visualEffectsPreviewBaseUrl.isNotEmpty) {
      return _visualEffectsPreviewBaseUrl;
    }
    final String? webUrl = _repository.cachedReadiness.webEnginePublicUrl;
    if (webUrl != null && webUrl.isNotEmpty) {
      return webUrl;
    }
    final String? domain = _repository.cachedReadiness.publicBaseDomain;
    if (domain != null && domain.isNotEmpty) {
      return 'https://$domain';
    }
    return '';
  }
  bool get isDemoMode => _repository.isDemoSession;
  List<CustomStyleTheme> get availableStyles => _repository.cachedStyles;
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
  String? get webConnectionId {
    final List<String> ids = webConnectionIds;
    return ids.isNotEmpty ? ids.first : _webConnectionId;
  }

  List<String?> get webConnectionSlots =>
      List<String?>.unmodifiable(_webConnectionSlots);

  List<String> get webConnectionIds {
    final List<String> ids = <String>[];
    for (final String? slot in _webConnectionSlots) {
      if (slot != null && slot.isNotEmpty && !ids.contains(slot)) {
        ids.add(slot);
      }
      if (ids.length >= 3) break;
    }
    return List<String>.unmodifiable(ids);
  }

  bool get canAddWebConnection => _webConnectionSlots.length < 3;
  String? get decisionConnectionId => _decisionConnectionId;
  String? get guardrailConnectionId => _guardrailConnectionId;
  int get visitorRateLimitPerMin => _visitorRateLimitPerMin;
  ReasoningEffort? get plannerEffort => _plannerEffort;
  ReasoningEffort? get ragEffort => _ragEffort;
  HarnessBudgetLimits get harnessLimits => _harnessLimits;

  List<ContextSource> get sources => List<ContextSource>.unmodifiable(_sources);
  List<MultimodalAttachment> get ephemeralReferenceImages =>
      List<MultimodalAttachment>.unmodifiable(_ephemeralReferenceImages);
  List<SpecialSectionSpec> get specialSections =>
      List<SpecialSectionSpec>.unmodifiable(_specialSections);
  List<CatalogItem> get catalogItems =>
      List<CatalogItem>.unmodifiable(_catalogItems);
  bool get isGeneratingCatalogBatch => _isGeneratingCatalogBatch;
  List<MediaAssetRef> get availableMediaRefs => _uploadedMedia
      .map((UploadedMediaRecord r) => r.asset)
      .toList(growable: false);

  bool get isUploadingMedia => _isUploadingMedia;
  bool get isSavingDraft => _isSavingDraft;
  bool get isApplyingConfigNoAi => _isApplyingConfigNoAi;
  bool get isLoadingPublishedSpec => _isLoadingPublishedSpec;
  bool get isRunningHarness => _isRunningHarness;
  bool get isProbingPlanner => _isProbingPlanner;
  bool get isProbingWeb => _isProbingWeb;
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

  int get elapsedSeconds => _elapsedSeconds;
  String? get liveStreamPhase => _liveStreamPhase;
  String? get liveStreamWidgetId => _liveStreamWidgetId;
  String? get liveStreamModel => _liveStreamModel;
  int get liveStreamOutputTokens => _liveStreamOutputTokens;
  int get liveStreamThinkingTokens => _liveStreamThinkingTokens;
  double get liveStreamTokPerSec => _liveStreamTokPerSec;

  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  String? get runErrorMessage => _runErrorMessage;

  InferenceConnectionItem? get selectedCreationConnection =>
      _repository.connectionById(_creationConnectionId);
  InferenceConnectionItem? get selectedWebConnection =>
      _repository.connectionById(webConnectionId);
  List<InferenceConnectionItem> get selectedWebConnections => webConnectionIds
      .map(_repository.connectionById)
      .whereType<InferenceConnectionItem>()
      .toList(growable: false);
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
    _stopElapsedTimer();
    _resetLiveTelemetry();
    _elapsedSeconds = 0;
    _traceEvents.clear();
    _runStatus = null;
    _runErrorMessage = null;
    _currentStep = 0;
    _inputTokens = 0;
    _outputTokens = 0;
    _resumableFromStep = null;
    notifyListeners();
  }

  void resetForNewProject() {
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
    _setFeedback(
      WizardFeedbackBlock.header,
      'Nuevo proyecto en blanco listo.',
      FeedbackSeverity.info,
    );
    notifyListeners();
  }

  void applyDemoDefaultTemplate() {
    if (_selectedTemplateId == 'empty' && _siteId.trim().isEmpty) {
      applyTemplate(PlanAndBuildUseCase.prdTemplates[1]);
    }
  }

  void applyTemplate(PrdSiteTemplate template) {
    final PlanSiteRequest req = template.request;
    _selectedTemplateId = template.id;
    final int ts = DateTime.now().millisecondsSinceEpoch;
    _blueprintId =
        template.id == 'empty' ? 'bp-draft-$ts' : 'bp-${template.id}-$ts';
    _siteIdLocked = false;
    _hasPublishedSite = false;
    _siteId = req.siteId;
    _siteTitle = req.siteTitle;
    _generalInstructions = req.goalPrompt;
    _iterationInstructions = '';
    _preferredTheme = req.preferredTheme;
    _styleId = req.styleId ?? req.preferredTheme.value;
    _showThemeSelector = req.showThemeSelector;
    _selectableStyleIds = List<String>.from(
      PlanAndBuildUseCase.selectableStyleIdsForTemplate(template.id),
    );
    _visualEffectsMode = VisualEffectsMode.auto;
    _enabledVisualEffects = <String>[];
    final CustomStyleTheme? presetStyle = _repository.styleById(_styleId);
    _designTokens = presetStyle != null
        ? DesignTokens(
            theme: presetStyle.basePreset,
            styleId: presetStyle.styleId,
            styleName: presetStyle.name,
            primaryColor: presetStyle.primaryColor,
            accentColor: presetStyle.accentColor,
            backgroundColor: presetStyle.backgroundColor,
            surfaceColor: presetStyle.surfaceColor,
            textColor: presetStyle.textColor,
            mutedColor: presetStyle.mutedTextColor,
            activeBgColor: presetStyle.activeBgColor,
            activeTextColor: presetStyle.activeTextColor,
            fontHeading: presetStyle.fontHeading,
            fontBody: presetStyle.fontBody,
            borderRadiusPx: presetStyle.borderRadiusPx,
          )
        : DesignTokens(theme: req.preferredTheme, styleId: _styleId);
    _customDesignMd = PlanAndBuildUseCase.customDesignMdForTemplate(template.id);
    _catalogItems = List<CatalogItem>.from(
      PlanAndBuildUseCase.catalogItemsForTemplate(template.id),
    );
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
    _ephemeralReferenceImages.clear();
    _specialSections
      ..clear()
      ..addAll(PlanAndBuildUseCase.specialSectionsForTemplate(template.id));
    if (req.visitorRateLimitPerMin != null) {
      _visitorRateLimitPerMin = req.visitorRateLimitPerMin!;
    }
    _harnessLimits = _defaultLimitsFromSettings(_repository.cachedSettings);
    _hasCustomHarnessLimits = false;
    _stopElapsedTimer();
    _resetLiveTelemetry();
    _elapsedSeconds = 0;
    _traceEvents.clear();
    _runStatus = null;
    _lastPublishedSpec = null;
    _requiresAiRegenerationPrompt = false;
    _webConnectionSlots
      ..clear()
      ..add(null);
    _reconcileSelectedConnections();
    _blockFeedback.clear();
    _errorMessage = null;
    _runErrorMessage = null;
    _statusMessage = null;
    if (template.id != 'empty') {
      _setFeedback(
        WizardFeedbackBlock.header,
        'Plantilla "${template.label}" cargada en el editor.',
        FeedbackSeverity.success,
      );
    }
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
    _iterationInstructions = bp.iterationInstructions;
    _deploymentTarget = bp.deploymentTarget;
    _preferredTheme = bp.recommendedTheme;
    _styleId = bp.styleId ?? bp.designTokens.styleId ?? bp.recommendedTheme.value;
    _showThemeSelector = bp.showThemeSelector;
    _selectableStyleIds = List<String>.from(bp.selectableStyleIds);
    _visualEffectsMode = bp.visualEffectsMode;
    _enabledVisualEffects = List<String>.from(bp.enabledVisualEffects);
    _ephemeralReferenceImages.clear();
    _designTokens = bp.designTokens;
    _customDesignMd = bp.customDesignMd ?? bp.designTokens.customDesignMd ?? '';
    _catalogItems = List<CatalogItem>.from(bp.catalogItems);
    _supportedLocales
      ..clear()
      ..addAll(bp.supportedLocales.isEmpty
          ? const <LocaleCode>[LocaleCode.es, LocaleCode.en]
          : bp.supportedLocales);
    _defaultLocale = _supportedLocales.contains(bp.defaultLocale)
        ? bp.defaultLocale
        : _supportedLocales.first;
    _creationConnectionId = bp.creationConnectionId;
    final List<String> loadedWebPool = <String>[
      ...bp.webConnectionIds,
      if (bp.webConnectionId != null && bp.webConnectionId!.isNotEmpty)
        bp.webConnectionId!,
    ].fold<List<String>>(<String>[], (List<String> acc, String id) {
      if (!acc.contains(id) && acc.length < 3) acc.add(id);
      return acc;
    });
    _webConnectionSlots
      ..clear()
      ..addAll(loadedWebPool.isEmpty ? <String?>[null] : loadedWebPool);
    _webConnectionId = loadedWebPool.isNotEmpty ? loadedWebPool.first : null;
    _decisionConnectionId = bp.decisionConnectionId;
    _guardrailConnectionId = bp.guardrailConnectionId;
    _visitorRateLimitPerMin = bp.visitorRateLimitPerMin;
    _harnessLimits = bp.harnessLimits;
    _hasCustomHarnessLimits = true;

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

    _stopElapsedTimer();
    _resetLiveTelemetry();
    _elapsedSeconds = 0;
    _activeRunId = resumeRunId ?? bp.lastRunId;
    _runStatus = bp.lastRunStatus;
    _errorMessage = bp.lastRunError;
    _runErrorMessage = bp.lastRunError;
    _resumableFromStep = resumeStep;
    _traceEvents.clear();
    _blockFeedback.clear();
    _reconcileSelectedConnections();
    if (bp.lastRunError != null && bp.lastRunError!.isNotEmpty) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        bp.lastRunError!,
        FeedbackSeverity.error,
      );
    }
    _setFeedback(
      WizardFeedbackBlock.header,
      'Proyecto "${bp.siteTitle}" (${bp.blueprintId}) abierto en el estudio.',
      FeedbackSeverity.info,
    );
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
    if (_hasPublishedSite) {
      try {
        _lastPublishedSpec = await _repository.getPublishedSiteSpec(bp.siteId);
        notifyListeners();
      } catch (_) {
        // Live spec lookup optional when archived or offline.
      }
    } else {
      _lastPublishedSpec = null;
    }
  }

  Future<SiteSpec?> fetchCurrentPublishedSpec() async {
    final String targetSiteId = _siteId.trim().toLowerCase();
    if (targetSiteId.isEmpty) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Define un subdominio (site_id) antes de abrir el editor de contenido.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    _isLoadingPublishedSpec = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteSpec spec = await _repository.getPublishedSiteSpec(targetSiteId);
      _lastPublishedSpec = spec;
      return spec;
    } catch (err) {
      _errorMessage = err.toString();
      _setFeedback(
        WizardFeedbackBlock.actions,
        'No se pudo cargar el contenido publicado: $err',
        FeedbackSeverity.error,
      );
      return null;
    } finally {
      _isLoadingPublishedSpec = false;
      notifyListeners();
    }
  }

  void setIterationInstructions(String value) {
    _iterationInstructions = value;
    notifyListeners();
  }

  void addEphemeralReferenceImages(List<PickedLocalFile> files) {
    if (files.isEmpty) {
      return;
    }
    int added = 0;
    for (final PickedLocalFile file in files) {
      final String mime = file.mimeType.trim().isNotEmpty
          ? file.mimeType.trim()
          : PlanAndBuildUseCase.inferMediaMimeType(file.name);
      if (!mime.startsWith('image/') &&
          !file.name.toLowerCase().endsWith('.png') &&
          !file.name.toLowerCase().endsWith('.jpg') &&
          !file.name.toLowerCase().endsWith('.jpeg') &&
          !file.name.toLowerCase().endsWith('.webp')) {
        continue;
      }
      if (_ephemeralReferenceImages.length >= 6) {
        break;
      }
      _ephemeralReferenceImages.add(
        MultimodalAttachment(
          sourceId:
              'ref-${DateTime.now().microsecondsSinceEpoch}-$added',
          mimeType: mime.startsWith('image/') ? mime : 'image/png',
          inlineBase64: base64Encode(file.bytes),
          altText: file.name,
        ),
      );
      added += 1;
    }
    if (added > 0) {
      _setFeedback(
        WizardFeedbackBlock.block1Identity,
        '$added imagen(es) de referencia añadidas en memoria (no se suben a GCS ni se guardan).',
        FeedbackSeverity.success,
      );
      notifyListeners();
    }
  }

  void removeEphemeralReferenceImage(String sourceId) {
    _ephemeralReferenceImages.removeWhere(
      (MultimodalAttachment att) => att.sourceId == sourceId,
    );
    notifyListeners();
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
    _styleId = theme.value;
    final CustomStyleTheme? preset = _repository.styleById(theme.value);
    _designTokens = preset != null
        ? _designTokens.copyWith(
            theme: theme,
            styleId: preset.styleId,
            styleName: preset.name,
            primaryColor: preset.primaryColor,
            accentColor: preset.accentColor,
            backgroundColor: preset.backgroundColor,
            surfaceColor: preset.surfaceColor,
            textColor: preset.textColor,
            mutedColor: preset.mutedTextColor,
            activeBgColor: preset.activeBgColor,
            activeTextColor: preset.activeTextColor,
            fontHeading: preset.fontHeading,
            fontBody: preset.fontBody,
            borderRadiusPx: preset.borderRadiusPx,
          )
        : _designTokens.copyWith(theme: theme, styleId: theme.value);
    notifyListeners();
  }

  void selectCustomStyle(CustomStyleTheme style) {
    _styleId = style.styleId;
    _preferredTheme = style.basePreset;
    _designTokens = _designTokens.copyWith(
      theme: style.basePreset,
      styleId: style.styleId,
      styleName: style.name,
      primaryColor: style.primaryColor,
      accentColor: style.accentColor,
      backgroundColor: style.backgroundColor,
      surfaceColor: style.surfaceColor,
      textColor: style.textColor,
      mutedColor: style.mutedTextColor,
      activeBgColor: style.activeBgColor,
      activeTextColor: style.activeTextColor,
      fontHeading: style.fontHeading,
      fontBody: style.fontBody,
      borderRadiusPx: style.borderRadiusPx,
    );
    notifyListeners();
  }

  void setShowThemeSelector(bool value) {
    _showThemeSelector = value;
    notifyListeners();
  }

  void setSelectableStyleIds(List<String> ids) {
    _selectableStyleIds = ids
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    notifyListeners();
  }

  bool get autoSystemTheme => _designTokens.autoSystemTheme;
  String? get lightStyleId => _designTokens.lightStyleId;
  String? get darkStyleId => _designTokens.darkStyleId;
  LayoutWidthMode get layoutWidth => _designTokens.layoutWidth;
  LayoutDensityMode get layoutDensity => _designTokens.layoutDensity;
  DesktopLayoutMode get desktopLayout => _designTokens.desktopLayout;

  void setAutoSystemTheme(bool value) {
    _designTokens = _designTokens.copyWith(autoSystemTheme: value);
    notifyListeners();
  }

  void setLightStyleId(String? styleId) {
    final String? cleaned =
        (styleId == null || styleId.trim().isEmpty) ? null : styleId.trim();
    if (cleaned != null) {
      _designTokens = _designTokens.copyWith(lightStyleId: cleaned);
    } else {
      final Map<String, dynamic> json = _designTokens.toJson()
        ..remove('light_style_id');
      _designTokens = DesignTokens.fromJson(json);
    }
    notifyListeners();
  }

  void setDarkStyleId(String? styleId) {
    final String? cleaned =
        (styleId == null || styleId.trim().isEmpty) ? null : styleId.trim();
    if (cleaned != null) {
      _designTokens = _designTokens.copyWith(darkStyleId: cleaned);
    } else {
      final Map<String, dynamic> json = _designTokens.toJson()
        ..remove('dark_style_id');
      _designTokens = DesignTokens.fromJson(json);
    }
    notifyListeners();
  }

  void setLayoutWidth(LayoutWidthMode width) {
    _designTokens = _designTokens.copyWith(layoutWidth: width);
    notifyListeners();
  }

  void setLayoutDensity(LayoutDensityMode density) {
    _designTokens = _designTokens.copyWith(layoutDensity: density);
    notifyListeners();
  }

  void setDesktopLayout(DesktopLayoutMode layout) {
    _designTokens = _designTokens.copyWith(desktopLayout: layout);
    notifyListeners();
  }

  void setVisualEffectsMode(VisualEffectsMode mode) {
    _visualEffectsMode = mode;
    notifyListeners();
  }

  void setEnabledVisualEffects(List<String> ids) {
    _enabledVisualEffects = ids
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    notifyListeners();
  }

  Future<CustomStyleTheme?> createCustomStyle(CreateStyleRequest request) async {
    final CustomStyleTheme created = await _repository.createStyle(request);
    selectCustomStyle(created);
    _setFeedback(
      WizardFeedbackBlock.block2Design,
      'Estilo "${created.name}" guardado con contraste WCAG AA.',
      FeedbackSeverity.success,
    );
    notifyListeners();
    return created;
  }

  Future<GenerateStyleResponse?> generateCustomStyleWithAi(
    GenerateStyleRequest request,
  ) async {
    final GenerateStyleResponse resp =
        await _repository.generateStyleWithAi(request);
    if (request.saveImmediately) {
      selectCustomStyle(resp.style);
    }
    return resp;
  }

  Future<void> deleteCustomStyle(String styleId) async {
    try {
      await _repository.deleteStyle(styleId);
      if (_styleId == styleId) {
        setTheme(_preferredTheme);
      } else {
        notifyListeners();
      }
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.block2Design,
        err.toString(),
        FeedbackSeverity.error,
      );
      notifyListeners();
    }
  }

  Future<bool> saveCatalogItem(
    UpsertCatalogItemRequest request, {
    String? existingItemId,
  }) async {
    if (!AdminRepository.hasCatalogItemContent(
      title: request.title,
      category: request.category,
      summary: request.summary,
      description: request.description,
      url: request.url,
      tags: request.tags,
      mediaAssetIds: request.mediaAssetIds,
      attributes: request.attributes,
    )) {
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        'La ficha debe tener al menos un campo relleno.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return false;
    }
    final String itemId = existingItemId != null && existingItemId.isNotEmpty
        ? existingItemId
        : 'item-${DateTime.now().microsecondsSinceEpoch}-${++_catalogItemSeq}';
    final CatalogItem next = CatalogItem(
      itemId: itemId,
      collectionName: request.collectionName,
      title: request.title,
      category: request.category,
      summary: request.summary,
      description: request.description,
      url: request.url,
      tags: List<String>.from(request.tags),
      mediaAssetIds: List<String>.from(request.mediaAssetIds),
      attributes: Map<String, dynamic>.from(request.attributes),
      translations: Map<String, dynamic>.from(request.translations),
      manuallyEdited: request.manuallyEdited,
      updatedAt: DateTime.now().toUtc(),
    );
    final int idx = _catalogItems.indexWhere((CatalogItem it) => it.itemId == itemId);
    if (idx >= 0) {
      _catalogItems[idx] = next;
    } else {
      _catalogItems.add(next);
    }
    _setFeedback(
      WizardFeedbackBlock.block4SpecialSections,
      'Ficha "$itemId" guardada en el borrador (0 tokens IA).',
      FeedbackSeverity.success,
    );
    notifyListeners();
    return true;
  }

  Future<bool> deleteCatalogItem(String itemId) async {
    _catalogItems.removeWhere((CatalogItem it) => it.itemId == itemId);
    notifyListeners();
    return true;
  }

  Future<CatalogBatchGenerateResponse?> batchGenerateCatalog(
    CatalogBatchGenerateRequest request,
  ) async {
    _isGeneratingCatalogBatch = true;
    _clearFeedback(WizardFeedbackBlock.block4SpecialSections);
    notifyListeners();
    try {
      final SiteBlueprint draft = buildCurrentBlueprintDraft();
      final SiteBlueprint saved = await _repository.saveDraft(draft);
      _blueprintId = saved.blueprintId;
      final CatalogBatchGenerateResponse resp =
          await _repository.batchGeneratePlanCatalog(saved.blueprintId, request);
      if (!request.dryRun) {
        final Map<String, CatalogItem> byId = <String, CatalogItem>{
          for (final CatalogItem it in resp.updatedItems) it.itemId: it,
        };
        _catalogItems = _catalogItems
            .map((CatalogItem it) => byId[it.itemId] ?? it)
            .toList();
      }
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        request.dryRun
            ? 'Vista previa Batch IA (${resp.modelUsed}): ${resp.changes.length} cambios propuestos.'
            : 'Batch IA (${resp.modelUsed}): ${resp.itemsProcessed} fichas procesadas, ${resp.fieldsFilled} campos completados.',
        FeedbackSeverity.success,
      );
      return resp;
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        err.toString(),
        FeedbackSeverity.error,
      );
      return null;
    } finally {
      _isGeneratingCatalogBatch = false;
      notifyListeners();
    }
  }

  Future<MediaAssetRef?> uploadCatalogMediaFile(PickedLocalFile file) async {
    final String filename = file.name.trim().isEmpty ? 'upload.bin' : file.name.trim();
    final String mime = file.mimeType.trim().isNotEmpty
        ? file.mimeType.trim()
        : PlanAndBuildUseCase.inferMediaMimeType(filename);
    try {
      final String targetSite = _siteId.isNotEmpty ? _siteId : 'draft-site';
      final UploadedMediaRecord rec = await _repository.uploadMediaViaSignedUrl(
        siteId: targetSite,
        blueprintId: _blueprintId,
        isDraft: true,
        filename: filename,
        contentType: mime,
        bytes: file.bytes,
      );
      _uploadedMedia.add(rec);
      notifyListeners();
      return rec.asset;
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        err.toString(),
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
  }

  Future<void> importDesignMd(String rawMarkdown) async {
    _customDesignMd = rawMarkdown;
    if (rawMarkdown.trim().isEmpty) {
      _designTokens = DesignTokens(theme: _preferredTheme);
      _setFeedback(
        WizardFeedbackBlock.block2Design,
        'Tokens personalizados limpiados; preset ${_preferredTheme.value} activo.',
        FeedbackSeverity.info,
      );
      notifyListeners();
      return;
    }
    _isImportingDesignMd = true;
    _clearFeedback(WizardFeedbackBlock.block2Design);
    notifyListeners();
    try {
      final ParseDesignMdResponse resp = await _repository.parseDesignMd(
        rawMarkdown: rawMarkdown,
        baseTheme: _preferredTheme,
      );
      _designTokens = resp.designTokens;
      _setFeedback(
        WizardFeedbackBlock.block2Design,
        'DESIGN.md aplicado (0 tokens IA · ${resp.extractedVarsCount} tokens extraídos).',
        FeedbackSeverity.success,
      );
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.block2Design,
        err.toString(),
        FeedbackSeverity.error,
      );
    } finally {
      _isImportingDesignMd = false;
      notifyListeners();
    }
  }

  Future<ParseDesignMdResponse?> parseDesignMd(
    String rawMarkdown,
    StyleTheme baseTheme,
  ) async {
    return _repository.parseDesignMd(
      rawMarkdown: rawMarkdown,
      baseTheme: baseTheme,
    );
  }

  Future<UpdateSiteContentResponse> updatePublishedSiteContent(
    UpdateSiteContentRequest request,
  ) async {
    final String targetSite =
        _lastPublishedSpec?.siteId ?? _siteId.trim().toLowerCase();
    final UpdateSiteContentResponse resp =
        await _repository.updateSiteContent(targetSite, request);
    _lastPublishedSpec = resp.siteSpec;
    _setFeedback(
      WizardFeedbackBlock.actions,
      'Contenido actualizado manualmente → v${resp.version} (0 tokens IA).',
      FeedbackSeverity.success,
    );
    notifyListeners();
    return resp;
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
    setWebConnectionAt(0, connectionId);
  }

  void setWebConnectionAt(int index, String? connectionId) {
    if (index < 0 || index >= _webConnectionSlots.length) return;
    if (connectionId != null && connectionId.isNotEmpty) {
      for (int i = 0; i < _webConnectionSlots.length; i++) {
        if (i != index && _webConnectionSlots[i] == connectionId) {
          _webConnectionSlots[i] = null;
        }
      }
    }
    _webConnectionSlots[index] = connectionId;
    _webConnectionId = webConnectionId;
    _ragEffort = selectedWebConnection?.reasoningEffort;
    _clampRagEffort();
    notifyListeners();
  }

  void addWebConnectionSlot() {
    if (_webConnectionSlots.length >= 3) return;
    final Set<String> used = _webConnectionSlots.whereType<String>().toSet();
    final InferenceConnectionItem? nextUnused = webConnections
        .cast<InferenceConnectionItem?>()
        .firstWhere(
          (InferenceConnectionItem? c) =>
              c != null && !used.contains(c.connectionId),
          orElse: () => null,
        );
    _webConnectionSlots.add(nextUnused?.connectionId);
    _webConnectionId = webConnectionId;
    notifyListeners();
  }

  void removeWebConnectionSlot(int index) {
    if (index <= 0 || index >= _webConnectionSlots.length) return;
    _webConnectionSlots.removeAt(index);
    _webConnectionId = webConnectionId;
    _ragEffort = selectedWebConnection?.reasoningEffort;
    _clampRagEffort();
    notifyListeners();
  }

  void setDecisionConnection(String? connectionId) {
    _decisionConnectionId = connectionId;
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
    int? maxOutputTokensPerCall,
    bool clearMaxOutputTokensPerCall = false,
    int? streamSliceMaxSeconds,
  }) {
    _hasCustomHarnessLimits = true;
    _harnessLimits = _harnessLimits.copyWith(
      maxSteps: maxSteps,
      maxTotalTokens: maxTotalTokens,
      maxDurationSeconds: maxDurationSeconds,
      maxRepairAttempts: maxRepairAttempts,
      maxOutputTokensPerCall: clearMaxOutputTokensPerCall
          ? null
          : (maxOutputTokensPerCall ?? _harnessLimits.maxOutputTokensPerCall),
      streamSliceMaxSeconds: streamSliceMaxSeconds,
    );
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
    int added = 0;
    for (final PickedLocalFile file in files) {
      final ContextSource? src = await _uploadOrInlineFile(
        file,
        feedbackBlock: WizardFeedbackBlock.block1Identity,
      );
      if (src != null) {
        _sources.add(src);
        added += 1;
      }
    }
    if (added > 0) {
      _setFeedback(
        WizardFeedbackBlock.block1Identity,
        '$added archivo(s) adjuntado(s) al proyecto.',
        FeedbackSeverity.success,
      );
    }
    notifyListeners();
  }

  Future<ContextSource?> _uploadOrInlineFile(
    PickedLocalFile file, {
    WizardFeedbackBlock feedbackBlock = WizardFeedbackBlock.block1Identity,
  }) async {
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
        _setFeedback(feedbackBlock, err.toString(), FeedbackSeverity.error);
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

  bool isCompilingRubricFor(String sectionId) =>
      _compilingRubricSections.contains(sectionId);

  Future<void> compileEvaluatorRubricForSection(String sectionId) async {
    final int idx = _specialSections.indexWhere(
      (SpecialSectionSpec s) => s.sectionId == sectionId,
    );
    if (idx < 0 || _compilingRubricSections.contains(sectionId)) {
      return;
    }
    final SpecialSectionSpec sec = _specialSections[idx];
    if (sec.kind != SpecialSectionKind.evaluator) {
      return;
    }
    final EvaluatorSectionConfig cfg =
        sec.evaluatorConfig ?? const EvaluatorSectionConfig();
    final String rubricText = cfg.rubricMarkdown.trim().isNotEmpty
        ? cfg.rubricMarkdown.trim()
        : cfg.decisionsPrompt.trim();
    if (rubricText.isEmpty && sec.referenceSources.isEmpty) {
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        'Escribe o pega una rúbrica (o adjunta un documento) antes de compilar criterios.',
        FeedbackSeverity.warning,
      );
      notifyListeners();
      return;
    }

    _compilingRubricSections.add(sectionId);
    notifyListeners();
    try {
      final CompileEvaluatorRubricResponse resp =
          await _repository.compileEvaluatorRubric(
        CompileEvaluatorRubricRequest(
          sectionTitle: sec.title,
          instructions: sec.instructions,
          rubricMarkdown: rubricText,
          decisionsPrompt: cfg.decisionsPrompt,
          supportsComparison: cfg.supportsComparison,
          enableUrlFetch: cfg.webContextConfig.enableUrlFetch,
          enableWebSearch: cfg.webContextConfig.enableWebSearch,
          referenceSources: sec.referenceSources,
          creationConnectionId: _creationConnectionId,
        ),
      );
      final EvaluatorSectionConfig nextCfg = cfg.copyWith(
        criteria: resp.criteria,
        evaluatorInputSchema: resp.evaluatorInputSchema,
      );
      _specialSections[idx] = sec.copyWith(evaluatorConfig: nextCfg);
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        'Rúbrica compilada: ${resp.criteria.length} criterio(s) editables listos en "${sec.title}".',
        FeedbackSeverity.success,
      );
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.block4SpecialSections,
        'No se pudo compilar la rúbrica: $err',
        FeedbackSeverity.error,
      );
    } finally {
      _compilingRubricSections.remove(sectionId);
      notifyListeners();
    }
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
      final ContextSource? src = await _uploadOrInlineFile(
        f,
        feedbackBlock: WizardFeedbackBlock.block4SpecialSections,
      );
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
      _setFeedback(
        WizardFeedbackBlock.block1Identity,
        'Selecciona primero una conexión de Creación.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    _isProbingPlanner = true;
    _clearFeedback(WizardFeedbackBlock.block1Identity);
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
      _setFeedback(
        WizardFeedbackBlock.block1Identity,
        resp.reachable
            ? 'Conexión "${conn.name}" verificada (${resp.latencyMs.toStringAsFixed(0)} ms).'
            : 'No se pudo alcanzar "${conn.name}": ${resp.message}',
        resp.reachable ? FeedbackSeverity.success : FeedbackSeverity.warning,
      );
      return resp;
    } catch (e) {
      _setFeedback(
        WizardFeedbackBlock.block1Identity,
        e.toString(),
        FeedbackSeverity.error,
      );
      return null;
    } finally {
      _isProbingPlanner = false;
      notifyListeners();
    }
  }

  Future<EndpointProbeResponse?> probeWebEndpoint({
    bool runSmokeTest = false,
  }) async {
    final List<InferenceConnectionItem> targets = selectedWebConnections;
    if (targets.isEmpty) {
      _setFeedback(
        WizardFeedbackBlock.block3Connections,
        'Selecciona primero al menos una conexión Web / RAG.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    _isProbingWeb = true;
    _clearFeedback(WizardFeedbackBlock.block3Connections);
    notifyListeners();
    try {
      EndpointProbeResponse? primaryResp;
      final List<String> summaries = <String>[];
      int okCount = 0;
      for (final InferenceConnectionItem conn in targets) {
        final EndpointProbeResponse resp = await _repository.probeEndpoint(
          EndpointProbeRequest(
            provider: conn.provider,
            connectionId: conn.connectionId,
            endpointUrl: conn.endpointUrl,
            modelName: conn.modelName,
            reasoningEffort: _ragEffort,
            testPrompt: runSmokeTest ? 'Responde OK en una palabra.' : null,
          ),
        );
        primaryResp ??= resp;
        if (resp.reachable) {
          okCount += 1;
          summaries.add('${conn.name}: OK (${resp.latencyMs.toStringAsFixed(0)} ms)');
        } else {
          summaries.add('${conn.name}: fallo (${resp.message})');
        }
      }
      final FeedbackSeverity severity = okCount == targets.length
          ? FeedbackSeverity.success
          : (okCount > 0 ? FeedbackSeverity.warning : FeedbackSeverity.error);
      _setFeedback(
        WizardFeedbackBlock.block3Connections,
        targets.length == 1
            ? (primaryResp!.reachable
                ? 'Conexión Web "${targets.first.name}" verificada (${primaryResp.latencyMs.toStringAsFixed(0)} ms).'
                : 'No se pudo alcanzar "${targets.first.name}": ${primaryResp.message}')
            : 'Pool Web ($okCount/${targets.length} OK): ${summaries.join(' · ')}',
        severity,
      );
      return primaryResp;
    } catch (e) {
      _setFeedback(
        WizardFeedbackBlock.block3Connections,
        e.toString(),
        FeedbackSeverity.error,
      );
      return null;
    } finally {
      _isProbingWeb = false;
      notifyListeners();
    }
  }

  Future<EndpointProbeResponse?> probeDecisionEndpoint({
    bool runSmokeTest = false,
  }) async {
    final InferenceConnectionItem? conn = selectedDecisionConnection;
    if (conn == null) {
      _setFeedback(
        WizardFeedbackBlock.block3Connections,
        'Selecciona primero una conexión de Decisión.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    _isProbingDecision = true;
    _clearFeedback(WizardFeedbackBlock.block3Connections);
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
      _setFeedback(
        WizardFeedbackBlock.block3Connections,
        resp.reachable
            ? 'Motor System 1 "${conn.name}" verificado (${resp.latencyMs.toStringAsFixed(0)} ms).'
            : 'No se pudo alcanzar "${conn.name}": ${resp.message}',
        resp.reachable ? FeedbackSeverity.success : FeedbackSeverity.warning,
      );
      return resp;
    } catch (e) {
      _setFeedback(
        WizardFeedbackBlock.block3Connections,
        e.toString(),
        FeedbackSeverity.error,
      );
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
    final List<InferenceConnectionItem> webPool = selectedWebConnections;
    final InferenceConnectionItem? web =
        webPool.isNotEmpty ? webPool.first : selectedWebConnection;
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
      iterationInstructions: _iterationInstructions.trim(),
      generalReferenceSources: List<ContextSource>.from(_sources),
      sources: List<ContextSource>.from(_sources),
      recommendedTheme: _preferredTheme,
      styleId: _styleId,
      showThemeSelector: _showThemeSelector,
      selectableStyleIds: List<String>.from(_selectableStyleIds),
      visualEffectsMode: _visualEffectsMode,
      enabledVisualEffects: List<String>.from(_enabledVisualEffects),
      designTokens: _designTokens.copyWith(
        theme: _preferredTheme,
        styleId: _styleId,
      ),
      customDesignMd: _customDesignMd.trim().isEmpty ? null : _customDesignMd,
      catalogItems: List<CatalogItem>.from(_catalogItems),
      deploymentTarget: _deploymentTarget,
      supportedLocales: List<LocaleCode>.from(_supportedLocales),
      defaultLocale: _defaultLocale,
      specialSections: List<SpecialSectionSpec>.from(_specialSections),
      creationConnectionId: creation?.connectionId,
      creationConnectionName: creation?.name,
      webConnectionId: web?.connectionId,
      webConnectionName: web?.name,
      webConnectionIds: webPool
          .map((InferenceConnectionItem c) => c.connectionId)
          .toList(growable: false),
      webConnectionNames:
          webPool.map((InferenceConnectionItem c) => c.name).toList(growable: false),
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
      _setFeedback(
        WizardFeedbackBlock.actions,
        'El Sitio ID (subdominio) debe tener solo minúsculas, dígitos y guiones.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    _isSavingDraft = true;
    _clearFeedback(WizardFeedbackBlock.actions);
    _requiresAiRegenerationPrompt = false;
    notifyListeners();
    try {
      final SiteBlueprint saved = await _repository.saveDraft(
        buildCurrentBlueprintDraft(),
      );
      _blueprintId = saved.blueprintId;
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Borrador "${saved.blueprintId}" guardado en Firestore (0 tokens IA).',
        FeedbackSeverity.success,
      );
      return saved;
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        err.toString(),
        FeedbackSeverity.error,
      );
      return null;
    } finally {
      _isSavingDraft = false;
      notifyListeners();
    }
  }

  Future<ApplyConfigNoAiResponse?> applyConfigNoAi() async {
    if (!isValidDnsSiteId) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Indica un Sitio ID válido.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    _isApplyingConfigNoAi = true;
    _clearFeedback(WizardFeedbackBlock.actions);
    _requiresAiRegenerationPrompt = false;
    notifyListeners();
    try {
      final ApplyConfigNoAiResponse resp = await _repository.applyConfigNoAi(
        ApplyConfigNoAiRequest(blueprint: buildCurrentBlueprintDraft()),
      );
      _lastPublishedSpec = resp.siteSpec;
      _siteIdLocked = true;
      _hasPublishedSite = true;
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Configuración aplicada sin IA → versión v${resp.version} (0 tokens).',
        FeedbackSeverity.success,
      );
      return resp;
    } catch (err) {
      if (err is AdminApiException &&
          err.errorCode == 'requires_ai_regeneration') {
        _requiresAiRegenerationPrompt = true;
        _setFeedback(
          WizardFeedbackBlock.actions,
          'Has cambiado instrucciones, idiomas o secciones que requieren "Generar y Publicar con IA".',
          FeedbackSeverity.warning,
        );
      } else {
        _setFeedback(
          WizardFeedbackBlock.actions,
          err.toString(),
          FeedbackSeverity.error,
        );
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
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Cancelación solicitada para ejecución $runId...',
        FeedbackSeverity.warning,
      );
      notifyListeners();
    } catch (err) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        err.toString(),
        FeedbackSeverity.error,
      );
      notifyListeners();
    }
  }

  Future<SiteSpec?> runHarness({
    String? resumeFromRunId,
    int? resumeFromStep,
    HarnessRunMode? iterationModeOverride,
    VoidCallback? onSitePublished,
    int handoffDepth = 0,
    bool isAutoHandoff = false,
  }) async {
    if (!isAutoHandoff) {
      _clearFeedback(WizardFeedbackBlock.actions);
      _requiresAiRegenerationPrompt = false;
    }

    if (isBlockedByConfig) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Configura primero tus conexiones: ${missingConfigPrerequisites.join(' · ')}.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }
    if (!isValidDnsSiteId || _siteTitle.trim().isEmpty) {
      _setFeedback(
        WizardFeedbackBlock.actions,
        'Completa Sitio ID (subdominio válido) y Título del Sitio.',
        FeedbackSeverity.error,
      );
      notifyListeners();
      return null;
    }

    await _runSub?.cancel();
    _isRunningHarness = true;
    _runStatus = HarnessRunStatus.running;
    _runErrorMessage = null;
    _currentStep = resumeFromStep ?? 1;
    _totalSteps = _harnessLimits.maxSteps.clamp(1, 7);
    if (!isAutoHandoff) {
      _resetLiveTelemetry();
      _startElapsedTimer();
      if (resumeFromRunId == null) {
        _traceEvents.clear();
        _inputTokens = 0;
        _outputTokens = 0;
      }
    }
    notifyListeners();

    final Completer<SiteSpec?> completer = Completer<SiteSpec?>();
    String? pendingHandoffRunId;
    int? pendingHandoffStep;
    final HarnessRunMode effectiveMode = iterationModeOverride ??
        (_hasPublishedSite ? HarnessRunMode.iterate : HarnessRunMode.auto);
    final HarnessExecuteRequest req = HarnessExecuteRequest(
      blueprint: buildCurrentBlueprintDraft(),
      iterationMode: effectiveMode,
      iterationInstructions: _iterationInstructions.trim(),
      ephemeralReferenceImages:
          List<MultimodalAttachment>.from(_ephemeralReferenceImages),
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

        if (event.kind == HarnessEventKind.heartbeat) {
          if (event.details['live_stream'] == true) {
            final String? phase = event.details['phase']?.toString();
            if (phase != null && phase.isNotEmpty) {
              _liveStreamPhase = phase;
            }
            final String? widgetId = event.details['widget_id']?.toString();
            if (widgetId != null && widgetId.isNotEmpty) {
              _liveStreamWidgetId = widgetId;
            }
            if (event.modelName != null && event.modelName!.isNotEmpty) {
              _liveStreamModel = event.modelName;
            }
            final Object? outTok = event.details['stream_output_tokens'];
            if (outTok is num) {
              _liveStreamOutputTokens = outTok.toInt();
            }
            final Object? thinkTok = event.details['stream_thinking_tokens'];
            if (thinkTok is num) {
              _liveStreamThinkingTokens = thinkTok.toInt();
            }
            final Object? tokSec = event.details['tokens_per_sec'];
            if (tokSec is num) {
              _liveStreamTokPerSec = tokSec.toDouble();
            }
          }
          notifyListeners();
          return;
        }

        _traceEvents.add(event);

        if (event.kind == HarnessEventKind.toolCall) {
          _liveStreamPhase = 'waiting';
          _liveStreamWidgetId = event.details['widget_id']?.toString();
          _liveStreamModel = event.modelName;
          _liveStreamOutputTokens = 0;
          _liveStreamThinkingTokens = 0;
          _liveStreamTokPerSec = 0.0;
        } else if (event.kind == HarnessEventKind.toolResult ||
            event.kind == HarnessEventKind.stepStarted ||
            event.kind == HarnessEventKind.checkpointSaved) {
          _liveStreamPhase = null;
          _liveStreamOutputTokens = 0;
          _liveStreamThinkingTokens = 0;
          _liveStreamTokPerSec = 0.0;
        } else if (event.kind == HarnessEventKind.handoff) {
          pendingHandoffRunId =
              event.details['resume_from_run_id']?.toString() ?? _activeRunId;
          final Object? rs = event.details['resume_from_step'];
          if (rs is num) {
            pendingHandoffStep = rs.toInt();
            _resumableFromStep = pendingHandoffStep;
          }
          _liveStreamPhase = null;
          _setFeedback(
            WizardFeedbackBlock.actions,
            event.message,
            FeedbackSeverity.info,
          );
        }

        if (event.kind == HarnessEventKind.error) {
          _liveStreamPhase = null;
          _stopElapsedTimer();
          _runStatus = HarnessRunStatus.failed;
          _runErrorMessage = event.message;
          _setFeedback(
            WizardFeedbackBlock.actions,
            event.message,
            FeedbackSeverity.error,
          );
          final Object? rs = event.details['resumable_from_step'];
          if (rs is int) {
            _resumableFromStep = rs;
          }
        } else if (event.kind == HarnessEventKind.warning &&
            event.details['status'] == 'cancelled') {
          _liveStreamPhase = null;
          _stopElapsedTimer();
          _runStatus = HarnessRunStatus.cancelled;
          _runErrorMessage = event.message;
          _setFeedback(
            WizardFeedbackBlock.actions,
            event.message,
            FeedbackSeverity.warning,
          );
        } else if (event.kind == HarnessEventKind.runCompleted) {
          _liveStreamPhase = null;
          _stopElapsedTimer();
          _runStatus = HarnessRunStatus.completed;
          _runErrorMessage = null;
          _siteIdLocked = true;
          _hasPublishedSite = true;
          _resumableFromStep = null;
          _setFeedback(
            WizardFeedbackBlock.actions,
            event.message,
            FeedbackSeverity.success,
          );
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
        _liveStreamPhase = null;
        _stopElapsedTimer();
        _runStatus = HarnessRunStatus.failed;
        _runErrorMessage = err.toString();
        _setFeedback(
          WizardFeedbackBlock.actions,
          err.toString(),
          FeedbackSeverity.error,
        );
        notifyListeners();
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
      onDone: () {
        if (pendingHandoffRunId != null &&
            _runStatus == HarnessRunStatus.running &&
            handoffDepth < 20) {
          unawaited(
            runHarness(
              resumeFromRunId: pendingHandoffRunId,
              resumeFromStep: pendingHandoffStep,
              iterationModeOverride: iterationModeOverride,
              onSitePublished: onSitePublished,
              handoffDepth: handoffDepth + 1,
              isAutoHandoff: true,
            ).then((SiteSpec? spec) {
              if (!completer.isCompleted) {
                completer.complete(spec);
              }
            }).catchError((Object err) {
              if (!completer.isCompleted) {
                completer.completeError(err);
              }
            }),
          );
          return;
        }
        _isRunningHarness = false;
        _liveStreamPhase = null;
        _stopElapsedTimer();
        if (_runStatus == HarnessRunStatus.running) {
          _runStatus = HarnessRunStatus.interrupted;
          final String msg = _traceEvents.isEmpty
              ? 'La conexión SSE se cerró sin recibir eventos del servidor. Verifica el estado del backend o vuelve a intentarlo.'
              : 'La conexión SSE se interrumpió antes de finalizar el paso $_currentStep/$_totalSteps. Puedes reanudar desde el último checkpoint.';
          _runErrorMessage = msg;
          _setFeedback(
            WizardFeedbackBlock.actions,
            msg,
            FeedbackSeverity.error,
          );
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
