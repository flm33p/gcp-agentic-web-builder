import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Triggers a local file download from in-memory bytes via Blob URL.
void triggerBrowserDownload({
  required Uint8List bytes,
  required String filename,
  String mimeType = 'application/zip',
}) {
  final web.Blob blob = web.Blob(
    <web.BlobPart>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final String objectUrl = web.URL.createObjectURL(blob);
  final web.HTMLAnchorElement anchor =
      web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = objectUrl;
  anchor.download = filename;
  anchor.style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(objectUrl);
}

/// Opens an external site URL safely in a new browser tab.
void openExternalUrl(String url) {
  final String trimmed = url.trim();
  if (trimmed.isEmpty) {
    return;
  }
  web.window.open(trimmed, '_blank', 'noopener,noreferrer');
}
