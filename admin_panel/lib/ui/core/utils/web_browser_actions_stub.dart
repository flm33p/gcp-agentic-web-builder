import 'dart:typed_data';

/// Non-web stub for browser Blob download and external tab navigation.
void triggerBrowserDownload({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/zip',
}) {}

/// Non-web stub for opening a live URL in a new browser tab.
void openExternalUrl(String url) {}
