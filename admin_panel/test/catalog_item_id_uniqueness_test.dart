import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:admin_panel/data/repositories/admin_repository.dart';
import 'package:admin_panel/data/services/admin_api_client.dart';
import 'package:admin_panel/data/services/auth_service.dart';
import 'package:admin_panel/ui/features/project_wizard/view_models/project_wizard_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'saveCatalogItem generates distinct itemIds when called synchronously in a batch loop',
      () async {
    final AuthService authService =
        AuthService(initialBaseUrl: 'https://api.example.test');
    final AdminRepository repository = AdminRepository(
      apiClient: AdminApiClient(),
      authService: authService,
    );
    final ProjectWizardViewModel vm =
        ProjectWizardViewModel(repository: repository);

    for (int i = 0; i < 6; i++) {
      final bool saved = await vm.saveCatalogItem(
        UpsertCatalogItemRequest(
          collectionName: 'projects',
          title: 'Proyecto #$i',
          category: 'En mantenimiento',
          summary: 'Resumen $i',
          tags: <String>['GCP', 'Tag$i'],
          translations: const <String, dynamic>{
            'en': <String, dynamic>{'summary': 'Summary'},
          },
          manuallyEdited: false,
        ),
      );
      expect(saved, isTrue);
    }

    expect(vm.catalogItems.length, 6);
    final Set<String> ids =
        vm.catalogItems.map((CatalogItem item) => item.itemId).toSet();
    expect(ids.length, 6);
    expect(vm.catalogItems.first.translations['en'], isNotNull);
  });
}
