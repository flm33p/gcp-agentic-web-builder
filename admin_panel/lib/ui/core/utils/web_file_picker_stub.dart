import 'package:flutter/foundation.dart';

import 'picked_local_file.dart';

/// Stub implementation used on non-web Dart VM targets (including `flutter test`).
bool get isWebFilePickerSupported => false;

Future<List<PickedLocalFile>> pickLocalFiles({
  String accept =
      '.pdf,.md,.txt,.csv,.json,.png,.jpg,.jpeg,.webp,.mp4,.webm,.mov,image/*,video/*,application/pdf,text/csv,application/json',
  bool multiple = true,
}) async {
  return const <PickedLocalFile>[];
}

VoidCallback? registerBrowserFileDropHandlers({
  required ValueChanged<bool> onHoverChanged,
  required ValueChanged<List<PickedLocalFile>> onFilesDropped,
}) {
  return null;
}
