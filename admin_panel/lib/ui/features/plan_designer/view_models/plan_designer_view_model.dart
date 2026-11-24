import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';

/// ViewModel for View 2 (`Revisar Planes`): Persisted plans CRUD, editable purpose
/// instructions, simplified Evaluator with reference files & Advanced accordion, and /build.
class PlanDesignerViewModel extends ChangeNotifier {
  PlanDesignerViewModel({
    required AdminRepository repository,
    PlanAndBuildUseCase useCase = const PlanAndBuildUseCase(),
  })  : _repository = repository,
        _useCase = useCase;

  final AdminRepository _repository;
  final PlanAndBuildUseCase _useCase;

  List<PlanSummary> _plans = <PlanSummary>[];
  SiteBlueprint? _blueprint;
  String _customDomain = '';
  bool _publishImmediately = true;
  bool _isLoadingPlans = false;
  bool _isSavingPlan = false;
  bool _isBuilding = false;
  String? _statusMessage;
  String? _errorMessage;
  BuildSiteResponse? _buildResult;
  HarnessRunRecord? _inspectedRun;
  bool _isLoadingRun = false;
  final Set<String> _probingProviders = <String>{};

  List<PlanSummary> get plans => List<PlanSummary>.unmodifiable(_plans);
  SiteBlueprint? get blueprint => _blueprint;
  String get customDomain => _customDomain;
  bool get publishImmediately => _publishImmediately;
  bool get isLoadingPlans => _isLoadingPlans;
  bool get isSavingPlan => _isSavingPlan;
  bool get isBuilding => _isBuilding;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  BuildSiteResponse? get buildResult => _buildResult;
  HarnessRunRecord? get inspectedRun => _inspectedRun;
  bool get isLoadingRun => _isLoadingRun;

  Future<SiteBlueprint?> fetchBlueprintForEditor(String blueprintId) async {
    try {
      return await _repository.getPlan(blueprintId);
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> inspectRunTrace(String runId) async {
    _isLoadingRun = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _inspectedRun = await _repository.getHarnessRun(runId);
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingRun = false;
      notifyListeners();
    }
  }

  void clearInspectedRun() {
    _inspectedRun = null;
    notifyListeners();
  }

  bool isProbingProvider(String provider) =>
      _probingProviders.contains(provider.trim().toLowerCase());

  EndpointProbeResponse? probeResultFor(String provider) =>
      _repository.lastProbeFor(provider);

  List<DiscoveredModelInfo> catalogForProvider(String provider) =>
      _repository.catalogForProvider(provider);

  List<ReasoningEffort> allowedEffortsForBinding(InferenceBinding binding) {
    return _repository.supportedEffortsFor(
      provider: binding.primaryProvider,
      modelName: binding.modelName,
      modelTier: binding.modelTier,
    );
  }

  List<String> get enabledGenerativeProviderIds =>
      PrimaryProviderConstants.generativeProviders;

  List<String> get enabledDecisionProviderIds =>
      PrimaryProviderConstants.decisionProviders;

  List<InferenceConnectionItem> get webConnections =>
      _repository.connectionsForRole(ConnectionRole.web);

  List<InferenceConnectionItem> get decisionConnections =>
      _repository.connectionsForRole(ConnectionRole.decision);

  void updateBindingConnection(
    InferenceBinding binding,
    String? connectionId,
  ) {
    final SiteBlueprint? current = _blueprint;
    final InferenceConnectionItem? conn =
        _repository.connectionById(connectionId);
    if (current == null || conn == null) {
      return;
    }
    final List<ReasoningEffort> allowed = _repository.supportedEffortsFor(
      provider: conn.provider,
      modelName: conn.modelName,
      modelTier: binding.modelTier,
    );
    final ReasoningEffort? nextEffort = allowed.contains(conn.reasoningEffort)
        ? conn.reasoningEffort
        : null;
    final InferenceBinding next = binding.copyWith(
      connectionId: conn.connectionId,
      connectionName: conn.name,
      primaryProvider: conn.provider,
      modelName: conn.modelName,
      reasoningEffort: nextEffort,
      useVertexAi: conn.provider == GenerativeProvider.vertexAi.value,
    );
    SiteBlueprint updatedBp = _useCase.updateInferenceBinding(current, next);
    if (binding.engineType == InferenceEngineType.generativeRag) {
      updatedBp = updatedBp.copyWith(
        webConnectionId: conn.connectionId,
        webConnectionName: conn.name,
      );
    } else if (binding.engineType == InferenceEngineType.decisionModel) {
      updatedBp = updatedBp.copyWith(
        decisionConnectionId: conn.connectionId,
        decisionConnectionName: conn.name,
      );
    }
    _blueprint = updatedBp;
    _errorMessage = null;
    notifyListeners();
  }

  void updateVisitorRateLimit(int value) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = current.copyWith(
      visitorRateLimitPerMin: value.clamp(1, 600),
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  void updateGuardrailConnection(String? connectionId) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final InferenceConnectionItem? conn =
        _repository.connectionById(connectionId);
    _blueprint = current.copyWith(
      guardrailConnectionId: conn?.connectionId,
      guardrailConnectionName: conn?.name,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  Future<void> loadPlans() async {
    _isLoadingPlans = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final ListPlansResponse resp = await _repository.listPlans();
      _plans = resp.plans;
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingPlans = false;
      notifyListeners();
    }
  }

  Future<void> openPlan(String blueprintId) async {
    _isLoadingPlans = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteBlueprint bp = await _repository.getPlan(blueprintId);
      _blueprint = bp;
      _buildResult = null;
      _statusMessage = 'Plan "${bp.siteTitle}" (${bp.blueprintId}) abierto para edición.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingPlans = false;
      notifyListeners();
    }
  }

  Future<void> openPlanForSite({
    String? blueprintId,
    required String siteId,
  }) async {
    _isLoadingPlans = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteBlueprint bp = await _repository.getPlanForSite(
        siteId,
        blueprintId: blueprintId,
      );
      _blueprint = bp;
      _buildResult = null;
      _statusMessage = 'Plan "${bp.blueprintId}" reabierto desde Mis Sitios Web.';
      final ListPlansResponse resp = await _repository.listPlans();
      _plans = resp.plans;
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingPlans = false;
      notifyListeners();
    }
  }

  Future<void> saveCurrentPlan() async {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _isSavingPlan = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SiteBlueprint saved =
          await _repository.updatePlan(current.blueprintId, current);
      _blueprint = saved;
      final ListPlansResponse resp = await _repository.listPlans();
      _plans = resp.plans;
      _statusMessage = 'Cambios del plan "${saved.blueprintId}" guardados en Firestore.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isSavingPlan = false;
      notifyListeners();
    }
  }

  Future<void> duplicatePlan(String blueprintId) async {
    _isLoadingPlans = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SiteBlueprint cloned = await _repository.duplicatePlan(blueprintId);
      _blueprint = cloned;
      _buildResult = null;
      final ListPlansResponse resp = await _repository.listPlans();
      _plans = resp.plans;
      _statusMessage =
          'Plan duplicado como "${cloned.siteTitle}" (${cloned.blueprintId}).';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingPlans = false;
      notifyListeners();
    }
  }

  Future<void> deletePlan(String blueprintId) async {
    _isLoadingPlans = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.deletePlan(blueprintId);
      if (_blueprint?.blueprintId == blueprintId) {
        _blueprint = null;
        _buildResult = null;
      }
      final ListPlansResponse resp = await _repository.listPlans();
      _plans = resp.plans;
      _statusMessage = 'Plan "$blueprintId" eliminado de Firestore.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingPlans = false;
      notifyListeners();
    }
  }

  Future<BuildSiteResponse?> publishPlanById(String blueprintId) async {
    if (_blueprint?.blueprintId != blueprintId) {
      await openPlan(blueprintId);
    }
    if (_blueprint == null) {
      return null;
    }
    return approveAndBuild();
  }

  void loadPlan(PlanSiteResponse response) {
    _blueprint = response.blueprint;
    _buildResult = null;
    _errorMessage = null;
    _statusMessage =
        'Plan "${response.blueprint.blueprintId}" listo (${response.plannerProviderUsed.value}, ${response.latencyMs.toStringAsFixed(1)} ms).';
    notifyListeners();
    loadPlans();
  }

  void loadBlueprint(SiteBlueprint blueprint) {
    _blueprint = blueprint;
    _buildResult = null;
    _errorMessage = null;
    notifyListeners();
  }

  void setCustomDomain(String domain) {
    _customDomain = domain.trim();
    notifyListeners();
  }

  void setPublishImmediately(bool value) {
    _publishImmediately = value;
    notifyListeners();
  }

  void updateTheme(StyleTheme theme) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = current.copyWith(
      recommendedTheme: theme,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  void updateDeploymentTarget(DeploymentTarget target) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = current.copyWith(
      deploymentTarget: target,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  void toggleSectionEnabled(String sectionId, bool enabled) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.toggleSectionEnabled(current, sectionId, enabled);
    notifyListeners();
  }

  void updateSectionPurpose(String sectionId, String purpose) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.updateSectionPurpose(current, sectionId, purpose);
    notifyListeners();
  }

  void addOrEnableSectionByType(PlannedSectionType sectionType) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.addOrEnableSectionByType(current, sectionType);
    _statusMessage = 'Sección ${sectionType.value} habilitada en el plan.';
    notifyListeners();
  }

  Future<void> attachReferenceFilesToSection(
    String sectionId,
    List<PickedLocalFile> files,
  ) async {
    final SiteBlueprint? current = _blueprint;
    if (current == null || files.isEmpty) {
      return;
    }
    SiteBlueprint updated = current;
    int added = 0;
    final List<String> skipped = <String>[];

    for (final PickedLocalFile file in files) {
      final String name = file.name.trim().isEmpty ? 'referencia.txt' : file.name.trim();
      final String lower = name.toLowerCase();
      final bool isPdf =
          lower.endsWith('.pdf') || file.mimeType.toLowerCase() == 'application/pdf';
      final bool isTextRef = lower.endsWith('.md') ||
          lower.endsWith('.markdown') ||
          lower.endsWith('.txt') ||
          lower.endsWith('.csv') ||
          lower.endsWith('.json');
      if (!isPdf && !isTextRef) {
        skipped.add(name);
        continue;
      }

      final String sourceId =
          'ref_${DateTime.now().millisecondsSinceEpoch}_${added}_${name.hashCode.abs()}';
      final String resolvedMime = file.mimeType.trim().isNotEmpty
          ? file.mimeType.trim()
          : PlanAndBuildUseCase.inferMediaMimeType(name);

      final Map<String, String> metadata = <String, String>{
        'filename': name,
        'mime_type': resolvedMime,
        'size_bytes': file.sizeBytes.toString(),
      };
      if (isPdf) {
        metadata['content_base64'] = base64Encode(file.bytes);
      } else {
        metadata['content'] = utf8.decode(file.bytes, allowMalformed: true);
      }

      final ContextSource src = ContextSource(
        sourceId: sourceId,
        sourceType: isPdf ? SourceType.pdfDocument : SourceType.rawText,
        uriOrRef: 'inline://$name',
        title: name,
        metadata: metadata,
      );
      updated = _useCase.addSectionReferenceSource(updated, sectionId, src);
      added += 1;
    }

    _blueprint = updated;
    if (skipped.isNotEmpty) {
      _errorMessage =
          'Formato no compatible para referencia (${skipped.join(", ")}). Usa PDF, MD, TXT, CSV o JSON.';
    } else if (added > 0) {
      _errorMessage = null;
      _statusMessage =
          '$added archivo(s) de referencia adjuntado(s) al Evaluador para sintetizar criterios en /build.';
    }
    notifyListeners();
  }

  void removeReferenceSourceFromSection(String sectionId, String sourceId) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint =
        _useCase.removeSectionReferenceSource(current, sectionId, sourceId);
    notifyListeners();
  }

  InferenceBinding? bindingForWidget(WidgetBlueprint widget) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return null;
    }
    for (final InferenceBinding b in current.inferenceBindings) {
      if (b.bindingId == widget.bindingId || b.widgetId == widget.widgetId) {
        return b;
      }
    }
    return null;
  }

  void updateBindingProvider(InferenceBinding binding, String newProvider) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final List<DiscoveredModelInfo> catalog = catalogForProvider(newProvider);
    final String nextModel = catalog.isNotEmpty
        ? catalog.first.modelId
        : _useCase.defaultModelForProvider(
            providerId: newProvider,
            tier: binding.modelTier,
          );
    final InferenceBinding next = binding.copyWith(
      primaryProvider: newProvider,
      modelName: nextModel,
      useVertexAi: newProvider == GenerativeProvider.vertexAi.value,
    );
    _blueprint = _useCase.updateInferenceBinding(current, next);
    _errorMessage = null;
    notifyListeners();
  }

  void updateBindingModel(InferenceBinding binding, String newModelName) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final String lower = newModelName.trim().toLowerCase();
    ModelTier nextTier = binding.modelTier;
    if (lower.contains('argon')) {
      nextTier = ModelTier.mid;
    } else if (lower.contains('carbon')) {
      nextTier = ModelTier.high;
    } else if (lower.contains('hydrogen')) {
      nextTier = ModelTier.low;
    }
    final InferenceBinding next = binding.copyWith(
      modelName: newModelName.trim(),
      modelTier: nextTier,
    );
    _blueprint = _useCase.updateInferenceBinding(current, next);
    _errorMessage = null;
    notifyListeners();
  }

  void updateBindingReasoningEffort(
    InferenceBinding binding,
    ReasoningEffort? effort,
  ) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    try {
      final InferenceBinding next = binding.copyWith(reasoningEffort: effort);
      _blueprint = _useCase.updateInferenceBinding(current, next);
      _errorMessage = null;
    } catch (err) {
      _errorMessage = err.toString();
    }
    notifyListeners();
  }

  Future<EndpointProbeResponse?> probeBindingEndpoint(
    String provider, {
    String? modelName,
    String? connectionId,
  }) async {
    final String key = provider.trim().toLowerCase();
    final InferenceConnectionItem? conn =
        _repository.connectionById(connectionId);
    _probingProviders.add(key);
    _errorMessage = null;
    notifyListeners();
    try {
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: key,
          connectionId: conn?.connectionId,
          endpointUrl: conn?.endpointUrl,
          modelName: modelName,
        ),
      );
      _statusMessage = resp.reachable
          ? 'Endpoint $key verificado: ${resp.models.length} modelo(s) disponible(s).'
          : 'Endpoint $key no accesible: ${resp.message}';
      return resp;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _probingProviders.remove(key);
      notifyListeners();
    }
  }

  void addDecisionQuestion({
    required InferenceBinding binding,
    required String questionId,
    required DecisionQuestionType type,
    required String instructions,
  }) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final String cleanId =
        questionId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (cleanId.isEmpty || instructions.trim().isEmpty) {
      _errorMessage =
          'El ID e instrucciones del criterio del Evaluador son obligatorios.';
      notifyListeners();
      return;
    }
    final DecisionQuestionSpec spec = DecisionQuestionSpec(
      questionId: cleanId,
      type: type,
      instructions: instructions.trim(),
      choiceCriteria: type == DecisionQuestionType.choice
          ? const <String, String>{
              'weak': 'Below baseline criteria',
              'medium': 'Balanced specifications',
              'strong': 'Exceeds criteria',
            }
          : null,
      scoreCriteria: type == DecisionQuestionType.score
          ? const <String>[
              'Weak / baseline',
              'Medium / balanced',
              'Strong / optimal',
            ]
          : null,
    );
    final List<DecisionQuestionSpec> updatedQuestions =
        List<DecisionQuestionSpec>.from(binding.decisionQuestions)..add(spec);
    _blueprint = _useCase.updateInferenceBinding(
      current,
      binding.copyWith(decisionQuestions: updatedQuestions),
    );
    _errorMessage = null;
    notifyListeners();
  }

  void removeDecisionQuestion(InferenceBinding binding, String questionId) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.removeDecisionQuestion(current, binding, questionId);
    notifyListeners();
  }

  void addCollection({
    required String collectionName,
    required String purpose,
  }) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final String clean = collectionName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    if (clean.isEmpty || !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(clean)) {
      _errorMessage = 'El nombre de colección debe cumplir ^[a-z][a-z0-9_]*\$.';
      notifyListeners();
      return;
    }
    _blueprint = _useCase.addCollection(
      current,
      FirestoreCollectionSchema(
        collectionName: clean,
        firestorePathTemplate: 'sites/${current.siteId}/collections/$clean',
        purpose: purpose.trim().isEmpty
            ? 'Zero-token structured Firestore collection'
            : purpose.trim(),
        fields: const <CollectionFieldSpec>[
          CollectionFieldSpec(
            name: 'title',
            fieldType: CollectionFieldType.string,
            filterable: true,
            sortable: true,
            description: 'Headline',
          ),
          CollectionFieldSpec(
            name: 'tags',
            fieldType: CollectionFieldType.stringArray,
            filterable: true,
            description: 'Filter tags',
          ),
        ],
      ),
    );
    _errorMessage = null;
    _statusMessage = 'Colección Firestore "$clean" añadida al blueprint.';
    notifyListeners();
  }

  void removeCollection(String collectionName) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.removeCollection(current, collectionName);
    notifyListeners();
  }

  Future<BuildSiteResponse?> approveAndBuild() async {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      _errorMessage = 'Selecciona o genera primero un plan.';
      notifyListeners();
      return null;
    }
    final bool hasEnabledSection =
        current.sections.any((SectionBlueprint s) => s.enabled);
    if (!hasEnabledSection) {
      _errorMessage =
          'Debes mantener al menos una sección habilitada para publicar el sitio.';
      notifyListeners();
      return null;
    }

    _isBuilding = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();

    try {
      final BuildSiteRequest req = BuildSiteRequest(
        blueprint: current,
        customDomain: _customDomain.isEmpty ? null : _customDomain,
        publishImmediately: _publishImmediately,
      );
      final BuildSiteResponse resp = await _repository.buildSite(req);
      _buildResult = resp;
      try {
        final ListPlansResponse plansResp = await _repository.listPlans();
        _plans = plansResp.plans;
      } catch (_) {
        // Non-fatal if plans list refresh fails immediately after build.
      }
      _statusMessage =
          'SiteSpec "${resp.siteSpec.specId}" publicado (${resp.collectionsProvisioned.length} colecciones, ${resp.ragIndexesConfigured.length} índices RAG). Telegram notificado: ${resp.telegramNotified}.';
      return resp;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isBuilding = false;
      notifyListeners();
    }
  }
}
