import 'dart:convert';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/domain/use_cases/plan_and_build_use_case.dart';
import 'package:admin_panel/ui/core/widgets/admin_widgets.dart';
import 'package:admin_panel/ui/features/configuration/view_models/configuration_view_model.dart';
import 'package:admin_panel/ui/features/project_wizard/view_models/project_wizard_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _fakeGoogleJwt({String email = 'admin@example.test'}) {
  final String header =
      base64UrlEncode(utf8.encode('{"alg":"RS256","typ":"JWT"}'))
          .replaceAll('=', '');
  final String payload = base64UrlEncode(
    utf8.encode(
        jsonEncode(<String, dynamic>{'email': email, 'name': 'Admin Test'})),
  ).replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  group('Runtime limits configuration & SSE auto-handoff', () {
    late AuthService authService;

    setUp(() {
      authService = AuthService(initialBaseUrl: 'https://api.example.test');
      authService.signInWithGoogleIdToken(
        backendBaseUrl: 'https://api.example.test',
        idToken: _fakeGoogleJwt(),
      );
    });

    test(
        'ConfigurationViewModel validates and persists runtime limits including null Auto output tokens',
        () async {
      AdminSettingsPayload storedSettings = const AdminSettingsPayload();

      final MockClient mockHttp = MockClient((http.Request request) async {
        if (request.url.path == '/api/v1/admin/settings' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'settings': storedSettings.toJson(),
              'connections': <dynamic>[],
              'secrets': <dynamic>[],
              'readiness': const CapabilityReadiness().toJson(),
              'purged_expired_keys': <String>[],
              'updated_at': '2026-12-03T12:00:00Z',
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/admin/settings' &&
            request.method == 'PUT') {
          final Map<String, dynamic> raw =
              jsonDecode(request.body) as Map<String, dynamic>;
          storedSettings = AdminSettingsPayload.fromJson(raw);
          if (!raw.containsKey('harness_max_output_tokens') ||
              raw['harness_max_output_tokens'] == null) {
            storedSettings = storedSettings.copyWith(
              harnessMaxOutputTokens: null,
            );
          }
          return http.Response(
            jsonEncode(<String, dynamic>{
              'settings': storedSettings.toJson(),
              'connections': <dynamic>[],
              'secrets': <dynamic>[],
              'readiness': const CapabilityReadiness().toJson(),
              'purged_expired_keys': <String>[],
              'updated_at': '2026-12-03T12:01:00Z',
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/admin/auth/passkeys') {
          return http.Response(
            jsonEncode(<String, dynamic>{'passkeys': <dynamic>[]}),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: authService,
      );
      final ConfigurationViewModel vm = ConfigurationViewModel(repository: repo);
      await vm.loadSettings();

      // Out-of-range duration is rejected locally
      final bool bad = await vm.saveRuntimeLimits(
        harnessMaxTotalTokens: 180000,
        harnessMaxOutputTokens: 16384,
        harnessMaxDurationSeconds: 5000,
        harnessStreamSliceMaxSeconds: 480,
        harnessMaxRepairAttempts: 2,
        requestTimeoutSeconds: 50.0,
        streamInactivityTimeoutSeconds: 180.0,
      );
      expect(bad, isFalse);
      expect(
        vm.feedbackFor(ConfigFeedbackSection.limits)?.severity,
        FeedbackSeverity.error,
      );

      // Valid values are saved
      final bool ok = await vm.saveRuntimeLimits(
        harnessMaxTotalTokens: 600000,
        harnessMaxOutputTokens: 32768,
        harnessMaxDurationSeconds: 1800,
        harnessStreamSliceMaxSeconds: 600,
        harnessMaxRepairAttempts: 3,
        requestTimeoutSeconds: 120.0,
        streamInactivityTimeoutSeconds: 300.0,
      );
      expect(ok, isTrue);
      expect(vm.settings.harnessMaxTotalTokens, 600000);
      expect(vm.settings.harnessMaxOutputTokens, 32768);
      expect(vm.settings.harnessMaxDurationSeconds, 1800);
      expect(vm.settings.harnessStreamSliceMaxSeconds, 600);
      expect(repo.cachedSettings.harnessMaxOutputTokens, 32768);

      // Clearing max output tokens to null (Auto) works
      final bool okNull = await vm.saveRuntimeLimits(
        harnessMaxTotalTokens: 600000,
        harnessMaxOutputTokens: null,
        harnessMaxDurationSeconds: 1800,
        harnessStreamSliceMaxSeconds: 600,
        harnessMaxRepairAttempts: 3,
        requestTimeoutSeconds: 120.0,
        streamInactivityTimeoutSeconds: 300.0,
      );
      expect(okNull, isTrue);
      expect(vm.settings.harnessMaxOutputTokens, isNull);
    });

    test(
        'ProjectWizardViewModel inherits cachedSettings limits and auto-resumes on HarnessEventKind.handoff',
        () async {
      final List<Map<String, dynamic>> runRequests = <Map<String, dynamic>>[];
      final InferenceConnectionItem creationConn = InferenceConnectionItem(
        connectionId: 'conn-creation-1',
        name: 'Creation Main',
        role: ConnectionRole.creation,
        provider: 'gemini_ai_studio',
        modelName: 'gemini-test',
        configured: true,
        hasApiKey: true,
        updatedAt: DateTime.utc(2026, 12, 3, 12, 0),
      );
      const AdminSettingsPayload customSettings = AdminSettingsPayload(
        harnessMaxTotalTokens: 450000,
        harnessMaxOutputTokens: 24576,
        harnessMaxDurationSeconds: 1800,
        harnessStreamSliceMaxSeconds: 480,
        harnessMaxRepairAttempts: 3,
      );

      final MockClient mockHttp = MockClient((http.Request request) async {
        if (request.url.path == '/api/v1/admin/settings' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'settings': customSettings.toJson(),
              'connections': <Map<String, dynamic>>[creationConn.toJson()],
              'secrets': <dynamic>[],
              'readiness': const CapabilityReadiness(
                creationReady: true,
                creationConnectionsCount: 1,
              ).toJson(),
              'purged_expired_keys': <String>[],
              'updated_at': '2026-12-03T12:00:00Z',
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/admin/projects/run' &&
            request.method == 'POST') {
          final Map<String, dynamic> body =
              jsonDecode(request.body) as Map<String, dynamic>;
          runRequests.add(body);
          final String? resumeRunId = body['resume_from_run_id'] as String?;

          if (resumeRunId == null) {
            final String sse = <String>[
              'data: ${jsonEncode(<String, dynamic>{
                    'event_id': 'evt-1',
                    'run_id': 'run-slice-1',
                    'seq': 1,
                    'kind': 'run_started',
                    'step_index': 1,
                    'step_name': 'validate_and_save_draft',
                    'message': 'Iniciando tramo 1',
                    'input_tokens': 100,
                    'output_tokens': 200,
                    'timestamp': '2026-12-03T12:00:01Z',
                  })}',
              'data: ${jsonEncode(<String, dynamic>{
                    'event_id': 'evt-2',
                    'run_id': 'run-slice-1',
                    'seq': 2,
                    'kind': 'handoff',
                    'step_index': 3,
                    'step_name': 'design_layout_and_free_blocks',
                    'message': 'Relevo automático hacia paso 4/7',
                    'details': <String, dynamic>{
                      'resume_from_run_id': 'run-slice-1',
                      'resume_from_step': 4,
                      'auto_resume': true,
                    },
                    'timestamp': '2026-12-03T12:08:00Z',
                  })}',
            ].join('\n\n');
            return http.Response(
              '$sse\n\n',
              200,
              headers: <String, String>{
                'content-type': 'text/event-stream; charset=utf-8',
              },
            );
          }

          final SiteSpec publishedSpec = SiteSpec(
            specId: 'spec-auto-demo-v1',
            siteId: 'auto-demo',
            blueprintId: 'bp-auto-demo',
            subdomain: 'auto-demo',
            publishedAt: DateTime.utc(2026, 12, 3, 12, 10),
          );
          final String sse2 = <String>[
            'data: ${jsonEncode(<String, dynamic>{
                  'event_id': 'evt-3',
                  'run_id': 'run-slice-2',
                  'seq': 1,
                  'kind': 'run_started',
                  'step_index': 4,
                  'step_name': 'populate_catalogs',
                  'message': 'Reanudando tramo 2',
                  'input_tokens': 150,
                  'output_tokens': 300,
                  'timestamp': '2026-12-03T12:08:02Z',
                })}',
            'data: ${jsonEncode(<String, dynamic>{
                  'event_id': 'evt-4',
                  'run_id': 'run-slice-2',
                  'seq': 2,
                  'kind': 'run_completed',
                  'step_index': 7,
                  'step_name': 'validate_publish_and_version',
                  'message': 'Publicado correctamente',
                  'details': <String, dynamic>{
                    'site_spec': publishedSpec.toJson(),
                  },
                  'timestamp': '2026-12-03T12:10:00Z',
                })}',
          ].join('\n\n');
          return http.Response(
            '$sse2\n\n',
            200,
            headers: <String, String>{
              'content-type': 'text/event-stream; charset=utf-8',
            },
          );
        }
        return http.Response('Not found', 404);
      });

      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: authService,
      );
      await repo.getAdminSettings();

      final ProjectWizardViewModel wizardVm =
          ProjectWizardViewModel(repository: repo);
      addTearDown(wizardVm.dispose);

      expect(wizardVm.harnessLimits.maxTotalTokens, 450000);
      expect(wizardVm.harnessLimits.maxOutputTokensPerCall, 24576);
      expect(wizardVm.harnessLimits.maxDurationSeconds, 1800);
      expect(wizardVm.harnessLimits.streamSliceMaxSeconds, 480);
      expect(wizardVm.harnessLimits.maxRepairAttempts, 3);

      wizardVm.updateProjectMetadata(
        siteId: 'auto-demo',
        siteTitle: 'Auto Demo',
      );

      final SiteSpec? result = await wizardVm.runHarness();
      expect(result, isNotNull);
      expect(result?.siteId, 'auto-demo');
      expect(wizardVm.runStatus, HarnessRunStatus.completed);
      expect(wizardVm.isRunningHarness, isFalse);
      expect(wizardVm.inputTokens, 250);
      expect(wizardVm.outputTokens, 500);
      expect(runRequests.length, 2);
      expect(runRequests[0]['resume_from_run_id'], isNull);
      expect(runRequests[1]['resume_from_run_id'], 'run-slice-1');
      expect(runRequests[1]['resume_from_step'], 4);
    });

    test(
        'applyTemplate generates unique timestamped blueprintId for non-empty templates',
        () {
      final AuthService localAuth = AuthService(
        initialBaseUrl: 'https://api.example.test',
      )..signInWithGoogleIdToken(
          backendBaseUrl: 'https://api.example.test',
          idToken: _fakeGoogleJwt(),
        );
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
        authService: localAuth,
      );
      final ProjectWizardViewModel wizardVm =
          ProjectWizardViewModel(repository: repo);
      addTearDown(wizardVm.dispose);

      final PrdSiteTemplate portfolioTpl = PlanAndBuildUseCase.prdTemplates
          .firstWhere((PrdSiteTemplate t) => t.id == 'portfolio');
      wizardVm.applyTemplate(portfolioTpl);

      expect(
        wizardVm.blueprintId,
        matches(RegExp(r'^bp-portfolio-\d+$')),
      );
    });

    test(
        'empty HTTP 200 SSE stream sets interrupted status, runErrorMessage and action feedback',
        () async {
      final InferenceConnectionItem creationConn = InferenceConnectionItem(
        connectionId: 'conn-creation-1',
        name: 'Creation Main',
        role: ConnectionRole.creation,
        provider: 'gemini_ai_studio',
        modelName: 'gemini-test',
        configured: true,
        hasApiKey: true,
        updatedAt: DateTime.utc(2026, 12, 3, 12, 0),
      );
      final MockClient mockHttp = MockClient((http.Request request) async {
        if (request.url.path == '/api/v1/admin/settings' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'settings': const AdminSettingsPayload().toJson(),
              'connections': <Map<String, dynamic>>[creationConn.toJson()],
              'secrets': <dynamic>[],
              'readiness': const CapabilityReadiness(
                creationReady: true,
                creationConnectionsCount: 1,
              ).toJson(),
              'purged_expired_keys': <String>[],
              'updated_at': '2026-12-03T12:00:00Z',
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/admin/projects/run' &&
            request.method == 'POST') {
          return http.Response(
            '',
            200,
            headers: <String, String>{
              'content-type': 'text/event-stream; charset=utf-8',
            },
          );
        }
        return http.Response('Not found', 404);
      });

      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: authService,
      );
      await repo.getAdminSettings();

      final ProjectWizardViewModel wizardVm =
          ProjectWizardViewModel(repository: repo);
      addTearDown(wizardVm.dispose);
      wizardVm.updateProjectMetadata(
        siteId: 'empty-sse-demo',
        siteTitle: 'Empty SSE Demo',
      );

      final SiteSpec? result = await wizardVm.runHarness();
      expect(result, isNull);
      expect(wizardVm.runStatus, HarnessRunStatus.interrupted);
      expect(wizardVm.runErrorMessage, isNotNull);
      expect(wizardVm.runErrorMessage, isNotEmpty);
      expect(
        wizardVm.feedbackFor(WizardFeedbackBlock.actions)?.severity,
        FeedbackSeverity.error,
      );
    });

    test(
        'HTTP 200 text/html response on projects/run fails with invalid_sse_content_type',
        () async {
      final InferenceConnectionItem creationConn = InferenceConnectionItem(
        connectionId: 'conn-creation-1',
        name: 'Creation Main',
        role: ConnectionRole.creation,
        provider: 'gemini_ai_studio',
        modelName: 'gemini-test',
        configured: true,
        hasApiKey: true,
        updatedAt: DateTime.utc(2026, 12, 3, 12, 0),
      );
      final MockClient mockHttp = MockClient((http.Request request) async {
        if (request.url.path == '/api/v1/admin/settings' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'settings': const AdminSettingsPayload().toJson(),
              'connections': <Map<String, dynamic>>[creationConn.toJson()],
              'secrets': <dynamic>[],
              'readiness': const CapabilityReadiness(
                creationReady: true,
                creationConnectionsCount: 1,
              ).toJson(),
              'purged_expired_keys': <String>[],
              'updated_at': '2026-12-03T12:00:00Z',
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/admin/projects/run' &&
            request.method == 'POST') {
          return http.Response(
            '<!doctype html><html><head><title>Login</title></head><body>Auth</body></html>',
            200,
            headers: <String, String>{
              'content-type': 'text/html; charset=utf-8',
            },
          );
        }
        return http.Response('Not found', 404);
      });

      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: authService,
      );
      await repo.getAdminSettings();

      final ProjectWizardViewModel wizardVm =
          ProjectWizardViewModel(repository: repo);
      addTearDown(wizardVm.dispose);
      wizardVm.updateProjectMetadata(
        siteId: 'html-sse-demo',
        siteTitle: 'HTML SSE Demo',
      );

      final SiteSpec? result = await wizardVm.runHarness();
      expect(result, isNull);
      expect(wizardVm.runStatus, HarnessRunStatus.failed);
      expect(wizardVm.runErrorMessage, isNotNull);
      expect(wizardVm.runErrorMessage, contains('invalid_sse_content_type'));
    });
  });
}
