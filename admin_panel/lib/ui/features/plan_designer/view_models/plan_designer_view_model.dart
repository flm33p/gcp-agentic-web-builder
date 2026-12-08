import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';

/// ViewModel for View 2 (`Revisar Planes`): Persisted drafts, saved blueprints library,
/// and harness execution trace inspection.
class PlanDesignerViewModel extends ChangeNotifier {
  PlanDesignerViewModel({
    required AdminRepository repository,
  }) : _repository = repository;

  final AdminRepository _repository;

  List<PlanSummary> _plans = <PlanSummary>[];
  bool _isLoadingPlans = false;
  String? _statusMessage;
  String? _errorMessage;
  HarnessRunRecord? _inspectedRun;
  bool _isLoadingRun = false;

  List<PlanSummary> get plans => List<PlanSummary>.unmodifiable(_plans);
  bool get isLoadingPlans => _isLoadingPlans;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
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

  Future<void> duplicatePlan(String blueprintId) async {
    _isLoadingPlans = true;
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
    try {
      final SiteBlueprint cloned = await _repository.duplicatePlan(blueprintId);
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
}
