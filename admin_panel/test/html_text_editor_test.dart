import 'package:admin_panel/ui/core/utils/html_text_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('extractEditableHtmlTextSegments parses leaf nodes and reinjects edits without breaking markup', () {
    const String original =
        '<section class="awb-hero-split"><h1 class="awb-title">Hola Mundo</h1>'
        '<p class="awb-subtitle">Texto inicial &amp; detalle.</p>'
        '<a class="awb-cta" href="/api/sites/s1/media/cv" download>Descargar CV</a></section>';

    final List<EditableHtmlTextSegment> segments =
        extractEditableHtmlTextSegments(original);
    expect(segments.length, 3);
    expect(segments[0].tagName, 'h1');
    expect(segments[0].text, 'Hola Mundo');
    expect(segments[1].text, 'Texto inicial & detalle.');
    expect(segments[2].tagName, 'a');
    expect(segments[2].text, 'Descargar CV');

    final String updated = applyEditableHtmlTextSegments(
      original,
      <int, String>{
        0: 'Portfolio v4 <Pro>',
        2: 'Bajar CV PDF',
      },
    );
    expect(updated.contains('<h1>Portfolio v4'), isFalse);
    expect(updated.contains('<h1 class="awb-title">Portfolio v4 &lt;Pro&gt;</h1>'), isTrue);
    expect(updated.contains('<p class="awb-subtitle">Texto inicial &amp; detalle.</p>'), isTrue);
    expect(updated.contains('<a class="awb-cta" href="/api/sites/s1/media/cv" download>Bajar CV PDF</a>'), isTrue);
  });
}
