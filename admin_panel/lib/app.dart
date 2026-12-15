import 'package:flutter/material.dart';

import 'data/models/openapi_models.dart';
import 'data/repositories/admin_repository.dart';
import 'data/services/admin_api_client.dart';
import 'data/services/auth_service.dart';
import 'ui/core/theme/admin_theme.dart';
import 'ui/core/utils/picked_local_file.dart';
import 'ui/core/widgets/admin_widgets.dart';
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
import 'ui/features/sites/view_models/sites_view_model.dart';
import 'ui/features/sites/views/sites_view.dart';

/// Root Flutter Web Admin SPA wiring MVVM dependencies and 5-tab Obsidian Studio navigation.
class AdminPanelApp extends StatefulWidget {
  const AdminPanelApp({
    super.key,
    this.apiClient,
    this.authService,
    this.pickFilesOverride,
    this.googleIdTokenProviderOverride,
    this.demoIsolatedOverride,
  });

  final AdminApiClient? apiClient;
  final AuthService? authService;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;
  final Future<String> Function(String clientId)? googleIdTokenProviderOverride;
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
  late final SitesViewModel _sitesViewModel;
  late final MonitoringViewModel _monitoringViewModel;
  late final ConfigurationViewModel _configurationViewModel;

  int _selectedIndex = 0;
  bool _wasAuthenticated = false;

  static const List<({String label, IconData icon, IconData selectedIcon})>
      _navDestinations =
      <({String label, IconData icon, IconData selectedIcon})>[
    (
      label: 'Crear Proyecto',
      icon: Icons.add_box_outlined,
      selectedIcon: Icons.add_box,
    ),
    (
      label: 'Revisar Planes',
      icon: Icons.architecture_outlined,
      selectedIcon: Icons.architecture,
    ),
    (
      label: 'Mis Sitios Web',
      icon: Icons.public_outlined,
      selectedIcon: Icons.public,
    ),
    (
      label: 'Monitor',
      icon: Icons.monitor_heart_outlined,
      selectedIcon: Icons.monitor_heart,
    ),
    (
      label: 'Configuración',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune,
    ),
  ];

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
      googleIdTokenProvider: widget.googleIdTokenProviderOverride,
    );
    _wizardViewModel = ProjectWizardViewModel(repository: _repository);
    _planDesignerViewModel = PlanDesignerViewModel(repository: _repository);
    _sitesViewModel = SitesViewModel(repository: _repository);
    _monitoringViewModel = MonitoringViewModel(repository: _repository);
    _configurationViewModel = ConfigurationViewModel(repository: _repository);

    _wasAuthenticated = _authService.isAuthenticated;
    if (_wasAuthenticated && (_authService.session?.demoMode ?? false)) {
      _wizardViewModel.applyDemoDefaultTemplate();
    }
    _authService.addListener(_onAuthChanged);
  }

  void _onAuthChanged() {
    final bool isNowAuthenticated = _authService.isAuthenticated;
    if (isNowAuthenticated &&
        !_wasAuthenticated &&
        (_authService.session?.demoMode ?? false)) {
      _wizardViewModel.applyDemoDefaultTemplate();
    }
    if (!isNowAuthenticated && _wasAuthenticated) {
      _selectedIndex = 0;
    }
    _wasAuthenticated = isNowAuthenticated;
  }

  @override
  void dispose() {
    _authService.removeListener(_onAuthChanged);
    _wizardViewModel.dispose();
    _planDesignerViewModel.dispose();
    _sitesViewModel.dispose();
    _monitoringViewModel.dispose();
    _configurationViewModel.dispose();
    _authViewModel.dispose();
    _repository.dispose();
    if (widget.authService == null) {
      _authService.dispose();
    }
    if (widget.apiClient == null) {
      _apiClient.dispose();
    }
    super.dispose();
  }

  void _onDestinationSelected(int idx) {
    setState(() => _selectedIndex = idx);
    switch (idx) {
      case 0:
        _wizardViewModel.refreshReadiness();
      case 1:
        _planDesignerViewModel.loadPlans();
      case 2:
        _sitesViewModel.loadSites();
      case 3:
        _monitoringViewModel.refreshDashboard();
      case 4:
        _configurationViewModel.loadSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Web Engine Studio · Control Plane',
      debugShowCheckedModeBanner: false,
      theme: buildAdminTheme(),
      home: ListenableBuilder(
        listenable: _authService,
        builder: (BuildContext context, _) {
          final AdminSession? session = _authService.session;
          if (session == null) {
            return LoginView(
              viewModel: _authViewModel,
              isDemoIsolated: widget.demoIsolatedOverride,
            );
          }

          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool useSidebar = constraints.maxWidth >= 900;
              final Widget body = AdminStudioBackdrop(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: <Widget>[
                    ProjectWizardView(
                      viewModel: _wizardViewModel,
                      pickFilesOverride: widget.pickFilesOverride,
                      onNavigateToConfiguration: () =>
                          _onDestinationSelected(4),
                      onNavigateToPlans: () => _onDestinationSelected(1),
                      onSitePublished: () {
                        _sitesViewModel.loadSites();
                        _planDesignerViewModel.loadPlans();
                        _monitoringViewModel.refreshDashboard();
                      },
                    ),
                    PlanDesignerView(
                      viewModel: _planDesignerViewModel,
                      onNavigateToWizard: () => _onDestinationSelected(0),
                      onOpenInEditor: (
                        SiteBlueprint bp, {
                        String? resumeRunId,
                        int? resumeStep,
                        bool hasPublishedSite = false,
                      }) async {
                        await _wizardViewModel.loadBlueprintForEditing(
                          bp,
                          resumeRunId: resumeRunId,
                          resumeStep: resumeStep,
                          hasPublishedSite: hasPublishedSite,
                        );
                        if (mounted) {
                          _onDestinationSelected(0);
                        }
                      },
                    ),
                    SitesView(
                      viewModel: _sitesViewModel,
                      pickFilesOverride: widget.pickFilesOverride,
                      onGoToWizard: () => _onDestinationSelected(0),
                      onReopenPlan: (SiteSummary site) async {
                        final SiteBlueprint? bp =
                            await _sitesViewModel.fetchBlueprintForSite(site);
                        if (bp != null) {
                          await _wizardViewModel.loadBlueprintForEditing(
                            bp,
                            hasPublishedSite:
                                site.status == SiteStatus.published,
                          );
                          if (mounted) {
                            _onDestinationSelected(0);
                          }
                        }
                      },
                    ),
                    MonitoringDashboardView(
                      viewModel: _monitoringViewModel,
                    ),
                    ConfigurationView(
                      viewModel: _configurationViewModel,
                    ),
                  ],
                ),
              );

              return Scaffold(
                appBar: AppBar(
                  toolbarHeight: 58,
                  bottom: const PreferredSize(
                    preferredSize: Size.fromHeight(1),
                    child: Divider(height: 1),
                  ),
                  title: Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      const AdminBrandMark(),
                      AdminTagChip(
                        label: session.demoMode
                            ? 'Modo Demo (builder.)'
                            : 'Control Plane (studio.)',
                        color: session.demoMode
                            ? AdminColors.warning
                            : AdminColors.accent,
                      ),
                    ],
                  ),
                  actions: <Widget>[
                    if (constraints.maxWidth >= 680)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            AdminInitialsAvatar(
                              label: session.adminEmail,
                              size: 28,
                              colorOverride: AdminColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              session.adminEmail,
                              style: const TextStyle(
                                color: AdminColors.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    IconButton(
                      key: const Key('sign_out_button'),
                      tooltip: 'Cerrar sesión',
                      onPressed: _authViewModel.signOut,
                      icon: const Icon(Icons.logout, size: 19),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
                body: useSidebar
                    ? Row(
                        children: <Widget>[
                          _StudioSidebar(
                            selectedIndex: _selectedIndex,
                            destinations: _navDestinations,
                            onSelected: _onDestinationSelected,
                          ),
                          const VerticalDivider(width: 1),
                          Expanded(child: body),
                        ],
                      )
                    : body,
                bottomNavigationBar: useSidebar
                    ? null
                    : NavigationBar(
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: _onDestinationSelected,
                        destinations: <NavigationDestination>[
                          for (int i = 0; i < _navDestinations.length; i++)
                            NavigationDestination(
                              key: Key('nav_tab_$i'),
                              icon: Icon(_navDestinations[i].icon),
                              selectedIcon:
                                  Icon(_navDestinations[i].selectedIcon),
                              label: _navDestinations[i].label,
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

class _StudioSidebar extends StatelessWidget {
  const _StudioSidebar({
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<({String label, IconData icon, IconData selectedIcon})>
      destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 224,
      color: const Color(0xFF141820),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              'WORKSPACE',
              style: TextStyle(
                color: AdminColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < destinations.length; i++) ...<Widget>[
            _SidebarNavItem(
              itemKey: Key('nav_tab_$i'),
              label: destinations[i].label,
              icon: selectedIndex == i
                  ? destinations[i].selectedIcon
                  : destinations[i].icon,
              selected: selectedIndex == i,
              onTap: () => onSelected(i),
            ),
            const SizedBox(height: 4),
          ],
          const Spacer(),
          const Divider(),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'Arquitectura \$0/mes · Firestore AES-256-GCM + Cloud Run',
              style: TextStyle(
                color: AdminColors.textMuted,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.itemKey,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final Key itemKey;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: itemKey,
      color: selected ? AdminColors.surfaceHighlight : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AdminColors.primary : Colors.transparent,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                icon,
                size: 18,
                color: selected
                    ? AdminColors.primarySoft
                    : AdminColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? AdminColors.textPrimary
                        : AdminColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
