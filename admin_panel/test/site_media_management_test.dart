import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _fakeGoogleJwt() {
  final String header =
      base64UrlEncode(utf8.encode('{"alg":"RS256","typ":"JWT"}')).replaceAll('=', '');
  final String payload = base64UrlEncode(
    utf8.encode(jsonEncode(<String, dynamic>{'email': 'admin@example.test'})),
  ).replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  group('Site media replace / delete via Signed URLs', () {
    late AuthService authService;

    setUp(() {
      authService = AuthService(initialBaseUrl: 'https://api.example.test');
      authService.signInWithGoogleIdToken(
        backendBaseUrl: 'https://api.example.test',
        idToken: _fakeGoogleJwt(),
      );
    });

    test('replace overwrites same asset in place and delete removes it', () async {
      String? replacePath;
      Map<String, dynamic>? replaceBody;
      String? putContentType;
      List<int>? putBytes;
      String? deletePath;

      final MockClient mockHttp = MockClient((http.Request request) async {
        if (request.method == 'POST' &&
            request.url.path ==
                '/api/v1/admin/sites/portfolio/media/cv-1/replace-signed-url') {
          replacePath = request.url.path;
          replaceBody =
              jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'asset': <String, dynamic>{
                'asset_id': 'cv-1',
                'gcs_object_path': 'sites/portfolio/media/cv-1-cv.pdf',
                'cdn_url': '/api/sites/portfolio/media/cv-1',
                'mime_type': 'application/pdf',
                'size_bytes': 3,
                'alt_text_es': 'cv-2026.pdf',
                'alt_text_en': 'cv-2026.pdf',
              },
              'upload_url':
                  'https://storage.googleapis.com/media-bucket/sites/portfolio/media/cv-1-cv.pdf?X-Goog-Signature=abc',
              'expires_in_seconds': 900,
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.method == 'PUT' &&
            request.url.host == 'storage.googleapis.com') {
          putContentType = request.headers['content-type'];
          putBytes = request.bodyBytes;
          return http.Response('', 200);
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/api/v1/admin/sites/portfolio/media/cv-1') {
          deletePath = request.url.path;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'site_id': 'portfolio',
              'asset_id': 'cv-1',
              'deleted': true,
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      });

      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(httpClient: mockHttp),
        authService: authService,
      );

      final UploadedMediaRecord replaced = await repo.replaceMediaViaSignedUrl(
        siteId: 'portfolio',
        assetId: 'cv-1',
        filename: 'cv-2026.pdf',
        contentType: 'application/pdf',
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
      );
      expect(replacePath,
          equals('/api/v1/admin/sites/portfolio/media/cv-1/replace-signed-url'));
      expect(replaceBody?['filename'], equals('cv-2026.pdf'));
      expect(replaceBody?['content_type'], equals('application/pdf'));
      expect(replaceBody?['size_bytes'], equals(3));
      expect(replaced.asset.assetId, equals('cv-1'));
      expect(replaced.asset.gcsObjectPath,
          equals('sites/portfolio/media/cv-1-cv.pdf'));
      expect(replaced.asset.sizeBytes, equals(3));
      expect(replaced.directGcsUpload, isTrue);
      expect(putContentType, equals('application/pdf'));
      expect(putBytes, equals(<int>[1, 2, 3]));

      final MediaDeleteResponse deleted =
          await repo.deleteMediaAsset(siteId: 'portfolio', assetId: 'cv-1');
      expect(deletePath, equals('/api/v1/admin/sites/portfolio/media/cv-1'));
      expect(deleted.deleted, isTrue);
      expect(deleted.assetId, equals('cv-1'));
    });

    test('demo mode replaces and deletes locally keeping the asset id', () async {
      final AuthService demoAuth = AuthService();
      demoAuth.signInDemo();
      final AdminRepository repo = AdminRepository(
        apiClient: AdminApiClient(),
        authService: demoAuth,
      );

      final UploadedMediaRecord replaced = await repo.replaceMediaViaSignedUrl(
        siteId: 'portfolio',
        assetId: 'cv-1',
        filename: 'cv-demo.pdf',
        contentType: 'application/pdf',
        bytes: Uint8List.fromList(<int>[9, 9]),
      );
      expect(replaced.asset.assetId, equals('cv-1'));
      expect(replaced.asset.sizeBytes, equals(2));
      expect(replaced.directGcsUpload, isFalse);

      final MediaDeleteResponse deleted =
          await repo.deleteMediaAsset(siteId: 'portfolio', assetId: 'cv-1');
      expect(deleted.deleted, isTrue);
    });
  });
}
