import 'package:flutter/foundation.dart';

import '../../../../data/services/admin_api_client.dart';
import '../../../../data/services/auth_service.dart';

/// ViewModel managing the Control Plane Admin login state.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    required AuthService authService,
    AdminApiClient? apiClient,
  })  : _authService = authService,
        _apiClient = apiClient;

  final AuthService _authService;
  final AdminApiClient? _apiClient;

  AdminAuthProvider _selectedProvider = AdminAuthProvider.googleOidc;
  String? _errorMessage;
  bool _isConnecting = false;

  AdminAuthProvider get selectedProvider => _selectedProvider;
  String? get errorMessage => _errorMessage;
  bool get isConnecting => _isConnecting;
  AdminSession? get session => _authService.session;
  bool get isAuthenticated => _authService.isAuthenticated;

  void selectProvider(AdminAuthProvider provider) {
    _selectedProvider = provider;
    _errorMessage = null;
    notifyListeners();
  }

  Future<bool> submitSignIn({
    required String backendBaseUrl,
    required String bearerToken,
    required String adminEmail,
    String? oauthJwt,
  }) async {
    _errorMessage = null;
    _isConnecting = true;
    notifyListeners();
    try {
      final String trimmedUrl = backendBaseUrl.trim();
      final String cleanUrl = trimmedUrl.isEmpty
          ? ''
          : (trimmedUrl.endsWith('/')
              ? trimmedUrl.substring(0, trimmedUrl.length - 1)
              : trimmedUrl);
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
      final String cleanToken = bearerToken.trim();
      if (!AuthService.isLocalBackendUrl(cleanUrl) && cleanToken.isEmpty) {
        throw ArgumentError(
          'Debes indicar un Google OIDC ID Token válido para autenticar el Control Plane.',
        );
      }
      if (_apiClient != null) {
        await _apiClient.fetchHealth(cleanUrl, bearerToken: cleanToken);
        await _apiClient.getAdminSettings(
          baseUrl: cleanUrl,
          bearerToken: cleanToken,
          oauthJwt: oauthJwt?.trim().isEmpty == true ? null : oauthJwt?.trim(),
        );
      }
      _authService.signIn(
        backendBaseUrl: cleanUrl,
        bearerToken: cleanToken,
        provider: AuthService.isLocalBackendUrl(cleanUrl) && cleanToken.isEmpty
            ? AdminAuthProvider.localDev
            : _selectedProvider,
        adminEmail: adminEmail,
        oauthJwt: oauthJwt,
      );
      return true;
    } on ArgumentError catch (err) {
      _errorMessage = err.message?.toString() ?? err.toString();
      return false;
    } catch (err) {
      _errorMessage =
          'No se pudo conectar con el Control Plane: $err. Verifica la sesión OIDC o la URL del proxy.';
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
    _authService.signOut();
    notifyListeners();
  }
}
