import 'package:flutter/foundation.dart';

import '../../../../data/services/admin_api_client.dart';
import '../../../../data/services/auth_service.dart';
import '../../../core/utils/google_identity_bridge.dart';

/// ViewModel managing Google Identity Services login (`studio.`),
/// localhost development fallback, and isolated Demo mode (`builder.`).
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    required AuthService authService,
    AdminApiClient? apiClient,
    Future<String> Function(String clientId)? googleIdTokenProvider,
  })  : _authService = authService,
        _apiClient = apiClient,
        _googleIdTokenProvider =
            googleIdTokenProvider ?? requestGoogleIdentityToken;

  final AuthService _authService;
  final AdminApiClient? _apiClient;
  final Future<String> Function(String clientId) _googleIdTokenProvider;

  AdminAuthConfig? _authConfig;
  String? _errorMessage;
  bool _isConnecting = false;
  bool _isLoadingConfig = false;

  AdminAuthConfig? get authConfig => _authConfig;
  String? get errorMessage => _errorMessage;
  bool get isConnecting => _isConnecting;
  bool get isLoadingConfig => _isLoadingConfig;
  AdminSession? get session => _authService.session;
  bool get isAuthenticated => _authService.isAuthenticated;

  bool get isDemoIsolated {
    final String? serverMode = _authConfig?.panelMode.trim().toLowerCase();
    if (serverMode == 'demo_isolated') {
      return true;
    }
    if (serverMode == 'private') {
      return AuthService.isDemoIsolatedBuild;
    }
    return AuthService.isDemoIsolatedBuild;
  }

  String get resolvedGoogleClientId {
    final String fromServer = _authConfig?.googleOauthClientId.trim() ?? '';
    if (fromServer.isNotEmpty) {
      return fromServer;
    }
    return AuthService.configuredGoogleClientId.trim();
  }

  Future<void> loadAuthConfig({String? baseUrlOverride}) async {
    if (_apiClient == null) {
      return;
    }
    _isLoadingConfig = true;
    notifyListeners();
    try {
      final String baseUrl =
          (baseUrlOverride ?? _authService.backendBaseUrl).trim();
      _authConfig = await _apiClient.fetchAuthConfig(baseUrl);
    } catch (_) {
      // Local Flutter dev servers without the Node proxy return HTML/404 for /auth/config.
      _authConfig ??= AdminAuthConfig(
        panelMode:
            AuthService.isDemoIsolatedBuild ? 'demo_isolated' : 'private',
        googleOauthClientId: AuthService.configuredGoogleClientId,
        sameOriginProxy: false,
        oidcRequired: false,
      );
    } finally {
      _isLoadingConfig = false;
      notifyListeners();
    }
  }

  Future<bool> signInWithGoogle({
    String? backendBaseUrl,
    String? clientIdOverride,
  }) async {
    _errorMessage = null;
    _isConnecting = true;
    notifyListeners();
    try {
      final String baseUrl =
          (backendBaseUrl ?? _authService.backendBaseUrl).trim();
      if (_authConfig == null && _apiClient != null) {
        await loadAuthConfig(baseUrlOverride: baseUrl);
      }
      final String clientId = (clientIdOverride ?? resolvedGoogleClientId).trim();
      if (clientId.isEmpty) {
        throw ArgumentError(
          'GOOGLE_OAUTH_CLIENT_ID no está configurado en el proxy de studio. Configúralo en Cloud Run para habilitar Google Sign-In.',
        );
      }

      final String idToken = (await _googleIdTokenProvider(clientId)).trim();
      if (idToken.isEmpty) {
        throw ArgumentError('No se recibió un Google ID Token válido.');
      }

      if (_apiClient != null) {
        await _apiClient.fetchHealth(baseUrl, googleIdToken: idToken);
        await _apiClient.getAdminSettings(
          baseUrl: baseUrl,
          googleIdToken: idToken,
        );
      }

      _authService.signInWithGoogleIdToken(
        backendBaseUrl: baseUrl,
        idToken: idToken,
      );
      return true;
    } on ArgumentError catch (err) {
      _errorMessage = err.message?.toString() ?? err.toString();
      return false;
    } catch (err) {
      _errorMessage =
          'No se pudo iniciar sesión con Google: $err. Verifica que tu email figure en ADMIN_ALLOWED_EMAILS.';
      return false;
    } finally {
      _isConnecting = false;
      notifyListeners();
    }
  }

  Future<bool> signInLocalBackend({
    required String backendBaseUrl,
    String adminEmail = 'dev@localhost',
  }) async {
    _errorMessage = null;
    _isConnecting = true;
    notifyListeners();
    try {
      final String trimmed = backendBaseUrl.trim();
      final String cleanUrl = trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
      if (!AuthService.isLocalBackendUrl(cleanUrl)) {
        throw ArgumentError(
          'El acceso sin Google Sign-In está restringido a http://localhost o http://127.0.0.1.',
        );
      }
      if (_apiClient != null) {
        await _apiClient.fetchHealth(cleanUrl);
        await _apiClient.getAdminSettings(baseUrl: cleanUrl);
      }
      _authService.signInLocalDev(
        backendBaseUrl: cleanUrl,
        adminEmail: adminEmail,
      );
      return true;
    } on ArgumentError catch (err) {
      _errorMessage = err.message?.toString() ?? err.toString();
      return false;
    } catch (err) {
      _errorMessage =
          'No se pudo conectar con el backend local: $err.';
      return false;
    } finally {
      _isConnecting = false;
      notifyListeners();
    }
  }

  void enterDemoMode({String backendBaseUrl = 'http://localhost:8080'}) {
    _errorMessage = null;
    _authService.signInDemo(backendBaseUrl: backendBaseUrl);
    notifyListeners();
  }

  void signOut() {
    _errorMessage = null;
    signOutGoogleIdentity();
    _authService.signOut();
    notifyListeners();
  }
}
