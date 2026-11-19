import 'dart:typed_data';

/// Local file selected or dropped by the user from the browser/OS file picker.
class PickedLocalFile {
  const PickedLocalFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;

  int get sizeBytes => bytes.length;
}
