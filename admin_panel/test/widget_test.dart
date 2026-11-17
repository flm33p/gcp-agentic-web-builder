import 'package:admin_panel/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AdminPanelApp end-to-end demo flow: Login -> Wizard -> /plan -> Build -> Monitor',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const AdminPanelApp());

    // 1. Login screen renders and allows entering Demo Mode
    expect(find.text('AI Web & Portfolio Engine'), findsOneWidget);
    await tester.tap(find.byKey(const Key('login_demo_button')));
    await tester.pumpAndSettle();

    // 2. Project Wizard loads PRD templates and allows generating /plan
    expect(
      find.text('Asistente de Proyectos & Ingesta Multimedia'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('template_laptop-comparator')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('generate_plan_button')));
    await tester.pumpAndSettle();

    // 3. Plan Designer opens with generated blueprint and lets user approve & build
    expect(find.byKey(const Key('approve_and_build_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('approve_and_build_button')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Publicado: spec-laptop-comparator-v1'), findsOneWidget);

    // 4. Switch to Monitoring Dashboard and verify Chaos button & site listing
    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Operativo, Cuotas y Exportación'), findsOneWidget);
    expect(find.byKey(const Key('chaos_trigger_button')), findsOneWidget);
  });
}
