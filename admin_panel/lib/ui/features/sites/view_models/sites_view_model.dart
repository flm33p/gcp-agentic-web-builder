import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../core/utils/web_browser_actions.dart';

/// Filter pills for the `Mis Sitios Web` operational table.
enum SiteFilterTab { all, active, maintenance }

/// ViewModel for View 3 (`Mis Sitios Web`): Live URLs, Active/Maintenance switch,
/// single atomic Root Portfolio tick, ETag/SHA-256 Sync, Admin-only .zip export,
/// Reopen Plan, and Delete Site.
class SitesViewModel extends ChangeNotifier {
  SitesViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  List<SiteSummary> _sites = <SiteSummary>[];
  SiteFilterTab _filterTab = SiteFilterTab.all;
  SiteSpec? _inspectedSpec;
  ListSiteVersionsResponse? _inspectedVersions;
  bool _isLoading = false;
  bool _isLoadingVersions = false;
  final Set<String> _busySiteIds = <String>{};
  String? _statusMessage;
  String? _errorMessage;

  List<SiteSummary> get sites => List<SiteSummary>.unmodifiable(_sites);
  SiteFilterTab get filterTab => _filterTab;
  SiteSpec? get inspectedSpec => _inspectedSpec;
  ListSiteVersionsResponse? get inspectedVersions => _inspectedVersions;
  bool get isLoading => _isLoading;
  bool get isLoadingVersions => _isLoadingVersions;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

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
    if (site.deploymentTarget == DeploymentTarget.cloudflareEdge ||
        site.deploymentTarget == DeploymentTarget.hybridLoadBalanced) {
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
          'Sync "$siteId": ${syncResp.checkedSources} fuentes comprobadas, ${syncResp.updatedSources} actualizadas, ${syncResp.skippedUnchanged} sin cambios (ETag/SHA-256), ${syncResp.embeddingsRecomputed} embeddings recalculados.';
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

  void clearInspectedVersions() {
    _inspectedVersions = null;
    notifyListeners();
  }

  Future<void> restoreVersion(String siteId, int version) async {
    _busySiteIds.add(siteId);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final RestoreVersionResponse resp =
          await _repository.restoreSiteVersion(siteId, version);
      _inspectedSpec = resp.siteSpec;
      _inspectedVersions = await _repository.listSiteVersions(siteId);
      final ListSitesResponse listResp = await _repository.listSites();
      _sites = listResp.sites;
      _statusMessage =
          'Sitio "$siteId" restaurado desde la versión v$version (sin IA, nueva versión v${resp.siteSpec.version}).';
    } catch (err) {
      _errorMessage = err.toString();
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
      if (_inspectedSpec?.siteId == siteId) {
        _inspectedSpec = null;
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
}
