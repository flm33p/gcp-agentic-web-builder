import 'dart:js_interop';

@JS('__awbPasskey.isAvailable')
external bool _isAvailable();

@JS('__awbPasskey.register')
external JSPromise<JSString> _register(JSString optionsJson);

@JS('__awbPasskey.login')
external JSPromise<JSString> _login(JSString optionsJson);

/// Browser WebAuthn bridge via `window.__awbPasskey` (see `web/index.html`).
bool get isPasskeySupported {
  try {
    return _isAvailable();
  } catch (_) {
    return false;
  }
}

Future<String> createPasskey(String optionsJson) async =>
    (await _register(optionsJson.toJS).toDart).toDart;

Future<String> getPasskey(String optionsJson) async =>
    (await _login(optionsJson.toJS).toDart).toDart;
