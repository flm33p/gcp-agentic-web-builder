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

  Future<T> _requestJson<T>(
    String method,
    Uri uri, {
    String? googleIdToken,
    Object? body,
    required T Function(Map<String, dynamic> json) fromJson,
  }) async {
    final bool hasBody = body != null;
    final Map<String, String> headers = _buildHeaders(
      googleIdToken: googleIdToken,
      jsonBody: hasBody,
    );
    final String? encodedBody = hasBody ? jsonEncode(body) : null;
    final http.Response response = switch (method) {
      'GET' => await _httpClient.get(uri, headers: headers),
      'POST' => await _httpClient.post(uri, headers: headers, body: encodedBody),
      'PUT' => await _httpClient.put(uri, headers: headers, body: encodedBody),
      'PATCH' => await _httpClient.patch(uri, headers: headers, body: encodedBody),
      'DELETE' => await _httpClient.delete(uri, headers: headers),
      _ => throw ArgumentError.value(method, 'method'),
    };
    if (response.statusCode != 200) {
      _throwHttpError(response);
    }
    return fromJson(_decodeObject(response));
  }

  /// GET /auth/config — Same-origin proxy OIDC configuration (`studio.` / `builder.`).
  Future<AdminAuthConfig> fetchAuthConfig(String baseUrl) => _requestJson(
        'GET',
        Uri.parse('$baseUrl/auth/config'),
        fromJson: AdminAuthConfig.fromJson,
      );

  /// GET /health — Service health, circuit breakers, and isolated plane quotas.
  Future<HealthResponse> fetchHealth(
    String baseUrl, {
    String? googleIdToken,
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/health'),
        googleIdToken: googleIdToken,
        fromJson: HealthResponse.fromJson,
      );

  /// GET /api/v1/admin/sites — List managed sites and sync status.
  Future<ListSitesResponse> listSites({
    required String baseUrl,
    String? googleIdToken,
    bool publishedOnly = false,
  }) {
    final String query = publishedOnly ? '?published_only=true' : '';
    return _requestJson(
      'GET',
      Uri.parse('$baseUrl/api/v1/admin/sites$query'),
      googleIdToken: googleIdToken,
      fromJson: ListSitesResponse.fromJson,
    );
  }

  /// GET /api/v1/admin/plans — List persisted SiteBlueprints from Firestore.
  Future<ListPlansResponse> listPlans({
    required String baseUrl,
    String? googleIdToken,
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/admin/plans'),
        googleIdToken: googleIdToken,
        fromJson: ListPlansResponse.fromJson,
      );

  /// GET /api/v1/admin/plans/{blueprint_id} — Fetch a persisted SiteBlueprint.
  Future<SiteBlueprint> getPlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
  }) =>
      _requestJson(
        'GET',
        Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}',
        ),
        googleIdToken: googleIdToken,
        fromJson: SiteBlueprint.fromJson,
      );

  /// PUT /api/v1/admin/plans/{blueprint_id} — Persist edits on an existing SiteBlueprint.
  Future<SiteBlueprint> updatePlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
    required SiteBlueprint blueprint,
  }) =>
      _requestJson(
        'PUT',
        Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}',
        ),
        googleIdToken: googleIdToken,
        body: blueprint.toJson(),
        fromJson: SiteBlueprint.fromJson,
      );

  /// DELETE /api/v1/admin/plans/{blueprint_id} — Delete a persisted SiteBlueprint.
  Future<DeleteResourceResponse> deletePlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}',
        ),
        googleIdToken: googleIdToken,
        fromJson: DeleteResourceResponse.fromJson,
      );

  /// POST /api/v1/admin/plans/{blueprint_id}/duplicate — Clone a persisted SiteBlueprint.
  Future<SiteBlueprint> duplicatePlan({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
    DuplicatePlanRequest? request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}/duplicate',
        ),
        googleIdToken: googleIdToken,
        body: request?.toJson(),
        fromJson: SiteBlueprint.fromJson,
      );

  /// PATCH /api/v1/admin/sites/{site_id}/state — Toggle maintenance_mode, root tick, or showThemeSelector.
  Future<SiteStateUpdateResponse> updateSiteState({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpdateSiteStateRequest request,
  }) =>
      _requestJson(
        'PATCH',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/state',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: SiteStateUpdateResponse.fromJson,
      );

  /// PUT /api/v1/admin/sites/{site_id}/content — Manually update published text/HTML/CSS at 0 tokens.
  Future<UpdateSiteContentResponse> updateSiteContent({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpdateSiteContentRequest request,
  }) =>
      _requestJson(
        'PUT',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/content',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: UpdateSiteContentResponse.fromJson,
      );

  /// DELETE /api/v1/admin/sites/{site_id} — Delete a managed website.
  Future<DeleteResourceResponse> deleteSite({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse('$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}'),
        googleIdToken: googleIdToken,
        fromJson: DeleteResourceResponse.fromJson,
      );

  /// POST /api/v1/admin/sites/plan — Run Control Plane /plan harness.
  Future<PlanSiteResponse> planSite({
    required String baseUrl,
    String? googleIdToken,
    required PlanSiteRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/sites/plan'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: PlanSiteResponse.fromJson,
      );

  /// POST /api/v1/admin/sites/build — Build collections, RAG indexes, and publish SiteSpec.
  Future<BuildSiteResponse> buildSite({
    required String baseUrl,
    String? googleIdToken,
    required BuildSiteRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/sites/build'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: BuildSiteResponse.fromJson,
      );

  /// POST /api/v1/admin/sites/{site_id}/sync — Trigger cascading ETag + SHA-256 delta sync.
  Future<SyncSiteResponse> syncSite({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    SyncSiteRequest request = const SyncSiteRequest(),
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/sync',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: SyncSiteResponse.fromJson,
      );

  /// GET /api/v1/admin/visual-effects — Fetch curated React Bits visual effects catalog.
  Future<VisualEffectsCatalogResponse> getVisualEffectsCatalog({
    required String baseUrl,
    String? googleIdToken,
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/admin/visual-effects'),
        googleIdToken: googleIdToken,
        fromJson: VisualEffectsCatalogResponse.fromJson,
      );

  /// POST /api/v1/admin/sites/{site_id}/iterate — Surgical AI patch on targeted blocks.
  Future<IterateSitePatchResponse> iterateSitePatch({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required IterateSitePatchRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/iterate',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: IterateSitePatchResponse.fromJson,
      );

  /// POST /api/v1/admin/sites/{site_id}/iterate/stream — Surgical AI patch over SSE with keepalives.
  Future<IterateSitePatchResponse> iterateSitePatchStream({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required IterateSitePatchRequest request,
    void Function(String message)? onStatus,
  }) async {
    final http.Request req = http.Request(
      'POST',
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/iterate/stream',
      ),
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

    String currentEvent = 'message';
    final StringBuffer dataBuf = StringBuffer();
    IterateSitePatchResponse? finalResponse;

    void handleFrame() {
      final String rawData = dataBuf.toString().trim();
      dataBuf.clear();
      final String eventName = currentEvent;
      currentEvent = 'message';
      if (rawData.isEmpty) {
        return;
      }
      final dynamic decoded = jsonDecode(rawData);
      if (decoded is! Map) {
        return;
      }
      final Map<String, dynamic> payload = Map<String, dynamic>.from(decoded);
      if (eventName == 'status') {
        final String msg = (payload['message'] as String? ?? '').trim();
        if (msg.isNotEmpty) {
          onStatus?.call(msg);
        }
      } else if (eventName == 'heartbeat') {
        final num? elapsed = payload['elapsed_seconds'] as num?;
        if (elapsed != null) {
          onStatus?.call('Esperando respuesta del modelo (${elapsed.toStringAsFixed(0)}s)...');
        }
      } else if (eventName == 'error') {
        final int code = (payload['status_code'] as num?)?.toInt() ?? 500;
        final String errCode =
            (payload['error_code'] as String? ?? 'iterate_stream_error').trim();
        final String msg =
            (payload['message'] as String? ?? 'Error durante la iteración con IA.').trim();
        throw AdminApiException(
          statusCode: code,
          errorCode: errCode,
          message: msg,
        );
      } else if (eventName == 'done') {
        finalResponse = IterateSitePatchResponse.fromJson(payload);
      }
    }

    await for (final String line
        in streamed.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.trim().isEmpty) {
        handleFrame();
        continue;
      }
      if (line.startsWith(':')) {
        continue;
      }
      if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (dataBuf.isNotEmpty) {
          dataBuf.write('\n');
        }
        dataBuf.write(line.substring(5).trim());
      }
    }
    if (dataBuf.isNotEmpty) {
      handleFrame();
    }

    if (finalResponse == null) {
      throw const AdminApiException(
        statusCode: 502,
        errorCode: 'incomplete_iterate_stream',
        message: 'El stream SSE finalizó sin devolver la nueva versión del sitio.',
      );
    }
    return finalResponse!;
  }

  /// GET /api/v1/admin/proposals — List staged MCP / agentic site edit proposals.
  Future<ListSiteEditProposalsResponse> listEditProposals({
    required String baseUrl,
    String? googleIdToken,
    String? siteId,
    EditProposalStatus? status,
  }) {
    final Map<String, String> queryParams = <String, String>{};
    if (siteId != null && siteId.trim().isNotEmpty) {
      queryParams['site_id'] = siteId.trim();
    }
    if (status != null) {
      queryParams['status'] = status.value;
    }
    final Uri uri = Uri.parse('$baseUrl/api/v1/admin/proposals').replace(
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
    return _requestJson(
      'GET',
      uri,
      googleIdToken: googleIdToken,
      fromJson: ListSiteEditProposalsResponse.fromJson,
    );
  }

  /// POST /api/v1/admin/proposals/{proposal_id}/approve — Manually approve & publish a proposal.
  Future<ApproveSiteEditProposalResponse> approveEditProposal({
    required String baseUrl,
    String? googleIdToken,
    required String proposalId,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/proposals/${Uri.encodeComponent(proposalId)}/approve',
        ),
        googleIdToken: googleIdToken,
        body: const <String, dynamic>{},
        fromJson: ApproveSiteEditProposalResponse.fromJson,
      );

  /// POST /api/v1/admin/proposals/{proposal_id}/reject — Reject a staged edit proposal.
  Future<RejectSiteEditProposalResponse> rejectEditProposal({
    required String baseUrl,
    String? googleIdToken,
    required String proposalId,
    String? reason,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/proposals/${Uri.encodeComponent(proposalId)}/reject',
        ),
        googleIdToken: googleIdToken,
        body: RejectSiteEditProposalRequest(reason: reason).toJson(),
        fromJson: RejectSiteEditProposalResponse.fromJson,
      );

  /// POST /api/v1/admin/media/signed-url — Request direct-to-GCS PUT Signed URLs.
  Future<SignedUrlResponse> generateSignedUrls({
    required String baseUrl,
    String? googleIdToken,
    required SignedUrlRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/media/signed-url'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: SignedUrlResponse.fromJson,
      );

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

  /// POST /api/v1/admin/sites/{site_id}/media/{asset_id}/replace-signed-url — Signed URL overwriting the asset in place.
  Future<MediaReplaceSignedUrlResponse> generateMediaReplaceSignedUrl({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required String assetId,
    required MediaReplaceSignedUrlRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/media/${Uri.encodeComponent(assetId)}/replace-signed-url',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: MediaReplaceSignedUrlResponse.fromJson,
      );

  /// DELETE /api/v1/admin/sites/{site_id}/media/{asset_id} — Remove an asset from the catalogue.
  Future<MediaDeleteResponse> deleteMediaAsset({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required String assetId,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/media/${Uri.encodeComponent(assetId)}',
        ),
        googleIdToken: googleIdToken,
        fromJson: MediaDeleteResponse.fromJson,
      );

  /// GET /api/v1/admin/sites/{site_id}/catalog — List individual catalog items.
  Future<CatalogItemsListResponse> listCatalogItems({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    String? collectionName,
  }) {
    final String query =
        collectionName != null && collectionName.trim().isNotEmpty
            ? '?collection_name=${Uri.encodeQueryComponent(collectionName.trim())}'
            : '';
    return _requestJson(
      'GET',
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog$query',
      ),
      googleIdToken: googleIdToken,
      fromJson: CatalogItemsListResponse.fromJson,
    );
  }

  /// POST /api/v1/admin/sites/{site_id}/catalog — Create an individual catalog item.
  Future<CatalogItem> createCatalogItem({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required UpsertCatalogItemRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: CatalogItem.fromJson,
      );

  /// PUT /api/v1/admin/sites/{site_id}/catalog/{item_id} — Update an individual catalog item.
  Future<CatalogItem> updateCatalogItem({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required String itemId,
    required UpsertCatalogItemRequest request,
  }) =>
      _requestJson(
        'PUT',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog/${Uri.encodeComponent(itemId)}',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: CatalogItem.fromJson,
      );

  /// DELETE /api/v1/admin/sites/{site_id}/catalog/{item_id} — Delete an individual catalog item.
  Future<DeleteResourceResponse> deleteCatalogItem({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required String itemId,
    String? collectionName,
  }) {
    final String query =
        collectionName != null && collectionName.trim().isNotEmpty
            ? '?collection_name=${Uri.encodeQueryComponent(collectionName.trim())}'
            : '';
    return _requestJson(
      'DELETE',
      Uri.parse(
        '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog/${Uri.encodeComponent(itemId)}$query',
      ),
      googleIdToken: googleIdToken,
      fromJson: DeleteResourceResponse.fromJson,
    );
  }

  /// POST /api/v1/admin/sites/{site_id}/catalog/ai-generate — Batch AI generation by column for a live site.
  Future<CatalogBatchGenerateResponse> batchGenerateSiteCatalog({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required CatalogBatchGenerateRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/catalog/ai-generate',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: CatalogBatchGenerateResponse.fromJson,
      );

  /// POST /api/v1/admin/plans/{blueprint_id}/catalog/ai-generate — Batch AI generation by column on a SiteBlueprint.
  Future<CatalogBatchGenerateResponse> batchGeneratePlanCatalog({
    required String baseUrl,
    String? googleIdToken,
    required String blueprintId,
    required CatalogBatchGenerateRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/plans/${Uri.encodeComponent(blueprintId)}/catalog/ai-generate',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: CatalogBatchGenerateResponse.fromJson,
      );

  /// GET /api/v1/admin/styles — List built-in & custom WCAG AA style themes.
  Future<ListStylesResponse> listStyles({
    required String baseUrl,
    String? googleIdToken,
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/admin/styles'),
        googleIdToken: googleIdToken,
        fromJson: ListStylesResponse.fromJson,
      );

  /// POST /api/v1/admin/styles — Persist a manually designed WCAG AA custom style theme.
  Future<CustomStyleTheme> createStyle({
    required String baseUrl,
    String? googleIdToken,
    required CreateStyleRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/styles'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: CustomStyleTheme.fromJson,
      );

  /// POST /api/v1/admin/styles/generate — Generate a WCAG AA custom style theme via AI.
  Future<GenerateStyleResponse> generateStyleWithAi({
    required String baseUrl,
    String? googleIdToken,
    required GenerateStyleRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/styles/generate'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: GenerateStyleResponse.fromJson,
      );

  /// DELETE /api/v1/admin/styles/{style_id} — Delete a custom style theme.
  Future<DeleteResourceResponse> deleteStyle({
    required String baseUrl,
    String? googleIdToken,
    required String styleId,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse('$baseUrl/api/v1/admin/styles/${Uri.encodeComponent(styleId)}'),
        googleIdToken: googleIdToken,
        fromJson: DeleteResourceResponse.fromJson,
      );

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
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/admin/settings'),
        googleIdToken: googleIdToken,
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// PUT /api/v1/admin/settings — Update global Control Plane technical presets.
  Future<AdminSettingsResponse> updateAdminSettings({
    required String baseUrl,
    String? googleIdToken,
    required AdminSettingsPayload payload,
  }) =>
      _requestJson(
        'PUT',
        Uri.parse('$baseUrl/api/v1/admin/settings'),
        googleIdToken: googleIdToken,
        body: payload.toJson(),
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// POST /api/v1/admin/settings/secrets — Encrypt and store an API key.
  Future<AdminSettingsResponse> upsertSecret({
    required String baseUrl,
    String? googleIdToken,
    required UpsertSecretRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/settings/secrets'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// DELETE /api/v1/admin/settings/secrets/{secret_key} — Purge an API key from the vault.
  Future<AdminSettingsResponse> deleteSecret({
    required String baseUrl,
    String? googleIdToken,
    required SecretProviderKey secretKey,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse(
          '$baseUrl/api/v1/admin/settings/secrets/${Uri.encodeComponent(secretKey.value)}',
        ),
        googleIdToken: googleIdToken,
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// POST /api/v1/admin/settings/connections — Create a named inference connection.
  Future<AdminSettingsResponse> createConnection({
    required String baseUrl,
    String? googleIdToken,
    required UpsertConnectionRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/settings/connections'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// PUT /api/v1/admin/settings/connections/{connection_id} — Update a named inference connection.
  Future<AdminSettingsResponse> updateConnection({
    required String baseUrl,
    String? googleIdToken,
    required String connectionId,
    required UpsertConnectionRequest request,
  }) =>
      _requestJson(
        'PUT',
        Uri.parse(
          '$baseUrl/api/v1/admin/settings/connections/${Uri.encodeComponent(connectionId)}',
        ),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// DELETE /api/v1/admin/settings/connections/{connection_id} — Delete a named inference connection.
  Future<AdminSettingsResponse> deleteConnection({
    required String baseUrl,
    String? googleIdToken,
    required String connectionId,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse(
          '$baseUrl/api/v1/admin/settings/connections/${Uri.encodeComponent(connectionId)}',
        ),
        googleIdToken: googleIdToken,
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// POST /api/v1/admin/settings/integrations/telegram — Save unified Telegram Bot Token + Chat ID.
  Future<AdminSettingsResponse> upsertTelegram({
    required String baseUrl,
    String? googleIdToken,
    required UpsertTelegramRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/settings/integrations/telegram'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// DELETE /api/v1/admin/settings/integrations/telegram — Delete unified Telegram integration.
  Future<AdminSettingsResponse> deleteTelegram({
    required String baseUrl,
    String? googleIdToken,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse('$baseUrl/api/v1/admin/settings/integrations/telegram'),
        googleIdToken: googleIdToken,
        fromJson: AdminSettingsResponse.fromJson,
      );

  /// POST /api/v1/admin/endpoints/probe — Test endpoint connectivity and discover models + efforts.
  Future<EndpointProbeResponse> probeEndpoint({
    required String baseUrl,
    String? googleIdToken,
    required EndpointProbeRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/endpoints/probe'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: EndpointProbeResponse.fromJson,
      );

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
  }) {
    final Map<String, String> qp = <String, String>{'days': '$days'};
    if (siteId != null && siteId.trim().isNotEmpty) {
      qp['site_id'] = siteId.trim();
    }
    return _requestJson(
      'GET',
      Uri.parse('$baseUrl/api/v1/admin/telemetry/summary')
          .replace(queryParameters: qp),
      googleIdToken: googleIdToken,
      fromJson: TelemetrySummaryResponse.fromJson,
    );
  }

  /// GET /api/v1/admin/telemetry/events — Recent anonymized telemetry events.
  Future<TelemetryEventsResponse> getTelemetryEvents({
    required String baseUrl,
    String? googleIdToken,
    String? siteId,
    TelemetryEventType? eventType,
    int limit = 50,
  }) {
    final Map<String, String> qp = <String, String>{'limit': '$limit'};
    if (siteId != null && siteId.trim().isNotEmpty) {
      qp['site_id'] = siteId.trim();
    }
    if (eventType != null) {
      qp['event_type'] = eventType.toJson();
    }
    return _requestJson(
      'GET',
      Uri.parse('$baseUrl/api/v1/admin/telemetry/events')
          .replace(queryParameters: qp),
      googleIdToken: googleIdToken,
      fromJson: TelemetryEventsResponse.fromJson,
    );
  }

  /// GET /api/v1/sites/{site_id}/spec — Fetch published immutable SiteSpec.
  Future<SiteSpec> getPublishedSiteSpec({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/sites/${Uri.encodeComponent(siteId)}/spec'),
        googleIdToken: googleIdToken,
        fromJson: SiteSpec.fromJson,
      );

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

  /// POST /api/v1/admin/projects/draft — Save blueprint draft without consuming AI tokens.
  Future<SiteBlueprint> saveProjectDraft({
    required String baseUrl,
    String? googleIdToken,
    required SaveDraftRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/projects/draft'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: SiteBlueprint.fromJson,
      );

  /// POST /api/v1/admin/projects/apply-config — Apply safe config changes at 0 tokens.
  Future<ApplyConfigNoAiResponse> applyConfigNoAi({
    required String baseUrl,
    String? googleIdToken,
    required ApplyConfigNoAiRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/projects/apply-config'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: ApplyConfigNoAiResponse.fromJson,
      );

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
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/runs/${Uri.encodeComponent(runId)}/cancel',
        ),
        googleIdToken: googleIdToken,
        fromJson: CancelRunResponse.fromJson,
      );

  /// GET /api/v1/admin/runs/{run_id} — Fetch complete harness trace & checkpoint state.
  Future<HarnessRunRecord> getHarnessRun({
    required String baseUrl,
    String? googleIdToken,
    required String runId,
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/admin/runs/${Uri.encodeComponent(runId)}'),
        googleIdToken: googleIdToken,
        fromJson: HarnessRunRecord.fromJson,
      );

  /// POST /api/v1/admin/design-tokens/parse — Parse DESIGN.md or CSS variables into DesignTokens.
  Future<ParseDesignMdResponse> parseDesignMd({
    required String baseUrl,
    String? googleIdToken,
    required ParseDesignMdRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/design-tokens/parse'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: ParseDesignMdResponse.fromJson,
      );

  /// POST /api/v1/admin/evaluators/compile-rubric — Compile evaluation rubric into editable criteria.
  Future<CompileEvaluatorRubricResponse> compileEvaluatorRubric({
    required String baseUrl,
    String? googleIdToken,
    required CompileEvaluatorRubricRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/evaluators/compile-rubric'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: CompileEvaluatorRubricResponse.fromJson,
      );

  /// GET /api/v1/admin/sites/{site_id}/versions — List published SiteSpec version snapshots.
  Future<ListSiteVersionsResponse> listSiteVersions({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
  }) =>
      _requestJson(
        'GET',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/versions',
        ),
        googleIdToken: googleIdToken,
        fromJson: ListSiteVersionsResponse.fromJson,
      );

  /// POST /api/v1/admin/sites/{site_id}/versions/{version}/restore — Rollback to an earlier snapshot.
  Future<RestoreVersionResponse> restoreSiteVersion({
    required String baseUrl,
    String? googleIdToken,
    required String siteId,
    required int version,
  }) =>
      _requestJson(
        'POST',
        Uri.parse(
          '$baseUrl/api/v1/admin/sites/${Uri.encodeComponent(siteId)}/versions/$version/restore',
        ),
        googleIdToken: googleIdToken,
        fromJson: RestoreVersionResponse.fromJson,
      );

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
  ) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/auth/passkey/login/options'),
        body: const <String, dynamic>{},
        fromJson: PasskeyLoginOptionsResponse.fromJson,
      );

  /// POST /auth/passkey/login/verify — Verify WebAuthn assertion and set HttpOnly cookie.
  Future<AdminAuthSessionStatus> postPasskeyLoginVerify(
    String baseUrl,
    PasskeyLoginVerifyRequest request,
  ) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/auth/passkey/login/verify'),
        body: request.toJson(),
        fromJson: AdminAuthSessionStatus.fromJson,
      );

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
  }) =>
      _requestJson(
        'GET',
        Uri.parse('$baseUrl/api/v1/admin/passkeys'),
        googleIdToken: googleIdToken,
        fromJson: ListPasskeysResponse.fromJson,
      );

  /// POST /api/v1/admin/passkeys/register/options — Generate registration options.
  Future<PasskeyRegisterOptionsResponse> createPasskeyRegisterOptions({
    required String baseUrl,
    String? googleIdToken,
    PasskeyRegisterOptionsRequest request = const PasskeyRegisterOptionsRequest(),
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/passkeys/register/options'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: PasskeyRegisterOptionsResponse.fromJson,
      );

  /// POST /api/v1/admin/passkeys/register/verify — Verify attestation and save passkey.
  Future<PasskeyItem> verifyPasskeyRegistration({
    required String baseUrl,
    String? googleIdToken,
    required PasskeyRegisterVerifyRequest request,
  }) =>
      _requestJson(
        'POST',
        Uri.parse('$baseUrl/api/v1/admin/passkeys/register/verify'),
        googleIdToken: googleIdToken,
        body: request.toJson(),
        fromJson: PasskeyItem.fromJson,
      );

  /// DELETE /api/v1/admin/passkeys/{passkey_id} — Revoke and delete a registered passkey.
  Future<DeleteResourceResponse> deletePasskey({
    required String baseUrl,
    String? googleIdToken,
    required String passkeyId,
  }) =>
      _requestJson(
        'DELETE',
        Uri.parse(
          '$baseUrl/api/v1/admin/passkeys/${Uri.encodeComponent(passkeyId)}',
        ),
        googleIdToken: googleIdToken,
        fromJson: DeleteResourceResponse.fromJson,
      );

  void dispose() {
    _httpClient.close();
  }
}
