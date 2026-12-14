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

  test('detects mixed-content inline links and preserves surrounding spaces on edit', () {
    const String original =
        '<p class="awb-note">Puedes descargar el CV completo aquí. Para una versión ajustada, '
        'usa <a href="#slot-cv-adaptado">CV adaptado</a> cuando quieras.</p>';

    final List<EditableHtmlTextSegment> segments =
        extractEditableHtmlTextSegments(original);
    expect(segments.length, 3);
    expect(segments[0].tagName, 'p');
    expect(
      segments[0].text,
      'Puedes descargar el CV completo aquí. Para una versión ajustada, usa',
    );
    expect(segments[1].tagName, 'a');
    expect(segments[1].text, 'CV adaptado');
    expect(segments[2].tagName, 'p');
    expect(segments[2].text, 'cuando quieras.');

    final String updated = applyEditableHtmlTextSegments(
      original,
      <int, String>{
        0: 'Descarga el CV aquí o usa',
        1: 'Generador CV',
        2: 'al instante.',
      },
    );
    expect(
      updated,
      '<p class="awb-note">Descarga el CV aquí o usa <a href="#slot-cv-adaptado">Generador CV</a> al instante.</p>',
    );
  });

  test('detects text inside icon-bearing links and buttons while skipping inline SVG', () {
    const String original =
        '<a class="awb-chip" href="mailto:flm33p@gmail.com">'
        '<svg viewBox="0 0 24 24"><path d="M0 0"/><title>Mail</title></svg> '
        'flm33p@gmail.com</a>'
        '<button type="button" data-attr="1>0"><span>Copiar</span></button>';

    final List<EditableHtmlTextSegment> segments =
        extractEditableHtmlTextSegments(original);
    expect(segments.length, 2);
    expect(segments[0].tagName, 'a');
    expect(segments[0].text, 'flm33p@gmail.com');
    expect(segments[1].tagName, 'span');
    expect(segments[1].text, 'Copiar');

    final String updated = applyEditableHtmlTextSegments(
      original,
      <int, String>{0: 'contacto@ejemplo.com'},
    );
    expect(
      updated.contains('<svg viewBox="0 0 24 24"><path d="M0 0"/><title>Mail</title></svg> contacto@ejemplo.com</a>'),
      isTrue,
    );
    expect(updated.contains('data-attr="1>0"><span>Copiar</span>'), isTrue);
  });

  test('detects div cards, strong/summary/code tags, br-split headings, and skips style/script/comments', () {
    const String original =
        '<!-- comentario oculto -->'
        '<style>.awb-box { color: red; }</style>'
        '<script>console.log("ignore");</script>'
        '<h1>Francisco Latorre<br/>Mena</h1>'
        '<div class="awb-window"><div class="awb-layer">Aplicaciones y frontend'
        '<div>Astro · React · Flutter / Dart</div></div></div>'
        '<details><summary>Ver detalles</summary><p>Usa <code>gcloud run</code> y <strong>Firestore</strong>.</p></details>';

    final List<EditableHtmlTextSegment> segments =
        extractEditableHtmlTextSegments(original);
    expect(
      segments.map((EditableHtmlTextSegment s) => s.text).toList(),
      <String>[
        'Francisco Latorre',
        'Mena',
        'Aplicaciones y frontend',
        'Astro · React · Flutter / Dart',
        'Ver detalles',
        'Usa',
        'gcloud run',
        'y',
        'Firestore',
        '.',
      ],
    );
    expect(segments[2].tagName, 'div');
    expect(segments[2].displayLabel, 'Bloque de texto');
    expect(segments[4].tagName, 'summary');
    expect(segments[4].displayLabel, 'Resumen desplegable');
    expect(segments[6].tagName, 'code');
    expect(segments[6].displayLabel, 'Código');
    expect(segments[8].tagName, 'strong');
    expect(segments[8].displayLabel, 'Texto destacado');

    final String updated = applyEditableHtmlTextSegments(
      original,
      <int, String>{
        2: 'Frontend & Apps',
        4: 'Detalles técnicos',
      },
    );
    expect(updated.contains('<!-- comentario oculto -->'), isTrue);
    expect(updated.contains('<style>.awb-box { color: red; }</style>'), isTrue);
    expect(updated.contains('<div class="awb-layer">Frontend &amp; Apps<div>Astro · React · Flutter / Dart</div></div>'), isTrue);
    expect(updated.contains('<details><summary>Detalles técnicos</summary>'), isTrue);
  });
}
