import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_browser_actions.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../../../core/widgets/site_editor_dialog.dart';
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

  Future<void> _openAppearanceLayoutDialog(
    SiteSummary site,
    SitesViewModel vm,
  ) async {
    final SiteSpec? spec = await vm.loadSiteSpecForAppearance(site.siteId);
    if (spec == null || !mounted) return;
    final List<CustomStyleTheme> allStyles =
        vm.availableStyles.isNotEmpty ? vm.availableStyles : spec.availableStyles;
    final List<CustomStyleTheme> lightStyles = allStyles
        .where((CustomStyleTheme s) => s.colorScheme == ColorSchemeMode.light)
        .toList();
    final List<CustomStyleTheme> darkStyles = allStyles
        .where((CustomStyleTheme s) => s.colorScheme == ColorSchemeMode.dark)
        .toList();

    final String currentStyleId =
        spec.designTokens.styleId ?? spec.designTokens.theme.value;
    final bool currentIsLight =
        spec.designTokens.colorScheme == ColorSchemeMode.light;
    String themeMode = spec.designTokens.autoSystemTheme
        ? 'system'
        : (currentIsLight ? 'force_light' : 'force_dark');
    String? lightId = lightStyles.any(
            (CustomStyleTheme s) => s.styleId == spec.designTokens.lightStyleId)
        ? spec.designTokens.lightStyleId
        : null;
    String? darkId = darkStyles.any(
            (CustomStyleTheme s) => s.styleId == spec.designTokens.darkStyleId)
        ? spec.designTokens.darkStyleId
        : null;
    String? forcedLightId = lightStyles
            .any((CustomStyleTheme s) => s.styleId == currentStyleId)
        ? currentStyleId
        : (lightId ??
            (lightStyles.isNotEmpty ? lightStyles.first.styleId : null));
    String? forcedDarkId = darkStyles
            .any((CustomStyleTheme s) => s.styleId == currentStyleId)
        ? currentStyleId
        : (darkId ?? (darkStyles.isNotEmpty ? darkStyles.first.styleId : null));
    LayoutWidthMode widthMode = spec.designTokens.layoutWidth;
    LayoutDensityMode densityMode = spec.designTokens.layoutDensity;
    DesktopLayoutMode desktopMode = spec.designTokens.desktopLayout;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setDialogState) {
            return AlertDialog(
              title: Text('Tema y Layout · ${site.siteTitle}'),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Text(
                        'Modo de tema por defecto:',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          ChoiceChip(
                            label: const Text('◐ Automático (Sistema)'),
                            selected: themeMode == 'system',
                            onSelected: (_) =>
                                setDialogState(() => themeMode = 'system'),
                          ),
                          ChoiceChip(
                            label: const Text('☀ Forzar Claro'),
                            selected: themeMode == 'force_light',
                            onSelected: (_) =>
                                setDialogState(() => themeMode = 'force_light'),
                          ),
                          ChoiceChip(
                            label: const Text('☾ Forzar Oscuro'),
                            selected: themeMode == 'force_dark',
                            onSelected: (_) =>
                                setDialogState(() => themeMode = 'force_dark'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (themeMode == 'system') ...<Widget>[
                        DropdownButtonFormField<String?>(
                          isExpanded: true,
                          value: lightId,
                          decoration: const InputDecoration(
                            labelText: '☀ Tema Claro por defecto',
                            isDense: true,
                          ),
                          items: <DropdownMenuItem<String?>>[
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Automático (primer claro)'),
                            ),
                            for (final CustomStyleTheme st in lightStyles)
                              DropdownMenuItem<String?>(
                                value: st.styleId,
                                child: Text(st.name),
                              ),
                          ],
                          onChanged: (String? v) =>
                              setDialogState(() => lightId = v),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          isExpanded: true,
                          value: darkId,
                          decoration: const InputDecoration(
                            labelText: '☾ Tema Oscuro por defecto',
                            isDense: true,
                          ),
                          items: <DropdownMenuItem<String?>>[
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Automático (primer oscuro)'),
                            ),
                            for (final CustomStyleTheme st in darkStyles)
                              DropdownMenuItem<String?>(
                                value: st.styleId,
                                child: Text(st.name),
                              ),
                          ],
                          onChanged: (String? v) =>
                              setDialogState(() => darkId = v),
                        ),
                      ] else if (themeMode == 'force_light' &&
                          lightStyles.isNotEmpty) ...<Widget>[
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: forcedLightId ?? lightStyles.first.styleId,
                          decoration: const InputDecoration(
                            labelText: '☀ Tema Claro fijo',
                            isDense: true,
                          ),
                          items: <DropdownMenuItem<String>>[
                            for (final CustomStyleTheme st in lightStyles)
                              DropdownMenuItem<String>(
                                value: st.styleId,
                                child: Text(st.name),
                              ),
                          ],
                          onChanged: (String? v) =>
                              setDialogState(() => forcedLightId = v),
                        ),
                      ] else if (themeMode == 'force_dark' &&
                          darkStyles.isNotEmpty) ...<Widget>[
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: forcedDarkId ?? darkStyles.first.styleId,
                          decoration: const InputDecoration(
                            labelText: '☾ Tema Oscuro fijo',
                            isDense: true,
                          ),
                          items: <DropdownMenuItem<String>>[
                            for (final CustomStyleTheme st in darkStyles)
                              DropdownMenuItem<String>(
                                value: st.styleId,
                                child: Text(st.name),
                              ),
                          ],
                          onChanged: (String? v) =>
                              setDialogState(() => forcedDarkId = v),
                        ),
                      ],
                      const Divider(height: 24),
                      DropdownButtonFormField<LayoutWidthMode>(
                        isExpanded: true,
                        value: widthMode,
                        decoration: const InputDecoration(
                          labelText: 'Ancho del lienzo en escritorio',
                          isDense: true,
                        ),
                        items: const <DropdownMenuItem<LayoutWidthMode>>[
                          DropdownMenuItem<LayoutWidthMode>(
                            value: LayoutWidthMode.standard,
                            child: Text('Estándar (1152px)'),
                          ),
                          DropdownMenuItem<LayoutWidthMode>(
                            value: LayoutWidthMode.wide,
                            child: Text('Ancho (1360px)'),
                          ),
                          DropdownMenuItem<LayoutWidthMode>(
                            value: LayoutWidthMode.ultrawide,
                            child: Text('Ultra-ancho (1536px)'),
                          ),
                        ],
                        onChanged: (LayoutWidthMode? v) {
                          if (v != null) setDialogState(() => widthMode = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<LayoutDensityMode>(
                        isExpanded: true,
                        value: densityMode,
                        decoration: const InputDecoration(
                          labelText: 'Densidad vertical',
                          isDense: true,
                        ),
                        items: const <DropdownMenuItem<LayoutDensityMode>>[
                          DropdownMenuItem<LayoutDensityMode>(
                            value: LayoutDensityMode.compact,
                            child: Text('Compacta (menos scroll)'),
                          ),
                          DropdownMenuItem<LayoutDensityMode>(
                            value: LayoutDensityMode.balanced,
                            child: Text('Equilibrada'),
                          ),
                          DropdownMenuItem<LayoutDensityMode>(
                            value: LayoutDensityMode.editorial,
                            child: Text('Editorial (amplia)'),
                          ),
                        ],
                        onChanged: (LayoutDensityMode? v) {
                          if (v != null) setDialogState(() => densityMode = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<DesktopLayoutMode>(
                        isExpanded: true,
                        value: desktopMode,
                        decoration: const InputDecoration(
                          labelText: 'Disposición en escritorio',
                          isDense: true,
                        ),
                        items: const <DropdownMenuItem<DesktopLayoutMode>>[
                          DropdownMenuItem<DesktopLayoutMode>(
                            value: DesktopLayoutMode.verticalGrids,
                            child: Text('Vertical con grids horizontales'),
                          ),
                          DropdownMenuItem<DesktopLayoutMode>(
                            value: DesktopLayoutMode.horizontalSplit,
                            child: Text('Horizontal Split (2 columnas)'),
                          ),
                          DropdownMenuItem<DesktopLayoutMode>(
                            value: DesktopLayoutMode.horizontalTabs,
                            child: Text('Pestañas horizontales'),
                          ),
                        ],
                        onChanged: (DesktopLayoutMode? v) {
                          if (v != null) setDialogState(() => desktopMode = v);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Aplicar (0 tokens)'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true && mounted) {
      await vm.updateSiteAppearanceAndLayout(
        site,
        autoSystemTheme: themeMode == 'system',
        forcedStyleId: themeMode == 'force_light'
            ? forcedLightId
            : (themeMode == 'force_dark' ? forcedDarkId : null),
        lightStyleId: lightId,
        darkStyleId: darkId,
        layoutWidth: widthMode,
        layoutDensity: densityMode,
        desktopLayout: desktopMode,
      );
    }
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
              style: FilledButton.styleFrom(backgroundColor: AdminColors.of(context).danger),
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

  Future<void> _confirmRejectProposal(SiteEditProposal proposal) async {
    String reasonText = '';
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Rechazar propuesta MCP'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'La web "${proposal.siteTitle}" (${proposal.siteId}) permanecerá intacta.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                key: Key('reject_proposal_reason_${proposal.proposalId}'),
                onChanged: (String value) => reasonText = value,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Motivo del rechazo (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: Key('confirm_reject_proposal_${proposal.proposalId}'),
              style: FilledButton.styleFrom(backgroundColor: AdminColors.of(context).danger),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Rechazar'),
            ),
          ],
        );
      },
    );
    final String reason = reasonText.trim();
    if (confirmed == true) {
      await widget.viewModel.rejectProposal(
        proposal.proposalId,
        reason: reason.isEmpty ? null : reason,
      );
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
                      color: AdminColors.of(context).danger,
                      icon: Icons.error_outline,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (vm.statusMessage != null) ...<Widget>[
                    AdminStatusBanner(
                      key: const Key('sites_status_banner'),
                      message: vm.statusMessage!,
                      color: AdminColors.of(context).accent,
                      icon: Icons.check_circle_outline,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (vm.pendingProposals.isNotEmpty) ...<Widget>[
                    _buildPendingProposalsCard(vm),
                    const SizedBox(height: 16),
                  ],
                  _buildSitesListCard(vm),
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
      borderColor: hasRoot ? AdminColors.of(context).primary : AdminColors.of(context).warning,
      backgroundColor: hasRoot
          ? AdminColors.of(context).surfaceHighlight
          : AdminColors.of(context).warning.withValues(alpha: 0.08),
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
                    color: AdminColors.of(context).warning,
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
                        ? AdminColors.of(context).accent
                        : AdminColors.of(context).warning,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                hasRoot
                    ? 'Responde en https://${vm.publicBaseDomain} y https://www.${vm.publicBaseDomain}. Al marcar ⭐ en otro sitio se transfiere automáticamente.'
                    : 'Marca el tick ⭐ en cualquier tarjeta inferior para asignarlo a https://${vm.publicBaseDomain} con failover híbrido.',
                style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12),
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

  Widget _buildPendingProposalsCard(SitesViewModel vm) {
    final List<SiteEditProposal> pending = vm.pendingProposals;
    return AdminSectionCard(
      key: const Key('pending_mcp_proposals_card'),
      title: 'Propuestas MCP pendientes de aprobación',
      countBadge: '${pending.length}',
      icon: Icons.rule_folder_outlined,
      iconColor: AdminColors.of(context).warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: pending.map((SiteEditProposal p) {
          final bool busy = vm.isProposalBusy(p.proposalId);
          return Container(
            key: Key('proposal_card_${p.proposalId}'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AdminColors.of(context).surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AdminColors.of(context).warning.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          p.siteTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        AdminTagChip(
                          label: p.source.toUpperCase(),
                          color: AdminColors.of(context).primarySoft,
                        ),
                        AdminTagChip(
                          label: '${p.siteId} · base v${p.baseVersion}',
                          color: AdminColors.of(context).textMuted,
                        ),
                      ],
                    ),
                    Text(
                      p.createdAt.toLocal().toIso8601String().substring(0, 16),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AdminColors.of(context).textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  p.summary,
                  style: const TextStyle(fontSize: 13),
                ),
                if (p.blockDiffs.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  ...p.blockDiffs.map((SiteEditProposalBlockDiff d) {
                    final Color diffColor = switch (d.action) {
                      'added' => AdminColors.of(context).accent,
                      'removed' => AdminColors.of(context).danger,
                      _ => AdminColors.of(context).primarySoft,
                    };
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          AdminTagChip(
                            label: '${d.action} · ${d.blockId}',
                            color: diffColor,
                          ),
                          if (d.localesChanged.isNotEmpty)
                            Text(
                              '[${d.localesChanged.join(", ")}]',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AdminColors.of(context).textMuted,
                              ),
                            ),
                          if (d.afterExcerpt.isNotEmpty)
                            Text(
                              d.afterExcerpt,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AdminColors.of(context).textSecondary,
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
                if (p.proposedCatalogUpserts.isNotEmpty ||
                    p.proposedCatalogDeletes.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Catálogo: +${p.proposedCatalogUpserts.length} actualización(es)/alta(s), -${p.proposedCatalogDeletes.length} eliminación(es).',
                    style: TextStyle(
                      fontSize: 12,
                      color: AdminColors.of(context).textSecondary,
                    ),
                  ),
                ],
                if (p.warnings.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Avisos: ${p.warnings.join(" | ")}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AdminColors.of(context).warning,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      key: Key('approve_proposal_${p.proposalId}'),
                      onPressed:
                          busy ? null : () => vm.approveProposal(p.proposalId),
                      icon: busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text('Aprobar y Publicar'),
                    ),
                    OutlinedButton.icon(
                      key: Key('reject_proposal_${p.proposalId}'),
                      onPressed:
                          busy ? null : () => _confirmRejectProposal(p),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Rechazar'),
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

  Widget _buildSitesListCard(SitesViewModel vm) {
    final List<SiteSummary> visibleSites = vm.filteredSites;

    return AdminSectionCard(
      title: 'Catálogo de Sitios Gestionados',
      countBadge: '${vm.sites.length}',
      icon: Icons.public_outlined,
      iconColor: AdminColors.of(context).accent,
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
              ? Text(
                  'No hay sitios web en esta vista. Publica un plan desde Revisar Planes.',
                  style: TextStyle(color: AdminColors.of(context).textMuted),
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
                        color: AdminColors.of(context).surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: site.isRootPortfolio
                              ? AdminColors.of(context).primary
                              : AdminColors.of(context).border,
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
                                                  ? AdminColors.of(context).warning
                                                  : AdminColors.of(context).accent,
                                            ),
                                            AdminTagChip(
                                              label: site.theme.value,
                                              color: AdminColors.of(context).primarySoft,
                                            ),
                                            AdminTagChip(
                                              label: site.deploymentTarget.value,
                                              color: AdminColors.of(context).textMuted,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'site_id: ${site.siteId} · v${site.publishedVersion ?? 1} · \$${site.estimatedMonthlyCostUsd.toStringAsFixed(2)}/mes',
                                          style: TextStyle(
                                            color: AdminColors.of(context).textMuted,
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
                                              ? AdminColors.of(context).warning
                                              : AdminColors.of(context).accent,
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
                                          ? AdminColors.of(context).primarySoft
                                          : AdminColors.of(context).textMuted,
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
                                          ? AdminColors.of(context).warning
                                          : AdminColors.of(context).textMuted,
                                    ),
                                    label: Text(
                                      site.isRootPortfolio
                                          ? '⭐ Raíz ${vm.publicBaseDomain}'
                                          : 'Asignar raíz ${vm.publicBaseDomain}',
                                    ),
                                    selected: site.isRootPortfolio,
                                    selectedColor: AdminColors.of(context).warning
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
                              Text(
                                'URL(s):',
                                style: TextStyle(
                                  color: AdminColors.of(context).textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              for (int i = 0; i < urls.length; i++)
                                ActionChip(
                                  key: Key('site_url_${site.siteId}_$i'),
                                  avatar: Icon(
                                    Icons.open_in_new,
                                    size: 14,
                                    color: AdminColors.of(context).accent,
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
                                  FilledButton.icon(
                                    key: Key('edit_web_site_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final SiteSpec? spec =
                                                await vm.loadSpecForContentEdit(
                                                    site.siteId);
                                            if (spec == null || !mounted) {
                                              return;
                                            }
                                            await showSiteEditorDialog(
                                              context,
                                              site: site,
                                              initialSpec: spec,
                                              viewModel: vm,
                                              pickFilesOverride:
                                                  widget.pickFilesOverride,
                                            );
                                          },
                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                    label: const Text('Editar Web'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('reopen_plan_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => widget.onReopenPlan(site),
                                    icon: const Icon(
                                      Icons.architecture_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Editar Plan'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('appearance_layout_${site.siteId}'),
                                    onPressed: busy
                                        ? null
                                        : () => _openAppearanceLayoutDialog(
                                              site,
                                              vm,
                                            ),
                                    icon: const Icon(
                                      Icons.dashboard_customize_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Tema / Layout'),
                                  ),
                                ],
                              ),
                              PopupMenuButton<String>(
                                key: Key('more_actions_site_${site.siteId}'),
                                tooltip: 'Más acciones',
                                enabled: !busy,
                                icon: const Icon(Icons.more_vert),
                                onSelected: (String action) {
                                  switch (action) {
                                    case 'sync':
                                      vm.syncSite(site.siteId);
                                    case 'zip':
                                      vm.downloadSiteZip(site.siteId);
                                    case 'delete':
                                      _confirmDeleteSite(site);
                                  }
                                },
                                itemBuilder: (BuildContext context) =>
                                    <PopupMenuEntry<String>>[
                                  PopupMenuItem<String>(
                                    key: Key('sync_site_${site.siteId}'),
                                    value: 'sync',
                                    child: const ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(Icons.sync, size: 18),
                                      title: Text('Sync ETag/SHA-256'),
                                    ),
                                  ),
                                  PopupMenuItem<String>(
                                    key: Key('export_zip_${site.siteId}'),
                                    value: 'zip',
                                    child: const ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading:
                                          Icon(Icons.archive_outlined, size: 18),
                                      title: Text('Descargar .zip'),
                                    ),
                                  ),
                                  const PopupMenuDivider(),
                                  PopupMenuItem<String>(
                                    key: Key('delete_site_${site.siteId}'),
                                    value: 'delete',
                                    child: ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: AdminColors.of(context).danger,
                                      ),
                                      title: Text(
                                        'Eliminar sitio web',
                                        style: TextStyle(
                                            color: AdminColors.of(context).danger),
                                      ),
                                    ),
                                  ),
                                ],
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
}
