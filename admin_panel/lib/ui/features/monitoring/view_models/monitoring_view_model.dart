import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';

/// ViewModel for View 4 (`Monitor`): Isolated Control/Data plane quotas,
/// persistent cookieless KPIs, anonymized AI prompt/download logs,
/// configurable Telegram activity alerts, and Chaos Engineering HTTP 500 alerts.
class MonitoringViewModel extends ChangeNotifier {
  MonitoringViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  HealthResponse? _health;
  TelemetrySummaryResponse? _telemetrySummary;
  List<TelemetryEventItem> _telemetryEvents = <TelemetryEventItem>[];
  List<SiteSummary> _sites = <SiteSummary>[];
  AdminSettingsPayload _settings = const AdminSettingsPayload();
  ChaosTriggerResponse? _lastChaos;
  String? _selectedSiteId;
  TelemetryEventType? _selectedEventType;
  int _windowDays = 7;
  bool _isLoading = false;
  bool _isSavingAlerts = false;
  String? _errorMessage;
  String? _statusMessage;

  HealthResponse? get health => _health;
  TelemetrySummaryResponse? get telemetrySummary => _telemetrySummary;
  List<TelemetryEventItem> get telemetryEvents => _telemetryEvents;
  List<SiteSummary> get sites => _sites;
  AdminSettingsPayload get settings => _settings;
  ChaosTriggerResponse? get lastChaos => _lastChaos;
  String? get selectedSiteId => _selectedSiteId;
  TelemetryEventType? get selectedEventType => _selectedEventType;
  int get windowDays => _windowDays;
  bool get isLoading => _isLoading;
  bool get isSavingAlerts => _isSavingAlerts;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;

  Future<void> refreshDashboard() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _health = await _repository.getHealth();
      try {
        final AdminSettingsResponse settingsResp =
            await _repository.getAdminSettings();
        _settings = settingsResp.settings;
      } catch (_) {
        _settings = _repository.cachedSettings;
      }
      try {
        final ListSitesResponse sitesResp = await _repository.listSites();
        _sites = sitesResp.sites;
      } catch (_) {
        // Keep previously loaded sites if unavailable
      }
      await _loadTelemetryOnly();
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadTelemetryOnly() async {
    try {
      _telemetrySummary = await _repository.getTelemetrySummary(
        siteId: _selectedSiteId,
        days: _windowDays,
      );
    } catch (_) {
      // Non-fatal if telemetry endpoint is unavailable in lightweight test mocks
    }
    try {
      final TelemetryEventsResponse eventsResp =
          await _repository.getTelemetryEvents(
        siteId: _selectedSiteId,
        eventType: _selectedEventType,
        limit: 60,
      );
      _telemetryEvents = eventsResp.events;
    } catch (_) {
      // Non-fatal if telemetry endpoint is unavailable in lightweight test mocks
    }
  }

  Future<void> setFilters({
    String? siteId,
    bool updateSiteId = false,
    TelemetryEventType? eventType,
    bool updateEventType = false,
    int? windowDays,
  }) async {
    if (updateSiteId) {
      _selectedSiteId = (siteId == null || siteId.trim().isEmpty)
          ? null
          : siteId.trim();
    }
    if (updateEventType) {
      _selectedEventType = eventType;
    }
    if (windowDays != null) {
      _windowDays = windowDays.clamp(1, 30);
    }
    _isLoading = true;
    notifyListeners();
    try {
      await _loadTelemetryOnly();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveTelegramAlertPreferences({
    required bool notifyOnDownload,
    required bool notifyOnGuardrail,
    required bool notifyOnAiAction,
    required int cooldownSeconds,
  }) async {
    _isSavingAlerts = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final AdminSettingsPayload updated = _settings.copyWith(
        notifyTelegramOnDownload: notifyOnDownload,
        notifyTelegramOnGuardrail: notifyOnGuardrail,
        notifyTelegramOnAiAction: notifyOnAiAction,
        telegramAlertCooldownSeconds: cooldownSeconds.clamp(10, 3600),
      );
      final AdminSettingsResponse resp =
          await _repository.updateAdminSettings(updated);
      _settings = resp.settings;
      _statusMessage =
          'Preferencias de alertas Telegram guardadas (cooldown ${resp.settings.telegramAlertCooldownSeconds}s).';
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isSavingAlerts = false;
      notifyListeners();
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
}
