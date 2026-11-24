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
    this.details,
    this.rawBody,
  });

  final int statusCode;
  final String message;
  final String? errorCode;
  final Map<String, dynamic>? details;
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
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is Map<dynamic, dynamic>) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Handled below with structured context.
    }
    final String preview = _summarizeBody(response.body);
    throw AdminApiException(
      statusCode: response.statusCode,
      message: preview.isEmpty
          ? 'La respuesta del servidor no es un JSON válido.'
          : 'El servidor no devolvió JSON de FastAPI ($preview).',
      rawBody: response.body,
    );
  }

  static String _summarizeBody(String body) {
    final String trimmed = body.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final String lower = trimmed.toLowerCase();
    if (lower.startsWith('<!doctype html') || lower.startsWith('<html')) {
      final RegExpMatch? titleMatch = RegExp(
        r'<title>(.*?)</title>',
        caseSensitive: false,
        dotAll: true,
      ).firstMatch(trimmed);
      final String title = titleMatch?.group(1)?.trim() ?? 'página HTML';
      return 'respuesta HTML "$title" — en el entorno Preview usa Modo Demo Offline o verifica la URL del backend FastAPI';
    }
    return trimmed.length > 240 ? '${trimmed.substring(0, 240)}...' : trimmed;
  }

  Never _throwHttpError(http.Response response) {
    String message = 'HTTP ${response.statusCode}';
    String? errorCode;
    Map<String, dynamic>? details;
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is Map<dynamic, dynamic>) {
        final Object? detail = decoded['detail'];
        if (detail is String) {
          message = detail;
        } else if (detail is Map<dynamic, dynamic>) {
          details = Map<String, dynamic>.from(detail);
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
      final String summary = _summarizeBody(response.body);
      if (summary.isNotEmpty) {
        message = 'HTTP ${response.statusCode}: $summary';
      }
    }
    throw AdminApiException(
      statusCode: response.statusCode,
      message: message,
      errorCode: errorCode,
      details: details,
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
    bool publishedOnly = false,
  }) async {
    final String query = publishedOnly ? '?published_only=true' : '';
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/sites$query'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListSitesResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/plans — List persisted SiteBlueprints from Firestore.
  Future<ListPlansResponse> listPlans({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/plans'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListPlansResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/plans/{blueprint_id} — Fetch a persisted SiteBlueprint.
  Future<SiteBlueprint> getPlan({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String blueprintId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteBlueprint.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/plans/{blueprint_id} — Persist edits on an existing SiteBlueprint.
  Future<SiteBlueprint> updatePlan({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String blueprintId,
    required SiteBlueprint blueprint,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse('$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(blueprint.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteBlueprint.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/plans/{blueprint_id} — Delete a persisted SiteBlueprint.
  Future<DeleteResourceResponse> deletePlan({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String blueprintId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/plans/{blueprint_id}/duplicate — Clone a persisted SiteBlueprint.
  Future<SiteBlueprint> duplicatePlan({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String blueprintId,
    DuplicatePlanRequest? request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}/duplicate'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: request != null,
      ),
      body: request == null ? null : jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteBlueprint.fromJson(_decodeObject(response));
  }

  /// PATCH /api/v1/admin/sites/{site_id}/state — Toggle maintenance_mode or atomic root tick.
  Future<SiteStateUpdateResponse> updateSiteState({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String siteId,
    required UpdateSiteStateRequest request,
  }) async {
    final http.Response response = await _httpClient.patch(
      Uri.parse('$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/state'),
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
    return SiteStateUpdateResponse.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/sites/{site_id} — Delete a managed website.
  Future<DeleteResourceResponse> deleteSite({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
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

  /// GET /api/v1/admin/settings — Get Control Plane configuration, named connections, and non-secret vault statuses.
  Future<AdminSettingsResponse> getAdminSettings({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/settings'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/settings — Update global Control Plane technical presets.
  Future<AdminSettingsResponse> updateAdminSettings({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required AdminSettingsPayload payload,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse('$baseUrl/api/v1/admin/settings'),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
      body: jsonEncode(payload.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/settings/secrets — Encrypt and store an API key with storage target and expiration.
  Future<AdminSettingsResponse> upsertSecret({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required UpsertSecretRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/settings/secrets'),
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
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/settings/secrets/{secret_key} — Purge an API key from the vault.
  Future<AdminSettingsResponse> deleteSecret({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required SecretProviderKey secretKey,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse(
        '$baseUrl/api/v1/admin/settings/secrets/${Uri.encodeComponent(secretKey.value)}',
      ),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/settings/connections — Create a named inference connection.
  Future<AdminSettingsResponse> createConnection({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required UpsertConnectionRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/settings/connections'),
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
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/settings/connections/{connection_id} — Update a named inference connection.
  Future<AdminSettingsResponse> updateConnection({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String connectionId,
    required UpsertConnectionRequest request,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(
        '$baseUrl/api/v1/admin/settings/connections/${Uri.encodeComponent(connectionId)}',
      ),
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
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/settings/connections/{connection_id} — Delete a named inference connection.
  Future<AdminSettingsResponse> deleteConnection({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String connectionId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse(
        '$baseUrl/api/v1/admin/settings/connections/${Uri.encodeComponent(connectionId)}',
      ),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/settings/integrations/telegram — Save unified Telegram Bot Token + Chat ID.
  Future<AdminSettingsResponse> upsertTelegram({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required UpsertTelegramRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/settings/integrations/telegram'),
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
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/settings/integrations/telegram — Delete unified Telegram integration.
  Future<AdminSettingsResponse> deleteTelegram({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/settings/integrations/telegram'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/endpoints/probe — Test endpoint connectivity and discover models + efforts.
  Future<EndpointProbeResponse> probeEndpoint({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required EndpointProbeRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/endpoints/probe'),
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
    return EndpointProbeResponse.fromJson(_decodeObject(response));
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

  /// GET /api/v1/admin/sites/{site_id}/export.zip — Download portable static site ZIP archive (Admin only).
  Future<Uint8List> downloadSiteZip({
    required String baseUrl,
    required String siteId,
    String? bearerToken,
    String? oauthJwt,
  }) async {
    final Map<String, String> headers = _buildHeaders(
      bearerToken: bearerToken,
      oauthJwt: oauthJwt,
    )..['Accept'] = 'application/zip';
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/export.zip'),
      headers: headers,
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

  /// POST /api/v1/admin/projects/draft — Save blueprint draft without consuming AI tokens.
  Future<SiteBlueprint> saveProjectDraft({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required SaveDraftRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/projects/draft'),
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
    return SiteBlueprint.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/projects/apply-config — Apply safe config changes at 0 tokens.
  Future<ApplyConfigNoAiResponse> applyConfigNoAi({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required ApplyConfigNoAiRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/projects/apply-config'),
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
    return ApplyConfigNoAiResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/projects/run — Stream real-time SSE events from the 7-step agentic harness.
  Stream<HarnessTraceEvent> streamHarnessRun({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required HarnessExecuteRequest request,
  }) async* {
    final http.Request req = http.Request(
      'POST',
      Uri.parse('$baseUrl/api/v1/admin/projects/run'),
    );
    req.headers.addAll(
      _buildHeaders(
        bearerToken: bearerToken,
        oauthJwt: oauthJwt,
        jsonBody: true,
      ),
    );
    req.headers['Accept'] = 'text/event-stream';
    req.body = jsonEncode(request.toJson());

    final http.StreamedResponse streamed = await _httpClient.send(req);
    if (streamed.statusCode != 200) {
      final String errorBody = await streamed.stream.bytesToString();
      _throwHttpError(
        http.Response(
          errorBody,
          streamed.statusCode,
          headers: streamed.headers,
        ),
      );
    }

    await for (final String line
        in streamed.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data: ')) {
        continue;
      }
      final String rawJson = line.substring(6).trim();
      if (rawJson.isEmpty) {
        continue;
      }
      final dynamic decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        yield HarnessTraceEvent.fromJson(decoded);
      } else if (decoded is Map) {
        yield HarnessTraceEvent.fromJson(Map<String, dynamic>.from(decoded));
      }
    }
  }

  /// POST /api/v1/admin/runs/{run_id}/cancel — Cancel an active harness run cleanly.
  Future<CancelRunResponse> cancelHarnessRun({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String runId,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/runs/${Uri.encodeComponent(runId)}/cancel'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CancelRunResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/runs — List harness execution runs, optionally filtered by site_id.
  Future<ListRunsResponse> listHarnessRuns({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    String? siteId,
  }) async {
    final String query = siteId != null && siteId.trim().isNotEmpty
        ? '?site_id=${Uri.encodeQueryComponent(siteId.trim())}'
        : '';
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/runs$query'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListRunsResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/runs/{run_id} — Fetch complete harness trace & checkpoint state.
  Future<HarnessRunRecord> getHarnessRun({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String runId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/runs/${Uri.encodeComponent(runId)}'),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return HarnessRunRecord.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/design-tokens/parse — Parse DESIGN.md or CSS variables into DesignTokens.
  Future<ParseDesignMdResponse> parseDesignMd({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required ParseDesignMdRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/design-tokens/parse'),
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
    return ParseDesignMdResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/sites/{site_id}/versions — List published SiteSpec version snapshots.
  Future<ListSiteVersionsResponse> listSiteVersions({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/versions',
      ),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListSiteVersionsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/versions/{version}/restore — Rollback to an earlier snapshot.
  Future<RestoreVersionResponse> restoreSiteVersion({
    required String baseUrl,
    required String bearerToken,
    String? oauthJwt,
    required String siteId,
    required int version,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/versions/$version/restore',
      ),
      headers: _buildHeaders(bearerToken: bearerToken, oauthJwt: oauthJwt),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return RestoreVersionResponse.fromJson(_decodeObject(response));
  }

  void dispose() {
    _httpClient.close();
  }
}
