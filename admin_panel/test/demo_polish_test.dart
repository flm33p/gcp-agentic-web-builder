import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/ui/features/project_wizard/view_models/project_wizard_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AdminRepository.builtinStylePresets includes 9 presets with accurate light/dark colorScheme', () {
    expect(AdminRepository.builtinStylePresets.length, 9);
    final CustomStyleTheme minimal = AdminRepository.builtinStylePresets.firstWhere(
      (CustomStyleTheme s) => s.styleId == 'minimal',
    );
    expect(minimal.colorScheme, ColorSchemeMode.light);

    final CustomStyleTheme bento = AdminRepository.builtinStylePresets.firstWhere(
      (CustomStyleTheme s) => s.styleId == 'bento',
    );
    expect(bento.colorScheme, ColorSchemeMode.dark);
  });

  test('Demo mode preloads portfolio template and populates editable blocks in Editar Web', () async {
    final AuthService auth = AuthService()..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final ProjectWizardViewModel wizardVm = ProjectWizardViewModel(repository: repo)
      ..applyDemoDefaultTemplate();

    expect(wizardVm.selectedTemplateId, 'portfolio');
    expect(wizardVm.siteId, 'portfolio');

    final SiteSpec spec = await repo.getPublishedSiteSpec('portfolio');
    expect(spec.pages, isNotEmpty);
    expect(spec.pages.first.blocks.length, greaterThanOrEqualTo(3));
    expect(
      spec.pages.first.blocks.any((PageBlockSpec b) => b.kind == PageBlockKind.freeHtml),
      isTrue,
    );
    expect(
      spec.pages.first.blocks.any((PageBlockSpec b) => b.kind == PageBlockKind.specialSlot),
      isTrue,
    );
    expect(spec.collections.map((FirestoreCollectionSchema c) => c.collectionName), contains('projects'));

    wizardVm.dispose();
    repo.dispose();
  });

  test('Demo sites point to real published flm33p.com URLs and wizard persists theme/layout preferences', () async {
    final AuthService auth = AuthService()..signInDemo();
    final AdminRepository repo = AdminRepository(
      apiClient: AdminApiClient(),
      authService: auth,
    );
    final List<SiteSummary> sites = (await repo.listSites()).sites;
    expect(sites.length, 4);
    for (final SiteSummary site in sites) {
      expect(site.liveUrls, isNotEmpty);
      expect(
        site.liveUrls.any((String u) => u.contains('awb-web-engine-demo.run.app')),
        isFalse,
      );
      expect(site.liveUrls.first.contains('flm33p.com'), isTrue);
    }
    final SiteSummary aiNews = sites.firstWhere((SiteSummary s) => s.siteId == 'ai-news');
    expect(aiNews.maintenanceMode, isFalse);

    final ProjectWizardViewModel wizardVm = ProjectWizardViewModel(repository: repo)
      ..applyDemoDefaultTemplate()
      ..setAutoSystemTheme(true)
      ..setLightStyleId('swiss')
      ..setDarkStyleId('obsidian')
      ..setLayoutWidth(LayoutWidthMode.ultrawide)
      ..setLayoutDensity(LayoutDensityMode.compact)
      ..setDesktopLayout(DesktopLayoutMode.horizontalSplit);

    final SiteBlueprint bp = wizardVm.buildCurrentBlueprintDraft();
    expect(bp.designTokens.autoSystemTheme, isTrue);
    expect(bp.designTokens.lightStyleId, 'swiss');
    expect(bp.designTokens.darkStyleId, 'obsidian');
    expect(bp.designTokens.layoutWidth, LayoutWidthMode.ultrawide);
    expect(bp.designTokens.layoutDensity, LayoutDensityMode.compact);
    expect(bp.designTokens.desktopLayout, DesktopLayoutMode.horizontalSplit);

    wizardVm.dispose();
    repo.dispose();
  });
}
