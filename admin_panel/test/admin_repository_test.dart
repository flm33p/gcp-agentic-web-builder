import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('AdminApiClient & AdminRepository Control Plane Flows', () {
    late AuthService authService;

    setUp(() {
      authService = AuthService(initialBaseUrl: 'https://api.example.test');
      authService.signIn(
        backendBaseUrl: 'https://api.example.test',
        bearerToken: 'secret-admin-token',
        provider: AdminAuthProvider.firebaseGoogleOAuth,
        adminEmail: 'admin@example.test',
      );
    });

    test('Full REST lifecycle: health, listSites, plan, build, sync, signedUrl PUT, zip, chaos',
        () async {
      final List<String> seenCalls = <String>[];
      String? capturedUploadContentType;
      String? capturedAuthHeader;

      final MockClient mockHttp = MockClient((http.Request request) async {
        seenCalls.add('${request.method} ${request.url}');
        if (request.url.host == 'api.example.test' &&
            request.url.path.startsWith('/api/v1/admin/')) {
          capturedAuthHeader = request.headers['Authorization'];
        }

        if (request.url.path == '/health') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'status': 'ok',
              'environment': 'test',
              'use_vertex_ai': false,
              'providers': <Map<String, dynamic>>[
                <String, dynamic>{
                  'provider_id': 'gemini_decisions',
                  'system_tier': 'system_1',
                  'configured': true,
                  'circuit_open': false,
                  'consecutive_failures': 0,
                },
              ],
              'control_plane_quota': <String, dynamic>{
                'plane': 'control_plane',
                'total_requests': 5,
              },
              'data_plane_quota': <String, dynamic>{
                'plane': 'data_plane',
                'total_requests': 120,
                'rate_limited_requests': 2,
              },
              'timestamp': '2026-11-17T12:00:00Z',
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'sites': <Map<String, dynamic>>[
                <String, dynamic>{
                  'site_id': 'portfolio',
                  'subdomain': 'portfolio',
                  'site_title': 'Portfolio Test',
                  'status': 'published',
                  'theme': 'bento',
                },
              ],
              'total': 1,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/plan') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'blueprint': <String, dynamic>{
                'blueprint_id': 'bp-001',
                'site_id': 'portfolio',
                'subdomain': 'portfolio',
                'site_title': 'Portfolio Test',
                'site_description': 'Goal',
                'planner_rationale': 'Hybrid Firestore + System 1 + System 2',
                'created_at': '2026-11-17T12:00:00Z',
                'updated_at': '2026-11-17T12:00:00Z',
              },
              'planner_provider_used': 'gemini_ai_studio',
              'latency_ms': 42.5,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/build') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_spec': <String, dynamic>{
                'spec_id': 'spec-portfolio-v1',
                'site_id': 'portfolio',
                'blueprint_id': 'bp-001',
                'subdomain': 'portfolio',
                'published_at': '2026-11-17T12:01:00Z',
              },
              'collections_provisioned': <String>['projects'],
              'rag_indexes_configured': <String>['portfolio-rag'],
              'telegram_notified': true,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/media/signed-url') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'targets': <Map<String, dynamic>>[
                <String, dynamic>{
                  'asset_id': 'asset-123',
                  'filename': 'demo.mp4',
                  'gcs_object_path': 'sites/portfolio/media/asset-123-demo.mp4',
                  'upload_url': 'https://storage.googleapis.com/bucket/sites/portfolio/media/asset-123-demo.mp4?X-Goog-Signature=abc',
                  'public_cdn_url': 'https://cdn.example.test/sites/portfolio/media/asset-123-demo.mp4',
                  'expires_in_seconds': 900,
                },
              ],
            }),
            200,
          );
        }

        if (request.method == 'PUT' && request.url.host == 'storage.googleapis.com') {
          capturedUploadContentType = request.headers['Content-Type'];
          expect(request.headers.containsKey('Authorization'), isFalse);
          return http.Response('', 200);
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/sync') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'checked_sources': 2,
              'updated_sources': 1,
              'skipped_unchanged': 1,
              'embeddings_recomputed': 3,
              'synced_at': '2026-11-17T12:05:00Z',
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/export.zip') {
          expect(request.headers['Authorization'], equals('Bearer secret-admin-token'));
          return http.Response.bytes(
            <int>[0x50, 0x4B, 0x03, 0x04],
            200,
            headers: <String, String>{'content-type': 'application/zip'},
          );
        }

        if (request.url.path == '/api/v1/admin/chaos/trigger-500') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'detail': <String, dynamic>{
                'error': 'chaos_fault_injected',
                'reason': 'chaos-panel-verify',
                'notify_telegram': true,
                'timestamp': '2026-11-17T12:10:00Z',
              },
            }),
            500,
          );
        }

        return http.Response('Not found', 404);
      });

      final AdminApiClient apiClient = AdminApiClient(httpClient: mockHttp);
      final AdminRepository repo = AdminRepository(
        apiClient: apiClient,
        authService: authService,
      );

      final HealthResponse health = await repo.getHealth();
      expect(health.controlPlaneQuota.totalRequests, equals(5));
      expect(health.dataPlaneQuota.rateLimitedRequests, equals(2));

      final ListSitesResponse listResp = await repo.listSites();
      expect(listResp.sites.single.siteId, equals('portfolio'));
      expect(capturedAuthHeader, equals('Bearer secret-admin-token'));

      final PlanSiteResponse planResp = await repo.planSite(
        const PlanSiteRequest(
          siteId: 'portfolio',
          subdomain: 'portfolio',
          siteTitle: 'Portfolio Test',
          goalPrompt: 'Goal',
        ),
      );
      expect(planResp.blueprint.blueprintId, equals('bp-001'));

      final UploadedMediaRecord uploaded = await repo.uploadMediaViaSignedUrl(
        siteId: 'portfolio',
        filename: 'demo.mp4',
        contentType: 'video/mp4',
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      );
      expect(uploaded.directGcsUpload, isTrue);
      expect(capturedUploadContentType, equals('video/mp4'));

      final BuildSiteResponse buildResp = await repo.buildSite(
        BuildSiteRequest(blueprint: planResp.blueprint),
      );
      expect(buildResp.telegramNotified, isTrue);

      final SyncSiteResponse syncResp = await repo.syncSite('portfolio');
      expect(syncResp.updatedSources, equals(1));

      final Uint8List zipBytes = await repo.exportSiteZip('portfolio');
      expect(zipBytes.sublist(0, 2), equals(<int>[0x50, 0x4B]));

      final ChaosTriggerResponse chaosResp = await repo.triggerChaos500(
        reason: 'chaos-panel-verify',
      );
      expect(chaosResp.triggered, isTrue);
      expect(chaosResp.reason, equals('chaos-panel-verify'));
      expect(seenCalls.length, equals(9));
    });

    test('probes endpoints and resolves models and efforts per endpoint in Demo mode', () async {
      final AuthService authService = AuthService();
      authService.signInDemo();
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(),
        authService: authService,
      );

      final EndpointProbeResponse ollamaProbe = await repo.probeEndpoint(
        const EndpointProbeRequest(
          provider: 'ollama_local',
          endpointUrl: 'http://localhost:11434',
          testPrompt: 'Ping',
        ),
      );
      expect(ollamaProbe.reachable, isTrue);
      expect(ollamaProbe.models.isNotEmpty, isTrue);
      expect(
        repo.supportedEffortsFor(provider: 'ollama_local', modelName: 'qwen3:8b'),
        isNot(contains(ReasoningEffort.xhigh)),
      );
      expect(
        repo.supportedEffortsFor(provider: 'gemini_decisions', modelName: 'gemini-decision-1'),
        equals(const <ReasoningEffort>[ReasoningEffort.minimal, ReasoningEffort.low]),
      );
      expect(
        repo.cachedSettings.enabledDecisionProviders,
        contains(DecisionProvider.ollamaLocal),
      );
    });

    test('detectDefaultBackendBaseUrl prefers configured BACKEND_API_URL override',
        () {
      expect(
        AuthService.detectDefaultBackendBaseUrl(
          configuredUrlOverride: 'https://awb-backend-test.run.app/',
        ),
        equals('https://awb-backend-test.run.app'),
      );
      expect(
        AuthService.detectDefaultBackendBaseUrl(configuredUrlOverride: ''),
        equals('http://localhost:8080'),
      );
    });
  });
}
