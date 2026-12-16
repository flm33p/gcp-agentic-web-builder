import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/app.dart';
import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/ui/core/theme/admin_theme.dart';
import 'package:admin_panel/ui/core/utils/picked_local_file.dart';
import 'package:admin_panel/ui/core/widgets/admin_widgets.dart';
import 'package:admin_panel/ui/features/configuration/view_models/configuration_view_model.dart';
import 'package:admin_panel/ui/features/configuration/views/configuration_view.dart';
import 'package:admin_panel/ui/features/monitoring/view_models/monitoring_view_model.dart';
import 'package:admin_panel/ui/features/monitoring/views/monitoring_dashboard_view.dart';
import 'package:admin_panel/ui/features/project_wizard/view_models/project_wizard_view_model.dart';
import 'package:admin_panel/ui/features/project_wizard/views/project_wizard_view.dart';
import 'package:admin_panel/ui/features/project_wizard/widgets/harness_live_console.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _makeTestGoogleJwt({String email = 'admin@flm33p.com'}) {
  final String h = base64UrlEncode(utf8.encode('{"alg":"RS256"}')).replaceAll('=', '');
  final String p = base64UrlEncode(
    utf8.encode(jsonEncode(<String, dynamic>{'email': email, 'name': 'Admin'})),
  ).replaceAll('=', '');
  return '$h.$p.sig';
}

void main() {
  testWidgets(
      'AdminPanelApp 5-tab Unified v3 E2E flow: Login -> Estudio 4 Bloques + SSE -> Revisar Planes -> Mis Sitios Web (Versiones/Catálogo) -> Monitor -> Configuración',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      AdminPanelApp(
        demoIsolatedOverride: true,
        pickFilesOverride: () async => <PickedLocalFile>[
          PickedLocalFile(
            name: 'demo-architecture.mp4',
            mimeType: 'video/mp4',
            bytes: Uint8List.fromList(<int>[0, 1, 2, 3, 4]),
          ),
          PickedLocalFile(
            name: 'notas.md',
            mimeType: 'text/markdown',
            bytes: Uint8List.fromList(utf8.encode('# Notas técnicas')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 1. Isolated Demo login
    expect(find.byKey(const Key('login_demo_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('login_demo_button')));
    await tester.pumpAndSettle();

    // Verify 5 navigation tabs preserved in exact order (Mis Sitios Web first)
    for (int i = 0; i < 5; i++) {
      expect(find.byKey(Key('nav_tab_$i')), findsOneWidget);
    }
    expect(find.byKey(const Key('site_card_portfolio')), findsOneWidget);

    // 2. Navigate to Crear Proyecto (Estudio Unificado preloads 1. Portfolio in Demo mode)
    await tester.tap(find.text('Crear Proyecto'));
    await tester.pumpAndSettle();
    final ChoiceChip demoDefaultChip = tester.widget<ChoiceChip>(
      find.byKey(const Key('template_portfolio')),
    );
    expect(demoDefaultChip.selected, isTrue);

    await tester.tap(find.byKey(const Key('template_empty')));
    await tester.pumpAndSettle();
    final ChoiceChip emptyChip = tester.widget<ChoiceChip>(
      find.byKey(const Key('template_empty')),
    );
    expect(emptyChip.selected, isTrue);

    await tester.tap(find.byKey(const Key('template_portfolio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_site_id')), findsOneWidget);
    expect(find.byKey(const Key('wizard_general_instructions')), findsOneWidget);
    expect(find.byKey(const Key('wizard_goal_expand_button')), findsOneWidget);
    expect(find.byKey(const Key('theme_preset_obsidian')), findsOneWidget);
    expect(find.byKey(const Key('create_custom_style_button')), findsOneWidget);
    expect(find.byKey(const Key('show_theme_selector_switch')), findsOneWidget);
    expect(find.byKey(const Key('wizard_creation_connection_dropdown')), findsOneWidget);

    // Add repeatable special section in Block 4
    await tester.ensureVisible(find.byKey(const Key('add_section_evaluator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_section_evaluator')));
    await tester.pumpAndSettle();

    // Save draft (0 tokens)
    await tester.ensureVisible(find.byKey(const Key('save_draft_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_draft_button')));
    await tester.pumpAndSettle();

    // Execute SSE Harness -> publishes and shows console
    await tester.ensureVisible(find.byKey(const Key('run_harness_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('run_harness_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('harness_live_console')), findsOneWidget);
    expect(find.byKey(const Key('apply_config_no_ai_button')), findsOneWidget);

    // 3. Revisar Planes lists saved/published plans and can reopen in Editor
    await tester.tap(find.text('Revisar Planes'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('refresh_plans_button')), findsOneWidget);

    // 4. Mis Sitios Web has simplified actions (Editar Web, Editar Plan, ⋮) + 5-tab Unified Editor
    await tester.tap(find.text('Mis Sitios Web'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('site_card_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('edit_web_site_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('reopen_plan_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('more_actions_site_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('site_theme_selector_tick_portfolio')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('edit_web_site_portfolio')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit_web_site_portfolio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('site_editor_dialog_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('site_editor_tab_ai')), findsOneWidget);
    expect(find.byKey(const Key('site_editor_tab_content')), findsOneWidget);
    expect(find.byKey(const Key('site_editor_tab_catalog')), findsOneWidget);
    expect(find.byKey(const Key('site_editor_tab_versions')), findsOneWidget);
    expect(find.byKey(const Key('site_editor_tab_spec')), findsOneWidget);
    await tester.tap(find.byKey(const Key('site_editor_close_button')));
    await tester.pumpAndSettle();

    // 5. Monitor & Configuración remain operational
    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chaos_trigger_button')), findsOneWidget);

    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('config_role_card_creation')), findsOneWidget);
  });

  testWidgets(
      'Smart capability blocking in live Google OIDC mode disables AI run and navigates to Configuración',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final MockClient mockHttp = MockClient((http.Request request) async {
      if (request.url.path == '/api/v1/admin/settings') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'settings': const AdminSettingsPayload().toJson(),
            'connections': <dynamic>[],
            'secrets': <Map<String, dynamic>>[],
            'readiness': <String, dynamic>{
              'creation_ready': false,
              'creation_connections_count': 0,
              'creation_missing': <String>['CONNECTION_CREATION'],
              'web_ready': false,
              'web_connections_count': 0,
              'rag_ready': false,
              'rag_missing': <String>[],
              'decision_ready': false,
              'decision_connections_count': 0,
              'decision_missing': <String>[],
              'public_base_domain': 'flm33p.com',
            },
            'purged_expired_keys': <String>[],
            'updated_at': '2026-11-23T12:00:00Z',
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/admin/styles') {
        return http.Response(
          jsonEncode(<String, dynamic>{'styles': <dynamic>[], 'total': 0}),
          200,
        );
      }
      if (request.url.path == '/api/v1/admin/plans') {
        return http.Response(
          jsonEncode(<String, dynamic>{'plans': <dynamic>[], 'total': 0}),
          200,
        );
      }
      if (request.url.path == '/api/v1/admin/sites') {
        return http.Response(
          jsonEncode(<String, dynamic>{'sites': <dynamic>[], 'total': 0}),
          200,
        );
      }
      if (request.url.path == '/health') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'status': 'ok',
            'environment': 'test',
            'use_vertex_ai': false,
            'providers': <dynamic>[],
            'control_plane_quota': <String, dynamic>{
              'plane': 'control_plane',
              'total_requests': 0,
            },
            'data_plane_quota': <String, dynamic>{
              'plane': 'data_plane',
              'total_requests': 0,
            },
            'timestamp': '2026-11-23T12:00:00Z',
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final AuthService liveAuth =
        AuthService(initialBaseUrl: 'https://api.example.test');
    liveAuth.signInWithGoogleIdToken(
      backendBaseUrl: 'https://api.example.test',
      idToken: _makeTestGoogleJwt(),
    );

    await tester.pumpWidget(
      AdminPanelApp(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: liveAuth,
        demoIsolatedOverride: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Crear Proyecto'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wizard_blocking_banner')), findsOneWidget);
    expect(find.byKey(const Key('wizard_go_to_config_button')), findsOneWidget);

    final FilledButton runButton = tester.widget<FilledButton>(
      find.byKey(const Key('run_harness_button')),
    );
    expect(runButton.onPressed, isNull);

    await tester.tap(find.byKey(const Key('wizard_go_to_config_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('config_role_card_creation')), findsOneWidget);
  });

  testWidgets(
      'Private AdminPanelApp login uses Google OIDC without static Bearer Token or Demo button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const AdminPanelApp(demoIsolatedOverride: false),
    );

    expect(find.byKey(const Key('login_google_button')), findsOneWidget);
    expect(find.byKey(const Key('login_local_dev_expansion')), findsOneWidget);
    expect(find.byKey(const Key('login_demo_button')), findsNothing);
    expect(find.byKey(const Key('login_bearer_token')), findsNothing);
    expect(find.text('Bearer Token'), findsNothing);
  });

  testWidgets(
      'AdminSecretTextField masks secret display via MaskedSecretController without obscureText password input',
      (WidgetTester tester) async {
    final MaskedSecretController controller =
        MaskedSecretController(text: '123456:SECRET');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminSecretTextField(
            fieldKey: const Key('test_secret_field'),
            controller: controller,
            labelText: 'Telegram Bot Token',
          ),
        ),
      ),
    );

    final TextField tf = tester.widget<TextField>(
      find.byKey(const Key('test_secret_field')),
    );
    expect(tf.obscureText, isFalse);
    expect(tf.autofillHints, isNull);
    expect(tf.autocorrect, isFalse);

    final TextSpan maskedSpan = controller.buildTextSpan(
      context: tester.element(find.byKey(const Key('test_secret_field'))),
      withComposing: false,
    );
    expect(maskedSpan.toPlainText(), '\u2022' * '123456:SECRET'.length);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();
    expect(controller.isObscured, isFalse);
    final TextSpan plainSpan = controller.buildTextSpan(
      context: tester.element(find.byKey(const Key('test_secret_field'))),
      withComposing: false,
    );
    expect(plainSpan.toPlainText(), '123456:SECRET');
  });

  testWidgets(
      'Single admin-panel image switches to Demo mode at runtime via GET /auth/config panel_mode',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final MockClient mockHttp = MockClient((http.Request request) async {
      if (request.url.path == '/auth/config') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'panel_mode': 'demo_isolated',
            'google_oauth_client_id': '',
            'same_origin_proxy': true,
            'oidc_required': false,
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    await tester.pumpWidget(
      AdminPanelApp(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: AuthService(initialBaseUrl: 'https://builder.example.test'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_demo_button')), findsOneWidget);
    expect(find.byKey(const Key('login_google_button')), findsNothing);
  });

  testWidgets(
      'HarnessLiveConsole filters heartbeat spam, shows live streaming card & connection chip, and omits 0 tok · 0 ms',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now().toUtc();
    final List<HarnessTraceEvent> events = <HarnessTraceEvent>[
      HarnessTraceEvent(
        eventId: 'e1',
        runId: 'run-1',
        seq: 1,
        kind: HarnessEventKind.toolCall,
        stepIndex: 3,
        stepName: 'design_layout_and_free_blocks',
        message: 'Invocando LLM de Creación (harness-design)...',
        provider: 'byok_openai_compatible',
        modelName: 'qwen3.8-flash',
        timestamp: now,
      ),
      HarnessTraceEvent(
        eventId: 'e2',
        runId: 'run-1',
        seq: 2,
        kind: HarnessEventKind.heartbeat,
        stepIndex: 3,
        stepName: 'design_layout_and_free_blocks',
        message: 'Heartbeat SSE activo durante operación LLM.',
        timestamp: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HarnessLiveConsole(
            events: events,
            isRunning: true,
            currentStep: 3,
            totalSteps: 7,
            inputTokens: 492,
            outputTokens: 471,
            elapsedSeconds: 42,
            liveStreamPhase: 'generating',
            liveStreamWidgetId: 'harness-design',
            liveStreamModel: 'qwen3.8-flash',
            liveStreamOutputTokens: 1450,
            liveStreamThinkingTokens: 320,
            liveStreamTokPerSec: 118.4,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('harness_live_console')), findsOneWidget);
    expect(find.byKey(const Key('harness_connection_chip')), findsOneWidget);
    expect(find.textContaining('Conexión activa · 42s'), findsOneWidget);
    expect(find.byKey(const Key('harness_live_activity_card')), findsOneWidget);
    expect(find.text('Generando respuesta…'), findsOneWidget);
    expect(find.textContaining('~1450 tok salida'), findsOneWidget);
    expect(find.textContaining('118.4 tok/s'), findsOneWidget);

    // Heartbeat rows and 0 tok · 0 ms noise must be suppressed
    expect(find.textContaining('Heartbeat SSE activo'), findsNothing);
    expect(find.textContaining('0 tok · 0 ms'), findsNothing);
    expect(find.text('byok_openai_compatible/qwen3.8-flash'), findsOneWidget);
  });

  testWidgets(
      'ProjectWizardView shows probe feedback below Block 3 (dismissible) and run errors below Actions without opening console',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService(initialBaseUrl: 'https://api.example.test')
      ..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final ProjectWizardViewModel vm = ProjectWizardViewModel(repository: repo);
    addTearDown(vm.dispose);
    await vm.refreshReadiness();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProjectWizardView(
            viewModel: vm,
            onNavigateToConfiguration: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Trigger Block 3 decision probe -> appears below Block 3, NOT in console
    await tester.ensureVisible(find.text('Probar Decisiones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Probar Decisiones'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wizard_feedback_block3')), findsOneWidget);
    expect(find.byKey(const Key('harness_live_console')), findsNothing);

    // Dismiss Block 3 banner
    final Finder closeInBlock3 = find.descendant(
      of: find.byKey(const Key('wizard_feedback_block3')),
      matching: find.byIcon(Icons.close),
    );
    await tester.tap(closeInBlock3);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_feedback_block3')), findsNothing);

    // Trigger runHarness validation error (empty site_id/title on 'empty' template)
    await tester.ensureVisible(find.byKey(const Key('run_harness_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('run_harness_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wizard_feedback_actions')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('wizard_feedback_actions')),
        matching: find.textContaining('Sitio ID'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'ConfigurationView renders section feedback directly below Integrations and Creation cards',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService(initialBaseUrl: '')..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final ConfigurationViewModel vm = ConfigurationViewModel(repository: repo);
    addTearDown(vm.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConfigurationView(viewModel: vm),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tapping Guardar Token with empty/short token triggers error below Integrations card
    await tester.ensureVisible(find.byKey(const Key('github_save_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('github_save_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('config_feedback_integrations')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('config_feedback_integrations')),
        matching: find.textContaining('al menos 4 caracteres'),
      ),
      findsOneWidget,
    );

    // Creating a Creation connection triggers success below Creation card
    await vm.createConnection(
      const UpsertConnectionRequest(
        name: 'Local Qwen',
        role: ConnectionRole.creation,
        provider: 'byok_openai_compatible',
        endpointUrl: 'http://127.0.0.1:8081/v1',
        apiKey: 'local-key',
        modelName: 'qwen3.8-flash',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('config_feedback_creation')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('config_feedback_creation')),
        matching: find.textContaining('Local Qwen'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('VisualEffectsSelector toggles off/auto/custom modes and selects effects',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService(initialBaseUrl: '')..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final ProjectWizardViewModel vm = ProjectWizardViewModel(repository: repo);
    addTearDown(vm.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProjectWizardView(
              viewModel: vm,
              onNavigateToConfiguration: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(vm.visualEffectsMode, VisualEffectsMode.auto);
    await tester.ensureVisible(find.byKey(const Key('visual_effects_toggle_header')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('visual_effects_toggle_header')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('fx_mode_custom')));
    await tester.pumpAndSettle();
    expect(vm.visualEffectsMode, VisualEffectsMode.custom);

    await tester.tap(find.byKey(const Key('fx_check_blur-text')));
    await tester.pumpAndSettle();
    expect(vm.enabledVisualEffects, contains('blur-text'));

    await tester.tap(find.byKey(const Key('fx_mode_off')));
    await tester.pumpAndSettle();
    expect(vm.visualEffectsMode, VisualEffectsMode.off);
  });

  testWidgets(
      'MonitoringDashboardView clarifies RAM /health quotas and omits Salud de Motores IA card',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService(initialBaseUrl: '')..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final MonitoringViewModel vm = MonitoringViewModel(repository: repo);
    addTearDown(vm.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MonitoringDashboardView(viewModel: vm),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('En RAM de esta instancia (/health, se reinicia al escalar a 0)'),
      findsNWidgets(2),
    );
    expect(find.text('Salud de Motores IA y Circuit Breakers'), findsNothing);
  });

  testWidgets(
      'ProjectWizardView Bloque 3 supports up to 3 Web/RAG connections and Probar Conexión Web button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService(initialBaseUrl: '')..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final ProjectWizardViewModel vm = ProjectWizardViewModel(repository: repo);
    addTearDown(vm.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProjectWizardView(
              viewModel: vm,
              onNavigateToConfiguration: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wizard_probe_web_button')), findsOneWidget);
    expect(find.text('Probar Conexión Web'), findsOneWidget);
    expect(find.byKey(const Key('wizard_add_web_connection_button')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('wizard_add_web_connection_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wizard_add_web_connection_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_web_connection_dropdown_1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('wizard_add_web_connection_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_web_connection_dropdown_2')), findsOneWidget);
    expect(find.byKey(const Key('wizard_add_web_connection_button')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('wizard_probe_web_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wizard_probe_web_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_feedback_block3')), findsOneWidget);
  });

  testWidgets(
      'AdminPanelApp defaults to ThemeMode.system and toggles between Vercel Stark (Dark) and Swiss Paper (Light)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService(initialBaseUrl: '')..signInDemo();
    final AdminThemeController themeController =
        AdminThemeController(initialMode: ThemeMode.system);
    addTearDown(themeController.dispose);

    await tester.pumpWidget(
      AdminPanelApp(
        authService: auth,
        themeController: themeController,
        demoIsolatedOverride: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(themeController.themeMode, ThemeMode.system);
    final Finder toggleFinder = find.byKey(const Key('theme_mode_toggle_button'));
    expect(toggleFinder, findsOneWidget);

    final BuildContext beforeCtx = tester.element(toggleFinder);
    final Brightness initialBrightness = AdminColors.of(beforeCtx).brightness;

    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();

    final BuildContext afterFirstCtx = tester.element(toggleFinder);
    final AdminPalette afterFirst = AdminColors.of(afterFirstCtx);
    expect(afterFirst.brightness, isNot(initialBrightness));
    expect(
      afterFirst.background,
      afterFirst.isDark
          ? AdminPalette.vercelDark.background
          : AdminPalette.swissLight.background,
    );

    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();

    final BuildContext afterSecondCtx = tester.element(toggleFinder);
    final AdminPalette afterSecond = AdminColors.of(afterSecondCtx);
    expect(afterSecond.brightness, initialBrightness);
    expect(
      afterSecond.primary,
      afterSecond.isDark
          ? AdminPalette.vercelDark.primary
          : AdminPalette.swissLight.primary,
    );
  });
}
