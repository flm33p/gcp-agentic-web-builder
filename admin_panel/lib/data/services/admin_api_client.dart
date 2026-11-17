import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

import '../models/openapi_models.dart';

/// Structured error raised by [AdminApiClient] on non-2xx responses or network failures.
class AdminApiException implements Exception {
  const AdminApiException({
    required this.statusCode,
    required this.message,
    this.errorCode,
    this.rawBody,
  });

  final int statusCode;
  final String message;
  final String? errorCode;
  final String? rawBody;

  @override
  String toString() =>
      'AdminApiException(statusCode: $statusCode, errorCode: $errorCode, message: $message)';
}

/// Typed HTTP client synchronized 1:1 with FastAPI OpenAPI 3.1 endpoints.
class AdminApiClient {
  AdminApiClient({
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  Map<String, String> _buildHeaders({
    String? bearerToken,
    String? oauthJwt,
    bool jsonBody = false,
  }) {
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
    };
    if (jsonBody) {
      headers['Content-Type'] = 'application/json; charset=UTF-8';
    }
    if (bearerToken != null && bearerToken.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${bearerToken.trim()}';
    }
    if (oauthJwt != null && oauthJwt.trim().isNotEmpty) {
      headers['X-Admin-OAuth-JWT'] = oauthJwt.trim();
    }
    return headers;
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    final Object? decoded = jsonDecode(response.body);
    if (decoded is Map<dynamic, dynamic>) {
      return Map<String, dynamic>.from(decoded);
    }
    throw AdminApiException(
      statusCode: response.statusCode,
      message: 'Unexpected JSON response shape from server.',
      rawBody: response.body,
    );
  }

  Never _throwHttpError(http.Response response) {
    String message = 'HTTP ${response.statusCode}';
    String? errorCode;
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is Map<dynamic, dynamic>) {
        final Object? detail = decoded['detail'];
        if (detail is String) {
          message = detail;
        } else if (detail is Map<dynamic, dynamic>) {
          message = (detail['message'] ?? detail['error'] ?? message).toString();
          errorCode = detail['error']?.toString();
        } else if (detail is List<dynamic> && detail.isNotEmpty) {
          message = detail.map((dynamic e) => e.toString()).join('; ');
        } else if (decoded['message'] != null) {
          message = decoded['message'].toString();
        }
        errorCode ??= decoded['error_code']?.toString() ?? decoded['error']?.toString();
      }
    } catch (_) {
      if (response.body.isNotEmpty) {
        message = response.body;
      }
    }
    throw AdminApiException(
      statusCode: response.statusCode,
      message: message,
      errorCode: errorCode,
      rawBody: response.body,
    );
  }

  /// GET /health — Service health, circuit breakers, and isolated plane quotas.
  Future<HealthResponse> fetchHealth(String baseUrl) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/health'),
      headers: _buildHeaders(),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return HealthResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/sites — List managed sites and sync status.
  Future<ListSitesResponse> listSites({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/sites'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListSitesResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/plan — Run Control Plane /plan harness.
  Future<PlanSiteResponse> planSite({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required PlanSiteRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/sites/plan'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return PlanSiteResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/build — Build collections, RAG indexes, and publish SiteSpec.
  Future<BuildSiteResponse> buildSite({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required BuildSiteRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/sites/build'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return BuildSiteResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/sync — Trigger ETag + SHA-256 delta sync.
  Future<SyncSiteResponse> syncSite({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String siteId,
    SyncSiteRequest request = const SyncSiteRequest(),
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/sync'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SyncSiteResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/media/signed-url — Request direct-to-GCS PUT Signed URLs.
  Future<SignedUrlResponse> generateSignedUrls({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required SignedUrlRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/media/signed-url'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SignedUrlResponse.fromJson(_decodeObject(response));
  }

  /// Direct HTTP PUT to a GCS V4 Signed URL without passing media bytes through Cloud Run.
  Future<void> uploadBytesToSignedUrl({
    required String uploadUrl,
    required String contentType,
    required Uint8List bytes,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(uploadUrl),
      headers: <String, String>{
        'Content-Type': contentType,
      },
      body: bytes,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AdminApiException(
        statusCode: response.statusCode,
        message: 'Direct GCS upload failed with HTTP ${response.statusCode}.',
        rawBody: response.body,
      );
    }
  }

  /// POST /api/v1/admin/chaos/trigger-500 — Inject controlled 500 fault & Telegram alert.
  Future<ChaosTriggerResponse> triggerChaos500({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    ChaosTriggerRequest request = const ChaosTriggerRequest(),
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/chaos/trigger-500'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode == 200) {
      return ChaosTriggerResponse.fromJson(_decodeObject(response));
    }
    if (response.statusCode == 500) {
      final Map<String, dynamic> decoded = _decodeObject(response);
      final Object? rawDetail = decoded['detail'];
      if (rawDetail is Map<dynamic, dynamic>) {
        final Map<String, dynamic> detail = Map<String, dynamic>.from(rawDetail);
        return ChaosTriggerResponse(
          triggered: true,
          reason: (detail['reason'] ?? request.reason).toString(),
          timestamp: detail['timestamp'] is String
              ? DateTime.parse(detail['timestamp'] as String)
              : DateTime.now().toUtc(),
        );
      }
      return ChaosTriggerResponse(
        triggered: true,
        reason: request.reason,
        timestamp: DateTime.now().toUtc(),
      );
    }
    _throwHttpError(response);
  }

  /// GET /api/v1/sites/{site_id}/spec — Fetch published immutable SiteSpec.
  Future<SiteSpec> getPublishedSiteSpec({
    required String baseUrl,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/sites/${Uri.encodeComponent(siteId)}/spec'),
      headers: _buildHeaders(),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteSpec.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/sites/{site_id}/export.zip — Download portable static site ZIP archive.
  Future<Uint8List> downloadSiteZip({
    required String baseUrl,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/sites/${Uri.encodeComponent(siteId)}/export.zip'),
      headers: <String, String>{'Accept': 'application/zip'},
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return response.bodyBytes;
  }

  /// POST /api/v1/gateways/decision — Test System 1 decision model gateway.
  Future<DecisionEvaluationResponse> testDecisionGateway({
    required String baseUrl,
    required DecisionEvaluationRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/gateways/decision'),
      headers: _buildHeaders(jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DecisionEvaluationResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/gateways/generative — Test System 2 generative synthesis gateway.
  Future<GenerativeSynthesisResponse> testGenerativeGateway({
    required String baseUrl,
    required GenerativeSynthesisRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/gateways/generative'),
      headers: _buildHeaders(jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return GenerativeSynthesisResponse.fromJson(_decodeObject(response));
  }

  void dispose() {
    _httpClient.close();
  }
}
