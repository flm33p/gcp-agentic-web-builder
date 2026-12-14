/// Lightweight pure-Dart extractor and re-injector for visible text nodes inside sanitized HTML blocks.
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
      case 'div':
        return 'Bloque de texto';
      case 'strong':
      case 'b':
        return 'Texto destacado';
      case 'em':
      case 'i':
        return 'Énfasis';
      case 'small':
        return 'Texto secundario';
      case 'label':
        return 'Etiqueta';
      case 'summary':
        return 'Resumen desplegable';
      case 'dt':
        return 'Término';
      case 'dd':
        return 'Descripción';
      case 'th':
        return 'Encabezado de tabla';
      case 'td':
        return 'Celda de tabla';
      case 'code':
      case 'pre':
        return 'Código';
      case 'time':
        return 'Fecha / Tiempo';
      case 'text':
        return 'Texto';
      default:
        return tagName.toUpperCase();
    }
  }
}

const Set<String> _opaqueTags = <String>{
  'style',
  'script',
  'noscript',
  'template',
  'svg',
};

const Set<String> _voidTags = <String>{
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

final RegExp _entityPattern = RegExp(
  r'&(amp|lt|gt|quot|apos|nbsp|#39|#x27);',
  caseSensitive: false,
);
final RegExp _closingTagNamePattern = RegExp(r'^/\s*([a-zA-Z][a-zA-Z0-9:-]*)');
final RegExp _openingTagNamePattern = RegExp(r'^([a-zA-Z][a-zA-Z0-9:-]*)');

String decodeBasicHtmlEntities(String raw) {
  return raw.replaceAllMapped(_entityPattern, (Match m) {
    final String token = (m.group(1) ?? '').toLowerCase();
    switch (token) {
      case 'amp':
        return '&';
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'quot':
        return '"';
      case 'apos':
      case '#39':
      case '#x27':
        return "'";
      case 'nbsp':
        return ' ';
      default:
        return m.group(0) ?? '';
    }
  });
}

String encodeBasicHtmlEntities(String plain) {
  return plain
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

bool _isWhitespaceCodeUnit(int code) {
  return code == 0x20 ||
      code == 0x09 ||
      code == 0x0A ||
      code == 0x0D ||
      code == 0x0C ||
      code == 0x0B;
}

int _findTagEnd(String html, int openBracketIndex) {
  final int len = html.length;
  int j = openBracketIndex + 1;
  int quote = 0;
  while (j < len) {
    final int ch = html.codeUnitAt(j);
    if (quote != 0) {
      if (ch == quote) {
        quote = 0;
      }
    } else {
      if (ch == 0x22 /* " */ || ch == 0x27 /* ' */) {
        quote = ch;
      } else if (ch == 0x3E /* > */) {
        return j;
      }
    }
    j++;
  }
  return -1;
}

/// Extract ordered visible text segments from a block's HTML string, skipping
/// comments and opaque subtrees (`<style>`, `<script>`, `<svg>`, etc.) while
/// preserving exact character offsets for lossless re-injection.
List<EditableHtmlTextSegment> extractEditableHtmlTextSegments(String html) {
  if (html.trim().isEmpty) {
    return const <EditableHtmlTextSegment>[];
  }
  final int len = html.length;
  final List<EditableHtmlTextSegment> segments = <EditableHtmlTextSegment>[];
  final List<String> tagStack = <String>[];
  String? opaqueTag;
  int opaqueDepth = 0;
  int idx = 0;
  int i = 0;

  void emitTextSlice(int rawStart, int rawEnd) {
    if (opaqueTag != null || rawEnd <= rawStart) {
      return;
    }
    int trimmedStart = rawStart;
    while (trimmedStart < rawEnd &&
        _isWhitespaceCodeUnit(html.codeUnitAt(trimmedStart))) {
      trimmedStart++;
    }
    int trimmedEnd = rawEnd;
    while (trimmedEnd > trimmedStart &&
        _isWhitespaceCodeUnit(html.codeUnitAt(trimmedEnd - 1))) {
      trimmedEnd--;
    }
    if (trimmedEnd <= trimmedStart) {
      return;
    }
    final String rawSlice = html.substring(trimmedStart, trimmedEnd);
    final String decoded = decodeBasicHtmlEntities(rawSlice);
    if (decoded.trim().isEmpty) {
      return;
    }
    segments.add(
      EditableHtmlTextSegment(
        index: idx,
        tagName: tagStack.isNotEmpty ? tagStack.last : 'text',
        text: decoded,
        startOffset: trimmedStart,
        endOffset: trimmedEnd,
      ),
    );
    idx += 1;
  }

  while (i < len) {
    if (html.codeUnitAt(i) == 0x3C /* < */) {
      if (html.startsWith('<!--', i)) {
        final int commentEnd = html.indexOf('-->', i + 4);
        i = commentEnd == -1 ? len : commentEnd + 3;
        continue;
      }
      if (html.startsWith('<!', i) || html.startsWith('<?', i)) {
        final int declEnd = _findTagEnd(html, i);
        i = declEnd == -1 ? len : declEnd + 1;
        continue;
      }

      final int tagEnd = _findTagEnd(html, i);
      if (tagEnd == -1) {
        emitTextSlice(i, len);
        break;
      }
      final String tagInner = html.substring(i + 1, tagEnd);
      final String trimmedInner = tagInner.trim();

      final Match? closeMatch = _closingTagNamePattern.firstMatch(trimmedInner);
      if (closeMatch != null) {
        final String closeName = (closeMatch.group(1) ?? '').toLowerCase();
        if (opaqueTag != null) {
          if (closeName == opaqueTag) {
            opaqueDepth -= 1;
            if (opaqueDepth <= 0) {
              opaqueTag = null;
              opaqueDepth = 0;
            }
          }
        } else {
          for (int s = tagStack.length - 1; s >= 0; s--) {
            if (tagStack[s] == closeName) {
              tagStack.removeRange(s, tagStack.length);
              break;
            }
          }
        }
        i = tagEnd + 1;
        continue;
      }

      final Match? openMatch = _openingTagNamePattern.firstMatch(trimmedInner);
      if (openMatch != null) {
        final String openName = (openMatch.group(1) ?? '').toLowerCase();
        final bool selfClosing = trimmedInner.endsWith('/');
        if (opaqueTag != null) {
          if (openName == opaqueTag && !selfClosing) {
            opaqueDepth += 1;
          }
        } else if (_opaqueTags.contains(openName)) {
          if (!selfClosing) {
            opaqueTag = openName;
            opaqueDepth = 1;
          }
        } else if (!selfClosing && !_voidTags.contains(openName)) {
          tagStack.add(openName);
        }
        i = tagEnd + 1;
        continue;
      }

      // Stray '<' not forming a valid tag: include as text up to next '<'.
      final int nextLt = html.indexOf('<', i + 1);
      final int endPos = nextLt == -1 ? len : nextLt;
      emitTextSlice(i, endPos);
      i = endPos;
      continue;
    }

    final int nextLt = html.indexOf('<', i);
    final int endPos = nextLt == -1 ? len : nextLt;
    emitTextSlice(i, endPos);
    i = endPos;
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
