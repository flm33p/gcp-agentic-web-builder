import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/app.dart';
import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/ui/core/utils/picked_local_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
      'AdminPanelApp 5-tab E2E flow: Login -> Crear Proyecto -> Revisar Planes -> Mis Sitios Web -> Monitor -> Configuración',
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
            name: 'cv-cloud-architect.pdf',
            mimeType: 'application/pdf',
            bytes: Uint8List.fromList(utf8.encode('%PDF-1.4\nCloud CV')),
          ),
          PickedLocalFile(
            name: 'notas.md',
            mimeType: 'text/markdown',
            bytes: Uint8List.fromList(utf8.encode('# Notas técnicas')),
          ),
        ],
        referencePickFilesOverride: () async => <PickedLocalFile>[
          PickedLocalFile(
            name: 'rubrica-portatiles.csv',
            mimeType: 'text/csv',
            bytes: Uint8List.fromList(utf8.encode('modelo,gpu,ram\nPro,RTX,32')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 1. Isolated Demo login (builder.) renders ONLY the Demo button
    expect(find.text('AI Web & Portfolio Engine'), findsOneWidget);
    expect(find.byKey(const Key('login_demo_button')), findsOneWidget);
    expect(find.byKey(const Key('login_backend_url')), findsNothing);
    expect(find.byKey(const Key('login_bearer_token')), findsNothing);
    expect(find.byKey(const Key('login_submit_button')), findsNothing);
    await tester.tap(find.byKey(const Key('login_demo_button')));
    await tester.pumpAndSettle();

    // Verify 5 navigation tabs in exact order
    expect(find.byKey(const Key('nav_tab_0')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_1')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_2')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_3')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_4')), findsOneWidget);

    // 2. Crear Proyecto loads with 0. Vacío by default and hides subdomain under gcp_primary
    final ChoiceChip emptyChip = tester.widget<ChoiceChip>(
      find.byKey(const Key('template_empty')),
    );
    expect(emptyChip.selected, isTrue);
    expect(find.byKey(const Key('wizard_subdomain')), findsNothing);
    expect(find.byKey(const Key('wizard_gcp_path_info')), findsOneWidget);

    // Selecting portfolio (hybrid_load_balanced) reveals mandatory subdomain field
    await tester.tap(find.byKey(const Key('template_portfolio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_subdomain')), findsOneWidget);

    // Select laptop-comparator (gcp_primary) -> subdomain hides again
    await tester.tap(find.byKey(const Key('template_laptop-comparator')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_subdomain')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('pick_files_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_files_button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Se mostrará automáticamente en MediaGalleryIsland de la web'),
      findsOneWidget,
    );
    expect(find.text('demo-architecture.mp4'), findsOneWidget);
    expect(find.text('cv-cloud-architect.pdf'), findsOneWidget);
    expect(find.text('notas.md'), findsOneWidget);

    expect(find.byKey(const Key('wizard_creation_connection_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('wizard_decision_connection_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('wizard_visitor_rate_limit_input')), findsOneWidget);
    expect(find.byKey(const Key('wizard_guardrail_connection_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('wizard_planner_effort_dropdown')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('wizard_probe_planner_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wizard_probe_planner_button')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('generate_plan_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('generate_plan_button')));
    await tester.pumpAndSettle();

    // 3. Revisar Planes opens with persisted plans list, editable purpose, simplified Evaluator
    expect(find.byKey(const Key('persisted_plans_card')), findsOneWidget);
    expect(find.byKey(const Key('theme_preview_card')), findsOneWidget);
    expect(find.byKey(const Key('section_purpose_sec-decision')), findsOneWidget);
    expect(find.byKey(const Key('provider_selector_system1-evaluator')), findsOneWidget);
    expect(find.byKey(const Key('model_selector_system1-evaluator')), findsOneWidget);
    expect(find.byKey(const Key('effort_selector_system1-evaluator')), findsNothing);
    expect(find.byKey(const Key('engine_selector_system1-evaluator')), findsNothing);
    expect(find.textContaining('BYOK'), findsNothing);

    await tester.ensureVisible(
      find.byKey(const Key('section_purpose_sec-decision')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('section_purpose_sec-decision')),
      'Evaluar portátiles por GPU, RAM y pantalla OLED.',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('attach_ref_files_sec-decision')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('attach_ref_files_sec-decision')));
    await tester.pumpAndSettle();
    expect(find.text('rubrica-portatiles.csv'), findsOneWidget);

    // Collapsed "Avanzado" accordion expands on tap to reveal decision questions
    expect(find.text('overall_fit'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('evaluator_advanced_sec-decision')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('evaluator_advanced_sec-decision')));
    await tester.pumpAndSettle();
    expect(find.text('overall_fit'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('theme_chip_terminal')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme_chip_terminal')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('theme_live_canvas_terminal')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('approve_and_build_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('approve_and_build_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Publicado: spec-laptop-comparator-v1'), findsOneWidget);

    // 4. Switch to Mis Sitios Web and test root tick, maintenance switch, zip, reopen plan
    await tester.tap(find.text('Mis Sitios Web'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('root_portfolio_banner')), findsOneWidget);
    expect(find.byKey(const Key('site_card_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('site_card_laptop-comparator')), findsOneWidget);
    expect(find.byKey(const Key('site_url_portfolio_0')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('export_zip_laptop-comparator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export_zip_laptop-comparator')));
    await tester.pumpAndSettle();
    expect(find.textContaining('laptop-comparator-site.zip'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('site_root_tick_repo-landing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('site_root_tick_repo-landing')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Portfolio raíz en https://flm33p.com'), findsOneWidget);

    // 5. Switch to Monitor and verify clean view WITHOUT Sitios Gestionados
    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();

    expect(find.text('Monitor Operativo y Resiliencia'), findsOneWidget);
    expect(find.textContaining('Sitios Gestionados'), findsNothing);
    expect(find.byKey(const Key('chaos_trigger_button')), findsOneWidget);

    // 6. Switch to Configuración and verify 4 clean sections without global save, defaults, or masked values
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('config_role_card_creation')), findsOneWidget);
    expect(find.byKey(const Key('config_role_card_web')), findsOneWidget);
    expect(find.byKey(const Key('config_role_card_decision')), findsOneWidget);
    expect(find.byKey(const Key('config_integrations_card')), findsOneWidget);
    expect(find.byKey(const Key('telegram_unified_card')), findsOneWidget);

    expect(find.text('Sincronizar Bóveda'), findsNothing);
    expect(find.text('Guardar Configuración Global'), findsNothing);
    expect(find.textContaining('Ollama Local'), findsNothing);
    expect(find.byKey(const Key('default_secret_storage_dropdown')), findsNothing);
    expect(find.byKey(const Key('config_isolated_demo_network_locked')), findsNothing);

    await tester.ensureVisible(
      find.byKey(const Key('add_connection_creation')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_connection_creation')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('connection_name_input')),
      'Mi Ollama Creación',
    );
    await tester.tap(find.byKey(const Key('connection_probe_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('connection_model_input')),
      'gemini-4-hydrogen',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('connection_effort_dropdown')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('connection_api_key_input')),
      'AIzaSyConnectionSecret987',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connection_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Mi Ollama Creación'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const Key('telegram_bot_token_input')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('telegram_bot_token_input')),
      '123456:ABC-DEF',
    );
    await tester.enterText(
      find.byKey(const Key('telegram_chat_id_input')),
      '-100123456789',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('telegram_save_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('telegram_save_button')));
    await tester.pumpAndSettle();

    final TextField tgTokenField = tester.widget<TextField>(
      find.byKey(const Key('telegram_bot_token_input')),
    );
    expect(tgTokenField.controller?.text, isEmpty);
  });

  testWidgets(
      'Smart capability blocking in live mode disables /plan and navigates to Configuración',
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
    liveAuth.signIn(
      backendBaseUrl: 'https://api.example.test',
      bearerToken: 'secret-token',
      provider: AdminAuthProvider.googleOidc,
      adminEmail: 'admin@flm33p.com',
    );

    await tester.pumpWidget(
      AdminPanelApp(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: liveAuth,
        demoIsolatedOverride: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wizard_blocking_banner')), findsOneWidget);
    expect(find.byKey(const Key('wizard_go_to_config_button')), findsOneWidget);

    final FilledButton generateButton = tester.widget<FilledButton>(
      find.byKey(const Key('generate_plan_button')),
    );
    expect(generateButton.onPressed, isNull);

    await tester.tap(find.byKey(const Key('wizard_go_to_config_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('config_role_card_creation')), findsOneWidget);
  });

  testWidgets(
      'Private AdminPanelApp login shows empty OIDC ID Token field without OAuth selector or Demo button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const AdminPanelApp(demoIsolatedOverride: false),
    );

    expect(find.byKey(const Key('login_backend_url')), findsOneWidget);
    expect(find.byKey(const Key('login_bearer_token')), findsOneWidget);
    expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
    expect(find.byKey(const Key('login_demo_button')), findsNothing);
    expect(find.byKey(const Key('login_oauth_jwt')), findsNothing);
    expect(find.text('OAuth JWT / Firebase'), findsNothing);

    final TextField tokenField = tester.widget<TextField>(
      find.byKey(const Key('login_bearer_token')),
    );
    expect(tokenField.controller?.text, isEmpty);
  });
}
