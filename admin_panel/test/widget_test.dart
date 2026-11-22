import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/app.dart';
import 'package:admin_panel/ui/core/utils/picked_local_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'AdminPanelApp end-to-end flow: Login -> Crear Proyecto (0. Vacío + Real File Picker + Media) -> Revisar Plan -> Configuración (Encrypted Vault + Always Isolated Demo Network) -> Monitor',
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

    // 1. Isolated Demo login renders ONLY the Demo button (no backend/token/OAuth fields)
    expect(find.text('AI Web & Portfolio Engine'), findsOneWidget);
    expect(find.byKey(const Key('login_demo_button')), findsOneWidget);
    expect(find.byKey(const Key('login_backend_url')), findsNothing);
    expect(find.byKey(const Key('login_bearer_token')), findsNothing);
    expect(find.byKey(const Key('login_submit_button')), findsNothing);
    expect(find.byKey(const Key('login_oauth_jwt')), findsNothing);
    await tester.tap(find.byKey(const Key('login_demo_button')));
    await tester.pumpAndSettle();

    // 2. Crear Proyecto loads with 0. Vacío by default
    expect(find.text('Crear Proyecto'), findsWidgets);
    final ChoiceChip emptyChip = tester.widget<ChoiceChip>(
      find.byKey(const Key('template_empty')),
    );
    expect(emptyChip.selected, isTrue);

    // Select a template and trigger real multi-file picker (video + PDF + Markdown)
    await tester.tap(find.byKey(const Key('template_laptop-comparator')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('pick_files_button')));
    await tester.tap(find.byKey(const Key('pick_files_button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Se mostrará automáticamente en MediaGalleryIsland de la web'),
      findsOneWidget,
    );
    expect(find.text('demo-architecture.mp4'), findsOneWidget);
    expect(find.text('cv-cloud-architect.pdf'), findsOneWidget);
    expect(find.text('notas.md'), findsOneWidget);

    // Probe planner endpoint and verify dynamic model & effort selectors in Crear Proyecto
    expect(find.byKey(const Key('wizard_planner_model_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('wizard_planner_effort_dropdown')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('wizard_probe_planner_button')));
    await tester.tap(find.byKey(const Key('wizard_probe_planner_button')));
    await tester.pumpAndSettle();

    // Generate plan using the button at the bottom of Crear Proyecto
    await tester.ensureVisible(find.byKey(const Key('generate_plan_button')));
    await tester.tap(find.byKey(const Key('generate_plan_button')));
    await tester.pumpAndSettle();

    // 3. Revisar Plan opens with interactive ThemePreviewCard, AI-recommended sections, and bottom Approve button
    expect(find.byKey(const Key('theme_preview_card')), findsOneWidget);
    expect(find.byKey(const Key('model_selector_system1-evaluator')), findsOneWidget);
    expect(find.byKey(const Key('effort_selector_system1-evaluator')), findsOneWidget);
    await tester.tap(find.byKey(const Key('theme_chip_terminal')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('theme_live_canvas_terminal')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('approve_and_build_button')));
    await tester.tap(find.byKey(const Key('approve_and_build_button')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Publicado: spec-laptop-comparator-v1'), findsOneWidget);

    // 4. Switch to Configuración and verify encrypted API key vault & mandatory locked demo network
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();

    expect(find.text('Configuración y Bóveda de Seguridad'), findsOneWidget);
    expect(find.byKey(const Key('config_isolated_demo_network_locked')), findsOneWidget);
    expect(find.byKey(const Key('config_isolated_demo_network_switch')), findsNothing);
    expect(find.text('SIEMPRE ACTIVO · 2 URLs en Fase 4'), findsOneWidget);
    expect(find.byKey(const Key('enable_dec_provider_ollama_local')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('secret_input_gemini_api_key')),
      'AIzaSySecretKey987654321',
    );
    await tester.tap(find.byKey(const Key('save_secret_gemini_api_key')));
    await tester.pumpAndSettle();

    // Plaintext must be scrubbed from input controller and only masked preview shown
    final TextField geminiField = tester.widget<TextField>(
      find.byKey(const Key('secret_input_gemini_api_key')),
    );
    expect(geminiField.controller?.text, isEmpty);
    expect(find.textContaining('Cifrada: AIz••••••••4321'), findsOneWidget);
    expect(find.byKey(const Key('config_byok_url_input')), findsOneWidget);
    expect(find.byKey(const Key('config_jev_url_input')), findsOneWidget);
    expect(find.byKey(const Key('probe_endpoint_ollama_local')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('probe_endpoint_ollama_local')));
    await tester.tap(find.byKey(const Key('probe_endpoint_ollama_local')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Endpoint ollama_local OK'), findsWidgets);

    // 5. Switch to Monitor and verify Chaos button & site listing
    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Operativo, Cuotas y Exportación'), findsOneWidget);
    expect(find.byKey(const Key('chaos_trigger_button')), findsOneWidget);
  });

  testWidgets(
      'Private AdminPanelApp login shows empty Bearer Token field without OAuth selector or Demo button',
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
