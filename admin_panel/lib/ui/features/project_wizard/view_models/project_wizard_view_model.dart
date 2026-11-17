import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';

/// ViewModel for View 1: Project Creation Wizard, Context Sources & GCS Signed URL Uploads.
class ProjectWizardViewModel extends ChangeNotifier {
  ProjectWizardViewModel({
    required AdminRepository repository,
  }) : _repository = repository {
    applyTemplate(PlanAndBuildUseCase.prdTemplates.first);
  }

  final AdminRepository _repository;

  String _siteId = 'portfolio';
  String _subdomain = 'portfolio';
  String _siteTitle = 'Portfolio Cloud & AI Architect';
  String _goalPrompt = '';
  StyleTheme _preferredTheme = StyleTheme.bento;
  final List<LocaleCode> _supportedLocales = <LocaleCode>[
    LocaleCode.es,
    LocaleCode.en,
  ];
  GenerativeProvider? _plannerProvider;
  ModelTier _plannerModelTier = ModelTier.low;
  ReasoningEffort _plannerEffort = ReasoningEffort.high;
  String _plannerModelOverride = '';
  DecisionProvider _preferredDecisionProvider = DecisionProvider.geminiDecisions;

  final List<ContextSource> _sources = <ContextSource>[];
  final List<UploadedMediaRecord> _uploadedMedia = <UploadedMediaRecord>[];

  bool _isUploadingMedia = false;
  bool _isGeneratingPlan = false;
  String? _statusMessage;
  String? _errorMessage;
  PlanSiteResponse? _lastPlanResponse;

  String get siteId => _siteId;
  String get subdomain => _subdomain;
  String get siteTitle => _siteTitle;
  String get goalPrompt => _goalPrompt;
  StyleTheme get preferredTheme => _preferredTheme;
  List<LocaleCode> get supportedLocales => List<LocaleCode>.unmodifiable(_supportedLocales);
  GenerativeProvider? get plannerProvider => _plannerProvider;
  ModelTier get plannerModelTier => _plannerModelTier;
  ReasoningEffort get plannerEffort => _plannerEffort;
  String get plannerModelOverride => _plannerModelOverride;
  DecisionProvider get preferredDecisionProvider => _preferredDecisionProvider;
  List<ContextSource> get sources => List<ContextSource>.unmodifiable(_sources);
  List<UploadedMediaRecord> get uploadedMedia =>
      List<UploadedMediaRecord>.unmodifiable(_uploadedMedia);
  bool get isUploadingMedia => _isUploadingMedia;
  bool get isGeneratingPlan => _isGeneratingPlan;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  PlanSiteResponse? get lastPlanResponse => _lastPlanResponse;

  List<ReasoningEffort> get allowedEfforts => allowedEffortsForModel(
        modelName: _plannerModelOverride.trim().isEmpty ? null : _plannerModelOverride,
        modelTier: _plannerModelTier,
      );

  void applyTemplate(PrdSiteTemplate template) {
    final PlanSiteRequest req = template.request;
    _siteId = req.siteId;
    _subdomain = req.subdomain;
    _siteTitle = req.siteTitle;
    _goalPrompt = req.goalPrompt;
    _preferredTheme = req.preferredTheme;
    _supportedLocales
      ..clear()
      ..addAll(req.supportedLocales);
    _plannerProvider = req.plannerProvider;
    _plannerModelTier = req.plannerModelTier;
    _plannerEffort = req.plannerEffort;
    _plannerModelOverride = req.plannerModel ?? '';
    _preferredDecisionProvider = req.preferredDecisionProvider;
    _sources
      ..clear()
      ..addAll(req.sources);
    _uploadedMedia
      ..clear()
      ..addAll(_repository.mediaForSite(_siteId));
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
    notifyListeners();
  }

  void setPlannerModelTier(ModelTier tier) {
    _plannerModelTier = tier;
    final List<ReasoningEffort> allowed = allowedEfforts;
    if (!allowed.contains(_plannerEffort)) {
      _plannerEffort = ReasoningEffort.high;
    }
    notifyListeners();
  }

  void setPlannerEffort(ReasoningEffort effort) {
    _plannerEffort = effort;
    notifyListeners();
  }

  void setPlannerModelOverride(String modelName) {
    _plannerModelOverride = modelName;
    final List<ReasoningEffort> allowed = allowedEfforts;
    if (!allowed.contains(_plannerEffort)) {
      _plannerEffort = ReasoningEffort.high;
    }
    notifyListeners();
  }

  void setPreferredDecisionProvider(DecisionProvider provider) {
    _preferredDecisionProvider = provider;
    notifyListeners();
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
    final Map<String, String> metadata = <String, String>{};
    if (rawContent != null && rawContent.trim().isNotEmpty) {
      metadata['content'] = rawContent.trim();
    }
    _sources.add(
      ContextSource(
        sourceId: sourceId,
        sourceType: sourceType,
        uriOrRef: trimmedUri,
        title: (title != null && title.trim().isNotEmpty) ? title.trim() : null,
        metadata: metadata,
      ),
    );
    _statusMessage = 'Fuente ${sourceType.value} agregada.';
    notifyListeners();
  }

  void removeContextSource(String sourceId) {
    _sources.removeWhere((ContextSource s) => s.sourceId == sourceId);
    notifyListeners();
  }

  /// Uploads multimedia/PDF directly to GCS using FastAPI V4 Signed URLs.
  Future<UploadedMediaRecord?> uploadMediaFile({
    required String filename,
    required String contentType,
    Uint8List? bytes,
    String altTextEs = '',
    String altTextEn = '',
  }) async {
    _isUploadingMedia = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();

    try {
      final Uint8List payload = bytes ??
          Uint8List.fromList(
            utf8.encode(
              'SignedUrlMediaPayload::$filename::$contentType::${DateTime.now().toIso8601String()}',
            ),
          );
      final UploadedMediaRecord record = await _repository.uploadMediaViaSignedUrl(
        siteId: _siteId.isEmpty ? 'draft-site' : _siteId,
        filename: filename.trim(),
        contentType: contentType.trim(),
        bytes: payload,
        altTextEs: altTextEs,
        altTextEn: altTextEn,
      );
      _uploadedMedia.add(record);
      _sources.add(
        ContextSource(
          sourceId: record.asset.assetId,
          sourceType: contentType == 'application/pdf'
              ? SourceType.pdfDocument
              : SourceType.mediaAsset,
          uriOrRef: record.asset.cdnUrl,
          title: record.filename,
          metadata: <String, String>{
            'gcs_object_path': record.asset.gcsObjectPath,
            'mime_type': record.asset.mimeType,
          },
        ),
      );
      _statusMessage =
          'Subido vía Signed URL (${record.asset.mimeType}) → ${record.asset.cdnUrl}';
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
      final String? modelOverride =
          _plannerModelOverride.trim().isEmpty ? null : _plannerModelOverride.trim();
      final PlanSiteRequest request = PlanSiteRequest(
        siteId: _siteId,
        subdomain: _subdomain,
        siteTitle: _siteTitle.trim(),
        goalPrompt: _goalPrompt.trim(),
        preferredTheme: _preferredTheme,
        supportedLocales: List<LocaleCode>.from(_supportedLocales),
        sources: List<ContextSource>.from(_sources),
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
