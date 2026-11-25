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

String _fakeGoogleJwt() {
  final String header = base64Url.encode(
    utf8.encode(jsonEncode(<String, String>{'alg': 'RS256', 'typ': 'JWT'})),
  );
  final String payload = base64Url.encode(
    utf8.encode(
      jsonEncode(<String, Object>{
        'email': 'owner@flm33p.com',
        'name': 'Studio Owner',
      }),
    ),
  );
  return '$header.$payload.sig';
}

void main() {
  testWidgets(
      'AdminPanelApp v3 E2E flow: Demo Login -> Crear Proyecto -> Revisar Planes (Estilos, Fuentes Globales, Catálogo + Lote IA, LaTeX/CV) -> Mis Sitios Web (Catálogo/Fuentes en vivo) -> Monitor -> Configuración',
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
      ),
    );
    await tester.pumpAndSettle();

    // 1. Isolated Demo login (builder.) renders ONLY the Demo button
    expect(find.text('AI Web & Portfolio Engine'), findsOneWidget);
    expect(find.byKey(const Key('login_demo_button')), findsOneWidget);
    expect(find.byKey(const Key('login_google_button')), findsNothing);
    expect(find.byKey(const Key('login_backend_url')), findsNothing);
    await tester.tap(find.byKey(const Key('login_demo_button')));
    await tester.pumpAndSettle();

    // Verify 5 navigation tabs in exact order
    expect(find.byKey(const Key('nav_tab_0')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_1')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_2')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_3')), findsOneWidget);
    expect(find.byKey(const Key('nav_tab_4')), findsOneWidget);

    // 2. Crear Proyecto loads with 0. Vacío, hides subdomain under gcp_primary, has expandable goal + custom styles + show_theme_selector
    final ChoiceChip emptyChip = tester.widget<ChoiceChip>(
      find.byKey(const Key('template_empty')),
    );
    expect(emptyChip.selected, isTrue);
    expect(find.byKey(const Key('wizard_subdomain')), findsNothing);
    expect(find.byKey(const Key('wizard_gcp_path_info')), findsOneWidget);
    expect(find.byKey(const Key('wizard_goal_expand_button')), findsOneWidget);
    expect(find.byKey(const Key('wizard_create_custom_style_button')), findsOneWidget);
    expect(find.byKey(const Key('wizard_show_theme_selector_switch')), findsOneWidget);

    await tester.tap(find.byKey(const Key('template_portfolio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_subdomain')), findsOneWidget);

    await tester.tap(find.byKey(const Key('template_laptop-comparator')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wizard_subdomain')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('pick_files_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick_files_button')));
    await tester.pumpAndSettle();
    expect(find.text('demo-architecture.mp4'), findsOneWidget);
    expect(find.text('cv-cloud-architect.pdf'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('generate_plan_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('generate_plan_button')));
    await tester.pumpAndSettle();

    // 3. Revisar Planes: Unified Global Sources (NO per-section attach_ref_files), Catalog Editor + Batch AI, Custom Styles, show_theme_selector, LaTeX/CV tick
    expect(find.byKey(const Key('persisted_plans_card')), findsOneWidget);
    expect(find.byKey(const Key('theme_preview_card')), findsOneWidget);
    expect(find.byKey(const Key('create_custom_style_button')), findsOneWidget);
    expect(find.byKey(const Key('show_theme_selector_switch')), findsOneWidget);
    expect(find.byKey(const Key('plan_global_sources_card')), findsOneWidget);
    expect(find.byKey(const Key('plan_catalog_editor_panel')), findsOneWidget);
    expect(find.byKey(const Key('attach_ref_files_sec-decision')), findsNothing);
    expect(find.byKey(const Key('section_purpose_expand_sec-decision')), findsOneWidget);
    expect(find.byKey(const Key('rag_latex_pdf_mode_rag-assistant')), findsOneWidget);

    // Toggle "Modo Documento LaTeX / CV"
    await tester.ensureVisible(
      find.byKey(const Key('rag_latex_pdf_mode_rag-assistant')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rag_latex_pdf_mode_rag-assistant')));
    await tester.pumpAndSettle();
    expect(find.text('Modo LaTeX -> PDF WASM'), findsOneWidget);

    // Toggle "Mostrar selector de temas en la web pública"
    await tester.ensureVisible(find.byKey(const Key('show_theme_selector_switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('show_theme_selector_switch')));
    await tester.pumpAndSettle();

    // Create a custom style manually
    await tester.ensureVisible(find.byKey(const Key('create_custom_style_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('create_custom_style_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('custom_style_creator_dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('style_name_input')),
      'Neon Studio',
    );
    await tester.tap(find.byKey(const Key('style_save_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('theme_chip_neon-studio')), findsOneWidget);

    // Individual Catalog Editor: validate >= 1 field rule, then create item & run batch AI
    await tester.ensureVisible(find.byKey(const Key('catalog_add_item_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog_add_item_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog_item_save_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('catalog_item_validation_error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('catalog_item_title_input')),
      'ThinkPad X1 Carbon Gen 13',
    );
    await tester.tap(find.byKey(const Key('catalog_item_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('ThinkPad X1 Carbon Gen 13'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('catalog_batch_generate_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog_batch_generate_button')));
    await tester.pumpAndSettle();

    // Approve & build
    await tester.ensureVisible(find.byKey(const Key('approve_and_build_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('approve_and_build_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Publicado: spec-laptop-comparator-v1'), findsOneWidget);

    // 4. Switch to Mis Sitios Web: open live Catalog Editor & live Global Sources
    await tester.tap(find.text('Mis Sitios Web'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('site_catalog_btn_portfolio')), findsOneWidget);
    expect(find.byKey(const Key('site_sources_btn_portfolio')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('site_catalog_btn_portfolio')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('site_catalog_btn_portfolio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('live_site_catalog_editor_panel')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('site_sources_btn_portfolio')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('site_sources_btn_portfolio')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('live_site_sources_panel')), findsOneWidget);

    // 5. Switch to Monitor & Configuración
    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();
    expect(find.text('Monitor Operativo y Resiliencia'), findsOneWidget);
    expect(find.textContaining('Sitios Gestionados'), findsNothing);

    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('config_role_card_creation')), findsOneWidget);
    expect(find.byKey(const Key('config_role_card_web')), findsOneWidget);
    expect(find.byKey(const Key('config_role_card_decision')), findsOneWidget);
    expect(find.byKey(const Key('config_integrations_card')), findsOneWidget);
  });

  testWidgets(
      'Private studio. login uses Google Identity Services button without Bearer Token or Demo button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final String fakeJwt = _fakeGoogleJwt();
    final MockClient mockHttp = MockClient((http.Request request) async {
      if (request.url.path == '/auth/config') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'panel_mode': 'private',
            'google_oauth_client_id': 'studio-client.apps.googleusercontent.com',
            'same_origin_proxy': true,
            'oidc_required': true,
          }),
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
            'timestamp': '2026-11-25T12:00:00Z',
          }),
          200,
        );
      }
      if (request.url.path == '/api/v1/admin/settings') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'settings': const AdminSettingsPayload().toJson(),
            'connections': <dynamic>[],
            'secrets': <dynamic>[],
            'readiness': <String, dynamic>{
              'creation_ready': false,
              'public_base_domain': 'flm33p.com',
            },
            'purged_expired_keys': <String>[],
            'updated_at': '2026-11-25T12:00:00Z',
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
      return http.Response('Not found', 404);
    });

    final AuthService studioAuth = AuthService(initialBaseUrl: 'https://studio.flm33p.com');
    await tester.pumpWidget(
      AdminPanelApp(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: studioAuth,
        demoIsolatedOverride: false,
        googleIdTokenProviderOverride: (String clientId) async {
          expect(clientId, equals('studio-client.apps.googleusercontent.com'));
          return fakeJwt;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_google_button')), findsOneWidget);
    expect(find.text('Iniciar sesión con Google'), findsOneWidget);
    expect(find.byKey(const Key('login_demo_button')), findsNothing);
    expect(find.byKey(const Key('login_bearer_token')), findsNothing);

    await tester.tap(find.byKey(const Key('login_google_button')));
    await tester.pumpAndSettle();

    expect(studioAuth.isAuthenticated, isTrue);
    expect(studioAuth.session?.adminEmail, equals('owner@flm33p.com'));
    expect(find.byKey(const Key('nav_tab_0')), findsOneWidget);
  });
}
