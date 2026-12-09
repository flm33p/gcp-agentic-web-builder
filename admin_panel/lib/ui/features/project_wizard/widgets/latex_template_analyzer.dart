/// Lightweight structural and safety analyzer for the Admin Panel LaTeX template editor.
class LatexTemplateAnalysis {
  const LatexTemplateAnalysis({
    required this.documentClass,
    required this.style,
    required this.color,
    required this.headerFields,
    required this.sections,
    required this.safetyErrors,
  });

  final String documentClass;
  final String style;
  final String color;
  final Map<String, String> headerFields;
  final List<String> sections;
  final List<String> safetyErrors;

  bool get isSafe => safetyErrors.isEmpty;
}

final List<({String id, RegExp pattern})> _forbiddenLatexRules =
    <({String id, RegExp pattern})>[
  (id: r'\write18', pattern: RegExp(r'\\write18\b', caseSensitive: false)),
  (
    id: r'\ShellEscape',
    pattern: RegExp(r'\\ShellEscape\b', caseSensitive: false),
  ),
  (id: r'\openout', pattern: RegExp(r'\\openout\b', caseSensitive: false)),
  (id: r'\openin', pattern: RegExp(r'\\openin\b', caseSensitive: false)),
  (id: r'\newwrite', pattern: RegExp(r'\\newwrite\b', caseSensitive: false)),
  (id: r'\catcode', pattern: RegExp(r'\\catcode\b', caseSensitive: false)),
  (id: r'\directlua', pattern: RegExp(r'\\directlua\b', caseSensitive: false)),
  (id: r'\readline', pattern: RegExp(r'\\readline\b', caseSensitive: false)),
  (
    id: 'ruta absoluta en \\input/\\include',
    pattern: RegExp(r'\\(?:input|include)\s*\{\s*/', caseSensitive: false),
  ),
  (
    id: 'traversal ../ en \\input/\\include',
    pattern: RegExp(r'\\(?:input|include)\s*\{[^}]*\.\./', caseSensitive: false),
  ),
];

bool _hasBalancedBraces(String source) {
  int depth = 0;
  int i = 0;
  while (i < source.length) {
    final String ch = source[i];
    if (ch == r'\') {
      i += 2;
      continue;
    }
    if (ch == '%') {
      final int nl = source.indexOf('\n', i);
      if (nl == -1) break;
      i = nl + 1;
      continue;
    }
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth < 0) return false;
    }
    i++;
  }
  return depth == 0;
}

LatexTemplateAnalysis analyzeLatexTemplate(String rawTex) {
  final String tex = rawTex.trim();
  final List<String> errors = <String>[];
  if (tex.isEmpty) {
    errors.add('La plantilla está vacía.');
  } else {
    if (!tex.contains(r'\documentclass')) {
      errors.add(r'Falta la declaración \documentclass.');
    }
    if (!tex.contains(r'\begin{document}') || !tex.contains(r'\end{document}')) {
      errors.add(r'Falta el bloque \begin{document} ... \end{document}.');
    }
    if (!_hasBalancedBraces(tex)) {
      errors.add('Se detectaron llaves `{}` desbalanceadas.');
    }
    for (final ({String id, RegExp pattern}) rule in _forbiddenLatexRules) {
      if (rule.pattern.hasMatch(tex)) {
        errors.add('Primitiva LaTeX prohibida por seguridad: ${rule.id}');
      }
    }
  }

  final RegExpMatch? clsMatch =
      RegExp(r'\\documentclass(?:\[[^\]]*\])?\{([^}]*)\}').firstMatch(tex);
  final String docClass = clsMatch?.group(1)?.trim() ?? 'No detectada';

  final RegExpMatch? styleMatch =
      RegExp(r'\\moderncvstyle(?:\[[^\]]*\])?\{([^}]*)\}').firstMatch(tex);
  final String style = styleMatch?.group(1)?.trim() ??
      (docClass == 'moderncv' ? 'banking (por defecto)' : 'Estándar');

  final RegExpMatch? colorMatch =
      RegExp(r'\\moderncvcolor\{([^}]*)\}').firstMatch(tex);
  final String color = colorMatch?.group(1)?.trim() ??
      (docClass == 'moderncv' ? 'blue (por defecto)' : 'N/A');

  final Map<String, String> headerFields = <String, String>{};
  final RegExpMatch? nameMatch =
      RegExp(r'\\name\{([^}]*)\}\{([^}]*)\}').firstMatch(tex);
  if (nameMatch != null) {
    final String full =
        '${nameMatch.group(1)?.trim() ?? ''} ${nameMatch.group(2)?.trim() ?? ''}'
            .trim();
    if (full.isNotEmpty) headerFields['\\name'] = full;
  }
  final RegExpMatch? titleMatch =
      RegExp(r'\\title\{([^}]*)\}').firstMatch(tex);
  if (titleMatch != null && (titleMatch.group(1)?.trim().isNotEmpty ?? false)) {
    headerFields['\\title'] = titleMatch.group(1)!.trim();
  }
  final RegExpMatch? emailMatch =
      RegExp(r'\\email\{([^}]*)\}').firstMatch(tex);
  if (emailMatch != null && (emailMatch.group(1)?.trim().isNotEmpty ?? false)) {
    headerFields['\\email'] = emailMatch.group(1)!.trim();
  }
  final RegExpMatch? phoneMatch =
      RegExp(r'\\phone(?:\[[^\]]*\])?\{([^}]*)\}').firstMatch(tex);
  if (phoneMatch != null && (phoneMatch.group(1)?.trim().isNotEmpty ?? false)) {
    headerFields['\\phone'] = phoneMatch.group(1)!.trim();
  }
  final List<String> socials = RegExp(r'\\social(?:\[([^\]]*)\])?\{([^}]*)\}')
      .allMatches(tex)
      .map((RegExpMatch m) {
        final String net = (m.group(1) ?? '').trim();
        final String handle = (m.group(2) ?? '').trim();
        return net.isEmpty ? handle : '$net: $handle';
      })
      .where((String s) => s.isNotEmpty)
      .toList();
  if (socials.isNotEmpty) {
    headerFields['\\social'] = socials.join(', ');
  }

  final List<String> sections = RegExp(r'\\section\*?\{([^}]*)\}')
      .allMatches(tex)
      .map((RegExpMatch m) => (m.group(1) ?? '').trim())
      .where((String s) => s.isNotEmpty)
      .toList();

  return LatexTemplateAnalysis(
    documentClass: docClass,
    style: style,
    color: color,
    headerFields: headerFields,
    sections: sections,
    safetyErrors: errors,
  );
}
