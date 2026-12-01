/// Lightweight pure-Dart extractor and re-injector for plain-text leaf nodes inside sanitized HTML blocks.
library;

class EditableHtmlTextSegment {
  const EditableHtmlTextSegment({
    required this.index,
    required this.tagName,
    required this.text,
    required this.startOffset,
    required this.endOffset,
  });

  final int index;
  final String tagName;
  final String text;
  final int startOffset;
  final int endOffset;

  String get displayLabel {
    switch (tagName) {
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        return 'Título ($tagName)';
      case 'p':
        return 'Párrafo';
      case 'a':
        return 'Enlace';
      case 'button':
        return 'Botón';
      case 'li':
        return 'Elemento de lista';
      case 'blockquote':
        return 'Cita';
      case 'figcaption':
        return 'Pie de figura';
      case 'span':
        return 'Etiqueta / Texto corto';
      default:
        return tagName.toUpperCase();
    }
  }
}

final RegExp _leafElementPattern = RegExp(
  r'<(h[1-6]|p|a|li|span|button|blockquote|figcaption|strong|em|dt|dd|td|th|small)\b[^>]*>([^<]+)</\1\s*>',
  caseSensitive: false,
);

String decodeBasicHtmlEntities(String raw) {
  return raw
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
}

String encodeBasicHtmlEntities(String plain) {
  return plain
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

/// Extract ordered plain-text leaf segments from a block's HTML string.
List<EditableHtmlTextSegment> extractEditableHtmlTextSegments(String html) {
  if (html.trim().isEmpty) {
    return const <EditableHtmlTextSegment>[];
  }
  final List<EditableHtmlTextSegment> segments = <EditableHtmlTextSegment>[];
  int idx = 0;
  for (final Match match in _leafElementPattern.allMatches(html)) {
    final String tag = (match.group(1) ?? 'p').toLowerCase();
    final String rawText = match.group(2) ?? '';
    final String decoded = decodeBasicHtmlEntities(rawText).trim();
    if (decoded.isEmpty) {
      continue;
    }
    // Capture inner group (group 2) exact offsets so attributes and tags stay untouched.
    final int fullStart = match.start;
    final int innerStart = html.indexOf('>', fullStart) + 1;
    final int innerEnd = html.lastIndexOf('<', match.end - 1);
    if (innerStart <= 0 || innerEnd <= innerStart) {
      continue;
    }
    segments.add(
      EditableHtmlTextSegment(
        index: idx,
        tagName: tag,
        text: decoded,
        startOffset: innerStart,
        endOffset: innerEnd,
      ),
    );
    idx += 1;
  }
  return segments;
}

/// Apply edited text values by segment index back into [html] without mutating surrounding markup.
String applyEditableHtmlTextSegments(
  String html,
  Map<int, String> updatedTextsByIndex,
) {
  if (updatedTextsByIndex.isEmpty) {
    return html;
  }
  final List<EditableHtmlTextSegment> segments =
      extractEditableHtmlTextSegments(html);
  if (segments.isEmpty) {
    return html;
  }
  final StringBuffer result = StringBuffer();
  int cursor = 0;
  for (final EditableHtmlTextSegment seg in segments) {
    if (seg.startOffset < cursor || seg.endOffset > html.length) {
      continue;
    }
    result.write(html.substring(cursor, seg.startOffset));
    final String? replacement = updatedTextsByIndex[seg.index];
    if (replacement != null) {
      result.write(encodeBasicHtmlEntities(replacement.trim()));
    } else {
      result.write(html.substring(seg.startOffset, seg.endOffset));
    }
    cursor = seg.endOffset;
  }
  result.write(html.substring(cursor));
  return result.toString();
}
