import 'theme_mode_storage_stub.dart'
    if (dart.library.js_interop) 'theme_mode_storage_web.dart' as impl;

/// Reads the persisted admin theme mode (`'light'`, `'dark'`, `'system'`), if any.
String? readStoredAdminThemeMode() => impl.readStoredAdminThemeMode();

/// Persists the selected admin theme mode (`'light'`, `'dark'`, `'system'`).
void writeStoredAdminThemeMode(String mode) =>
    impl.writeStoredAdminThemeMode(mode);
