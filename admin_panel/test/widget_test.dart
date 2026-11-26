import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/app.dart';
import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/ui/core/utils/picked_local_file.dart';
import 'package:admin_panel/ui/core/widgets/admin_widgets.dart';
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

    // Verify 5 navigation tabs preserved in exact order
    for (int i = 0; i < 5; i++) {
      expect(find.byKey(Key('nav_tab_$i')), findsOneWidget);
    }

    // 2. Estudio Unificado loads with 0. Vacío by default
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

    // 4. Mis Sitios Web supports Version History, Theme Selector toggle & Live Catalog Editor
    await tester.tap(find.text('Mis Sitios Web'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('site_card_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('versions_site_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('catalog_site_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('site_theme_selector_tick_portfolio')), findsOneWidget);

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
}
