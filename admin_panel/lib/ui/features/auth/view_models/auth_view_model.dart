import 'package:flutter/foundation.dart';

import '../../../../data/services/auth_service.dart';

/// ViewModel managing the Control Plane Admin login state.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel({required AuthService authService})
      : _authService = authService;

  final AuthService _authService;

  AdminAuthProvider _selectedProvider = AdminAuthProvider.firebaseGoogleOAuth;
  String? _errorMessage;

  AdminAuthProvider get selectedProvider => _selectedProvider;
  String? get errorMessage => _errorMessage;
  AdminSession? get session => _authService.session;
  bool get isAuthenticated => _authService.isAuthenticated;

  void selectProvider(AdminAuthProvider provider) {
    _selectedProvider = provider;
    _errorMessage = null;
    notifyListeners();
  }

  bool submitSignIn({
    required String backendBaseUrl,
    required String bearerToken,
    required String adminEmail,
    String? oauthJwt,
  }) {
    _errorMessage = null;
    try {
      _authService.signIn(
        backendBaseUrl: backendBaseUrl,
        bearerToken: bearerToken,
        provider: _selectedProvider,
        adminEmail: adminEmail,
        oauthJwt: oauthJwt,
      );
      notifyListeners();
      return true;
    } catch (err) {
      _errorMessage = err.toString();
      notifyListeners();
      return false;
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
