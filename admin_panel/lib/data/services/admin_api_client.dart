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

/// Public auth metadata exposed by `admin_panel/proxy/server.mjs` at `GET /auth/config`.
class AdminAuthConfig {
  const AdminAuthConfig({
    required this.panelMode,
    required this.googleOauthClientId,
    required this.sameOriginProxy,
    required this.oidcRequired,
    this.passkeyEnabled = false,
  });

  final String panelMode;
  final String googleOauthClientId;
  final bool sameOriginProxy;
  final bool oidcRequired;
  final bool passkeyEnabled;

  factory AdminAuthConfig.fromJson(Map<String, dynamic> json) {
    return AdminAuthConfig(
      panelMode: (json['panel_mode'] as String? ?? 'private').trim(),
      googleOauthClientId:
          (json['google_oauth_client_id'] as String? ?? '').trim(),
      sameOriginProxy: json['same_origin_proxy'] as bool? ?? false,
      oidcRequired: json['oidc_required'] as bool? ?? false,
      passkeyEnabled: json['passkey_enabled'] as bool? ?? false,
    );
  }
}

/// Session metadata returned by `GET /auth/session` when an HttpOnly passkey cookie is active.
class AdminAuthSessionStatus {
  const AdminAuthSessionStatus({
    required this.authenticated,
    this.email = '',
    this.provider = '',
  });

  final bool authenticated;
  final String email;
  final String provider;

  factory AdminAuthSessionStatus.fromJson(Map<String, dynamic> json) {
    return AdminAuthSessionStatus(
      authenticated: json['authenticated'] as bool? ?? false,
      email: (json['email'] as String? ?? '').trim(),
      provider: (json['provider'] as String? ?? '').trim(),
    );
  }
}

/// Typed HTTP client synchronized 1:1 with FastAPI OpenAPI 3.1 endpoints.
class AdminApiClient {
  AdminApiClient({
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  Map<String, String> _buildHeaders({
    String? googleIdToken,
    bool jsonBody = false,
  }) {
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      'X-Requested-With': 'awb-studio',
    };
    if (jsonBody) {
      headers['Content-Type'] = 'application/json; charset=UTF-8';
    }
    if (googleIdToken != null && googleIdToken.trim().isNotEmpty) {
      final String clean = googleIdToken.trim();
      headers['Authorization'] = 'Bearer $clean';
      headers['X-Admin-Id-Token'] = clean;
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

  List<dynamic> _decodeList(http.Response response) {
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is List<dynamic>) {
        return decoded;
      }
    } catch (_) {
      // Handled below with structured context.
    }
    final String preview = _summarizeBody(response.body);
    throw AdminApiException(
      statusCode: response.statusCode,
      message: preview.isEmpty
          ? 'La respuesta del servidor no es una lista JSON válida.'
          : 'El servidor no devolvió lista JSON ($preview).',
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
      return 'respuesta HTML "$title" — usa builder. (Demo) o verifica el proxy same-origin de studio.';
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
        errorCode ??=
            decoded['error_code']?.toString() ?? decoded['error']?.toString();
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

  /// GET /auth/config — Same-origin proxy OIDC configuration (`studio.` / `builder.`).
  Future<AdminAuthConfig> fetchAuthConfig(String baseUrl) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/auth/config'),
      headers: _buildHeaders(),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminAuthConfig.fromJson(_decodeObject(response));
  }

  /// GET /health — Service health, circuit breakers, and isolated plane quotas.
  Future<HealthResponse> fetchHealth(
    String baseUrl, {
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/health'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return HealthResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/sites — List managed sites and sync status.
  Future<ListSitesResponse> listSites({
    required String baseUrl,
    String? googleIdToken,
    bool publishedOnly = false,
  }) async {
    final String query = publishedOnly ? '?published_only=true' : '';
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/sites$query'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListSitesResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/plans — List persisted SiteBlueprints from Firestore.
  Future<ListPlansResponse> listPlans({
    required String baseUrl,
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/plans'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListPlansResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/plans/{blueprint_id} — Fetch a persisted SiteBlueprint.
  Future<SiteBlueprint> getPlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteBlueprint.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/plans/{blueprint_id} — Persist edits on an existing SiteBlueprint.
  Future<SiteBlueprint> updatePlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
    required SiteBlueprint blueprint,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required String blueprintId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/plans/{blueprint_id}/duplicate — Clone a persisted SiteBlueprint.
  Future<SiteBlueprint> duplicatePlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
    DuplicatePlanRequest? request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}/duplicate'),
      headers: _buildHeaders(
        googleIdToken: googleIdToken,
        jsonBody: request != null,
      ),
      body: request == null ? null : jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteBlueprint.fromJson(_decodeObject(response));
  }

  /// PATCH /api/v1/admin/sites/{site_id}/state — Toggle maintenance_mode, root tick, or showThemeSelector.
  Future<SiteStateUpdateResponse> updateSiteState({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpdateSiteStateRequest request,
  }) async {
    final http.Response response = await _httpClient.patch(
      Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/state'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteStateUpdateResponse.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/sites/{site_id}/content — Manually update published text/HTML/CSS at 0 tokens.
  Future<UpdateSiteContentResponse> updateSiteContent({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpdateSiteContentRequest request,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/content',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return UpdateSiteContentResponse.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/sites/{site_id} — Delete a managed website.
  Future<DeleteResourceResponse> deleteSite({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/plan — Run Control Plane /plan harness.
  Future<PlanSiteResponse> planSite({
    required String baseUrl,
    String? googleIdToken,
    required PlanSiteRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/sites/plan'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required BuildSiteRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/sites/build'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return BuildSiteResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/sync — Trigger cascading ETag + SHA-256 delta sync.
  Future<SyncSiteResponse> syncSite({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    SyncSiteRequest request = const SyncSiteRequest(),
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/sync'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SyncSiteResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/visual-effects — Fetch curated React Bits visual effects catalog.
  Future<VisualEffectsCatalogResponse> getVisualEffectsCatalog({
    required String baseUrl,
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/visual-effects'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return VisualEffectsCatalogResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/iterate — Surgical AI patch on targeted blocks.
  Future<IterateSitePatchResponse> iterateSitePatch({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required IterateSitePatchRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/iterate'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return IterateSitePatchResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/media/signed-url — Request direct-to-GCS PUT Signed URLs.
  Future<SignedUrlResponse> generateSignedUrls({
    required String baseUrl,
    String? googleIdToken,
    required SignedUrlRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/media/signed-url'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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

  /// GET /api/v1/admin/sites/{site_id}/catalog — List individual catalog items.
  Future<CatalogItemsListResponse> listCatalogItems({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    String? collectionName,
  }) async {
    final String query =
        collectionName != null && collectionName.trim().isNotEmpty
            ? '?collection_name=${Uri.encodeQueryComponent(collectionName.trim())}'
            : '';
    final http.Response response = await _httpClient.get(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog$query',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CatalogItemsListResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/catalog — Create an individual catalog item.
  Future<CatalogItem> createCatalogItem({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpsertCatalogItemRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CatalogItem.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/sites/{site_id}/catalog/{item_id} — Update an individual catalog item.
  Future<CatalogItem> updateCatalogItem({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required String itemId,
    required UpsertCatalogItemRequest request,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog/${Uri.encodeComponent(itemId)}',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CatalogItem.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/sites/{site_id}/catalog/{item_id} — Delete an individual catalog item.
  Future<DeleteResourceResponse> deleteCatalogItem({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required String itemId,
    String? collectionName,
  }) async {
    final String query =
        collectionName != null && collectionName.trim().isNotEmpty
            ? '?collection_name=${Uri.encodeQueryComponent(collectionName.trim())}'
            : '';
    final http.Response response = await _httpClient.delete(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog/${Uri.encodeComponent(itemId)}$query',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/catalog/ai-generate — Batch AI generation by column for a live site.
  Future<CatalogBatchGenerateResponse> batchGenerateSiteCatalog({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required CatalogBatchGenerateRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog/ai-generate',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CatalogBatchGenerateResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/plans/{blueprint_id}/catalog/ai-generate — Batch AI generation by column on a SiteBlueprint.
  Future<CatalogBatchGenerateResponse> batchGeneratePlanCatalog({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
    required CatalogBatchGenerateRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
        '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}/catalog/ai-generate',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CatalogBatchGenerateResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/sites/{site_id}/sources — Fetch unified global context sources.
  Future<SiteSourcesResponse> getSiteSources({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/sources',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteSourcesResponse.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/sites/{site_id}/sources — Replace unified global context sources.
  Future<SiteSourcesResponse> updateSiteSources({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpdateSiteSourcesRequest request,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/sources',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return SiteSourcesResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/styles — List built-in & custom WCAG AA style themes.
  Future<ListStylesResponse> listStyles({
    required String baseUrl,
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/styles'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListStylesResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/styles — Persist a manually designed WCAG AA custom style theme.
  Future<CustomStyleTheme> createStyle({
    required String baseUrl,
    String? googleIdToken,
    required CreateStyleRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/styles'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CustomStyleTheme.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/styles/generate — Generate a WCAG AA custom style theme via AI.
  Future<GenerateStyleResponse> generateStyleWithAi({
    required String baseUrl,
    String? googleIdToken,
    required GenerateStyleRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/styles/generate'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return GenerateStyleResponse.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/styles/{style_id} — Delete a custom style theme.
  Future<DeleteResourceResponse> deleteStyle({
    required String baseUrl,
    String? googleIdToken,
    required String styleId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/styles/${Uri.encodeComponent(styleId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/harness/skills — List modular Harness v3 skills.
  Future<List<HarnessSkillDescriptor>> listHarnessSkills({
    required String baseUrl,
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/harness/skills'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    final List<dynamic> decoded = _decodeList(response);
    return decoded
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (Map<dynamic, dynamic> raw) =>
              HarnessSkillDescriptor.fromJson(Map<String, dynamic>.from(raw)),
        )
        .toList();
  }

  /// GET /api/v1/admin/settings — Get Control Plane configuration, named connections, styles, and vault statuses.
  Future<AdminSettingsResponse> getAdminSettings({
    required String baseUrl,
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/settings'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// PUT /api/v1/admin/settings — Update global Control Plane technical presets.
  Future<AdminSettingsResponse> updateAdminSettings({
    required String baseUrl,
    String? googleIdToken,
    required AdminSettingsPayload payload,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse('$baseUrl/api/v1/admin/settings'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(payload.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/settings/secrets — Encrypt and store an API key.
  Future<AdminSettingsResponse> upsertSecret({
    required String baseUrl,
    String? googleIdToken,
    required UpsertSecretRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/settings/secrets'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required SecretProviderKey secretKey,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse(
        '$baseUrl/api/v1/admin/settings/secrets/${Uri.encodeComponent(secretKey.value)}',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/settings/connections — Create a named inference connection.
  Future<AdminSettingsResponse> createConnection({
    required String baseUrl,
    String? googleIdToken,
    required UpsertConnectionRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/settings/connections'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required String connectionId,
    required UpsertConnectionRequest request,
  }) async {
    final http.Response response = await _httpClient.put(
      Uri.parse(
        '$baseUrl/api/v1/admin/settings/connections/${Uri.encodeComponent(connectionId)}',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required String connectionId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse(
        '$baseUrl/api/v1/admin/settings/connections/${Uri.encodeComponent(connectionId)}',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/settings/integrations/telegram — Save unified Telegram Bot Token + Chat ID.
  Future<AdminSettingsResponse> upsertTelegram({
    required String baseUrl,
    String? googleIdToken,
    required UpsertTelegramRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/settings/integrations/telegram'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/settings/integrations/telegram'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminSettingsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/endpoints/probe — Test endpoint connectivity and discover models + efforts.
  Future<EndpointProbeResponse> probeEndpoint({
    required String baseUrl,
    String? googleIdToken,
    required EndpointProbeRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/endpoints/probe'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    ChaosTriggerRequest request = const ChaosTriggerRequest(),
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/chaos/trigger-500'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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

  /// GET /api/v1/admin/telemetry/summary — Persistent cookieless KPI summary.
  Future<TelemetrySummaryResponse> getTelemetrySummary({
    required String baseUrl,
    String? googleIdToken,
    String? siteId,
    int days = 7,
  }) async {
    final Map<String, String> qp = <String, String>{'days': '$days'};
    if (siteId != null && siteId.trim().isNotEmpty) {
      qp['site_id'] = siteId.trim();
    }
    final Uri uri = Uri.parse('$baseUrl/api/v1/admin/telemetry/summary')
        .replace(queryParameters: qp);
    final http.Response response = await _httpClient.get(
      uri,
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return TelemetrySummaryResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/telemetry/events — Recent anonymized telemetry events.
  Future<TelemetryEventsResponse> getTelemetryEvents({
    required String baseUrl,
    String? googleIdToken,
    String? siteId,
    TelemetryEventType? eventType,
    int limit = 50,
  }) async {
    final Map<String, String> qp = <String, String>{'limit': '$limit'};
    if (siteId != null && siteId.trim().isNotEmpty) {
      qp['site_id'] = siteId.trim();
    }
    if (eventType != null) {
      qp['event_type'] = eventType.toJson();
    }
    final Uri uri = Uri.parse('$baseUrl/api/v1/admin/telemetry/events')
        .replace(queryParameters: qp);
    final http.Response response = await _httpClient.get(
      uri,
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return TelemetryEventsResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/sites/{site_id}/spec — Fetch published immutable SiteSpec.
  Future<SiteSpec> getPublishedSiteSpec({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/sites/${Uri.encodeComponent(siteId)}/spec'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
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
    String? googleIdToken,
  }) async {
    final Map<String, String> headers = _buildHeaders(
      googleIdToken: googleIdToken,
    )..['Accept'] = 'application/zip';
    final http.Response response = await _httpClient.get(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/export.zip',
      ),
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
    String? googleIdToken,
    required DecisionEvaluationRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/gateways/decision'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required GenerativeSynthesisRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/gateways/generative'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required SaveDraftRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/projects/draft'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required ApplyConfigNoAiRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/projects/apply-config'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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
    String? googleIdToken,
    required HarnessExecuteRequest request,
  }) async* {
    final http.Request req = http.Request(
      'POST',
      Uri.parse('$baseUrl/api/v1/admin/projects/run'),
    );
    req.headers.addAll(
      _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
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

    final String contentType =
        (streamed.headers['content-type'] ?? '').toLowerCase();
    if (contentType.isNotEmpty &&
        !contentType.contains('text/event-stream')) {
      final String body = await streamed.stream.bytesToString();
      final String summary = _summarizeBody(body);
      throw AdminApiException(
        statusCode: streamed.statusCode,
        message: summary.isEmpty
            ? 'El servidor no devolvió un stream SSE válido (Content-Type: $contentType).'
            : 'El servidor no devolvió un stream SSE válido ($summary).',
        errorCode: 'invalid_sse_content_type',
        rawBody: body,
      );
    }

    await for (final String line
        in streamed.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data:')) {
        continue;
      }
      final String rawJson = line.substring(5).trim();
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
    String? googleIdToken,
    required String runId,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/runs/${Uri.encodeComponent(runId)}/cancel'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CancelRunResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/runs — List harness execution runs, optionally filtered by site_id.
  Future<ListRunsResponse> listHarnessRuns({
    required String baseUrl,
    String? googleIdToken,
    String? siteId,
  }) async {
    final String query = siteId != null && siteId.trim().isNotEmpty
        ? '?site_id=${Uri.encodeQueryComponent(siteId.trim())}'
        : '';
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/runs$query'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListRunsResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/runs/{run_id} — Fetch complete harness trace & checkpoint state.
  Future<HarnessRunRecord> getHarnessRun({
    required String baseUrl,
    String? googleIdToken,
    required String runId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/runs/${Uri.encodeComponent(runId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return HarnessRunRecord.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/design-tokens/parse — Parse DESIGN.md or CSS variables into DesignTokens.
  Future<ParseDesignMdResponse> parseDesignMd({
    required String baseUrl,
    String? googleIdToken,
    required ParseDesignMdRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/design-tokens/parse'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ParseDesignMdResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/evaluators/compile-rubric — Compile evaluation rubric into editable criteria.
  Future<CompileEvaluatorRubricResponse> compileEvaluatorRubric({
    required String baseUrl,
    String? googleIdToken,
    required CompileEvaluatorRubricRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/evaluators/compile-rubric'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return CompileEvaluatorRubricResponse.fromJson(_decodeObject(response));
  }

  /// GET /api/v1/admin/sites/{site_id}/versions — List published SiteSpec version snapshots.
  Future<ListSiteVersionsResponse> listSiteVersions({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/versions',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListSiteVersionsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/sites/{site_id}/versions/{version}/restore — Rollback to an earlier snapshot.
  Future<RestoreVersionResponse> restoreSiteVersion({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required int version,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/versions/$version/restore',
      ),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return RestoreVersionResponse.fromJson(_decodeObject(response));
  }

  /// GET /auth/session — Check active HttpOnly passkey cookie session on same-origin proxy.
  Future<AdminAuthSessionStatus> fetchAuthSession(String baseUrl) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/auth/session'),
      headers: _buildHeaders(),
    );
    if (response.statusCode != 200) {
      return const AdminAuthSessionStatus(authenticated: false);
    }
    return AdminAuthSessionStatus.fromJson(_decodeObject(response));
  }

  /// POST /auth/passkey/login/options — Request discoverable WebAuthn login challenge.
  Future<PasskeyLoginOptionsResponse> postPasskeyLoginOptions(
    String baseUrl,
  ) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/auth/passkey/login/options'),
      headers: _buildHeaders(jsonBody: true),
      body: '{}',
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return PasskeyLoginOptionsResponse.fromJson(_decodeObject(response));
  }

  /// POST /auth/passkey/login/verify — Verify WebAuthn assertion and set HttpOnly cookie.
  Future<AdminAuthSessionStatus> postPasskeyLoginVerify(
    String baseUrl,
    PasskeyLoginVerifyRequest request,
  ) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/auth/passkey/login/verify'),
      headers: _buildHeaders(jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return AdminAuthSessionStatus.fromJson(_decodeObject(response));
  }

  /// POST /auth/passkey/logout — Revoke and clear HttpOnly passkey cookie session.
  Future<void> postPasskeyLogout(String baseUrl) async {
    await _httpClient.post(
      Uri.parse('$baseUrl/auth/passkey/logout'),
      headers: _buildHeaders(jsonBody: true),
      body: '{}',
    );
  }

  /// GET /api/v1/admin/passkeys — List registered passkeys for the Control Plane.
  Future<ListPasskeysResponse> listPasskeys({
    required String baseUrl,
    String? googleIdToken,
  }) async {
    final http.Response response = await _httpClient.get(
      Uri.parse('$baseUrl/api/v1/admin/passkeys'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return ListPasskeysResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/passkeys/register/options — Generate registration options.
  Future<PasskeyRegisterOptionsResponse> createPasskeyRegisterOptions({
    required String baseUrl,
    String? googleIdToken,
    PasskeyRegisterOptionsRequest request = const PasskeyRegisterOptionsRequest(),
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/passkeys/register/options'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return PasskeyRegisterOptionsResponse.fromJson(_decodeObject(response));
  }

  /// POST /api/v1/admin/passkeys/register/verify — Verify attestation and save passkey.
  Future<PasskeyItem> verifyPasskeyRegistration({
    required String baseUrl,
    String? googleIdToken,
    required PasskeyRegisterVerifyRequest request,
  }) async {
    final http.Response response = await _httpClient.post(
      Uri.parse('$baseUrl/api/v1/admin/passkeys/register/verify'),
      headers: _buildHeaders(googleIdToken: googleIdToken, jsonBody: true),
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return PasskeyItem.fromJson(_decodeObject(response));
  }

  /// DELETE /api/v1/admin/passkeys/{passkey_id} — Revoke and delete a registered passkey.
  Future<DeleteResourceResponse> deletePasskey({
    required String baseUrl,
    String? googleIdToken,
    required String passkeyId,
  }) async {
    final http.Response response = await _httpClient.delete(
      Uri.parse('$baseUrl/api/v1/admin/passkeys/${Uri.encodeComponent(passkeyId)}'),
      headers: _buildHeaders(googleIdToken: googleIdToken),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return DeleteResourceResponse.fromJson(_decodeObject(response));
  }

  void dispose() {
    _httpClient.close();
  }
}
