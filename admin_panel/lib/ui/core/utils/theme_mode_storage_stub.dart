String? _memoryThemeMode;

String? readStoredAdminThemeMode() => _memoryThemeMode;

void writeStoredAdminThemeMode(String mode) {
  _memoryThemeMode = mode;
}
