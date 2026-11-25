import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_browser_actions.dart';

/// Filter pills for the `Mis Sitios Web` operational table.
enum SiteFilterTab { all, active, maintenance }

/// ViewModel for View 3 (`Mis Sitios Web`): Live URLs, Active/Maintenance switch,
/// single atomic Root Portfolio tick, live Catalog Editor + Batch AI, Global Sources,
/// ETag/SHA-256 Cascading Sync, Admin-only .zip export, Reopen Plan, and Delete Site.
class SitesViewModel extends ChangeNotifier {
  SitesViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  List<SiteSummary> _sites = <SiteSummary>[];
  SiteFilterTab _filterTab = SiteFilterTab.all;
  SiteSpec? _inspectedSpec;
  bool _isLoading = false;
  final Set<String> _busySiteIds = <String>{};
  String? _statusMessage;
  String? _errorMessage;

  // Live Catalog Editor state
  String? _activeCatalogSiteId;
  String _catalogCollectionName = 'projects';
  List<CatalogItem> _catalogItems = <CatalogItem>[];
  List<MediaAssetRef> _catalogAvailableMedia = <MediaAssetRef>[];
  bool _isLoadingCatalog = false;
  bool _isGeneratingCatalogBatch = false;

  // Live Global Sources state
  String? _activeSourcesSiteId;
  List<ContextSource> _siteSources = <ContextSource>[];
  bool _isLoadingSources = false;
  bool _isSavingSources = false;
  bool _isUploadingSourceMedia = false;

  List<SiteSummary> get sites => List<SiteSummary>.unmodifiable(_sites);
  SiteFilterTab get filterTab => _filterTab;
  SiteSpec? get inspectedSpec => _inspectedSpec;
  bool get isLoading => _isLoading;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  String? get activeCatalogSiteId => _activeCatalogSiteId;
  String get catalogCollectionName => _catalogCollectionName;
  List<CatalogItem> get catalogItems => List<CatalogItem>.unmodifiable(_catalogItems);
  List<MediaAssetRef> get catalogAvailableMedia =>
      List<MediaAssetRef>.unmodifiable(_catalogAvailableMedia);
  bool get isLoadingCatalog => _isLoadingCatalog;
  bool get isGeneratingCatalogBatch => _isGeneratingCatalogBatch;

  String? get activeSourcesSiteId => _activeSourcesSiteId;
  List<ContextSource> get siteSources => List<ContextSource>.unmodifiable(_siteSources);
  bool get isLoadingSources => _isLoadingSources;
  bool get isSavingSources => _isSavingSources;
  bool get isUploadingSourceMedia => _isUploadingSourceMedia;

  bool isSiteBusy(String siteId) => _busySiteIds.contains(siteId);

  String get publicBaseDomain =>
      _repository.cachedReadiness.publicBaseDomain ?? 'flm33p.com';

  int get activeCount =>
      _sites.where((SiteSummary s) => !s.maintenanceMode).length;

  int get maintenanceCount =>
      _sites.where((SiteSummary s) => s.maintenanceMode).length;

  SiteSummary? get currentRootSite {
    for (final SiteSummary site in _sites) {
      if (site.isRootPortfolio) {
        return site;
      }
    }
    return null;
  }

  List<SiteSummary> get filteredSites {
    return switch (_filterTab) {
      SiteFilterTab.all => List<SiteSummary>.unmodifiable(_sites),
      SiteFilterTab.active => _sites
          .where((SiteSummary s) => !s.maintenanceMode)
          .toList(growable: false),
      SiteFilterTab.maintenance => _sites
          .where((SiteSummary s) => s.maintenanceMode)
          .toList(growable: false),
    };
  }

  String get formattedInspectedSpec {
    final SiteSpec? spec = _inspectedSpec;
    if (spec == null) {
      return '';
    }
    return const JsonEncoder.withIndent('  ').convert(spec.toJson());
  }

  List<String> urlsFor(SiteSummary site) {
    if (site.liveUrls.isNotEmpty) {
      return site.liveUrls;
    }
    if (site.isRootPortfolio) {
      return <String>['https://$publicBaseDomain', 'https://www.$publicBaseDomain'];
    }
    if (site.deploymentTarget == DeploymentTarget.hybridLoadBalanced) {
      return <String>['https://${site.subdomain}.$publicBaseDomain'];
    }
    final String? baseEngine = _repository.cachedReadiness.webEnginePublicUrl;
    if (baseEngine != null && baseEngine.isNotEmpty) {
      return <String>['$baseEngine/sites/${site.siteId}'];
    }
    return <String>['/sites/${site.siteId}'];
  }

  void setFilter(SiteFilterTab tab) {
    _filterTab = tab;
    notifyListeners();
  }

  Future<void> loadSites() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final ListSitesResponse resp = await _repository.listSites();
      _sites = resp.sites;
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> toggleMaintenance(SiteSummary site, bool enableMaintenance) async {
    _busySiteIds.add(site.siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SiteStateUpdateResponse resp = await _repository.updateSiteState(
        site.siteId,
        UpdateSiteStateRequest(maintenanceMode: enableMaintenance),
      );
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage = resp.summary.maintenanceMode
          ? 'Sitio "${site.siteTitle}" puesto en modo Mantenimiento (HTTP 503).'
          : 'Sitio "${site.siteTitle}" reactivado en producción.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _busySiteIds.remove(site.siteId);
      notifyListeners();
    }
  }

  Future<void> toggleRootPortfolio(SiteSummary site, bool makeRoot) async {
    _busySiteIds.add(site.siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SiteStateUpdateResponse resp = await _repository.updateSiteState(
        site.siteId,
        UpdateSiteStateRequest(isRootPortfolio: makeRoot),
      );
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      if (makeRoot) {
        final String transferNote = resp.previousRootSiteId != null
            ? ' (transferido desde "${resp.previousRootSiteId}")'
            : '';
        _statusMessage =
            '⭐ "${site.siteTitle}" asignado como Portfolio raíz en https://$publicBaseDomain con topología híbrida$transferNote.';
      } else {
        _statusMessage =
            'Portfolio raíz liberado. https://$publicBaseDomain mostrará mantenimiento (503) hasta asignar un nuevo sitio.';
      }
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _busySiteIds.remove(site.siteId);
      notifyListeners();
    }
  }

  Future<void> syncSite(String siteId, {bool force = false}) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SyncSiteResponse syncResp =
          await _repository.syncSite(siteId, force: force);
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage =
          'Sync en cascada "$siteId": ${syncResp.checkedSources} fuentes comprobadas, ${syncResp.updatedSources} actualizadas, ${syncResp.skippedUnchanged} sin cambios (ETag/SHA-256), ${syncResp.embeddingsRecomputed} embeddings recalculados.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<Uint8List?> downloadSiteZip(String siteId) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final Uint8List bytes = await _repository.exportSiteZip(siteId);
      triggerBrowserDownload(
        bytes: bytes,
        filename: '$siteId-site.zip',
        mimeType: 'application/zip',
      );
      final bool hasZipMagic =
          bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
      _statusMessage =
          'Descarga iniciada: $siteId-site.zip (${bytes.length} bytes${hasZipMagic ? ', PKZIP válido' : ', snapshot JSON demo'}).';
      return bytes;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<void> inspectSpec(String siteId) async {
    _errorMessage = null;
    try {
      _inspectedSpec = await _repository.getPublishedSiteSpec(siteId);
      _statusMessage =
          'SiteSpec "$siteId" cargado (${_inspectedSpec!.specId}).';
    } catch (err) {
      _errorMessage = err.toString();
    }
    notifyListeners();
  }

  void clearInspectedSpec() {
    _inspectedSpec = null;
    notifyListeners();
  }

  Future<void> deleteSite(String siteId) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.deleteSite(siteId);
      if (_inspectedSpec?.siteId == siteId) {
        _inspectedSpec = null;
      }
      if (_activeCatalogSiteId == siteId) {
        _activeCatalogSiteId = null;
        _catalogItems = <CatalogItem>[];
      }
      if (_activeSourcesSiteId == siteId) {
        _activeSourcesSiteId = null;
        _siteSources = <ContextSource>[];
      }
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage = 'Sitio "$siteId" eliminado permanentemente.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Live Catalog Editor in Mis Sitios Web
  // ---------------------------------------------------------------------------

  Future<void> openSiteCatalog(SiteSummary site) async {
    _activeCatalogSiteId = site.siteId;
    _isLoadingCatalog = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final CatalogItemsListResponse listResp =
          await _repository.listCatalogItems(site.siteId);
      _catalogCollectionName = listResp.collectionName;
      _catalogItems = listResp.items;
      try {
        final SiteSpec spec = await _repository.getPublishedSiteSpec(site.siteId);
        _catalogAvailableMedia = <MediaAssetRef>[
          ...spec.mediaCatalogue,
          ..._repository
              .mediaForSite(site.siteId)
              .map((UploadedMediaRecord r) => r.asset),
        ];
      } catch (_) {
        _catalogAvailableMedia = _repository
            .mediaForSite(site.siteId)
            .map((UploadedMediaRecord r) => r.asset)
            .toList();
      }
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingCatalog = false;
      notifyListeners();
    }
  }

  void closeSiteCatalog() {
    _activeCatalogSiteId = null;
    _catalogItems = <CatalogItem>[];
    _catalogAvailableMedia = <MediaAssetRef>[];
    notifyListeners();
  }

  Future<MediaAssetRef?> uploadCatalogMediaForSite(PickedLocalFile file) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return null;
    }
    try {
      final String mime = file.mimeType.trim().isNotEmpty
          ? file.mimeType.trim()
          : PlanAndBuildUseCase.inferMediaMimeType(file.name);
      final UploadedMediaRecord rec = await _repository.uploadMediaViaSignedUrl(
        siteId: siteId,
        filename: file.name,
        contentType: mime,
        bytes: file.bytes,
      );
      _catalogAvailableMedia = <MediaAssetRef>[
        ..._catalogAvailableMedia,
        rec.asset,
      ];
      _statusMessage = 'Media "${rec.filename}" subida vía Signed URL (${rec.asset.assetId}).';
      notifyListeners();
      return rec.asset;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> saveLiveCatalogItem(
    UpsertCatalogItemRequest request, {
    String? existingItemId,
  }) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return false;
    }
    _errorMessage = null;
    try {
      if (existingItemId == null) {
        await _repository.createCatalogItem(siteId, request);
        _statusMessage = 'Ficha creada en vivo en el catálogo de "$siteId".';
      } else {
        await _repository.updateCatalogItem(siteId, existingItemId, request);
        _statusMessage = 'Ficha "$existingItemId" actualizada (protegida manualmente).';
      }
      final CatalogItemsListResponse listResp = await _repository.listCatalogItems(
        siteId,
        collectionName: _catalogCollectionName,
      );
      _catalogItems = listResp.items;
      notifyListeners();
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteLiveCatalogItem(String itemId) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return false;
    }
    _errorMessage = null;
    try {
      await _repository.deleteCatalogItem(
        siteId,
        itemId,
        collectionName: _catalogCollectionName,
      );
      _catalogItems = _catalogItems
          .where((CatalogItem it) => it.itemId != itemId)
          .toList();
      _statusMessage = 'Ficha "$itemId" eliminada del catálogo de "$siteId".';
      notifyListeners();
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return false;
    }
  }

  Future<CatalogBatchGenerateResponse?> batchGenerateLiveCatalog(
    CatalogBatchGenerateRequest request,
  ) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return null;
    }
    _isGeneratingCatalogBatch = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final CatalogBatchGenerateResponse resp =
          await _repository.batchGenerateSiteCatalog(siteId, request);
      final CatalogItemsListResponse listResp = await _repository.listCatalogItems(
        siteId,
        collectionName: _catalogCollectionName,
      );
      _catalogItems = listResp.items;
      _statusMessage =
          'Lote IA en vivo completado en "$siteId": ${resp.fieldsFilled} campos rellenos en ${resp.itemsProcessed} fichas.';
      return resp;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isGeneratingCatalogBatch = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Live Global Sources Panel in Mis Sitios Web
  // ---------------------------------------------------------------------------

  Future<void> openSiteSources(SiteSummary site) async {
    _activeSourcesSiteId = site.siteId;
    _isLoadingSources = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteSourcesResponse resp =
          await _repository.getSiteSources(site.siteId);
      _siteSources = resp.sources;
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingSources = false;
      notifyListeners();
    }
  }

  void closeSiteSources() {
    _activeSourcesSiteId = null;
    _siteSources = <ContextSource>[];
    notifyListeners();
  }

  Future<void> ingestLiveSiteFiles(List<PickedLocalFile> files) async {
    final String? siteId = _activeSourcesSiteId;
    if (siteId == null || files.isEmpty) {
      return;
    }
    _isUploadingSourceMedia = true;
    _errorMessage = null;
    notifyListeners();
    try {
      for (final PickedLocalFile file in files) {
        final String name = file.name.trim();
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
            siteId: siteId,
            filename: name,
            contentType: resolvedMime,
            bytes: file.bytes,
          );
          _siteSources = <ContextSource>[
            ..._siteSources,
            ContextSource(
              sourceId: rec.asset.assetId,
              sourceType:
                  isPdf ? SourceType.pdfDocument : SourceType.mediaAsset,
              uriOrRef: rec.asset.cdnUrl,
              title: rec.filename,
              metadata: <String, String>{
                'gcs_object_path': rec.asset.gcsObjectPath,
                'mime_type': rec.asset.mimeType,
                'size_bytes': rec.asset.sizeBytes.toString(),
                if (isPdf) 'pdf_base64': base64Encode(file.bytes),
              },
            ),
          ];
        } else {
          final String decoded =
              utf8.decode(file.bytes, allowMalformed: true).trim();
          _siteSources = <ContextSource>[
            ..._siteSources,
            ContextSource(
              sourceId:
                  'src_${DateTime.now().millisecondsSinceEpoch}_${_siteSources.length}',
              sourceType: SourceType.rawText,
              uriOrRef: name.isEmpty ? 'documento.md' : name,
              title: name.isEmpty ? 'Documento local' : name,
              metadata: <String, String>{
                'filename': name,
                'content': decoded.isEmpty ? name : decoded,
              },
            ),
          ];
        }
      }
      _statusMessage = 'Archivo(s) añadidos a las Fuentes Globales de "$siteId". Pulsa "Guardar Fuentes" para persistir.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isUploadingSourceMedia = false;
      notifyListeners();
    }
  }

  void addLiveSiteAutoDetectedSource(String rawInput) {
    final String trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final SourceType detected =
        PlanAndBuildUseCase.autoDetectContextSourceType(trimmed);
    final String sourceId =
        'src_${DateTime.now().millisecondsSinceEpoch}_${_siteSources.length}';
    _siteSources = <ContextSource>[
      ..._siteSources,
      ContextSource(
        sourceId: sourceId,
        sourceType: detected,
        uriOrRef: trimmed,
        title: trimmed.length > 48 ? '${trimmed.substring(0, 48)}...' : trimmed,
        metadata: <String, String>{
          if (detected == SourceType.rawText) 'content': trimmed,
        },
      ),
    ];
    notifyListeners();
  }

  void removeLiveSiteSource(String sourceId) {
    _siteSources = _siteSources
        .where((ContextSource s) => s.sourceId != sourceId)
        .toList();
    notifyListeners();
  }

  void toggleLiveSiteSourceSync(String sourceId, bool syncEnabled) {
    _siteSources = _siteSources
        .map(
          (ContextSource s) =>
              s.sourceId == sourceId ? s.copyWith(syncEnabled: syncEnabled) : s,
        )
        .toList();
    notifyListeners();
  }

  Future<void> saveLiveSiteSources({bool runSyncAfter = false}) async {
    final String? siteId = _activeSourcesSiteId;
    if (siteId == null) {
      return;
    }
    _isSavingSources = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteSourcesResponse resp =
          await _repository.updateSiteSources(siteId, _siteSources);
      _siteSources = resp.sources;
      _statusMessage =
          'Fuentes Globales de "$siteId" guardadas (${resp.total} fuente(s)).';
      if (runSyncAfter) {
        await syncSite(siteId);
      }
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isSavingSources = false;
      notifyListeners();
    }
  }
}
