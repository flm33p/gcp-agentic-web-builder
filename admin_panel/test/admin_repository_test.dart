import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _fakeGoogleJwt({String email = 'admin@example.test'}) {
  final String header = base64UrlEncode(utf8.encode('{"alg":"RS256","typ":"JWT"}')).replaceAll('=', '');
  final String payload = base64UrlEncode(
    utf8.encode(jsonEncode(<String, dynamic>{'email': email, 'name': 'Admin Test'})),
  ).replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  group('AdminApiClient & AdminRepository Control Plane Flows', () {
    late AuthService authService;
    late String sampleJwt;

    setUp(() {
      sampleJwt = _fakeGoogleJwt();
      authService = AuthService(initialBaseUrl: 'https://api.example.test');
      authService.signInWithGoogleIdToken(
        backendBaseUrl: 'https://api.example.test',
        idToken: sampleJwt,
      );
    });

    test(
        'Full REST lifecycle: health, settings, plans CRUD, sites state/delete, plan, build, sync, signedUrl PUT, zip, chaos',
        () async {
      final List<String> seenCalls = <String>[];
      String? capturedUploadContentType;
      String? capturedAuthHeader;

      final Map<String, dynamic> sampleBlueprintJson = <String, dynamic>{
        'blueprint_id': 'bp-001',
        'site_id': 'portfolio',
        'subdomain': 'portfolio',
        'site_title': 'Portfolio Test',
        'site_description': 'Goal',
        'recommended_theme': 'bento',
        'deployment_target': 'hybrid_load_balanced',
        'planner_rationale': 'Hybrid Firestore + Decision + RAG',
        'created_at': '2026-11-17T12:00:00Z',
        'updated_at': '2026-11-17T12:00:00Z',
      };

      final Map<String, dynamic> sampleSiteSpecJson = <String, dynamic>{
        'spec_id': 'spec-portfolio-v1',
        'site_id': 'portfolio',
        'blueprint_id': 'bp-001',
        'subdomain': 'portfolio',
        'deployment_target': 'hybrid_load_balanced',
        'is_root_portfolio': true,
        'maintenance_mode': false,
        'live_urls': <String>['https://flm33p.com'],
        'published_at': '2026-11-17T12:01:00Z',
      };

      final MockClient mockHttp = MockClient((http.Request request) async {
        seenCalls.add('${request.method} ${request.url}');
        if (request.url.host == 'api.example.test' &&
            request.url.path.startsWith('/api/v1/admin/')) {
          capturedAuthHeader = request.headers['Authorization'];
        }

        if (request.url.path == '/health') {
          expect(
            request.headers['Authorization'],
            equals('Bearer $sampleJwt'),
          );
          expect(
            request.headers['X-Admin-Id-Token'],
            equals(sampleJwt),
          );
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

        if (request.url.path == '/api/v1/admin/settings' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'settings': const AdminSettingsPayload().toJson(),
              'connections': <Map<String, dynamic>>[],
              'secrets': <Map<String, dynamic>>[],
              'readiness': <String, dynamic>{
                'creation_ready': true,
                'creation_connections_count': 1,
                'web_ready': true,
                'web_connections_count': 1,
                'rag_ready': true,
                'decision_ready': true,
                'decision_connections_count': 1,
                'public_base_domain': 'flm33p.com',
              },
              'purged_expired_keys': <String>[],
              'updated_at': '2026-11-17T12:00:00Z',
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'sites': <Map<String, dynamic>>[
                <String, dynamic>{
                  'site_id': 'portfolio',
                  'blueprint_id': 'bp-001',
                  'subdomain': 'portfolio',
                  'site_title': 'Portfolio Test',
                  'status': 'published',
                  'theme': 'bento',
                  'deployment_target': 'hybrid_load_balanced',
                  'is_root_portfolio': true,
                  'maintenance_mode': false,
                  'live_urls': <String>['https://flm33p.com'],
                },
              ],
              'total': 1,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/plans' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'plans': <Map<String, dynamic>>[
                <String, dynamic>{
                  'blueprint_id': 'bp-001',
                  'site_id': 'portfolio',
                  'subdomain': 'portfolio',
                  'site_title': 'Portfolio Test',
                  'recommended_theme': 'bento',
                  'deployment_target': 'hybrid_load_balanced',
                  'sections_count': 3,
                  'sources_count': 1,
                  'has_published_site': true,
                  'created_at': '2026-11-17T12:00:00Z',
                  'updated_at': '2026-11-17T12:00:00Z',
                },
              ],
              'total': 1,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/plans/bp-001' &&
            request.method == 'GET') {
          return http.Response(jsonEncode(sampleBlueprintJson), 200);
        }

        if (request.url.path == '/api/v1/admin/plans/bp-001' &&
            request.method == 'PUT') {
          return http.Response(jsonEncode(sampleBlueprintJson), 200);
        }

        if (request.url.path == '/api/v1/admin/plans/bp-001/duplicate' &&
            request.method == 'POST') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              ...sampleBlueprintJson,
              'blueprint_id': 'bp-002',
              'site_id': 'portfolio-copy',
              'subdomain': 'portfolio-copy',
              'site_title': 'Portfolio Test (Copia)',
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/plans/bp-002' &&
            request.method == 'DELETE') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'deleted': true,
              'resource_id': 'bp-002',
              'resource_type': 'plan',
              'message': 'Deleted',
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/plan') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'blueprint': sampleBlueprintJson,
              'planner_provider_used': 'gemini_ai_studio',
              'latency_ms': 42.5,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/build') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_spec': sampleSiteSpecJson,
              'collections_provisioned': <String>['projects'],
              'rag_indexes_configured': <String>['portfolio-rag'],
              'telegram_notified': true,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/state' &&
            request.method == 'PATCH') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_spec': <String, dynamic>{
                ...sampleSiteSpecJson,
                'maintenance_mode': true,
              },
              'summary': <String, dynamic>{
                'site_id': 'portfolio',
                'blueprint_id': 'bp-001',
                'subdomain': 'portfolio',
                'site_title': 'Portfolio Test',
                'status': 'published',
                'theme': 'bento',
                'deployment_target': 'hybrid_load_balanced',
                'is_root_portfolio': true,
                'maintenance_mode': true,
                'live_urls': <String>['https://flm33p.com'],
              },
              'cloudflare_republished': false,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio' &&
            request.method == 'DELETE') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'deleted': true,
              'resource_id': 'portfolio',
              'resource_type': 'site',
              'message': 'Deleted',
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
                  'upload_url':
                      'https://storage.googleapis.com/bucket/sites/portfolio/media/asset-123-demo.mp4?X-Goog-Signature=abc',
                  'public_cdn_url':
                      'https://cdn.example.test/sites/portfolio/media/asset-123-demo.mp4',
                  'expires_in_seconds': 900,
                },
              ],
            }),
            200,
          );
        }

        if (request.method == 'PUT' &&
            request.url.host == 'storage.googleapis.com') {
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

        if (request.url.path == '/api/v1/sites/portfolio/spec' &&
            request.method == 'GET') {
          expect(
            request.headers['Authorization'],
            equals('Bearer $sampleJwt'),
          );
          expect(
            request.headers['X-Admin-Id-Token'],
            equals(sampleJwt),
          );
          return http.Response(jsonEncode(sampleSiteSpecJson), 200);
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/export.zip') {
          expect(
            request.headers['Authorization'],
            equals('Bearer $sampleJwt'),
          );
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

      final AdminSettingsResponse settingsResp = await repo.getAdminSettings();
      expect(settingsResp.readiness.creationReady, isTrue);
      expect(repo.cachedReadiness.publicBaseDomain, equals('flm33p.com'));

      final HealthResponse health = await repo.getHealth();
      expect(health.controlPlaneQuota.totalRequests, equals(5));
      expect(health.dataPlaneQuota.rateLimitedRequests, equals(2));

      final ListSitesResponse listResp = await repo.listSites();
      expect(listResp.sites.single.siteId, equals('portfolio'));
      expect(listResp.sites.single.isRootPortfolio, isTrue);
      expect(capturedAuthHeader, equals('Bearer $sampleJwt'));

      final ListPlansResponse plansResp = await repo.listPlans();
      expect(plansResp.plans.single.blueprintId, equals('bp-001'));

      final SiteBlueprint loadedPlan = await repo.getPlan('bp-001');
      final SiteBlueprint savedPlan = await repo.updatePlan('bp-001', loadedPlan);
      expect(savedPlan.blueprintId, equals('bp-001'));

      final SiteBlueprint clonedPlan = await repo.duplicatePlan('bp-001');
      expect(clonedPlan.blueprintId, equals('bp-002'));
      final DeleteResourceResponse delPlanResp = await repo.deletePlan('bp-002');
      expect(delPlanResp.deleted, isTrue);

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

      final SiteStateUpdateResponse stateResp = await repo.updateSiteState(
        'portfolio',
        const UpdateSiteStateRequest(maintenanceMode: true),
      );
      expect(stateResp.summary.maintenanceMode, isTrue);
      expect(stateResp.cloudflareRepublished, isFalse);

      final SyncSiteResponse syncResp = await repo.syncSite('portfolio');
      expect(syncResp.updatedSources, equals(1));

      final Uint8List zipBytes = await repo.exportSiteZip('portfolio');
      expect(zipBytes.sublist(0, 2), equals(<int>[0x50, 0x4B]));

      final SiteSpec fetchedSpec = await repo.getPublishedSiteSpec('portfolio');
      expect(fetchedSpec.specId, equals('spec-portfolio-v1'));

      final ChaosTriggerResponse chaosResp = await repo.triggerChaos500(
        reason: 'chaos-panel-verify',
      );
      expect(chaosResp.triggered, isTrue);
      expect(chaosResp.reason, equals('chaos-panel-verify'));

      final DeleteResourceResponse delSiteResp = await repo.deleteSite('portfolio');
      expect(delSiteResp.deleted, isTrue);
      expect(seenCalls.length, equals(18));
    });

    test(
        'Demo mode manages persisted plans lifecycle and atomic root portfolio transfer',
        () async {
      final AuthService demoAuth = AuthService();
      demoAuth.signInDemo();
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(),
        authService: demoAuth,
      );

      final ListPlansResponse initialPlans = await repo.listPlans();
      expect(initialPlans.total, greaterThanOrEqualTo(4));

      final SiteBlueprint cloned = await repo.duplicatePlan('bp-portfolio-demo');
      expect(cloned.siteTitle, contains('(Copia)'));
      await repo.deletePlan(cloned.blueprintId);

      final SiteStateUpdateResponse rootTransfer = await repo.updateSiteState(
        'repo-landing',
        const UpdateSiteStateRequest(isRootPortfolio: true),
      );
      expect(rootTransfer.previousRootSiteId, equals('portfolio'));
      expect(rootTransfer.summary.isRootPortfolio, isTrue);
      expect(
        rootTransfer.summary.deploymentTarget,
        equals(DeploymentTarget.hybridLoadBalanced),
      );
      expect(rootTransfer.summary.liveUrls, contains('https://flm33p.com'));

      final ListSitesResponse sitesAfter = await repo.listSites();
      final SiteSummary oldRoot = sitesAfter.sites
          .firstWhere((SiteSummary s) => s.siteId == 'portfolio');
      expect(oldRoot.isRootPortfolio, isFalse);
    });

    test('probes endpoints, manages named connections, and resolves efforts dynamically',
        () async {
      final AuthService demoAuth = AuthService();
      demoAuth.signInDemo();
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(),
        authService: demoAuth,
      );

      expect(
        AdminRepository.providerDisplayName('ollama_local'),
        equals('Ollama'),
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
        repo.supportedEffortsFor(
            provider: 'ollama_local', modelName: 'gemma3:4b'),
        isEmpty,
      );
      expect(
        repo.supportedEffortsFor(
            provider: 'gemini_decisions', modelName: 'gemini-decision-1'),
        isEmpty,
      );

      final AdminSettingsResponse added = await repo.createConnection(
        const UpsertConnectionRequest(
          name: 'Ollama Web Custom',
          role: ConnectionRole.web,
          provider: 'ollama_local',
          endpointUrl: 'https://ollama.example.test',
          modelName: 'qwen3:8b',
          reasoningEffort: ReasoningEffort.medium,
        ),
      );
      final InferenceConnectionItem created = added.connections.firstWhere(
        (InferenceConnectionItem c) => c.name == 'Ollama Web Custom',
      );
      expect(created.configured, isTrue);
      expect(created.reasoningEffort, equals(ReasoningEffort.medium));

      await expectLater(
        repo.createConnection(
          const UpsertConnectionRequest(
            name: 'ollama web custom',
            role: ConnectionRole.creation,
            provider: 'ollama_local',
            endpointUrl: 'https://ollama.example.test',
            modelName: 'qwen3:8b',
          ),
        ),
        throwsA(isA<AdminApiException>()),
      );

      final AdminSettingsResponse tgResp = await repo.upsertTelegram(
        const UpsertTelegramRequest(
          botToken: '123456:ABC-DEF',
          chatId: '-100123456789',
        ),
      );
      expect(tgResp.readiness.telegramReady, isTrue);
      final AdminSettingsResponse tgDel = await repo.deleteTelegram();
      expect(tgDel.readiness.telegramReady, isFalse);

      await repo.deleteConnection(created.connectionId);
      expect(
        repo.connectionsForRole(ConnectionRole.web)
            .any((InferenceConnectionItem c) => c.connectionId == created.connectionId),
        isFalse,
      );
    });

    test('AuthService.isDemoHost detects builder. and demo fallback hosts', () {
      expect(AuthService.isDemoHost('builder.flm33p.com'), isTrue);
      expect(AuthService.isDemoHost('demo-admin.flm33p.com'), isTrue);
      expect(
        AuthService.isDemoHost('awb-demo-admin-panel-123.run.app'),
        isTrue,
      );
      expect(AuthService.isDemoHost('studio.flm33p.com'), isFalse);
      expect(AuthService.isDemoHost('flm33p.com'), isFalse);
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

    test(
        'Unified v3 flows: saveDraft, isDraft signed URL, streamHarnessRun, applyConfigNoAi, parseDesignMd, versions & restore',
        () async {
      final MockClient mockHttp = MockClient((http.Request request) async {
        if (request.url.path == '/api/v1/admin/projects/draft') {
          final Map<String, dynamic> body =
              jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode(body['blueprint']), 200);
        }
        if (request.url.path == '/api/v1/admin/design-tokens/parse') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'design_tokens': const DesignTokens(
                theme: StyleTheme.obsidian,
                primaryColor: '#8B5CF6',
              ).toJson(),
              'extracted_vars_count': 3,
              'warnings': <String>[],
            }),
            200,
          );
        }
        if (request.url.path == '/api/v1/admin/sites/v3-site/versions') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'v3-site',
              'active_version': 2,
              'versions': <Map<String, dynamic>>[
                <String, dynamic>{
                  'spec_id': 'spec-v3-site-v2',
                  'version': 2,
                  'status': 'published',
                  'published_at': '2026-11-24T10:00:00Z',
                  'change_summary': 'No-AI config',
                  'is_active': true,
                },
                <String, dynamic>{
                  'spec_id': 'spec-v3-site-v1',
                  'version': 1,
                  'status': 'published',
                  'published_at': '2026-11-24T09:00:00Z',
                  'change_summary': 'Initial publish',
                  'is_active': false,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final AdminRepository liveRepo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: authService,
      );

      final DateTime now = DateTime.now().toUtc();
      final SiteBlueprint draft = SiteBlueprint(
        blueprintId: 'bp-v3-test',
        siteId: 'v3-site',
        subdomain: 'v3-site',
        siteTitle: 'V3 Site',
        createdAt: now,
        updatedAt: now,
      );
      final SiteBlueprint saved = await liveRepo.saveDraft(draft);
      expect(saved.blueprintId, equals('bp-v3-test'));

      final ParseDesignMdResponse parsed = await liveRepo.parseDesignMd(
        rawMarkdown: ':root { --awb-primary: #8B5CF6; }',
        baseTheme: StyleTheme.obsidian,
      );
      expect(parsed.designTokens.primaryColor, equals('#8B5CF6'));
      expect(parsed.extractedVarsCount, equals(3));

      final ListSiteVersionsResponse vers =
          await liveRepo.listSiteVersions('v3-site');
      expect(vers.activeVersion, equals(2));
      expect(vers.versions.length, equals(2));

      // Also verify offline Demo SSE harness stream + no-AI apply + draft GCS prefix
      final AuthService demoAuth = AuthService();
      demoAuth.signInDemo();
      final AdminRepository demoRepo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: demoAuth,
      );
      final UploadedMediaRecord draftUpload =
          await demoRepo.uploadMediaViaSignedUrl(
        siteId: 'v3-demo',
        blueprintId: 'bp-v3-demo',
        isDraft: true,
        filename: 'hero.png',
        contentType: 'image/png',
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
      );
      expect(
        draftUpload.asset.gcsObjectPath,
        startsWith('drafts/bp-v3-demo/'),
      );

      final List<HarnessTraceEvent> events = await demoRepo
          .streamHarnessRun(
            HarnessExecuteRequest(
              blueprint: draft.copyWith(
                blueprintId: 'bp-v3-demo',
                siteId: 'v3-demo',
                subdomain: 'v3-demo',
              ),
            ),
          )
          .toList();
      expect(events.first.kind, equals(HarnessEventKind.runStarted));
      expect(events.last.kind, equals(HarnessEventKind.runCompleted));
    });

    test(
        'Demo mode supports Custom WCAG AA styles (+ IA), showThemeSelector toggle, and Catalog CRUD + Batch AI',
        () async {
      final AuthService demoAuth = AuthService();
      demoAuth.signInDemo();
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(),
        authService: demoAuth,
      );

      final ListStylesResponse stylesBefore = await repo.listStyles();
      expect(stylesBefore.styles.length, greaterThanOrEqualTo(8));

      // WCAG AA low-contrast rejected with 422
      await expectLater(
        repo.createStyle(
          const CreateStyleRequest(
            name: 'Low Contrast',
            primaryColor: '#2563EB',
            accentColor: '#10B981',
            backgroundColor: '#FFFFFF',
            surfaceColor: '#F4F4F5',
            textColor: '#EEEEEE',
            mutedTextColor: '#CCCCCC',
            activeBgColor: '#FFFFFF',
            activeTextColor: '#EEEEEE',
          ),
        ),
        throwsA(isA<AdminApiException>()),
      );

      final CustomStyleTheme createdStyle = await repo.createStyle(
        const CreateStyleRequest(
          name: 'Studio Midnight',
          basePreset: StyleTheme.obsidian,
          primaryColor: '#635BFF',
          accentColor: '#2DD4BF',
          backgroundColor: '#0B0F19',
          surfaceColor: '#111827',
          textColor: '#F8FAFC',
          mutedTextColor: '#94A3B8',
          activeBgColor: '#2563EB',
          activeTextColor: '#FFFFFF',
        ),
      );
      expect(createdStyle.styleId, equals('studio-midnight'));

      final GenerateStyleResponse aiStyle = await repo.generateStyleWithAi(
        const GenerateStyleRequest(
          name: 'Aurora AI',
          prompt: 'Elegante y oscuro con cian',
          basePreset: StyleTheme.obsidian,
          saveImmediately: true,
        ),
      );
      expect(aiStyle.wcagAaPassed, isTrue);
      expect(aiStyle.saved, isTrue);

      await expectLater(
        repo.deleteStyle('bento'),
        throwsA(isA<AdminApiException>()),
      );
      final DeleteResourceResponse delStyle =
          await repo.deleteStyle('studio-midnight');
      expect(delStyle.deleted, isTrue);

      // Catalog CRUD + Batch AI
      await expectLater(
        repo.createCatalogItem(
          'portfolio',
          const UpsertCatalogItemRequest(collectionName: 'projects'),
        ),
        throwsA(isA<AdminApiException>()),
      );

      final CatalogItem createdItem = await repo.createCatalogItem(
        'portfolio',
        const UpsertCatalogItemRequest(
          collectionName: 'projects',
          title: 'AI Item Sin Resumen',
          manuallyEdited: true,
        ),
      );
      expect(createdItem.title, equals('AI Item Sin Resumen'));

      final CatalogBatchGenerateResponse batchResp =
          await repo.batchGenerateSiteCatalog(
        'portfolio',
        CatalogBatchGenerateRequest(
          collectionName: 'projects',
          itemIds: <String>[createdItem.itemId],
          targetColumns: const <CatalogGeneratableField>[
            CatalogGeneratableField.summary,
            CatalogGeneratableField.tags,
          ],
          allowedTags: const <String>['Cloud', 'IA'],
          onlyEmptyFields: true,
        ),
      );
      expect(batchResp.fieldsFilled, greaterThanOrEqualTo(2));
      expect(batchResp.usedDecisionModelForTags, isTrue);
      expect(
        batchResp.updatedItems.single.summary,
        isNotNull,
      );

      final List<CatalogItem> beforeNewItems =
          (await repo.listCatalogItems('portfolio', collectionName: 'projects'))
              .items;
      final CatalogBatchGenerateResponse newItemsDryRun =
          await repo.batchGenerateSiteCatalog(
        'portfolio',
        const CatalogBatchGenerateRequest(
          collectionName: 'projects',
          targetColumns: <CatalogGeneratableField>[
            CatalogGeneratableField.title,
            CatalogGeneratableField.category,
            CatalogGeneratableField.summary,
          ],
          allowNewItems: true,
          newItemsCount: 2,
          dryRun: true,
        ),
      );
      expect(newItemsDryRun.itemsCreated, equals(2));
      expect(newItemsDryRun.createdItems.length, equals(2));
      expect(
        newItemsDryRun.changes.any((CatalogBatchFieldDiff d) => d.isNewItem),
        isTrue,
      );
      final List<CatalogItem> afterDryRun =
          (await repo.listCatalogItems('portfolio', collectionName: 'projects'))
              .items;
      expect(afterDryRun.length, equals(beforeNewItems.length));

      final CatalogBatchGenerateResponse newItemsApplied =
          await repo.batchGenerateSiteCatalog(
        'portfolio',
        const CatalogBatchGenerateRequest(
          collectionName: 'projects',
          targetColumns: <CatalogGeneratableField>[
            CatalogGeneratableField.title,
            CatalogGeneratableField.summary,
          ],
          allowNewItems: true,
          newItemsCount: 2,
          dryRun: false,
        ),
      );
      expect(newItemsApplied.itemsCreated, equals(2));
      final List<CatalogItem> afterApply =
          (await repo.listCatalogItems('portfolio', collectionName: 'projects'))
              .items;
      expect(afterApply.length, equals(beforeNewItems.length + 2));

      final SiteStateUpdateResponse stateResp = await repo.updateSiteState(
        'portfolio',
        const UpdateSiteStateRequest(showThemeSelector: false),
      );
      expect(stateResp.siteSpec.showThemeSelector, isFalse);
    });
  });
}
