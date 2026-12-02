import 'dart:convert';
import 'package:flutter/foundation.dart';

/// Supported authentication providers for the private Admin SPA.
enum AdminAuthProvider {
  googleOidc('google_oidc', 'Google Identity Services (studio.)'),
  passkey('passkey', 'Passkey (studio.)'),
  localDev('local_dev', 'Desarrollo Local (localhost)');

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
    required this.googleIdToken,
    this.demoMode = false,
    required this.authenticatedAt,
  });

  final String adminEmail;
  final String displayName;
  final AdminAuthProvider provider;
  final String backendBaseUrl;
  final String googleIdToken;
  final bool demoMode;
  final DateTime authenticatedAt;
}

/// Manages Google Identity Services (GIS) OIDC authentication on `studio.`
/// and isolated Demo sessions on `builder.` without static bearer tokens.
class AuthService extends ChangeNotifier {
  /// Compile-time `--dart-define=BACKEND_API_URL=...` injected during Docker/CI builds.
  static const String configuredBackendApiUrl =
      String.fromEnvironment('BACKEND_API_URL');

  /// Compile-time `--dart-define=GOOGLE_OAUTH_CLIENT_ID=...` optional fallback for local Web.
  static const String configuredGoogleClientId =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID');

  /// Returns `true` when [host] belongs to an isolated Demo Admin Panel domain.
  static bool isDemoHost(String host) {
    final String lower = host.trim().toLowerCase();
    return lower.startsWith('builder.') ||
        lower.startsWith('demo-admin.') ||
        lower.contains('demo-admin-panel');
  }

  /// Returns `true` when the browser host belongs to an isolated Demo Admin Panel.
  static bool get isDemoIsolatedBuild {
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

  /// Decodes a Google OIDC JWT payload claims map if valid base64url JSON.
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

  /// Signs into `studio.` using a Google Identity Services ID Token (OIDC).
  void signInWithGoogleIdToken({
    required String backendBaseUrl,
    required String idToken,
    String fallbackEmail = 'admin@flm33p.com',
  }) {
    final String cleanUrl = _normalizeBaseUrl(backendBaseUrl);
    if (cleanUrl.isNotEmpty) {
      final Uri? parsedUri = Uri.tryParse(cleanUrl);
      if (parsedUri == null ||
          !(parsedUri.isScheme('http') || parsedUri.isScheme('https')) ||
          parsedUri.host.isEmpty) {
        throw ArgumentError(
          'La URL del backend debe comenzar por http:// o https:// (o quedar vacía para same-origin).',
        );
      }
    }
    final String cleanToken = idToken.trim();
    if (cleanToken.split('.').length != 3) {
      throw ArgumentError('El Google ID Token recibido no tiene formato JWT válido.');
    }

    String resolvedEmail = fallbackEmail.trim().isEmpty
        ? 'admin@flm33p.com'
        : fallbackEmail.trim();
    String resolvedName = 'Control Plane Admin';
    final Map<String, dynamic>? claims = decodeJwtClaims(cleanToken);
    if (claims != null) {
      if (claims['email'] is String && (claims['email'] as String).trim().isNotEmpty) {
        resolvedEmail = (claims['email'] as String).trim();
      }
      if (claims['name'] is String && (claims['name'] as String).trim().isNotEmpty) {
        resolvedName = (claims['name'] as String).trim();
      }
    }

    _backendBaseUrl = cleanUrl;
    _session = AdminSession(
      adminEmail: resolvedEmail,
      displayName: resolvedName,
      provider: AdminAuthProvider.googleOidc,
      backendBaseUrl: cleanUrl,
      googleIdToken: cleanToken,
      demoMode: false,
      authenticatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  /// Connects to a local FastAPI development server (`localhost` / `127.0.0.1`) without OIDC.
  void signInWithPasskey({
    required String backendBaseUrl,
    required String adminEmail,
  }) {
    final String cleanUrl = _normalizeBaseUrl(backendBaseUrl);
    final String resolvedEmail = adminEmail.trim().isEmpty
        ? 'admin@flm33p.com'
        : adminEmail.trim().toLowerCase();
    _backendBaseUrl = cleanUrl;
    _session = AdminSession(
      adminEmail: resolvedEmail,
      displayName: 'Control Plane Admin',
      provider: AdminAuthProvider.passkey,
      backendBaseUrl: cleanUrl,
      googleIdToken: '',
      demoMode: false,
      authenticatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  /// Connects to a local FastAPI development server (`localhost` / `127.0.0.1`) without OIDC.
  void signInLocalDev({
    String backendBaseUrl = 'http://localhost:8080',
    String adminEmail = 'dev@localhost',
  }) {
    final String cleanUrl = _normalizeBaseUrl(backendBaseUrl);
    if (!isLocalBackendUrl(cleanUrl)) {
      throw ArgumentError(
        'El acceso sin Google Identity solo está permitido contra http://localhost o http://127.0.0.1.',
      );
    }
    _backendBaseUrl = cleanUrl;
    _session = AdminSession(
      adminEmail: adminEmail.trim().isEmpty ? 'dev@localhost' : adminEmail.trim(),
      displayName: 'Local Developer',
      provider: AdminAuthProvider.localDev,
      backendBaseUrl: cleanUrl,
      googleIdToken: '',
      demoMode: false,
      authenticatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
  }

  /// Convenience sign-in for isolated Demo mode (`builder.`) without backend connectivity.
  void signInDemo({String backendBaseUrl = 'http://localhost:8080'}) {
    _backendBaseUrl = _normalizeBaseUrl(backendBaseUrl);
    _session = AdminSession(
      adminEmail: 'architect@gcp-web-engine.dev',
      displayName: 'Demo Sandbox Architect',
      provider: AdminAuthProvider.localDev,
      backendBaseUrl: _backendBaseUrl,
      googleIdToken: '',
      demoMode: true,
      authenticatedAt: DateTime.now().toUtc(),
    );
    notifyListeners();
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
        googleIdToken: current.googleIdToken,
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
