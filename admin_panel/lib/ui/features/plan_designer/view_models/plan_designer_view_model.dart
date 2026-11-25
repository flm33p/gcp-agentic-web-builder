import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';

/// ViewModel for View 2 (`Revisar Planes`): Persisted plans CRUD, Custom Styles + `show_theme_selector`,
/// Unified Global Sources, Individual Catalog Editor + Batch Column AI, LaTeX/CV RAG toggle,
/// simplified Evaluator without local section attachments, and /build.
class PlanDesignerViewModel extends ChangeNotifier {
  PlanDesignerViewModel({
    required AdminRepository repository,
    PlanAndBuildUseCase useCase = const PlanAndBuildUseCase(),
  })  : _repository = repository,
        _useCase = useCase {
    _repository.stylesVersion.addListener(_onRepositoryStylesChanged);
  }

  final AdminRepository _repository;
  final PlanAndBuildUseCase _useCase;

  List<PlanSummary> _plans = <PlanSummary>[];
  SiteBlueprint? _blueprint;
  String _customDomain = '';
  bool _publishImmediately = true;
  bool _isLoadingPlans = false;
  bool _isSavingPlan = false;
  bool _isBuilding = false;
  bool _isUploadingGlobalMedia = false;
  bool _isGeneratingCatalogBatch = false;
  String? _statusMessage;
  String? _errorMessage;
  BuildSiteResponse? _buildResult;
  final Set<String> _probingProviders = <String>{};

  @override
  void dispose() {
    _repository.stylesVersion.removeListener(_onRepositoryStylesChanged);
    super.dispose();
  }

  void _onRepositoryStylesChanged() {
    notifyListeners();
  }

  List<PlanSummary> get plans => List<PlanSummary>.unmodifiable(_plans);
  SiteBlueprint? get blueprint => _blueprint;
  String get customDomain => _customDomain;
  bool get publishImmediately => _publishImmediately;
  bool get isLoadingPlans => _isLoadingPlans;
  bool get isSavingPlan => _isSavingPlan;
  bool get isBuilding => _isBuilding;
  bool get isUploadingGlobalMedia => _isUploadingGlobalMedia;
  bool get isGeneratingCatalogBatch => _isGeneratingCatalogBatch;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  BuildSiteResponse? get buildResult => _buildResult;

  List<CustomStyleTheme> get availableStyles => _repository.cachedStyles;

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

  List<InferenceConnectionItem> get creationConnections =>
      _repository.connectionsForRole(ConnectionRole.creation);

  List<InferenceConnectionItem> get webConnections =>
      _repository.connectionsForRole(ConnectionRole.web);

  List<InferenceConnectionItem> get decisionConnections =>
      _repository.connectionsForRole(ConnectionRole.decision);

  List<MediaAssetRef> get availableMediaAssets {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return const <MediaAssetRef>[];
    }
    final Map<String, MediaAssetRef> byId = <String, MediaAssetRef>{};
    for (final UploadedMediaRecord rec in _repository.mediaForSite(current.siteId)) {
      byId[rec.asset.assetId] = rec.asset;
    }
    for (final ContextSource src in current.sources) {
      if (src.sourceType == SourceType.mediaAsset && !byId.containsKey(src.sourceId)) {
        byId[src.sourceId] = MediaAssetRef(
          assetId: src.sourceId,
          gcsObjectPath: src.metadata['gcs_object_path'] ??
              'sites/${current.siteId}/media/${src.sourceId}',
          cdnUrl: src.uriOrRef,
          mimeType: src.metadata['mime_type'] ?? 'image/webp',
          sizeBytes: int.tryParse(src.metadata['size_bytes'] ?? '1024') ?? 1024,
          altTextEs: src.title ?? src.sourceId,
          altTextEn: src.title ?? src.sourceId,
        );
      }
    }
    return byId.values.toList();
  }

  String get defaultCatalogCollectionName {
    final SiteBlueprint? current = _blueprint;
    if (current == null || current.collections.isEmpty) {
      return 'projects';
    }
    return current.collections.first.collectionName;
  }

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
      try {
        await _repository.listStyles();
      } catch (_) {
        // Keep cached built-in styles if backend is unavailable.
      }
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
      _statusMessage =
          'Plan "${bp.siteTitle}" (${bp.blueprintId}) abierto para edición.';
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
      _statusMessage =
          'Cambios del plan "${saved.blueprintId}" guardados en Firestore.';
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
      styleId: theme.value,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  void selectCustomStyle(CustomStyleTheme style) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = current.copyWith(
      recommendedTheme: style.basePreset,
      styleId: style.styleId,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  void setShowThemeSelector(bool value) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = current.copyWith(
      showThemeSelector: value,
      updatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  Future<CustomStyleTheme?> createCustomStyle(CreateStyleRequest request) async {
    _errorMessage = null;
    try {
      final CustomStyleTheme created = await _repository.createStyle(request);
      selectCustomStyle(created);
      _statusMessage =
          'Estilo personalizado "${created.name}" creado y asignado al plan.';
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
      final SiteBlueprint? current = _blueprint;
      if (current != null && current.styleId == styleId) {
        _blueprint = current.copyWith(
          styleId: current.recommendedTheme.value,
          updatedAt: DateTime.now().toUtc(),
        );
      }
      _statusMessage = 'Estilo personalizado "$styleId" eliminado.';
      notifyListeners();
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
    }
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

  void updateRagLatexMode({
    required String sectionId,
    required String widgetId,
    required bool enabled,
  }) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.updateRagLatexMode(
      current,
      sectionId: sectionId,
      widgetId: widgetId,
      enabled: enabled,
    );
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

  // ---------------------------------------------------------------------------
  // Unified Global Sources inside Revisar Planes
  // ---------------------------------------------------------------------------

  Future<void> ingestGlobalFiles(List<PickedLocalFile> files) async {
    final SiteBlueprint? current = _blueprint;
    if (current == null || files.isEmpty) {
      return;
    }
    _isUploadingGlobalMedia = true;
    _errorMessage = null;
    notifyListeners();
    try {
      SiteBlueprint updated = current;
      int added = 0;
      for (final PickedLocalFile file in files) {
        final String name = file.name.trim().isEmpty ? 'fuente.txt' : file.name.trim();
        final String lower = name.toLowerCase();
        final String mime = file.mimeType.trim().toLowerCase();
        final bool isPdf = lower.endsWith('.pdf') || mime == 'application/pdf';
        final bool isMedia = mime.startsWith('image/') ||
            mime.startsWith('video/') ||
            lower.endsWith('.png') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.webp') ||
            lower.endsWith('.mp4') ||
            lower.endsWith('.webm') ||
            lower.endsWith('.mov');

        if (isPdf || isMedia) {
          final String resolvedMime = mime.isNotEmpty
              ? mime
              : PlanAndBuildUseCase.inferMediaMimeType(name);
          final UploadedMediaRecord rec =
              await _repository.uploadMediaViaSignedUrl(
            siteId: current.siteId,
            filename: name,
            contentType: resolvedMime,
            bytes: file.bytes,
          );
          final ContextSource src = ContextSource(
            sourceId: rec.asset.assetId,
            sourceType: isPdf ? SourceType.pdfDocument : SourceType.mediaAsset,
            uriOrRef: rec.asset.cdnUrl,
            title: rec.filename,
            metadata: <String, String>{
              'gcs_object_path': rec.asset.gcsObjectPath,
              'mime_type': rec.asset.mimeType,
              'size_bytes': rec.asset.sizeBytes.toString(),
              if (isPdf) 'pdf_base64': base64Encode(file.bytes),
            },
          );
          updated = _useCase.addGlobalSource(updated, src);
        } else {
          final String decoded =
              utf8.decode(file.bytes, allowMalformed: true).trim();
          final String resolvedMime = mime.isNotEmpty
              ? mime
              : PlanAndBuildUseCase.inferMediaMimeType(name);
          final ContextSource src = ContextSource(
            sourceId:
                'src_${DateTime.now().millisecondsSinceEpoch}_${added}_${name.hashCode.abs()}',
            sourceType: SourceType.rawText,
            uriOrRef: 'inline://$name',
            title: name,
            metadata: <String, String>{
              'filename': name,
              'mime_type': resolvedMime,
              'size_bytes': file.sizeBytes.toString(),
              'content': decoded.isEmpty ? name : decoded,
            },
          );
          updated = _useCase.addGlobalSource(updated, src);
        }
        added += 1;
      }
      _blueprint = updated;
      _statusMessage =
          '$added fuente(s) añadida(s) al Panel de Fuentes Globales del plan.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isUploadingGlobalMedia = false;
      notifyListeners();
    }
  }

  void addGlobalAutoDetectedSource(String rawInput) {
    final SiteBlueprint? current = _blueprint;
    final String trimmed = rawInput.trim();
    if (current == null || trimmed.isEmpty) {
      return;
    }
    final SourceType detected =
        PlanAndBuildUseCase.autoDetectContextSourceType(trimmed);
    final ContextSource src = ContextSource(
      sourceId: 'src_${DateTime.now().millisecondsSinceEpoch}',
      sourceType: detected,
      uriOrRef: trimmed,
      title: trimmed.length > 48 ? '${trimmed.substring(0, 48)}...' : trimmed,
      metadata: <String, String>{
        if (detected == SourceType.rawText) 'content': trimmed,
      },
    );
    _blueprint = _useCase.addGlobalSource(current, src);
    _statusMessage = 'Fuente global (${detected.value}) añadida al plan.';
    notifyListeners();
  }

  void removeGlobalSource(String sourceId) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.removeGlobalSource(current, sourceId);
    notifyListeners();
  }

  void toggleGlobalSourceSync(String sourceId, bool syncEnabled) {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return;
    }
    _blueprint = _useCase.toggleGlobalSourceSync(current, sourceId, syncEnabled);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Individual Catalog Editor + Batch AI inside Revisar Planes
  // ---------------------------------------------------------------------------

  Future<MediaAssetRef?> uploadCatalogMediaForPlan(PickedLocalFile file) async {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return null;
    }
    try {
      final String resolvedMime = file.mimeType.trim().isNotEmpty
          ? file.mimeType.trim()
          : PlanAndBuildUseCase.inferMediaMimeType(file.name);
      final UploadedMediaRecord rec = await _repository.uploadMediaViaSignedUrl(
        siteId: current.siteId,
        filename: file.name,
        contentType: resolvedMime,
        bytes: file.bytes,
      );
      final ContextSource mediaSource = ContextSource(
        sourceId: rec.asset.assetId,
        sourceType: SourceType.mediaAsset,
        uriOrRef: rec.asset.cdnUrl,
        title: rec.filename,
        metadata: <String, String>{
          'gcs_object_path': rec.asset.gcsObjectPath,
          'mime_type': rec.asset.mimeType,
          'size_bytes': rec.asset.sizeBytes.toString(),
        },
      );
      _blueprint = _useCase.addGlobalSource(current, mediaSource);
      _statusMessage = 'Media "${rec.filename}" subida vía Signed URL y vinculada al plan.';
      notifyListeners();
      return rec.asset;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> savePlanCatalogItem(
    UpsertCatalogItemRequest request, {
    String? existingItemId,
  }) async {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return false;
    }
    if (!AdminRepository.hasCatalogItemContent(
      title: request.title,
      summary: request.summary,
      description: request.description,
      url: request.url,
      tags: request.tags,
      mediaAssetIds: request.mediaAssetIds,
      attributes: request.attributes,
    )) {
      _errorMessage =
          'La ficha requiere al menos 1 campo relleno (foto/vídeo, título, resumen, descripción, tag, URL o atributo).';
      notifyListeners();
      return false;
    }
    final String id =
        existingItemId ?? 'item-${DateTime.now().microsecondsSinceEpoch}';
    final CatalogItem item = CatalogItem(
      itemId: id,
      collectionName: request.collectionName,
      title: request.title,
      summary: request.summary,
      description: request.description,
      url: request.url,
      tags: List<String>.from(request.tags),
      mediaAssetIds: List<String>.from(request.mediaAssetIds),
      attributes: Map<String, dynamic>.from(request.attributes),
      manuallyEdited: request.manuallyEdited,
      updatedAt: DateTime.now().toUtc(),
    );
    _blueprint = _useCase.upsertCatalogItem(current, item);
    _errorMessage = null;
    _statusMessage = existingItemId == null
        ? 'Ficha añadida al catálogo del plan.'
        : 'Ficha "$id" actualizada en el plan.';
    notifyListeners();
    return true;
  }

  Future<bool> deletePlanCatalogItem(String itemId) async {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return false;
    }
    _blueprint = _useCase.deleteCatalogItem(current, itemId);
    _statusMessage = 'Ficha "$itemId" eliminada del plan.';
    notifyListeners();
    return true;
  }

  Future<CatalogBatchGenerateResponse?> batchGeneratePlanCatalog(
    CatalogBatchGenerateRequest request,
  ) async {
    final SiteBlueprint? current = _blueprint;
    if (current == null) {
      return null;
    }
    _isGeneratingCatalogBatch = true;
    _errorMessage = null;
    notifyListeners();
    try {
      // Persist latest catalog items in the blueprint before invoking backend batch AI.
      final SiteBlueprint saved =
          await _repository.updatePlan(current.blueprintId, current);
      _blueprint = saved;
      final CatalogBatchGenerateResponse resp =
          await _repository.batchGeneratePlanCatalog(saved.blueprintId, request);
      SiteBlueprint nextBp = saved;
      for (final CatalogItem updated in resp.updatedItems) {
        nextBp = _useCase.upsertCatalogItem(nextBp, updated);
      }
      _blueprint = nextBp;
      _statusMessage =
          'Generación IA en lote completada: ${resp.fieldsFilled} campos rellenos en ${resp.itemsProcessed} fichas.';
      return resp;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isGeneratingCatalogBatch = false;
      notifyListeners();
    }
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
