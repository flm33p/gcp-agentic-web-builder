import 'dart:js_interop';

@JS('__awbGoogleAuth.isAvailable')
external bool _gisIsAvailable();

@JS('__awbGoogleAuth.requestIdToken')
external JSPromise<JSString> _gisRequestIdToken(JSString clientId);

@JS('__awbGoogleAuth.signOut')
external void _gisSignOut();

/// Browser Google Identity Services (GIS) bridge via `window.__awbGoogleAuth`.
bool get isGoogleIdentitySupported {
  try {
    return _gisIsAvailable();
  } catch (_) {
    return false;
  }
}

Future<String> requestGoogleIdentityToken(String clientId) async {
  final JSString raw = await _gisRequestIdToken(clientId.toJS).toDart;
  final String token = raw.toDart.trim();
  if (token.isEmpty) {
    throw StateError('Google Identity no devolvió un ID Token válido.');
  }
  return token;
}

void signOutGoogleIdentity() {
  try {
    _gisSignOut();
  } catch (_) {
    // Ignore when GIS script has not finished loading.
  }
}
