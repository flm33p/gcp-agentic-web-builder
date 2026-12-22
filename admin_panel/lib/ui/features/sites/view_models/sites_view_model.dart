import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_browser_actions.dart';

/// Filter pills for the `Mis Sitios Web` operational table.
enum SiteFilterTab { all, active, maintenance }

/// ViewModel for View 3 (`Mis Sitios Web`): Live URLs, Active/Maintenance switch,
/// single atomic Root Portfolio tick, ETag/SHA-256 Sync, Admin-only .zip export,
/// Reopen Plan, live Catalog CRUD/batch AI, and Delete Site.
class SitesViewModel extends ChangeNotifier {
  SitesViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  List<SiteSummary> _sites = <SiteSummary>[];
  List<SiteEditProposal> _proposals = <SiteEditProposal>[];
  SiteFilterTab _filterTab = SiteFilterTab.all;
  ListSiteVersionsResponse? _inspectedVersions;
  bool _isLoading = false;
  bool _isLoadingVersions = false;
  final Set<String> _busySiteIds = <String>{};
  final Set<String> _busyProposalIds = <String>{};
  final Map<String, bool> _showThemeSelectorBySite = <String, bool>{};
  String? _activeCatalogSiteId;
  String _activeCatalogCollection = 'projects';
  List<String> _activeCatalogCollections = <String>[];
  Map<String, String> _activeCatalogLabels = <String, String>{};
  int _catalogLoadSeq = 0;
  List<CatalogItem> _catalogItems = <CatalogItem>[];
  List<MediaAssetRef> _activeCatalogMedia = <MediaAssetRef>[];
  bool _isLoadingCatalog = false;
  bool _isBatchGeneratingCatalog = false;
  String? _statusMessage;
  String? _errorMessage;

  List<SiteSummary> get sites => List<SiteSummary>.unmodifiable(_sites);
  List<SiteEditProposal> get proposals =>
      List<SiteEditProposal>.unmodifiable(_proposals);
  List<SiteEditProposal> get pendingProposals => _proposals
      .where((SiteEditProposal p) => p.status == EditProposalStatus.pending)
      .toList(growable: false);
  List<SiteEditProposal> pendingProposalsFor(String siteId) => _proposals
      .where((SiteEditProposal p) =>
          p.status == EditProposalStatus.pending && p.siteId == siteId)
      .toList(growable: false);
  SiteFilterTab get filterTab => _filterTab;
  ListSiteVersionsResponse? get inspectedVersions => _inspectedVersions;
  bool get isLoading => _isLoading;
  bool get isLoadingVersions => _isLoadingVersions;
  String? get activeCatalogSiteId => _activeCatalogSiteId;
  String get activeCatalogCollection => _activeCatalogCollection;
  List<String> get activeCatalogCollections =>
      List<String>.unmodifiable(_activeCatalogCollections);
  String catalogCollectionLabel(String collectionName) =>
      _activeCatalogLabels[collectionName] ?? collectionName;
  List<CatalogItem> get catalogItems =>
      List<CatalogItem>.unmodifiable(_catalogItems);
  List<MediaAssetRef> get activeCatalogMedia =>
      List<MediaAssetRef>.unmodifiable(_activeCatalogMedia);
  bool get isLoadingCatalog => _isLoadingCatalog;
  bool get isBatchGeneratingCatalog => _isBatchGeneratingCatalog;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  bool isSiteBusy(String siteId) => _busySiteIds.contains(siteId);
  bool isProposalBusy(String proposalId) =>
      _busyProposalIds.contains(proposalId);
  bool showThemeSelectorFor(String siteId) =>
      _showThemeSelectorBySite[siteId] ?? true;

  String get publicBaseDomain =>
      _repository.cachedReadiness.publicBaseDomain ?? 'flm33p.com';

  String get webEnginePreviewBaseUrl {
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

  List<InferenceConnectionItem> get creationConnections =>
      _repository.connectionsForRole(ConnectionRole.creation);

  Future<VisualEffectsCatalogResponse> loadVisualEffectsCatalog() =>
      _repository.getVisualEffectsCatalog();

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
      try {
        final ListSiteEditProposalsResponse propResp =
            await _repository.listEditProposals();
        _proposals = propResp.proposals;
      } catch (_) {
        // Keep existing proposals list if secondary fetch is unavailable.
      }
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadProposals({String? siteId}) async {
    try {
      final ListSiteEditProposalsResponse resp =
          await _repository.listEditProposals(siteId: siteId);
      _proposals = resp.proposals;
      notifyListeners();
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
    }
  }

  Future<ApproveSiteEditProposalResponse?> approveProposal(
    String proposalId,
  ) async {
    _busyProposalIds.add(proposalId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final ApproveSiteEditProposalResponse resp =
          await _repository.approveEditProposal(proposalId);
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      final ListSiteEditProposalsResponse propResp =
          await _repository.listEditProposals();
      _proposals = propResp.proposals;
      _statusMessage =
          'Propuesta "$proposalId" aprobada y publicada en "${resp.siteSpec.siteId}" (v${resp.siteSpec.version}).';
      return resp;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _busyProposalIds.remove(proposalId);
      notifyListeners();
    }
  }

  Future<bool> rejectProposal(
    String proposalId, {
    String? reason,
  }) async {
    _busyProposalIds.add(proposalId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.rejectEditProposal(proposalId, reason: reason);
      final ListSiteEditProposalsResponse propResp =
          await _repository.listEditProposals();
      _proposals = propResp.proposals;
      _statusMessage =
          'Propuesta "$proposalId" rechazada. La web publicada no ha sido modificada.';
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      return false;
    } finally {
      _busyProposalIds.remove(proposalId);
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
      final List<String> summaryParts = <String>[
        '${syncResp.checkedSources} fuentes comprobadas',
        '${syncResp.updatedSources} actualizadas',
        '${syncResp.skippedUnchanged} sin cambios',
      ];
      if (syncResp.failedSources > 0) {
        summaryParts.add('${syncResp.failedSources} con error');
      }
      if (syncResp.patchedBlocks > 0) {
        summaryParts.add('${syncResp.patchedBlocks} bloque HTML actualizado');
      }
      if (syncResp.embeddingsRecomputed > 0) {
        summaryParts.add('${syncResp.embeddingsRecomputed} embeddings');
      }
      final String baseSummary = 'Sync "$siteId": ${summaryParts.join(', ')}.';

      final List<String> failureNotes = <String>[];
      for (final SourceSyncDetail sr in syncResp.sourceResults) {
        if (sr.status == 'failed') {
          final String errDetail = sr.error?.isNotEmpty == true
              ? sr.error!
              : (sr.httpStatus != null ? 'HTTP ${sr.httpStatus}' : 'error');
          failureNotes.add(
            '${sr.url.isNotEmpty ? sr.url : sr.sourceId} ($errDetail)',
          );
        }
      }
      for (final Map<String, dynamic> sec in syncResp.failedSections) {
        failureNotes.add(
          'sección ${sec['section_id'] ?? '?'}: ${sec['reason'] ?? 'error'}',
        );
      }

      if (failureNotes.isNotEmpty) {
        _errorMessage = '$baseSummary Incidencias: ${failureNotes.join(' · ')}';
      } else {
        _statusMessage = syncResp.warnings.isNotEmpty
            ? '$baseSummary Avisos: ${syncResp.warnings.join(', ')}.'
            : baseSummary;
      }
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

  Future<void> loadVersions(String siteId) async {
    _isLoadingVersions = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _inspectedVersions = await _repository.listSiteVersions(siteId);
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoadingVersions = false;
      notifyListeners();
    }
  }

  Future<SiteSpec?> restoreVersion(String siteId, int version) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final RestoreVersionResponse resp =
          await _repository.restoreSiteVersion(siteId, version);
      _inspectedVersions = await _repository.listSiteVersions(siteId);
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage =
          'Sitio "$siteId" restaurado desde la versión v$version (sin IA, nueva versión v${resp.siteSpec.version}).';
      return resp.siteSpec;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<IterateSitePatchResponse> iterateSitePatch(
    String siteId,
    IterateSitePatchRequest request, {
    void Function(String message)? onStatus,
  }) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final IterateSitePatchResponse resp =
          await _repository.iterateSitePatch(
        siteId,
        request,
        onStatus: onStatus,
      );
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage =
          'Sitio "$siteId" iterado a v${resp.siteSpec.version} (${resp.modifiedBlockIds.length} modificado(s), ${resp.insertedBlockIds.length} insertado(s)).';
      return resp;
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<SiteBlueprint?> fetchBlueprintForSite(SiteSummary site) async {
    try {
      return await _repository.getPlanForSite(
        site.siteId,
        blueprintId: site.blueprintId,
      );
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteSite(String siteId) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.deleteSite(siteId);
      if (_activeCatalogSiteId == siteId) {
        _activeCatalogSiteId = null;
        _catalogItems = <CatalogItem>[];
        _activeCatalogMedia = <MediaAssetRef>[];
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

  Future<void> toggleShowThemeSelector(SiteSummary site, bool show) async {
    _busySiteIds.add(site.siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.updateSiteState(
        site.siteId,
        UpdateSiteStateRequest(showThemeSelector: show),
      );
      _showThemeSelectorBySite[site.siteId] = show;
      _statusMessage = show
          ? 'Selector público de temas activado en "${site.siteTitle}".'
          : 'Selector público de temas ocultado en "${site.siteTitle}".';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _busySiteIds.remove(site.siteId);
      notifyListeners();
    }
  }

  List<CustomStyleTheme> get availableStyles => _repository.cachedStyles;

  Future<SiteSpec?> loadSiteSpecForAppearance(String siteId) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteSpec spec = await _repository.getPublishedSiteSpec(siteId);
      _showThemeSelectorBySite[siteId] = spec.showThemeSelector;
      return spec;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<bool> updateSiteAppearanceAndLayout(
    SiteSummary site, {
    required bool autoSystemTheme,
    String? forcedStyleId,
    String? lightStyleId,
    String? darkStyleId,
    required LayoutWidthMode layoutWidth,
    required LayoutDensityMode layoutDensity,
    required DesktopLayoutMode desktopLayout,
  }) async {
    _busySiteIds.add(site.siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.updateSiteState(
        site.siteId,
        UpdateSiteStateRequest(
          styleId: forcedStyleId,
          autoSystemTheme: autoSystemTheme,
          lightStyleId: lightStyleId ?? '',
          darkStyleId: darkStyleId ?? '',
          layoutWidth: layoutWidth,
          layoutDensity: layoutDensity,
          desktopLayout: desktopLayout,
        ),
      );
      _statusMessage =
          'Tema y layout actualizados a 0 tokens en "${site.siteTitle}".';
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      return false;
    } finally {
      _busySiteIds.remove(site.siteId);
      notifyListeners();
    }
  }

  Future<bool> updateSiteVisualEffects(
    SiteSummary site, {
    required String speed,
    required List<String> disabledEffects,
  }) async {
    _busySiteIds.add(site.siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      await _repository.updateSiteState(
        site.siteId,
        UpdateSiteStateRequest(
          visualEffectsSpeed: speed,
          disabledVisualEffects: disabledEffects,
        ),
      );
      _statusMessage =
          'Efectos React Bits actualizados a 0 tokens en "${site.siteTitle}" (velocidad: $speed).';
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      return false;
    } finally {
      _busySiteIds.remove(site.siteId);
      notifyListeners();
    }
  }

  (List<String>, Map<String, String>) _extractCatalogCollections(SiteSpec spec) {
    final List<String> names = <String>[];
    final Map<String, String> labels = <String, String>{};
    for (final FirestoreCollectionSchema col in spec.collections) {
      final String name = col.collectionName.trim();
      if (name.isEmpty) continue;
      if (!names.contains(name)) {
        names.add(name);
      }
    }
    for (final PageSpec page in spec.pages) {
      for (final PageBlockSpec block in page.blocks) {
        if (block.kind != PageBlockKind.specialSlot) continue;
        final ComponentSpec? comp = block.component;
        if (comp == null ||
            (comp.componentKind != 'CatalogIsland' &&
                comp.componentKind != 'catalog' &&
                comp.componentKind != 'FilterableCardGrid')) {
          continue;
        }
        final String name = (comp.collectionName ?? '').trim();
        if (name.isEmpty) continue;
        if (!names.contains(name)) {
          names.add(name);
        }
        final Object? rawTitle =
            comp.props['title'] ?? comp.props['title_es'] ?? comp.props['title_en'];
        final String title = rawTitle is String ? rawTitle.trim() : '';
        if (title.isNotEmpty && !labels.containsKey(name)) {
          labels[name] = title;
        }
      }
    }
    return (names, labels);
  }

  Future<void> openCatalogEditor(
    SiteSummary site, {
    SiteSpec? initialSpec,
    String? preferredCollection,
  }) async {
    final int seq = ++_catalogLoadSeq;
    _activeCatalogSiteId = site.siteId;
    _isLoadingCatalog = true;
    _errorMessage = null;
    if (initialSpec != null) {
      final (List<String> initCols, Map<String, String> initLabels) =
          _extractCatalogCollections(initialSpec);
      _activeCatalogCollections = initCols;
      _activeCatalogLabels = initLabels;
      _activeCatalogMedia = List<MediaAssetRef>.from(initialSpec.mediaCatalogue);
      if (preferredCollection != null &&
          initCols.contains(preferredCollection)) {
        _activeCatalogCollection = preferredCollection;
      } else if (initCols.isNotEmpty &&
          !initCols.contains(_activeCatalogCollection)) {
        _activeCatalogCollection = initCols.first;
      }
    }
    notifyListeners();
    try {
      final SiteSpec spec = await _repository.getPublishedSiteSpec(site.siteId);
      if (seq != _catalogLoadSeq || _activeCatalogSiteId != site.siteId) {
        return;
      }
      _showThemeSelectorBySite[site.siteId] = spec.showThemeSelector;
      _activeCatalogMedia = List<MediaAssetRef>.from(spec.mediaCatalogue);
      final (List<String> cols, Map<String, String> labels) =
          _extractCatalogCollections(spec);
      _activeCatalogCollections = cols;
      _activeCatalogLabels = labels;

      String? targetCol;
      if (preferredCollection != null && cols.contains(preferredCollection)) {
        targetCol = preferredCollection;
      } else if (cols.contains(_activeCatalogCollection)) {
        targetCol = _activeCatalogCollection;
      } else if (cols.isNotEmpty) {
        targetCol = cols.first;
      }
      _activeCatalogCollection = targetCol ?? 'projects';

      final CatalogItemsListResponse listResp =
          await _repository.listCatalogItems(
        site.siteId,
        collectionName: targetCol,
      );
      if (seq != _catalogLoadSeq || _activeCatalogSiteId != site.siteId) {
        return;
      }
      _activeCatalogCollection = listResp.collectionName;
      if (listResp.collectionName.isNotEmpty &&
          !_activeCatalogCollections.contains(listResp.collectionName)) {
        _activeCatalogCollections = <String>[
          ..._activeCatalogCollections,
          listResp.collectionName,
        ];
      }
      _catalogItems = List<CatalogItem>.from(listResp.items);
      _statusMessage =
          'Catálogo "${listResp.collectionName}" de "${site.siteTitle}" cargado (${_catalogItems.length} fichas).';
    } catch (err) {
      if (seq != _catalogLoadSeq || _activeCatalogSiteId != site.siteId) {
        return;
      }
      _errorMessage = err.toString();
    } finally {
      if (seq == _catalogLoadSeq && _activeCatalogSiteId == site.siteId) {
        _isLoadingCatalog = false;
        notifyListeners();
      }
    }
  }

  Future<void> selectCatalogCollection(String collectionName) async {
    final String? siteId = _activeCatalogSiteId;
    final String trimmed = collectionName.trim();
    if (siteId == null || trimmed.isEmpty) {
      return;
    }
    final int seq = ++_catalogLoadSeq;
    _activeCatalogCollection = trimmed;
    _catalogItems = <CatalogItem>[];
    _isLoadingCatalog = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final CatalogItemsListResponse listResp =
          await _repository.listCatalogItems(
        siteId,
        collectionName: trimmed,
      );
      if (seq != _catalogLoadSeq || _activeCatalogSiteId != siteId) {
        return;
      }
      _activeCatalogCollection = listResp.collectionName;
      _catalogItems = List<CatalogItem>.from(listResp.items);
      _statusMessage =
          'Catálogo "${listResp.collectionName}" cargado (${_catalogItems.length} fichas).';
    } catch (err) {
      if (seq != _catalogLoadSeq || _activeCatalogSiteId != siteId) {
        return;
      }
      _errorMessage = err.toString();
    } finally {
      if (seq == _catalogLoadSeq && _activeCatalogSiteId == siteId) {
        _isLoadingCatalog = false;
        notifyListeners();
      }
    }
  }

  void closeCatalogEditor({bool notify = true}) {
    _catalogLoadSeq += 1;
    _activeCatalogSiteId = null;
    _activeCatalogCollections = <String>[];
    _activeCatalogLabels = <String, String>{};
    _catalogItems = <CatalogItem>[];
    _activeCatalogMedia = <MediaAssetRef>[];
    _isLoadingCatalog = false;
    if (notify) {
      notifyListeners();
    }
  }

  Future<bool> saveCatalogItem(
    UpsertCatalogItemRequest request, {
    String? existingItemId,
  }) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return false;
    }
    final String rawReqCol = request.collectionName.trim();
    final String targetCollection =
        rawReqCol.isNotEmpty ? rawReqCol : _activeCatalogCollection;
    _errorMessage = null;
    try {
      if (existingItemId != null && existingItemId.isNotEmpty) {
        final CatalogItem updated = await _repository.updateCatalogItem(
          siteId,
          existingItemId,
          request,
        );
        if (_activeCatalogSiteId == siteId &&
            _activeCatalogCollection == targetCollection) {
          _catalogItems = _catalogItems
              .map((CatalogItem it) => it.itemId == existingItemId ? updated : it)
              .toList();
        }
      } else {
        final CatalogItem created =
            await _repository.createCatalogItem(siteId, request);
        if (_activeCatalogSiteId == siteId &&
            _activeCatalogCollection == targetCollection) {
          _catalogItems = <CatalogItem>[
            ..._catalogItems.where((CatalogItem it) => it.itemId != created.itemId),
            created,
          ];
        }
      }
      _statusMessage =
          'Ficha de catálogo guardada manualmente (0 tokens IA, protegida con manually_edited=true).';
      notifyListeners();
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteCatalogItem(String itemId) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return false;
    }
    final String targetCollection = _activeCatalogCollection;
    _errorMessage = null;
    try {
      await _repository.deleteCatalogItem(
        siteId,
        itemId,
        collectionName: targetCollection,
      );
      if (_activeCatalogSiteId == siteId &&
          _activeCatalogCollection == targetCollection) {
        _catalogItems = _catalogItems
            .where((CatalogItem it) => it.itemId != itemId)
            .toList();
      }
      _statusMessage = 'Ficha "$itemId" eliminada del catálogo.';
      notifyListeners();
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return false;
    }
  }

  Future<CatalogBatchGenerateResponse?> batchGenerateCatalog(
    CatalogBatchGenerateRequest request,
  ) async {
    final String? siteId = _activeCatalogSiteId;
    if (siteId == null) {
      return null;
    }
    final String rawReqCol = (request.collectionName ?? '').trim();
    final String targetCollection =
        rawReqCol.isNotEmpty ? rawReqCol : _activeCatalogCollection;
    _isBatchGeneratingCatalog = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final CatalogBatchGenerateResponse resp =
          await _repository.batchGenerateSiteCatalog(siteId, request);
      if (!request.dryRun &&
          _activeCatalogSiteId == siteId &&
          _activeCatalogCollection == targetCollection) {
        final Map<String, CatalogItem> updatedById = <String, CatalogItem>{
          for (final CatalogItem it in resp.updatedItems) it.itemId: it,
        };
        _catalogItems = _catalogItems
            .map((CatalogItem it) => updatedById[it.itemId] ?? it)
            .toList();
      }
      _statusMessage = request.dryRun
          ? 'Vista previa Batch IA (${resp.modelUsed}): ${resp.changes.length} cambios propuestos.'
          : 'Batch IA (${resp.modelUsed}): ${resp.itemsProcessed} fichas procesadas, ${resp.fieldsFilled} campos completados.';
      return resp;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _isBatchGeneratingCatalog = false;
      notifyListeners();
    }
  }

  Future<SiteSpec?> loadSpecForContentEdit(String siteId) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    notifyListeners();
    try {
      final SiteSpec spec = await _repository.getPublishedSiteSpec(siteId);
      return spec;
    } catch (err) {
      _errorMessage = err.toString();
      return null;
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<UpdateSiteContentResponse> updateSiteContent(
    String siteId,
    UpdateSiteContentRequest request,
  ) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final UpdateSiteContentResponse resp =
          await _repository.updateSiteContent(siteId, request);
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage =
          'Contenido de "$siteId" actualizado a v${resp.version} (0 tokens IA).';
      return resp;
    } finally {
      _busySiteIds.remove(siteId);
      notifyListeners();
    }
  }

  Future<MediaAssetRef?> uploadCatalogMediaFile(PickedLocalFile file) async {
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
        isDraft: false,
        filename: file.name,
        contentType: mime,
        bytes: file.bytes,
      );
      _activeCatalogMedia = <MediaAssetRef>[..._activeCatalogMedia, rec.asset];
      notifyListeners();
      return rec.asset;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<MediaAssetRef?> uploadSiteMediaFile(
    String siteId,
    PickedLocalFile file,
  ) async {
    try {
      final String mime = file.mimeType.trim().isNotEmpty
          ? file.mimeType.trim()
          : PlanAndBuildUseCase.inferMediaMimeType(file.name);
      final UploadedMediaRecord rec = await _repository.uploadMediaViaSignedUrl(
        siteId: siteId,
        isDraft: false,
        filename: file.name,
        contentType: mime,
        bytes: file.bytes,
      );
      if (_activeCatalogSiteId == siteId &&
          !_activeCatalogMedia.any((MediaAssetRef a) => a.assetId == rec.asset.assetId)) {
        _activeCatalogMedia = <MediaAssetRef>[..._activeCatalogMedia, rec.asset];
      }
      notifyListeners();
      return rec.asset;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<MediaAssetRef?> replaceSiteMediaFile(
    String siteId,
    String assetId,
    PickedLocalFile file,
  ) async {
    try {
      final String mime = file.mimeType.trim().isNotEmpty
          ? file.mimeType.trim()
          : PlanAndBuildUseCase.inferMediaMimeType(file.name);
      final UploadedMediaRecord rec = await _repository.replaceMediaViaSignedUrl(
        siteId: siteId,
        assetId: assetId,
        filename: file.name,
        contentType: mime,
        bytes: file.bytes,
      );
      if (_activeCatalogSiteId == siteId) {
        _activeCatalogMedia = _activeCatalogMedia
            .map((MediaAssetRef a) => a.assetId == assetId ? rec.asset : a)
            .toList();
        if (!_activeCatalogMedia.any((MediaAssetRef a) => a.assetId == assetId)) {
          _activeCatalogMedia = <MediaAssetRef>[..._activeCatalogMedia, rec.asset];
        }
      }
      notifyListeners();
      return rec.asset;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteSiteMediaAsset(String siteId, String assetId) async {
    try {
      await _repository.deleteMediaAsset(siteId: siteId, assetId: assetId);
      if (_activeCatalogSiteId == siteId) {
        _activeCatalogMedia = _activeCatalogMedia
            .where((MediaAssetRef a) => a.assetId != assetId)
            .toList();
      }
      notifyListeners();
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return false;
    }
  }
}
