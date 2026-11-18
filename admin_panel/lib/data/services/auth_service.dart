import 'dart:convert';
import 'package:flutter/foundation.dart';

/// Supported authentication providers for the private Admin SPA.
enum AdminAuthProvider {
  firebaseGoogleOAuth('firebase_google_oauth', 'Firebase Auth / Google OAuth JWT'),
  bearerToken('bearer_token', 'Control Plane Bearer Token');

  const AdminAuthProvider(this.id, this.label);
  final String id;
  final String label;
}

/// Immutable Admin authentication session for Control Plane requests.
class AdminSession {
  const AdminSession({
    required this.adminEmail,
    required this.displayName,
    required this.provider,
    required this.backendBaseUrl,
    required this.bearerToken,
    this.oauthJwt,
    this.demoMode = false,
    required this.authenticatedAt,
  });

  final String adminEmail;
  final String displayName;
  final AdminAuthProvider provider;
  final String backendBaseUrl;
  final String bearerToken;
  final String? oauthJwt;
  final bool demoMode;
  final DateTime authenticatedAt;

  /// Masks secret credentials when displaying session details in the UI.
  String get maskedToken {
    if (bearerToken.length <= 6) {
      return '******';
    }
    return '${bearerToken.substring(0, 4)}••••${bearerToken.substring(bearerToken.length - 3)}';
  }
}

/// Manages Admin OAuth JWT / Firebase Auth + Control Plane Bearer credentials.
class AuthService extends ChangeNotifier {
  AuthService({
    String initialBaseUrl = 'http://localhost:8080',
  }) : _backendBaseUrl = _normalizeBaseUrl(initialBaseUrl);

  AdminSession? _session;
  String _backendBaseUrl;

  AdminSession? get session => _session;
  bool get isAuthenticated => _session != null;
  String get backendBaseUrl => _session?.backendBaseUrl ?? _backendBaseUrl;

  static String detectDefaultBackendBaseUrl() {
    if (!kIsWeb) {
      return 'http://localhost:8080';
    }
    try {
      final Uri base = Uri.base;
      final String current = base.toString();
      final RegExpMatch? blobMatch =
          RegExp(r'^blob:(https?://[^/]+)', caseSensitive: false).firstMatch(current);
      if (blobMatch != null) {
        return blobMatch.group(1)!;
      }
      if (base.scheme == 'https' && base.host.isNotEmpty) {
        return '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}';
      }
    } catch (_) {
      // Fallback safely when running inside sandboxed blob/opaque origins.
    }
    return 'http://localhost:8080';
  }

  static String _normalizeBaseUrl(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return detectDefaultBackendBaseUrl();
    }
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  /// Validates and decodes an OAuth / Firebase JWT payload claims if present.
  static Map<String, dynamic>? decodeJwtClaims(String jwt) {
    final List<String> parts = jwt.trim().split('.');
    if (parts.length != 3) {
      return null;
    }
    try {
      final String normalized = base64Url.normalize(parts[1]);
      final String jsonText = utf8.decode(base64Url.decode(normalized));
      final Object? decoded = jsonDecode(jsonText);
      if (decoded is Map<dynamic, dynamic>) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Signs in using OAuth JWT (Firebase Auth / Google Identity) + Control Plane Bearer token.
  void signIn({
    required String backendBaseUrl,
    required String bearerToken,
    required AdminAuthProvider provider,
    String adminEmail = 'admin@tudominio.com',
    String? oauthJwt,
    bool demoMode = false,
  }) {
    final String cleanUrl = _normalizeBaseUrl(backendBaseUrl);
    final Uri? parsedUri = Uri.tryParse(cleanUrl);
    if (parsedUri == null ||
        !(parsedUri.isScheme('http') || parsedUri.isScheme('https')) ||
        parsedUri.host.isEmpty) {
      throw ArgumentError('La URL del backend debe comenzar por http:// o https://');
    }
    final String cleanToken = bearerToken.trim();
    if (!demoMode && cleanToken.isEmpty) {
      throw ArgumentError('Debes indicar el MCP_ADMIN_TOKEN / Bearer Token.');
    }

    String resolvedEmail = adminEmail.trim().isEmpty ? 'admin@tudominio.com' : adminEmail.trim();
    String resolvedName = 'Platform Admin';
    final String? trimmedJwt = oauthJwt?.trim();
    if (provider == AdminAuthProvider.firebaseGoogleOAuth &&
        trimmedJwt != null &&
        trimmedJwt.isNotEmpty) {
      final Map<String, dynamic>? claims = decodeJwtClaims(trimmedJwt);
      if (claims != null) {
        if (claims['email'] is String && (claims['email'] as String).isNotEmpty) {
          resolvedEmail = claims['email'] as String;
        }
        if (claims['name'] is String && (claims['name'] as String).isNotEmpty) {
          resolvedName = claims['name'] as String;
        }
      }
    }

    _backendBaseUrl = cleanUrl;
    _session = AdminSession(
      adminEmail: resolvedEmail,
      displayName: resolvedName,
      provider: provider,
      backendBaseUrl: cleanUrl,
      bearerToken: cleanToken.isEmpty ? 'demo-admin-token' : cleanToken,
      oauthJwt: (trimmedJwt != null && trimmedJwt.isNotEmpty) ? trimmedJwt : null,
      demoMode: demoMode,
      authenticatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  /// Convenience sign-in for local demo mode without needing a running backend.
  void signInDemo({String backendBaseUrl = 'http://localhost:8080'}) {
    signIn(
      backendBaseUrl: backendBaseUrl,
      bearerToken: 'dev-mcp-admin-token',
      provider: AdminAuthProvider.firebaseGoogleOAuth,
      adminEmail: 'architect@gcp-web-engine.dev',
      demoMode: true,
    );
  }

  void updateBackendUrl(String newUrl) {
    _backendBaseUrl = _normalizeBaseUrl(newUrl);
    if (_session != null) {
      final AdminSession current = _session!;
      _session = AdminSession(
        adminEmail: current.adminEmail,
        displayName: current.displayName,
        provider: current.provider,
        backendBaseUrl: _backendBaseUrl,
        bearerToken: current.bearerToken,
        oauthJwt: current.oauthJwt,
        demoMode: current.demoMode,
        authenticatedAt: current.authenticatedAt,
      );
    }
    notifyListeners();
  }

  void signOut() {
    _session = null;
    notifyListeners();
  }
}
