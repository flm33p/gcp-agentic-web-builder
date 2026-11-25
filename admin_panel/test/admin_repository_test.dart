import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _buildTestGoogleJwt({
  String email = 'admin@example.test',
  String name = 'Platform Admin',
}) {
  final String header = base64Url.encode(
    utf8.encode(jsonEncode(<String, String>{'alg': 'RS256', 'typ': 'JWT'})),
  );
  final String payload = base64Url.encode(
    utf8.encode(jsonEncode(<String, Object>{'email': email, 'name': name})),
  );
  return '$header.$payload.sig';
}

void main() {
  group('AdminApiClient & AdminRepository Control Plane v3 Flows', () {
    late AuthService authService;
    late String testGoogleJwt;

    setUp(() {
      testGoogleJwt = _buildTestGoogleJwt();
      authService = AuthService(initialBaseUrl: 'https://api.example.test');
      authService.signInWithGoogleIdToken(
        backendBaseUrl: 'https://api.example.test',
        idToken: testGoogleJwt,
      );
    });

    test(
        'Full REST lifecycle: auth config, health, settings, plans CRUD, sites state/delete, catalog CRUD & batch AI, sources, styles WCAG AA, plan, build, sync, signedUrl PUT, zip, chaos',
        () async {
      final List<String> seenCalls = <String>[];
      String? capturedUploadContentType;
      String? capturedAuthHeader;
      String? capturedIdTokenHeader;

      final Map<String, dynamic> sampleBlueprintJson = <String, dynamic>{
        'blueprint_id': 'bp-001',
        'site_id': 'portfolio',
        'subdomain': 'portfolio',
        'site_title': 'Portfolio Test',
        'site_description': 'Goal',
        'recommended_theme': 'bento',
        'style_id': 'bento',
        'show_theme_selector': true,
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
        'show_theme_selector': true,
        'live_urls': <String>['https://flm33p.com'],
        'published_at': '2026-11-17T12:01:00Z',
      };

      final Map<String, dynamic> sampleCatalogItemJson = <String, dynamic>{
        'item_id': 'item-1',
        'collection_name': 'projects',
        'title': 'Cloud Run App',
        'summary': 'Serverless free-tier web.',
        'tags': <String>['Cloud Run'],
        'media_asset_ids': <String>['asset-123'],
        'attributes': <String, dynamic>{},
        'manually_edited': true,
      };

      final Map<String, dynamic> sampleCustomStyleJson = <String, dynamic>{
        'style_id': 'obsidian-pro',
        'name': 'Obsidian Pro',
        'description': 'High contrast dark studio style',
        'is_builtin': false,
        'base_preset': 'bento',
        'primary_color': '#635BFF',
        'accent_color': '#2DD4BF',
        'background_color': '#0B0F19',
        'surface_color': '#151C2E',
        'text_color': '#F8FAFC',
        'muted_text_color': '#94A3B8',
        'active_bg_color': '#635BFF',
        'active_text_color': '#FFFFFF',
        'font_heading': 'Space Grotesk',
        'font_body': 'Inter',
        'border_radius_px': 12,
      };

      final MockClient mockHttp = MockClient((http.Request request) async {
        seenCalls.add('${request.method} ${request.url}');
        if (request.url.host == 'api.example.test' &&
            request.url.path.startsWith('/api/v1/admin/')) {
          capturedAuthHeader = request.headers['Authorization'];
          capturedIdTokenHeader = request.headers['X-Admin-Id-Token'];
        }

        if (request.url.path == '/auth/config') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'panel_mode': 'private',
              'google_oauth_client_id': 'client-123.apps.googleusercontent.com',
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
              'custom_styles': <Map<String, dynamic>>[sampleCustomStyleJson],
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
            (request.method == 'GET' || request.method == 'PUT')) {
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

        if (request.url.path == '/api/v1/admin/sites/portfolio/catalog' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'collection_name': 'projects',
              'items': <Map<String, dynamic>>[sampleCatalogItemJson],
              'total': 1,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/catalog' &&
            request.method == 'POST') {
          return http.Response(jsonEncode(sampleCatalogItemJson), 200);
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/catalog/item-1' &&
            request.method == 'PUT') {
          return http.Response(jsonEncode(sampleCatalogItemJson), 200);
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/catalog/item-1' &&
            request.method == 'DELETE') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'deleted': true,
              'resource_id': 'item-1',
              'resource_type': 'catalog_item',
              'message': 'Deleted',
            }),
            200,
          );
        }

        if ((request.url.path ==
                    '/api/v1/admin/sites/portfolio/catalog/ai-generate' ||
                request.url.path ==
                    '/api/v1/admin/plans/bp-001/catalog/ai-generate') &&
            request.method == 'POST') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'collection_name': 'projects',
              'updated_items': <Map<String, dynamic>>[sampleCatalogItemJson],
              'items_processed': 1,
              'fields_filled': 2,
              'used_decision_model_for_tags': true,
              'provider_used': 'gemini_ai_studio',
              'model_used': 'gemini-4-hydrogen',
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/sites/portfolio/sources' &&
            (request.method == 'GET' || request.method == 'PUT')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'sources': <Map<String, dynamic>>[
                <String, dynamic>{
                  'source_id': 'src-1',
                  'source_type': 'github_repo',
                  'uri_or_ref': 'https://github.com/flm33p/gcp-agentic-web-builder',
                  'title': 'Repo',
                },
              ],
              'total': 1,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/styles' &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'styles': <Map<String, dynamic>>[sampleCustomStyleJson],
              'total': 1,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/styles' &&
            request.method == 'POST') {
          return http.Response(jsonEncode(sampleCustomStyleJson), 200);
        }

        if (request.url.path == '/api/v1/admin/styles/generate' &&
            request.method == 'POST') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'style': sampleCustomStyleJson,
              'contrast_ratios': <String, double>{'text_on_background': 14.5},
              'wcag_aa_passed': true,
              'repair_attempted': false,
              'saved': false,
            }),
            200,
          );
        }

        if (request.url.path == '/api/v1/admin/styles/obsidian-pro' &&
            request.method == 'DELETE') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'deleted': true,
              'resource_id': 'obsidian-pro',
              'resource_type': 'style',
              'message': 'Deleted',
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

        if (request.url.path == '/api/v1/admin/sites/portfolio/export.zip') {
          expect(
            request.headers['Authorization'],
            equals('Bearer $testGoogleJwt'),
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

      final AdminAuthConfig authCfg =
          await apiClient.fetchAuthConfig('https://api.example.test');
      expect(authCfg.oidcRequired, isTrue);
      expect(authCfg.googleOauthClientId, contains('googleusercontent.com'));

      final AdminSettingsResponse settingsResp = await repo.getAdminSettings();
      expect(settingsResp.readiness.creationReady, isTrue);
      expect(repo.cachedStyles.length, equals(1));

      final HealthResponse health = await repo.getHealth();
      expect(health.controlPlaneQuota.totalRequests, equals(5));

      final ListSitesResponse listResp = await repo.listSites();
      expect(listResp.sites.single.siteId, equals('portfolio'));
      expect(capturedAuthHeader, equals('Bearer $testGoogleJwt'));
      expect(capturedIdTokenHeader, equals(testGoogleJwt));

      await repo.listPlans();
      final SiteBlueprint loadedPlan = await repo.getPlan('bp-001');
      await repo.updatePlan('bp-001', loadedPlan);
      final SiteBlueprint clonedPlan = await repo.duplicatePlan('bp-001');
      expect(clonedPlan.blueprintId, equals('bp-002'));
      await repo.deletePlan('bp-002');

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

      final CatalogItemsListResponse catList =
          await repo.listCatalogItems('portfolio');
      expect(catList.total, equals(1));
      final CatalogItem createdItem = await repo.createCatalogItem(
        'portfolio',
        const UpsertCatalogItemRequest(
          collectionName: 'projects',
          mediaAssetIds: <String>['asset-123'],
        ),
      );
      expect(createdItem.itemId, equals('item-1'));
      await repo.updateCatalogItem(
        'portfolio',
        'item-1',
        const UpsertCatalogItemRequest(
          collectionName: 'projects',
          title: 'Updated',
        ),
      );
      final CatalogBatchGenerateResponse batchSiteResp =
          await repo.batchGenerateSiteCatalog(
        'portfolio',
        const CatalogBatchGenerateRequest(
          targetColumns: <CatalogGeneratableField>[
            CatalogGeneratableField.summary,
            CatalogGeneratableField.tags,
          ],
          allowedTags: <String>['Cloud Run'],
        ),
      );
      expect(batchSiteResp.usedDecisionModelForTags, isTrue);
      await repo.batchGeneratePlanCatalog(
        'bp-001',
        const CatalogBatchGenerateRequest(
          targetColumns: <CatalogGeneratableField>[
            CatalogGeneratableField.summary,
          ],
        ),
      );
      await repo.deleteCatalogItem('portfolio', 'item-1');

      final SiteSourcesResponse srcResp = await repo.getSiteSources('portfolio');
      expect(srcResp.total, equals(1));
      await repo.updateSiteSources('portfolio', srcResp.sources);

      final GenerateStyleResponse aiStyle = await repo.generateStyleWithAi(
        const GenerateStyleRequest(
          name: 'Obsidian Pro',
          prompt: 'Dark indigo studio style',
        ),
      );
      expect(aiStyle.wcagAaPassed, isTrue);
      await repo.createStyle(
        const CreateStyleRequest(
          name: 'Obsidian Pro',
          primaryColor: '#635BFF',
          accentColor: '#2DD4BF',
        ),
      );
      await repo.listStyles();
      await repo.deleteStyle('obsidian-pro');

      final BuildSiteResponse buildResp = await repo.buildSite(
        BuildSiteRequest(blueprint: planResp.blueprint),
      );
      expect(buildResp.telegramNotified, isTrue);

      final SiteStateUpdateResponse stateResp = await repo.updateSiteState(
        'portfolio',
        const UpdateSiteStateRequest(maintenanceMode: true),
      );
      expect(stateResp.summary.maintenanceMode, isTrue);

      await repo.syncSite('portfolio');
      final Uint8List zipBytes = await repo.exportSiteZip('portfolio');
      expect(zipBytes.sublist(0, 2), equals(<int>[0x50, 0x4B]));
      await repo.triggerChaos500(reason: 'chaos-panel-verify');
      await repo.deleteSite('portfolio');
      expect(seenCalls.length, greaterThanOrEqualTo(25));
    });

    test(
        'Demo mode enforces >=1 catalog field, WCAG AA custom styles, and global sources',
        () async {
      final AuthService demoAuth = AuthService();
      demoAuth.signInDemo();
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(),
        authService: demoAuth,
      );

      // Empty catalog item rejected
      await expectLater(
        repo.createCatalogItem(
          'portfolio',
          const UpsertCatalogItemRequest(collectionName: 'projects'),
        ),
        throwsA(isA<AdminApiException>()),
      );

      // Media-only item allowed (>= 1 field) and enriched in batch
      final CatalogItem mediaOnly = await repo.createCatalogItem(
        'portfolio',
        const UpsertCatalogItemRequest(
          collectionName: 'projects',
          mediaAssetIds: <String>['asset-demo-99'],
        ),
      );
      final CatalogBatchGenerateResponse batchResp =
          await repo.batchGenerateSiteCatalog(
        'portfolio',
        CatalogBatchGenerateRequest(
          itemIds: <String>[mediaOnly.itemId],
          targetColumns: const <CatalogGeneratableField>[
            CatalogGeneratableField.title,
            CatalogGeneratableField.tags,
          ],
          allowedTags: const <String>['Cloud', 'IA'],
        ),
      );
      expect(batchResp.fieldsFilled, equals(2));
      expect(batchResp.usedDecisionModelForTags, isTrue);

      // Low-contrast custom style rejected in Demo mode
      await expectLater(
        repo.createStyle(
          const CreateStyleRequest(
            name: 'Low Contrast Bad',
            backgroundColor: '#111111',
            surfaceColor: '#111111',
            textColor: '#1A1A1A',
            mutedTextColor: '#1A1A1A',
            activeBgColor: '#111111',
            activeTextColor: '#1A1A1A',
          ),
        ),
        throwsA(isA<AdminApiException>()),
      );

      // AI-generated WCAG AA style succeeds and saves
      final GenerateStyleResponse gen = await repo.generateStyleWithAi(
        const GenerateStyleRequest(
          name: 'Cobalto Demo',
          prompt: 'Estilo oscuro editorial con acento cobalto',
          saveImmediately: true,
        ),
      );
      expect(gen.wcagAaPassed, isTrue);
      expect(gen.saved, isTrue);
      expect(
        repo.cachedStyles.any((CustomStyleTheme s) => s.name == 'Cobalto Demo'),
        isTrue,
      );

      final ListPlansResponse initialPlans = await repo.listPlans();
      expect(initialPlans.total, greaterThanOrEqualTo(4));

      final SiteStateUpdateResponse rootTransfer = await repo.updateSiteState(
        'repo-landing',
        const UpdateSiteStateRequest(isRootPortfolio: true),
      );
      expect(rootTransfer.previousRootSiteId, equals('portfolio'));
      expect(rootTransfer.summary.isRootPortfolio, isTrue);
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
  });
}
