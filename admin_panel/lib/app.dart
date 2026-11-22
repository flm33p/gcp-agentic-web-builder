import 'package:flutter/material.dart';

import 'data/models/openapi_models.dart';
import 'data/repositories/admin_repository.dart';
import 'data/services/admin_api_client.dart';
import 'data/services/auth_service.dart';
import 'ui/core/theme/admin_theme.dart';
import 'ui/core/utils/picked_local_file.dart';
import 'ui/features/auth/view_models/auth_view_model.dart';
import 'ui/features/auth/views/login_view.dart';
import 'ui/features/configuration/view_models/configuration_view_model.dart';
import 'ui/features/configuration/views/configuration_view.dart';
import 'ui/features/monitoring/view_models/monitoring_view_model.dart';
import 'ui/features/monitoring/views/monitoring_dashboard_view.dart';
import 'ui/features/plan_designer/view_models/plan_designer_view_model.dart';
import 'ui/features/plan_designer/views/plan_designer_view.dart';
import 'ui/features/project_wizard/view_models/project_wizard_view_model.dart';
import 'ui/features/project_wizard/views/project_wizard_view.dart';

/// Root Flutter Web Admin SPA wiring MVVM dependencies and responsive navigation.
class AdminPanelApp extends StatefulWidget {
  const AdminPanelApp({
    super.key,
    this.apiClient,
    this.authService,
    this.pickFilesOverride,
    this.demoIsolatedOverride,
  });

  final AdminApiClient? apiClient;
  final AuthService? authService;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;
  final bool? demoIsolatedOverride;

  @override
  State<AdminPanelApp> createState() => _AdminPanelAppState();
}

class _AdminPanelAppState extends State<AdminPanelApp> {
  late final AdminApiClient _apiClient;
  late final AuthService _authService;
  late final AdminRepository _repository;
  late final AuthViewModel _authViewModel;
  late final ProjectWizardViewModel _wizardViewModel;
  late final PlanDesignerViewModel _planDesignerViewModel;
  late final MonitoringViewModel _monitoringViewModel;
  late final ConfigurationViewModel _configurationViewModel;

  int _selectedIndex = 0;

  bool get _isDemoIsolated =>
      widget.demoIsolatedOverride ?? AuthService.isDemoIsolatedBuild;

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? AdminApiClient();
    _authService = widget.authService ?? AuthService();
    _repository = AdminRepository(
      apiClient: _apiClient,
      authService: _authService,
    );
    _authViewModel = AuthViewModel(
      authService: _authService,
      apiClient: _apiClient,
    );
    _wizardViewModel = ProjectWizardViewModel(repository: _repository);
    _planDesignerViewModel = PlanDesignerViewModel(repository: _repository);
    _monitoringViewModel = MonitoringViewModel(repository: _repository);
    _configurationViewModel = ConfigurationViewModel(repository: _repository);
  }

  @override
  void dispose() {
    if (widget.apiClient == null) {
      _apiClient.dispose();
    }
    super.dispose();
  }

  void _onDestinationSelected(int idx) {
    setState(() => _selectedIndex = idx);
    if (idx == 2) {
      _monitoringViewModel.refreshDashboard();
    } else if (idx == 3) {
      _configurationViewModel.loadSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Web Engine · Control Plane Admin',
      debugShowCheckedModeBanner: false,
      theme: buildAdminTheme(),
      home: ListenableBuilder(
        listenable: _authService,
        builder: (BuildContext context, _) {
          final AdminSession? session = _authService.session;
          if (session == null) {
            return LoginView(
              viewModel: _authViewModel,
              isDemoIsolated: _isDemoIsolated,
            );
          }

          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool useRail = constraints.maxWidth >= 820;
              final Widget body = IndexedStack(
                index: _selectedIndex,
                children: <Widget>[
                  ProjectWizardView(
                    viewModel: _wizardViewModel,
                    pickFilesOverride: widget.pickFilesOverride,
                    onPlanGenerated: (PlanSiteResponse resp) {
                      _planDesignerViewModel.loadPlan(resp);
                      setState(() => _selectedIndex = 1);
                    },
                  ),
                  PlanDesignerView(
                    viewModel: _planDesignerViewModel,
                    onGoToWizard: () => setState(() => _selectedIndex = 0),
                    onSiteBuilt: (_) {
                      _monitoringViewModel.refreshDashboard();
                    },
                  ),
                  MonitoringDashboardView(
                    viewModel: _monitoringViewModel,
                  ),
                  ConfigurationView(
                    viewModel: _configurationViewModel,
                  ),
                ],
              );

              return Scaffold(
                appBar: AppBar(
                  backgroundColor: AdminColors.surface,
                  title: Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      const Text(
                        'AI Web Engine · Control Plane',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      AdminTagChip(
                        label: session.demoMode
                            ? 'Modo Demo Offline (Red Aislada)'
                            : 'Live FastAPI (GCP Host Principal)',
                        color: session.demoMode ? AdminColors.warning : AdminColors.accent,
                      ),
                    ],
                  ),
                  actions: <Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: Text(
                          session.adminEmail,
                          style: const TextStyle(
                            color: AdminColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('sign_out_button'),
                      tooltip: 'Cerrar sesión',
                      onPressed: _authViewModel.signOut,
                      icon: const Icon(Icons.logout),
                    ),
                  ],
                ),
                body: useRail
                    ? Row(
                        children: <Widget>[
                          NavigationRail(
                            backgroundColor: AdminColors.surface,
                            selectedIndex: _selectedIndex,
                            labelType: NavigationRailLabelType.all,
                            onDestinationSelected: _onDestinationSelected,
                            destinations: const <NavigationRailDestination>[
                              NavigationRailDestination(
                                icon: Icon(Icons.add_box_outlined),
                                selectedIcon: Icon(Icons.add_box),
                                label: Text('Crear Proyecto'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.architecture_outlined),
                                selectedIcon: Icon(Icons.architecture),
                                label: Text('Revisar Plan'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.monitor_heart_outlined),
                                selectedIcon: Icon(Icons.monitor_heart),
                                label: Text('Monitor'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.security_outlined),
                                selectedIcon: Icon(Icons.security),
                                label: Text('Configuración'),
                              ),
                            ],
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(child: body),
                        ],
                      )
                    : body,
                bottomNavigationBar: useRail
                    ? null
                    : NavigationBar(
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: _onDestinationSelected,
                        destinations: const <NavigationDestination>[
                          NavigationDestination(
                            icon: Icon(Icons.add_box_outlined),
                            label: 'Crear Proyecto',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.architecture_outlined),
                            label: 'Revisar Plan',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.monitor_heart_outlined),
                            label: 'Monitor',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.security_outlined),
                            label: 'Configuración',
                          ),
                        ],
                      ),
              );
            },
          );
        },
      ),
    );
  }
}
