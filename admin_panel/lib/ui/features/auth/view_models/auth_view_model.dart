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

  AdminAuthProvider _selectedProvider = AdminAuthProvider.bearerToken;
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
          ? AuthService.detectDefaultBackendBaseUrl()
          : (trimmedUrl.endsWith('/')
              ? trimmedUrl.substring(0, trimmedUrl.length - 1)
              : trimmedUrl);
      final Uri? parsedUri = Uri.tryParse(cleanUrl);
      if (parsedUri == null ||
          !(parsedUri.isScheme('http') || parsedUri.isScheme('https')) ||
          parsedUri.host.isEmpty) {
        throw ArgumentError(
          'La URL del backend debe comenzar por http:// o https://',
        );
      }
      final String cleanToken = bearerToken.trim();
      if (cleanToken.isEmpty) {
        throw ArgumentError(
          'Debes indicar el MCP_ADMIN_TOKEN / Bearer Token.',
        );
      }
      if (_apiClient != null) {
        await _apiClient.fetchHealth(cleanUrl);
        await _apiClient.getAdminSettings(
          baseUrl: cleanUrl,
          bearerToken: cleanToken,
          oauthJwt: oauthJwt?.trim().isEmpty == true ? null : oauthJwt?.trim(),
        );
      }
      _authService.signIn(
        backendBaseUrl: cleanUrl,
        bearerToken: cleanToken,
        provider: _selectedProvider,
        adminEmail: adminEmail,
        oauthJwt: oauthJwt,
      );
      return true;
    } on ArgumentError catch (err) {
      _errorMessage = err.message?.toString() ?? err.toString();
      return false;
    } catch (err) {
      _errorMessage =
          'No se pudo conectar con FastAPI: $err. Verifica la URL del backend y el MCP_ADMIN_TOKEN.';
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
