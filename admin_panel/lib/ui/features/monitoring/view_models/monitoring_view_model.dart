import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';

/// ViewModel for View 4 (`Monitor`): Isolated Control/Data plane quotas,
/// provider health / circuit breakers, and Chaos Engineering HTTP 500 alerts.
class MonitoringViewModel extends ChangeNotifier {
  MonitoringViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  HealthResponse? _health;
  ChaosTriggerResponse? _lastChaos;
  bool _isLoading = false;
  String? _errorMessage;
  String? _statusMessage;

  HealthResponse? get health => _health;
  ChaosTriggerResponse? get lastChaos => _lastChaos;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;

  Future<void> refreshDashboard() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _health = await _repository.getHealth();
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      _isLoading = false;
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
