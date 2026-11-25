/// Non-web stub for Google Identity Services bridge.
bool get isGoogleIdentitySupported => false;

Future<String> requestGoogleIdentityToken(String clientId) {
  return Future<String>.error(
    UnsupportedError(
      'Google Identity Services solo está disponible en Flutter Web.',
    ),
  );
}

void signOutGoogleIdentity() {}
