import 'package:web/web.dart' as web;

const String _storageKey = 'awb_admin_theme_mode';

String? readStoredAdminThemeMode() {
  try {
    return web.window.localStorage.getItem(_storageKey);
  } catch (_) {
    return null;
  }
}

void writeStoredAdminThemeMode(String mode) {
  try {
    web.window.localStorage.setItem(_storageKey, mode);
  } catch (_) {
    // Ignore storage quota or private-mode restrictions.
  }
}
