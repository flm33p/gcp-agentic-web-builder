import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';

/// ViewModel for View 2 (`Revisar Plan`): Interactive `/plan` Review, Theme Preview, Section Manager & Build Publisher.
class PlanDesignerViewModel extends ChangeNotifier {
  PlanDesignerViewModel({
    required AdminRepository repository,
    PlanAndBuildUseCase useCase = const PlanAndBuildUseCase(),
  })  : _repository = repository,
        _useCase = useCase;

  final AdminRepository _repository;
  final PlanAndBuildUseCase _useCase;

  SiteBlueprint? _blueprint;
  String _customDomain = '';
  bool _publishImmediately = true;
  bool _isBuilding = false;
  String? _statusMessage;
  String? _errorMessage;
  BuildSiteResponse? _buildResult;
  final Set<String> _probingProviders = <String>{};

  SiteBlueprint? get blueprint => _blueprint;
  String get customDomain => _customDomain;
  bool get publishImmediately => _publishImmediately;
  bool get isBuilding => _isBuilding;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  BuildSiteResponse? get buildResult => _buildResult;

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

  List<String> get enabledGenerativeProviderIds => _repository
      .cachedSettings.enabledGenerativeProviders
      .map((GenerativeProvider p) => p.value)
      .toList();

  List<String> get enabledDecisionProviderIds => _repository
      .cachedSettings.enabledDecisionProviders
      .map((DecisionProvider p) => p.value)
      .toList();

  void loadPlan(PlanSiteResponse response) {
    _blueprint = response.blueprint;
    _buildResult = null;
    _errorMessage = null;
    _statusMessage =
        'Plan "${response.blueprint.blueprintId}" listo (${response.plannerProviderUsed.value}, ${response.latencyMs.toStringAsFixed(1)} ms). Revisa temas, secciones recomendadas por la IA y motores antes de aprobar al final.';
    notifyListeners();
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

  void addOrEnableSectionByType(PlannedSectionType sectionType) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.addOrEnableSectionByType(current, sectionType);
    _statusMessage = 'Sección ${sectionType.value} habilitada en el plan.';
    notifyListeners();
  }

  void updateSectionStorageStrategy(String sectionId, StorageStrategy strategy) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.updateSectionStorageStrategy(current, sectionId, strategy);
    notifyListeners();
  }

  void updateSectionSandboxHtml(String sectionId, bool allowed) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.updateSectionSandboxHtml(current, sectionId, allowed);
    notifyListeners();
  }

  void updateWidgetEngine(String widgetId, InferenceEngineType engineType) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.updateWidgetEngine(current, widgetId, engineType);
    _statusMessage = 'Motor de "$widgetId" actualizado a ${engineType.value}.';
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

  void updateBindingModelTier(InferenceBinding binding, ModelTier tier) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final String nextModel = _useCase.defaultModelForProvider(
      providerId: binding.primaryProvider,
      tier: tier,
    );
    final InferenceBinding next = binding.copyWith(
      modelTier: tier,
      modelName: nextModel,
    );
    _blueprint = _useCase.updateInferenceBinding(current, next);
    _errorMessage = null;
    notifyListeners();
  }

  void updateBindingReasoningEffort(
    InferenceBinding binding,
    ReasoningEffort effort,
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
  }) async {
    final String key = provider.trim().toLowerCase();
    _probingProviders.add(key);
    _errorMessage = null;
    notifyListeners();
    try {
      final AdminSettingsPayload settings = _repository.cachedSettings;
      final String? urlOverride = switch (key) {
        'ollama_local' => settings.ollamaBaseUrl,
        'byok_openai_compatible' => settings.byokOpenaiBaseUrl,
        'jev_api' => settings.jevApiUrl,
        _ => null,
      };
      final EndpointProbeResponse resp = await _repository.probeEndpoint(
        EndpointProbeRequest(
          provider: key,
          endpointUrl: urlOverride,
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

  void toggleBindingVisitorByok(InferenceBinding binding, bool allowed) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.updateInferenceBinding(
      current,
      binding.copyWith(allowVisitorByok: allowed),
    );
    notifyListeners();
  }

  void toggleBindingVertexAi(InferenceBinding binding, bool useVertex) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final String provider = useVertex
        ? GenerativeProvider.vertexAi.value
        : GenerativeProvider.geminiAiStudio.value;
    _blueprint = _useCase.updateInferenceBinding(
      current,
      binding.copyWith(
        useVertexAi: useVertex,
        primaryProvider: provider,
      ),
    );
    notifyListeners();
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
    final String cleanId = questionId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (cleanId.isEmpty || instructions.trim().isEmpty) {
      _errorMessage = 'El ID e instrucciones de la pregunta System 1 son obligatorios.';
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

  void addCollection({
    required String collectionName,
    required String purpose,
  }) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    final String clean = collectionName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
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
      _errorMessage = 'Genera primero un /plan desde Crear Proyecto.';
      notifyListeners();
      return null;
    }
    final bool hasEnabledSection = current.sections.any((SectionBlueprint s) => s.enabled);
    if (!hasEnabledSection) {
      _errorMessage = 'Debes mantener al menos una sección habilitada para publicar el sitio.';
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
