import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/services/admin_api_client.dart';
import '../../../../data/services/auth_service.dart';
import '../../../core/utils/google_identity_bridge.dart';
import '../../../core/utils/passkey_bridge.dart';

/// ViewModel managing Google Identity Services login (`studio.`),
/// WebAuthn Passkeys, localhost development fallback, and Demo mode (`builder.`).
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    required AuthService authService,
    AdminApiClient? apiClient,
    Future<String> Function(String clientId)? googleIdTokenProvider,
    Future<String> Function(String optionsJson)? passkeyAssertionProvider,
  })  : _authService = authService,
        _apiClient = apiClient,
        _googleIdTokenProvider =
            googleIdTokenProvider ?? requestGoogleIdentityToken,
        _passkeyAssertionProvider = passkeyAssertionProvider ?? getPasskey;

  final AuthService _authService;
  final AdminApiClient? _apiClient;
  final Future<String> Function(String clientId) _googleIdTokenProvider;
  final Future<String> Function(String optionsJson) _passkeyAssertionProvider;

  AdminAuthConfig? _authConfig;
  String? _errorMessage;
  bool _isConnecting = false;
  bool _isLoadingConfig = false;

  AdminAuthConfig? get authConfig => _authConfig;
  String? get errorMessage => _errorMessage;
  bool get isConnecting => _isConnecting;
  bool get isLoadingConfig => _isLoadingConfig;

  bool get passkeyAvailable =>
      isPasskeySupported && (_authConfig?.passkeyEnabled ?? false);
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
      if (_authConfig!.sameOriginProxy &&
          _authConfig!.passkeyEnabled &&
          !isDemoIsolated) {
        try {
          final AdminAuthSessionStatus sessionStatus =
              await _apiClient.fetchAuthSession(baseUrl);
          if (sessionStatus.authenticated && sessionStatus.email.isNotEmpty) {
            await _apiClient.fetchHealth(baseUrl);
            await _apiClient.getAdminSettings(baseUrl: baseUrl);
            _authService.signInWithPasskey(
              backendBaseUrl: baseUrl,
              adminEmail: sessionStatus.email,
            );
          }
        } catch (_) {
          // Ignore expired or missing HttpOnly passkey cookie.
        }
      }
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
          'Falta configurar el inicio de sesión con Google.',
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
          'No se pudo iniciar sesión con Google. Comprueba que tu email esté autorizado.';
      return false;
    } finally {
      _isConnecting = false;
      notifyListeners();
    }
  }

  Future<bool> signInWithPasskey({String? backendBaseUrl}) async {
    final AdminApiClient? api = _apiClient;
    if (api == null) {
      return false;
    }
    _errorMessage = null;
    _isConnecting = true;
    notifyListeners();
    try {
      final String baseUrl =
          (backendBaseUrl ?? _authService.backendBaseUrl).trim();
      final PasskeyLoginOptionsResponse options =
          await api.postPasskeyLoginOptions(baseUrl);
      final Map<String, dynamic> assertion =
          jsonDecode(await _passkeyAssertionProvider(jsonEncode(options.toJson())))
              as Map<String, dynamic>;
      final AdminAuthSessionStatus status = await api.postPasskeyLoginVerify(
        baseUrl,
        PasskeyLoginVerifyRequest(
          challengeId: options.challengeId,
          id: (assertion['id'] as String? ?? '').trim(),
          clientDataJson: (assertion['client_data_json'] as String? ?? '').trim(),
          authenticatorData:
              (assertion['authenticator_data'] as String? ?? '').trim(),
          signature: (assertion['signature'] as String? ?? '').trim(),
        ),
      );
      if (!status.authenticated) {
        throw StateError('Passkey session was not established.');
      }
      await api.fetchHealth(baseUrl);
      await api.getAdminSettings(baseUrl: baseUrl);
      _authService.signInWithPasskey(
        backendBaseUrl: baseUrl,
        adminEmail: status.email,
      );
      return true;
    } catch (_) {
      _errorMessage =
          'No se pudo entrar con la passkey. Inténtalo de nuevo o usa Google.';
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
          'Solo se permite localhost en desarrollo local.',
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
          'No se pudo conectar con el backend local.';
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
    if (_authService.session?.provider == AdminAuthProvider.passkey) {
      _apiClient?.postPasskeyLogout(_authService.backendBaseUrl).ignore();
    }
    signOutGoogleIdentity();
    _authService.signOut();
    notifyListeners();
  }
}
