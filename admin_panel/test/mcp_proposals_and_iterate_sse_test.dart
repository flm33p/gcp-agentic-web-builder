import 'dart:convert';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/ui/core/theme/admin_theme.dart';
import 'package:admin_panel/ui/features/sites/view_models/sites_view_model.dart';
import 'package:admin_panel/ui/features/sites/views/sites_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('AdminApiClient.iterateSitePatchStream parses status, heartbeat, and done SSE frames', () async {
    final SiteSpec spec = SiteSpec(
      specId: 'spec-demo-v2',
      siteId: 'demo',
      blueprintId: 'bp-demo',
      subdomain: 'demo',
      version: 2,
      publishedAt: DateTime.utc(2026, 12, 15, 10, 0),
    );
    final IterateSitePatchResponse expected = IterateSitePatchResponse(
      siteSpec: spec,
      previousVersion: 1,
      modifiedBlockIds: const <String>['hero'],
      translatedVia: 'none',
      inputTokens: 40,
      outputTokens: 25,
    );

    final MockClient mockClient = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/admin/sites/demo/iterate/stream');
      expect(request.headers['Accept'], 'text/event-stream');

      final String sseBody = <String>[
        'event: status\ndata: ${jsonEncode(<String, dynamic>{"phase": "preparing", "message": "Analizando bloques..."})}\n\n',
        'event: heartbeat\ndata: ${jsonEncode(<String, dynamic>{"keepalive": true, "elapsed_seconds": 15.0})}\n\n',
        'event: done\ndata: ${jsonEncode(expected.toJson())}\n\n',
      ].join();

      return http.Response(
        sseBody,
        200,
        headers: const <String, String>{
          'content-type': 'text/event-stream; charset=utf-8',
        },
      );
    });

    final AdminApiClient client = AdminApiClient(httpClient: mockClient);
    final List<String> statuses = <String>[];
    final IterateSitePatchResponse actual = await client.iterateSitePatchStream(
      baseUrl: 'https://studio.example.com',
      siteId: 'demo',
      request: const IterateSitePatchRequest(instructions: 'Actualiza el hero'),
      onStatus: statuses.add,
    );

    expect(actual.siteSpec.version, 2);
    expect(actual.modifiedBlockIds, <String>['hero']);
    expect(statuses.length, 2);
    expect(statuses.first, 'Analizando bloques...');
    expect(statuses.last, contains('15s'));
    client.dispose();
  });

  test('AdminApiClient.iterateSitePatchStream throws AdminApiException on error SSE frame', () async {
    final MockClient mockClient = MockClient((http.Request request) async {
      final String sseBody =
          'event: error\ndata: ${jsonEncode(<String, dynamic>{"status_code": 422, "error_code": "missing_prerequisites", "message": "Motor no configurado"})}\n\n';
      return http.Response(
        sseBody,
        200,
        headers: const <String, String>{'content-type': 'text/event-stream'},
      );
    });

    final AdminApiClient client = AdminApiClient(httpClient: mockClient);
    expect(
      () => client.iterateSitePatchStream(
        baseUrl: 'https://studio.example.com',
        siteId: 'demo',
        request: const IterateSitePatchRequest(instructions: 'Cambia hero'),
      ),
      throwsA(
        isA<AdminApiException>()
            .having((AdminApiException e) => e.statusCode, 'statusCode', 422)
            .having((AdminApiException e) => e.errorCode, 'errorCode', 'missing_prerequisites'),
      ),
    );
    client.dispose();
  });

  testWidgets('SitesView displays pending MCP proposal card and supports manual approval', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService()..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final SitesViewModel vm = SitesViewModel(repository: repo);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAdminDarkTheme(),
        home: Scaffold(
          body: SitesView(
            viewModel: vm,
            onReopenPlan: (_) {},
            onGoToWizard: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pending_mcp_proposals_card')), findsOneWidget);
    expect(find.byKey(const Key('approve_proposal_prop-demo-portfolio-1')), findsOneWidget);
    expect(find.byKey(const Key('reject_proposal_prop-demo-portfolio-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('approve_proposal_prop-demo-portfolio-1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pending_mcp_proposals_card')), findsNothing);
    expect(find.byKey(const Key('sites_status_banner')), findsOneWidget);
    expect(vm.pendingProposals, isEmpty);
  });

  testWidgets('SitesView supports rejecting pending MCP proposal with reason', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthService auth = AuthService()..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final SitesViewModel vm = SitesViewModel(repository: repo);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAdminDarkTheme(),
        home: Scaffold(
          body: SitesView(
            viewModel: vm,
            onReopenPlan: (_) {},
            onGoToWizard: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reject_proposal_prop-demo-portfolio-1')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('reject_proposal_reason_prop-demo-portfolio-1')),
      'Prefiero editarlo manualmente',
    );
    await tester.tap(
      find.byKey(const Key('confirm_reject_proposal_prop-demo-portfolio-1')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pending_mcp_proposals_card')), findsNothing);
    expect(vm.proposals.first.status, EditProposalStatus.rejected);
    expect(vm.proposals.first.rejectionReason, 'Prefiero editarlo manualmente');
  });
}
