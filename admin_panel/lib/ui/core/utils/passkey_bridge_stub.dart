/// Non-web stub for the WebAuthn (passkey) bridge.
bool get isPasskeySupported => false;

Future<String> createPasskey(String optionsJson) => Future<String>.error(
      UnsupportedError('Las passkeys solo están disponibles en Flutter Web.'),
    );

Future<String> getPasskey(String optionsJson) => Future<String>.error(
      UnsupportedError('Las passkeys solo están disponibles en Flutter Web.'),
    );
