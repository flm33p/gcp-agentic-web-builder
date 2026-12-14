import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/ui/core/widgets/site_content_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SiteContentEditorPane allows editing special_slot titles per locale at 0 tokens', (
    WidgetTester tester,
  ) async {
    UpdateSiteContentRequest? savedRequest;

    final SiteSpec spec = SiteSpec(
      specId: 'spec-demo-v3',
      siteId: 'demo-site',
      blueprintId: 'bp-demo',
      version: 3,
      subdomain: 'demo-site',
      supportedLocales: const <LocaleCode>[LocaleCode.es, LocaleCode.en],
      defaultLocale: LocaleCode.es,
      publishedAt: DateTime.utc(2026, 12, 14, 12, 0),
      pages: const <PageSpec>[
        PageSpec(
          pageId: 'home',
          slug: '/',
          titleI18n: <String, String>{'es': 'Mi Web', 'en': 'My Web'},
          metaDescriptionI18n: <String, String>{'es': 'Desc', 'en': 'Desc EN'},
          blocks: <PageBlockSpec>[
            PageBlockSpec(
              blockId: 'hero',
              kind: PageBlockKind.freeHtml,
              order: 0,
              htmlI18n: <String, String>{
                'es': '<section><h1>Hola</h1></section>',
                'en': '<section><h1>Hello</h1></section>',
              },
            ),
            PageBlockSpec(
              blockId: 'slot-cat_3',
              kind: PageBlockKind.specialSlot,
              order: 1,
              slotSectionId: 'cat_3',
              component: ComponentSpec(
                componentId: 'comp-cat_3',
                widgetId: 'cat_3',
                componentKind: 'CatalogIsland',
                engineType: InferenceEngineType.databaseOnly,
                bindingId: 'bind-cat_3',
                collectionName: 'catalog_cat_3',
                props: <String, dynamic>{
                  'section_id': 'cat_3',
                  'title': 'Laboratorio en imágenes y demos',
                  'title_es': 'Laboratorio en imágenes y demos',
                  'title_en': 'Lab in images and demos',
                },
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1100,
            height: 700,
            child: SiteContentEditorPane(
              spec: spec,
              onSave: (UpdateSiteContentRequest req) async {
                savedRequest = req;
                return UpdateSiteContentResponse(
                  siteSpec: spec.copyWith(version: 4),
                  version: 4,
                );
              },
            ),
          ),
        ),
      ),
    );

    // Select the special_slot block in the left block list.
    await tester.tap(find.text('slot-cat_3'));
    await tester.pumpAndSettle();

    final Finder titleFieldFinder = find.byKey(
      const Key('slot_title_field_slot-cat_3'),
    );
    expect(titleFieldFinder, findsOneWidget);
    expect(find.text('Laboratorio en imágenes y demos'), findsWidgets);

    // Edit ES title.
    await tester.enterText(titleFieldFinder, 'Proyectos');
    await tester.pumpAndSettle();

    // Switch to EN locale via ChoiceChip and edit EN title.
    await tester.tap(find.widgetWithText(ChoiceChip, 'EN'));
    await tester.pumpAndSettle();
    expect(find.text('Lab in images and demos'), findsWidgets);

    await tester.enterText(titleFieldFinder, 'Projects');
    await tester.pumpAndSettle();

    // Save changes.
    await tester.tap(find.byKey(const Key('content_editor_save_button')));
    await tester.pumpAndSettle();

    expect(savedRequest, isNotNull);
    final PageBlockSpec savedSlot = savedRequest!.blocks[1];
    expect(savedSlot.kind, PageBlockKind.specialSlot);
    expect(savedSlot.component, isNotNull);
    expect(savedSlot.component!.props['title_es'], 'Proyectos');
    expect(savedSlot.component!.props['title'], 'Proyectos');
    expect(savedSlot.component!.props['title_en'], 'Projects');
  });
}
