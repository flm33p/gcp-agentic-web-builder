import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_browser_actions.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../../../core/widgets/catalog_editor_panel.dart';
import '../../../core/widgets/site_content_editor_dialog.dart';
import '../view_models/sites_view_model.dart';

/// View 3 (`Mis Sitios Web`): Live URLs, Active/Maintenance switch, single atomic Root Portfolio
/// tick, ETag/SHA-256 Sync, authenticated .zip download, Reopen Plan, live Catalog CRUD, and Delete Site.
class SitesView extends StatefulWidget {
  const SitesView({
    super.key,
    required this.viewModel,
    required this.onReopenPlan,
    required this.onGoToWizard,
    this.pickFilesOverride,
  });

  final SitesViewModel viewModel;
  final ValueChanged<SiteSummary> onReopenPlan;
  final VoidCallback onGoToWizard;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;

  @override
  State<SitesView> createState() => _SitesViewState();
}

class _SitesViewState extends State<SitesView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.viewModel.loadSites();
    });
  }

  Future<void> _confirmDeleteSite(SiteSummary site) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Eliminar sitio web'),
          content: Text(
            '¿Seguro que deseas eliminar "${site.siteTitle}" (${site.siteId}) de Cloud Run / Firestore?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_delete_site_button'),
              style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await widget.viewModel.deleteSite(site.siteId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final SitesViewModel vm = widget.viewModel;
        final SiteSummary? rootSite = vm.currentRootSite;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminPageHeader(
                    title: 'Mis Sitios Web y Dominios',
                    subtitle:
                        'Gestiona URLs públicas, modo Mantenimiento (HTTP 503), tick único de Portfolio raíz, sincronización ETag/SHA-256 y exportación .zip privada.',
                    actions: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('refresh_sites_button'),
                        onPressed: vm.isLoading ? null : vm.loadSites,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Actualizar'),
                      ),
                      FilledButton.icon(
                        onPressed: widget.onGoToWizard,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Nuevo Proyecto'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildRootPortfolioBanner(vm, rootSite),
                  const SizedBox(height: 16),
                  if (vm.errorMessage != null) ...<Widget>[
                    AdminStatusBanner(
                      message: vm.errorMessage!,
                      color: AdminColors.danger,
                      icon: Icons.error_outline,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (vm.statusMessage != null) ...<Widget>[
                    AdminStatusBanner(
                      key: const Key('sites_status_banner'),
                      message: vm.statusMessage!,
                      color: AdminColors.accent,
                      icon: Icons.check_circle_outline,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildSitesListCard(vm),
                  if (vm.activeCatalogSiteId != null) ...<Widget>[
                    const SizedBox(height: 16),
                    CatalogEditorPanel(
                      panelKey: Key('site_catalog_panel_${vm.activeCatalogSiteId}'),
                      keyPrefix: 'site_catalog_',
                      title: 'Catálogo en Vivo · ${vm.activeCatalogSiteId}',
                      subtitle:
                          'Edita fichas 1 a 1 o enriquece columnas vacías con IA respetando manually_edited.',
                      collectionName: vm.activeCatalogCollection,
                      items: vm.catalogItems,
                      availableMedia: vm.activeCatalogMedia,
                      isLoading: vm.isLoadingCatalog,
                      isBatchGenerating: vm.isBatchGeneratingCatalog,
                      onSaveItem: vm.saveCatalogItem,
                      onDeleteItem: vm.deleteCatalogItem,
                      onBatchGenerate: vm.batchGenerateCatalog,
                      onUploadMediaFile: vm.uploadCatalogMediaFile,
                      pickFilesOverride: widget.pickFilesOverride,
                      headerTrailing: IconButton(
                        onPressed: vm.closeCatalogEditor,
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                  if (vm.inspectedVersions != null) ...<Widget>[
                    const SizedBox(height: 16),
                    _buildVersionsCard(vm),
                  ],
                  if (vm.inspectedSpec != null) ...<Widget>[
                    const SizedBox(height: 16),
                    _buildSpecPreviewCard(vm),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRootPortfolioBanner(
    SitesViewModel vm,
    SiteSummary? rootSite,
  ) {
    final bool hasRoot = rootSite != null;
    return AdminAccentFrame(
      key: const Key('root_portfolio_banner'),
      borderColor: hasRoot ? AdminColors.primary : AdminColors.warning,
      backgroundColor: hasRoot
          ? AdminColors.surfaceHighlight
          : AdminColors.warning.withValues(alpha: 0.08),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Icon(
                    hasRoot ? Icons.star_rounded : Icons.star_border_rounded,
                    color: AdminColors.warning,
                    size: 20,
                  ),
                  Text(
                    hasRoot
                        ? 'Portfolio Raíz Activo: ${rootSite.siteTitle}'
                        : 'Dominio Raíz (${vm.publicBaseDomain}) sin sitio asignado',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  AdminTagChip(
                    label: hasRoot
                        ? (rootSite.maintenanceMode
                            ? 'En Mantenimiento (503)'
                            : 'Híbrido GCP ↔ Edge')
                        : 'HTTP 503 Mantenimiento',
                    color: hasRoot && !rootSite.maintenanceMode
                        ? AdminColors.accent
                        : AdminColors.warning,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                hasRoot
                    ? 'Responde en https://${vm.publicBaseDomain} y https://www.${vm.publicBaseDomain}. Al marcar ⭐ en otro sitio se transfiere automáticamente.'
                    : 'Marca el tick ⭐ en cualquier tarjeta inferior para asignarlo a https://${vm.publicBaseDomain} con failover híbrido.',
                style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
              ),
            ],
          ),
          if (hasRoot)
            ActionChip(
              avatar: const Icon(Icons.open_in_new, size: 15),
              label: Text('https://${vm.publicBaseDomain}'),
              onPressed: () => openExternalUrl('https://${vm.publicBaseDomain}'),
            ),
        ],
      ),
    );
  }

  Widget _buildSitesListCard(SitesViewModel vm) {
    final List<SiteSummary> visibleSites = vm.filteredSites;

    return AdminSectionCard(
      title: 'Catálogo de Sitios Gestionados',
      countBadge: '${vm.sites.length}',
      icon: Icons.public_outlined,
      iconColor: AdminColors.accent,
      headerTrailing: AdminSegmentedBar<SiteFilterTab>(
        selected: vm.filterTab,
        onChanged: vm.setFilter,
        options: <({SiteFilterTab value, String label, Key? key})>[
          (
            value: SiteFilterTab.all,
            label: 'Todos (${vm.sites.length})',
            key: const Key('sites_filter_all'),
          ),
          (
            value: SiteFilterTab.active,
            label: 'Activos (${vm.activeCount})',
            key: const Key('sites_filter_active'),
          ),
          (
            value: SiteFilterTab.maintenance,
            label: 'Mantenimiento (${vm.maintenanceCount})',
            key: const Key('sites_filter_maintenance'),
          ),
        ],
      ),
      child: vm.isLoading && vm.sites.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          : visibleSites.isEmpty
              ? const Text(
                  'No hay sitios web en esta vista. Publica un plan desde Revisar Planes.',
                  style: TextStyle(color: AdminColors.textMuted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: visibleSites.map((SiteSummary site) {
                    final bool busy = vm.isSiteBusy(site.siteId);
                    final List<String> urls = vm.urlsFor(site);

                    return Container(
                      key: Key('site_card_${site.siteId}'),
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AdminColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: site.isRootPortfolio
                              ? AdminColors.primary
                              : AdminColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  AdminInitialsAvatar(
                                    label: site.siteTitle,
                                    size: 38,
                                  ),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 480),
                                      child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: <Widget>[
                                            Text(
                                              site.siteTitle,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                            AdminTagChip(
                                              label: site.maintenanceMode
                                                  ? 'Mantenimiento · 503'
                                                  : 'Activo',
                                              color: site.maintenanceMode
                                                  ? AdminColors.warning
                                                  : AdminColors.accent,
                                            ),
                                            AdminTagChip(
                                              label: site.theme.value,
                                              color: AdminColors.primarySoft,
                                            ),
                                            AdminTagChip(
                                              label: site.deploymentTarget.value,
                                              color: AdminColors.textMuted,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'site_id: ${site.siteId} · v${site.publishedVersion ?? 1} · \$${site.estimatedMonthlyCostUsd.toStringAsFixed(2)}/mes',
                                          style: const TextStyle(
                                            color: AdminColors.textMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Switch(
                                        key: Key(
                                          'site_maintenance_switch_${site.siteId}',
                                        ),
                                        value: !site.maintenanceMode,
                                        onChanged: busy
                                            ? null
                                            : (bool active) =>
                                                vm.toggleMaintenance(
                                                  site,
                                                  !active,
                                                ),
                                      ),
                                      Text(
                                        site.maintenanceMode
                                            ? 'Mantenimiento'
                                            : 'Activo',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: site.maintenanceMode
                                              ? AdminColors.warning
                                              : AdminColors.accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  FilterChip(
                                    key: Key('site_theme_selector_tick_${site.siteId}'),
                                    avatar: Icon(
                                      vm.showThemeSelectorFor(site.siteId)
                                          ? Icons.palette_outlined
                                          : Icons.palette,
                                      size: 15,
                                      color: vm.showThemeSelectorFor(site.siteId)
                                          ? AdminColors.primarySoft
                                          : AdminColors.textMuted,
                                    ),
                                    label: const Text('Selector temas público'),
                                    selected: vm.showThemeSelectorFor(site.siteId),
                                    onSelected: busy
                                        ? null
                                        : (bool selected) =>
                                            vm.toggleShowThemeSelector(
                                              site,
                                              selected,
                                            ),
                                  ),
                                  FilterChip(
                                    key: Key('site_root_tick_${site.siteId}'),
                                    avatar: Icon(
                                      site.isRootPortfolio
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      size: 16,
                                      color: site.isRootPortfolio
                                          ? AdminColors.warning
                                          : AdminColors.textMuted,
                                    ),
                                    label: Text(
                                      site.isRootPortfolio
                                          ? '⭐ Raíz ${vm.publicBaseDomain}'
                                          : 'Asignar raíz ${vm.publicBaseDomain}',
                                    ),
                                    selected: site.isRootPortfolio,
                                    selectedColor: AdminColors.warning
                                        .withValues(alpha: 0.16),
                                    onSelected: busy
                                        ? null
                                        : (bool selected) =>
                                            vm.toggleRootPortfolio(
                                              site,
                                              selected,
                                            ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              const Text(
                                'URL(s):',
                                style: TextStyle(
                                  color: AdminColors.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              for (int i = 0; i < urls.length; i++)
                                ActionChip(
                                  key: Key('site_url_${site.siteId}_$i'),
                                  avatar: const Icon(
                                    Icons.open_in_new,
                                    size: 14,
                                    color: AdminColors.accent,
                                  ),
                                  label: Text(
                                    urls[i],
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () => openExternalUrl(urls[i]),
                                ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: <Widget>[
                                  OutlinedButton.icon(
                                    key: Key('sync_site_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => vm.syncSite(site.siteId),
                                    icon: const Icon(Icons.sync, size: 15),
                                    label: const Text('Sync ETag/SHA-256'),
                                  ),
                                  FilledButton.tonalIcon(
                                    key: Key('export_zip_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => vm.downloadSiteZip(site.siteId),
                                    icon: const Icon(
                                      Icons.archive_outlined,
                                      size: 15,
                                    ),
                                    label: const Text('Descargar .zip'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('catalog_site_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => vm.openCatalogEditor(site),
                                    icon: const Icon(Icons.view_carousel_outlined, size: 15),
                                    label: const Text('Catálogo'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('edit_content_site_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final SiteSpec? spec =
                                                await vm.loadSpecForContentEdit(
                                                    site.siteId);
                                            if (spec == null || !context.mounted) {
                                              return;
                                            }
                                            await showSiteContentEditorDialog(
                                              context,
                                              spec: spec,
                                              onSave: (UpdateSiteContentRequest req) =>
                                                  vm.updateSiteContent(
                                                      site.siteId, req),
                                            );
                                          },
                                    icon: const Icon(Icons.edit_note, size: 15),
                                    label: const Text('Editar Contenido / Código'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('reopen_plan_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => widget.onReopenPlan(site),
                                    icon: const Icon(
                                      Icons.architecture_outlined,
                                      size: 15,
                                    ),
                                    label: const Text('Editar en Estudio'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('versions_site_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => vm.loadVersions(site.siteId),
                                    icon: const Icon(Icons.history, size: 15),
                                    label: const Text('Versiones'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('spec_site_${site.siteId}'),
                                    onPressed: () => vm.inspectSpec(site.siteId),
                                    icon: const Icon(Icons.code, size: 15),
                                    label: const Text('SiteSpec'),
                                  ),
                                ],
                              ),
                              AdminDangerIconButton(
                                key: Key('delete_site_${site.siteId}'),
                                tooltip: 'Eliminar sitio web',
                                onPressed: busy
                                    ? null
                                    : () => _confirmDeleteSite(site),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
    );
  }

  Widget _buildVersionsCard(SitesViewModel vm) {
    final ListSiteVersionsResponse list = vm.inspectedVersions!;
    return AdminSectionCard(
      title: 'Historial de Versiones (Rollback 0 tokens) · ${list.siteId}',
      countBadge: '${list.versions.length}',
      icon: Icons.history,
      iconColor: AdminColors.primarySoft,
      headerTrailing: IconButton(
        onPressed: vm.clearInspectedVersions,
        icon: const Icon(Icons.close),
      ),
      child: list.versions.isEmpty
          ? const Text(
              'No hay snapshots guardados todavía.',
              style: TextStyle(color: AdminColors.textMuted),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: list.versions.map((SiteVersionSummary ver) {
                return ListTile(
                  key: Key('site_version_${list.siteId}_v${ver.version}'),
                  dense: true,
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor: ver.isActive
                        ? AdminColors.accent.withValues(alpha: 0.2)
                        : AdminColors.surfaceElevated,
                    child: Text(
                      'v${ver.version}',
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                  title: Text(
                    ver.changeSummary.isEmpty
                        ? ver.specId
                        : ver.changeSummary,
                    style: const TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    '${ver.status.value} · ${ver.publishedAt.toIso8601String()}',
                    style: const TextStyle(
                        fontSize: 11, color: AdminColors.textMuted),
                  ),
                  trailing: ver.isActive
                      ? const Chip(
                          label: Text('Activa', style: TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                        )
                      : OutlinedButton(
                          key: Key('restore_version_${list.siteId}_v${ver.version}'),
                          onPressed: vm.isSiteBusy(list.siteId)
                              ? null
                              : () => vm.restoreVersion(list.siteId, ver.version),
                          child: const Text('Restaurar'),
                        ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildSpecPreviewCard(SitesViewModel vm) {
    return AdminSectionCard(
      title: 'Inspector SiteSpec JSON · ${vm.inspectedSpec!.siteId}',
      icon: Icons.data_object,
      headerTrailing: IconButton(
        onPressed: vm.clearInspectedSpec,
        icon: const Icon(Icons.close),
      ),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxHeight: 280),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AdminColors.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AdminColors.border),
        ),
        child: SingleChildScrollView(
          child: SelectableText(
            vm.formattedInspectedSpec,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
    );
  }
}
