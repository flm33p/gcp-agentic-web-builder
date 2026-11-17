import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';

/// ViewModel for View 3: Quota Monitoring, Provider Health, Sync, ZIP Export, and Chaos Tests.
class MonitoringViewModel extends ChangeNotifier {
  MonitoringViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  HealthResponse? _health;
  List<SiteSummary> _sites = <SiteSummary>[];
  SyncSiteResponse? _lastSync;
  ChaosTriggerResponse? _lastChaos;
  SiteSpec? _inspectedSpec;
  String? _lastZipReport;
  bool _isLoading = false;
  String? _errorMessage;
  String? _statusMessage;

  HealthResponse? get health => _health;
  List<SiteSummary> get sites => List<SiteSummary>.unmodifiable(_sites);
  SyncSiteResponse? get lastSync => _lastSync;
  ChaosTriggerResponse? get lastChaos => _lastChaos;
  SiteSpec? get inspectedSpec => _inspectedSpec;
  String? get lastZipReport => _lastZipReport;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;

  String get formattedInspectedSpec {
    final SiteSpec? spec = _inspectedSpec;
    if (spec == null) {
      return '';
    }
    return const JsonEncoder.withIndent('  ').convert(spec.toJson());
  }

  Future<void> refreshDashboard() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final HealthResponse healthResp = await _repository.getHealth();
      final ListSitesResponse sitesResp = await _repository.listSites();
      _health = healthResp;
      _sites = sitesResp.sites;
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> syncSite(String siteId, {bool force = false}) async {
    _isLoading = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SyncSiteResponse syncResp =
          await _repository.syncSite(siteId, force: force);
      _lastSync = syncResp;
      _statusMessage =
          'Sync "$siteId": ${syncResp.checkedSources} fuentes comprobadas, ${syncResp.updatedSources} actualizadas, ${syncResp.skippedUnchanged} sin cambios (ETag/SHA-256), ${syncResp.embeddingsRecomputed} embeddings recalculados.';
      await refreshDashboard();
    } catch (err) {
      _errorMessage = err.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> inspectSpec(String siteId) async {
    _errorMessage = null;
    try {
      _inspectedSpec = await _repository.getPublishedSiteSpec(siteId);
      _statusMessage = 'SiteSpec "$siteId" cargado (${_inspectedSpec!.specId}).';
    } catch (err) {
      _errorMessage = err.toString();
    }
    notifyListeners();
  }

  Future<Uint8List?> exportSiteZip(String siteId) async {
    _errorMessage = null;
    _statusMessage = null;
    try {
      final Uint8List bytes = await _repository.exportSiteZip(siteId);
      final bool hasZipMagic = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;
      _lastZipReport =
          'Paquete $siteId-site.zip generado (${bytes.length} bytes${hasZipMagic ? ', firma PKZIP válida' : ', payload JSON demo'}).';
      _statusMessage = _lastZipReport;
      notifyListeners();
      return bytes;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> triggerChaosAlert({
    String reason = 'admin-panel-chaos-test',
    bool notifyTelegram = true,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final ChaosTriggerResponse chaosResp = await _repository.triggerChaos500(
        reason: reason.trim().isEmpty ? 'admin-panel-chaos-test' : reason.trim(),
        notifyTelegram: notifyTelegram,
      );
      _lastChaos = chaosResp;
      _statusMessage =
          'Chaos HTTP 500 ejecutado ("${chaosResp.reason}") a las ${chaosResp.timestamp.toIso8601String()}. Alerta Telegram enviada.';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearInspectedSpec() {
    _inspectedSpec = null;
    notifyListeners();
  }
}
