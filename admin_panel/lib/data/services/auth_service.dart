import 'dart:convert';
import 'package:flutter/foundation.dart';

/// Supported authentication providers for the private Admin SPA.
enum AdminAuthProvider {
  googleOidc('google_oidc', 'Google Identity OIDC (studio.)'),
  localDev('local_dev', 'Desarrollo Local');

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
  /// Compile-time `--dart-define=BACKEND_API_URL=...` injected during Docker/CI builds.
  static const String configuredBackendApiUrl =
      String.fromEnvironment('BACKEND_API_URL');

  /// Compile-time `--dart-define=PANEL_MODE=private|demo_isolated` injected during builds.
  static const String configuredPanelMode =
      String.fromEnvironment('PANEL_MODE', defaultValue: 'private');

  /// Returns `true` when [host] belongs to an isolated Demo Admin Panel domain.
  static bool isDemoHost(String host) {
    final String lower = host.trim().toLowerCase();
    return lower.startsWith('builder.') ||
        lower.startsWith('demo-admin.') ||
        lower.contains('demo-admin-panel');
  }

  /// Returns `true` when running as the isolated Demo Admin Panel build or host.
  static bool get isDemoIsolatedBuild {
    if (configuredPanelMode.trim().toLowerCase() == 'demo_isolated') {
      return true;
    }
    if (kIsWeb) {
      try {
        if (isDemoHost(Uri.base.host)) {
          return true;
        }
      } catch (_) {
        // Ignore opaque/sandboxed origins.
      }
    }
    return false;
  }

  AuthService({
    String? initialBaseUrl,
  }) : _backendBaseUrl = _normalizeBaseUrl(
          initialBaseUrl ?? detectDefaultBackendBaseUrl(),
        );

  AdminSession? _session;
  String _backendBaseUrl;

  AdminSession? get session => _session;
  bool get isAuthenticated => _session != null;
  String get backendBaseUrl => _session?.backendBaseUrl ?? _backendBaseUrl;

  static String detectDefaultBackendBaseUrl({String? configuredUrlOverride}) {
    final String configured =
        (configuredUrlOverride ?? configuredBackendApiUrl).trim();
    if (configured.isNotEmpty) {
      return configured.endsWith('/')
          ? configured.substring(0, configured.length - 1)
          : configured;
    }
    if (!kIsWeb) {
      return 'http://localhost:8080';
    }
    try {
      final String host = Uri.base.host.toLowerCase();
      if (host == 'localhost' || host == '127.0.0.1' || host.isEmpty) {
        return 'http://localhost:8080';
      }
    } catch (_) {
      return 'http://localhost:8080';
    }
    return '';
  }

  static String _normalizeBaseUrl(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  static bool isLocalBackendUrl(String cleanUrl) {
    if (cleanUrl.isEmpty) {
      return false;
    }
    final Uri? parsed = Uri.tryParse(cleanUrl);
    if (parsed == null) {
      return false;
    }
    final String host = parsed.host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1';
  }

  /// Validates and decodes an OAuth / Google OIDC JWT payload claims if present.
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

  /// Signs in using Google Identity OIDC ID Token (studio.) or local development session.
  void signIn({
    required String backendBaseUrl,
    required String bearerToken,
    required AdminAuthProvider provider,
    String adminEmail = 'admin@tudominio.com',
    String? oauthJwt,
    bool demoMode = false,
  }) {
    final String cleanUrl = _normalizeBaseUrl(backendBaseUrl);
    if (cleanUrl.isNotEmpty) {
      final Uri? parsedUri = Uri.tryParse(cleanUrl);
      if (parsedUri == null ||
          !(parsedUri.isScheme('http') || parsedUri.isScheme('https')) ||
          parsedUri.host.isEmpty) {
        throw ArgumentError('La URL del backend debe comenzar por http:// o https://');
      }
    }
    final String cleanToken = bearerToken.trim();
    if (!demoMode && !isLocalBackendUrl(cleanUrl) && cleanToken.isEmpty) {
      throw ArgumentError(
        'Debes indicar un Google OIDC ID Token válido para autenticar el Control Plane.',
      );
    }

    String resolvedEmail = adminEmail.trim().isEmpty ? 'admin@tudominio.com' : adminEmail.trim();
    String resolvedName = 'Platform Admin';
    final String? trimmedJwt = (oauthJwt != null && oauthJwt.trim().isNotEmpty)
        ? oauthJwt.trim()
        : (cleanToken.split('.').length == 3 ? cleanToken : null);
    if (provider == AdminAuthProvider.googleOidc &&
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
      bearerToken: cleanToken,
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
      bearerToken: '',
      provider: AdminAuthProvider.localDev,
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
