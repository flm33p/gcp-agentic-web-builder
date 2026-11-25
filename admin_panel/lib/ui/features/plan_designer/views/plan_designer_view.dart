import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../../../core/widgets/catalog_editor_panel.dart';
import '../../../core/widgets/global_sources_panel.dart';
import '../../../core/widgets/theme_preview_card.dart';
import '../view_models/plan_designer_view_model.dart';

/// View 2 (`Revisar Planes`): Persisted plans list, Custom WCAG Styles + `show_theme_selector`,
/// Unified Global Sources, Individual Catalog Editor + Batch AI, expandable LLM purpose boxes,
/// LaTeX/CV RAG toggle, simplified Evaluator without local section attachments, and /build.
class PlanDesignerView extends StatefulWidget {
  const PlanDesignerView({
    super.key,
    required this.viewModel,
    required this.onGoToWizard,
    required this.onSiteBuilt,
    this.onGoToSites,
    this.pickFilesOverride,
  });

  final PlanDesignerViewModel viewModel;
  final VoidCallback onGoToWizard;
  final ValueChanged<BuildSiteResponse> onSiteBuilt;
  final VoidCallback? onGoToSites;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;

  @override
  State<PlanDesignerView> createState() => _PlanDesignerViewState();
}

class _PlanDesignerViewState extends State<PlanDesignerView> {
  final TextEditingController _customDomainController = TextEditingController();
  final TextEditingController _newCollectionNameController =
      TextEditingController();
  final TextEditingController _newCollectionPurposeController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.viewModel.loadPlans();
    });
  }

  @override
  void dispose() {
    _customDomainController.dispose();
    _newCollectionNameController.dispose();
    _newCollectionPurposeController.dispose();
    super.dispose();
  }

  String _sectionTypeLabel(PlannedSectionType type) {
    return switch (type) {
      PlannedSectionType.catalogDb => 'Catálogo BD (0 Tokens)',
      PlannedSectionType.decisionEvaluator => 'Evaluador de Decisión (0 Output)',
      PlannedSectionType.ragAssistant => 'Asistente Documental RAG',
      PlannedSectionType.mediaGallery => 'Galería Multimedia CDN',
      PlannedSectionType.sandboxHtml => 'Sandbox HTML Aislado',
    };
  }

  String _autoStorageSummary(SectionBlueprint sec) {
    return switch (sec.sectionType) {
      PlannedSectionType.catalogDb => 'Almacenamiento automático: Firestore (0 Tokens)',
      PlannedSectionType.decisionEvaluator =>
        'Almacenamiento automático: Edge / Evaluador 0 Output',
      PlannedSectionType.ragAssistant =>
        'Almacenamiento automático: Firestore Vector Search RAG',
      PlannedSectionType.mediaGallery =>
        'Almacenamiento automático: Cloud Storage CDN',
      PlannedSectionType.sandboxHtml =>
        'Almacenamiento automático: iframe Sandbox CSP Estricto',
    };
  }

  Future<void> _confirmDeletePlan(PlanSummary plan) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Eliminar plan guardado'),
          content: Text(
            '¿Seguro que deseas eliminar "${plan.siteTitle}" (${plan.blueprintId}) de Firestore?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('confirm_delete_plan_button'),
              style: FilledButton.styleFrom(backgroundColor: AdminColors.danger),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await widget.viewModel.deletePlan(plan.blueprintId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final PlanDesignerViewModel vm = widget.viewModel;
        final SiteBlueprint? bp = vm.blueprint;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminPageHeader(
                    title: 'Planes Guardados y Arquitectura',
                    subtitle:
                        'Abre, edita, duplica, publica o elimina planes en Firestore. Configura estilos WCAG AA, Fuentes Globales, Catálogo (individual y lote IA) y propósito por bloque.',
                    actions: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('refresh_plans_button'),
                        onPressed: vm.isLoadingPlans ? null : vm.loadPlans,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Actualizar Planes'),
                      ),
                      FilledButton.icon(
                        onPressed: widget.onGoToWizard,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Nuevo Plan'),
                      ),
                    ],
                  ),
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
                      message: vm.statusMessage!,
                      color: AdminColors.accent,
                      icon: Icons.check_circle_outline,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildPersistedPlansCard(vm, bp),
                  const SizedBox(height: 18),
                  if (bp == null)
                    _buildNoPlanSelectedCard()
                  else ...<Widget>[
                    if (vm.buildResult != null) ...<Widget>[
                      _buildResultBanner(vm.buildResult!),
                      const SizedBox(height: 16),
                    ],
                    _buildBlueprintSummaryCard(vm, bp),
                    const SizedBox(height: 16),
                    ThemePreviewCard(
                      selectedTheme: bp.recommendedTheme,
                      selectedStyleId: bp.styleId,
                      availableStyles: vm.availableStyles,
                      showThemeSelector: bp.showThemeSelector,
                      siteTitle: bp.siteTitle,
                      creationConnections: vm.creationConnections,
                      onThemeSelected: vm.updateTheme,
                      onStyleSelected: vm.selectCustomStyle,
                      onShowThemeSelectorChanged: vm.setShowThemeSelector,
                      onCreateCustomStyle: vm.createCustomStyle,
                      onGenerateCustomStyleWithAi: vm.generateCustomStyleWithAi,
                      onDeleteCustomStyle: vm.deleteCustomStyle,
                    ),
                    const SizedBox(height: 16),
                    GlobalSourcesPanel(
                      cardKey: const Key('plan_global_sources_card'),
                      keyPrefix: 'plan_',
                      dropZoneKey: const Key('plan_sources_drop_zone'),
                      pickButtonKey: const Key('plan_sources_pick_button'),
                      sourceInputKey: const Key('plan_sources_uri_input'),
                      addSourceButtonKey: const Key('plan_sources_add_button'),
                      title: 'Fuentes Globales Unificadas del Sitio',
                      subtitle:
                          'Fuente única de verdad compartida por el layout HTML, RAG, Catálogo y Evaluador (sin adjuntos duplicados por sección).',
                      sources: bp.sources,
                      isUploading: vm.isUploadingGlobalMedia,
                      pickFilesOverride: widget.pickFilesOverride,
                      onFilesPicked: vm.ingestGlobalFiles,
                      onAddAutoDetectedSource: vm.addGlobalAutoDetectedSource,
                      onRemoveSource: vm.removeGlobalSource,
                      onToggleSync: vm.toggleGlobalSourceSync,
                    ),
                    const SizedBox(height: 16),
                    CatalogEditorPanel(
                      panelKey: const Key('plan_catalog_editor_panel'),
                      keyPrefix: '',
                      title: 'Editor Individual de Catálogo + Lote IA por Columna',
                      subtitle:
                          'Crea o edita fichas individuales (>= 1 campo relleno, subida directa foto/vídeo Signed URL) o rellena columnas vacías con el Worker Multimodal.',
                      collectionName: vm.defaultCatalogCollectionName,
                      items: bp.catalogItems,
                      availableMedia: vm.availableMediaAssets,
                      isLoading: vm.isSavingPlan,
                      isBatchGenerating: vm.isGeneratingCatalogBatch,
                      pickFilesOverride: widget.pickFilesOverride,
                      onUploadMediaFile: vm.uploadCatalogMediaForPlan,
                      onSaveItem: vm.savePlanCatalogItem,
                      onDeleteItem: vm.deletePlanCatalogItem,
                      onBatchGenerate: vm.batchGeneratePlanCatalog,
                    ),
                    const SizedBox(height: 16),
                    _buildSectionsAndWidgetsPanel(vm, bp),
                    const SizedBox(height: 16),
                    _buildCollectionsAndRagPanel(vm, bp),
                    const SizedBox(height: 20),
                    _buildBottomApproveBar(vm, bp),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPersistedPlansCard(
    PlanDesignerViewModel vm,
    SiteBlueprint? activeBp,
  ) {
    return AdminSectionCard(
      key: const Key('persisted_plans_card'),
      title: 'Planes Guardados en Firestore',
      countBadge: '${vm.plans.length}',
      subtitle:
          'Selecciona un plan para editar sus secciones, fuentes globales, catálogo y estilos, o duplícalo/publícalo directamente.',
      icon: Icons.folder_copy_outlined,
      iconColor: AdminColors.primarySoft,
      child: vm.isLoadingPlans && vm.plans.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          : vm.plans.isEmpty
              ? const Text(
                  'Aún no hay planes persistidos. Genera uno desde "Crear Proyecto".',
                  style: TextStyle(color: AdminColors.textMuted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: List<Widget>.generate(vm.plans.length, (int i) {
                    final PlanSummary p = vm.plans[i];
                    final bool isActive =
                        activeBp?.blueprintId == p.blueprintId;
                    return Container(
                      key: Key('plan_row_${p.blueprintId}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isActive
                            ? AdminColors.surfaceHighlight
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border(
                          bottom: i == vm.plans.length - 1
                              ? BorderSide.none
                              : const BorderSide(color: AdminColors.borderSubtle),
                        ),
                      ),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              AdminInitialsAvatar(label: p.siteTitle, size: 34),
                              const SizedBox(width: 12),
                              Flexible(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 420),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: <Widget>[
                                          Text(
                                            p.siteTitle,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          if (isActive)
                                            const AdminTagChip(
                                              label: 'Editando',
                                              color: AdminColors.primarySoft,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${p.siteId} · subdominio: ${p.subdomain} · ${p.sectionsCount} secciones · ${p.sourcesCount} fuentes',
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
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              AdminTagChip(
                                label: p.recommendedTheme.value,
                                color: AdminColors.primarySoft,
                              ),
                              AdminTagChip(
                                label: p.hasPublishedSite
                                    ? 'Publicado'
                                    : 'Borrador',
                                color: p.hasPublishedSite
                                    ? AdminColors.accent
                                    : AdminColors.warning,
                              ),
                              OutlinedButton.icon(
                                key: Key('open_plan_${p.blueprintId}'),
                                onPressed: vm.isLoadingPlans
                                    ? null
                                    : () => vm.openPlan(p.blueprintId),
                                icon: const Icon(Icons.edit_outlined, size: 15),
                                label: const Text('Abrir'),
                              ),
                              OutlinedButton.icon(
                                key: Key('duplicate_plan_${p.blueprintId}'),
                                onPressed: vm.isLoadingPlans
                                    ? null
                                    : () => vm.duplicatePlan(p.blueprintId),
                                icon: const Icon(Icons.copy_outlined, size: 15),
                                label: const Text('Duplicar'),
                              ),
                              FilledButton.tonalIcon(
                                key: Key('publish_plan_${p.blueprintId}'),
                                onPressed: vm.isBuilding
                                    ? null
                                    : () async {
                                        final BuildSiteResponse? resp =
                                            await vm.publishPlanById(
                                          p.blueprintId,
                                        );
                                        if (resp != null && mounted) {
                                          widget.onSiteBuilt(resp);
                                        }
                                      },
                                icon: const Icon(
                                  Icons.rocket_launch_outlined,
                                  size: 15,
                                ),
                                label: const Text('Publicar'),
                              ),
                              AdminDangerIconButton(
                                key: Key('delete_plan_${p.blueprintId}'),
                                tooltip: 'Eliminar plan',
                                onPressed: vm.isLoadingPlans
                                    ? null
                                    : () => _confirmDeletePlan(p),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                ),
    );
  }

  Widget _buildNoPlanSelectedCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: <Widget>[
            const Icon(
              Icons.architecture_outlined,
              size: 42,
              color: AdminColors.primarySoft,
            ),
            const SizedBox(height: 10),
            const Text(
              'Selecciona un plan guardado arriba o crea uno nuevo',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Desde aquí puedes editar propósito expandible por bloque, Fuentes Globales, fichas de catálogo e IA en lote, modo LaTeX/CV y publicar en 1 clic.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AdminColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: widget.onGoToWizard,
              icon: const Icon(Icons.add_box_outlined),
              label: const Text('Ir a Crear Proyecto'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultBanner(BuildSiteResponse res) {
    return AdminAccentFrame(
      borderColor: AdminColors.accent,
      backgroundColor: AdminColors.accent.withValues(alpha: 0.08),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Publicado: ${res.siteSpec.specId} (v${res.siteSpec.version}) · ${res.siteSpec.deploymentTarget.value}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AdminColors.accent,
                ),
              ),
              Text(
                'Colecciones: ${res.collectionsProvisioned.join(", ")} · Índices RAG: ${res.ragIndexesConfigured.join(", ")} · Multimedia: ${res.siteSpec.mediaCatalogue.length} archivos',
                style: const TextStyle(color: AdminColors.textMuted, fontSize: 12.5),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              AdminTagChip(
                label: res.telegramNotified ? 'Telegram Notificado' : 'Build Local',
                icon: Icons.send_outlined,
                color: AdminColors.accent,
              ),
              if (widget.onGoToSites != null)
                OutlinedButton.icon(
                  key: const Key('go_to_sites_after_build_button'),
                  onPressed: widget.onGoToSites,
                  icon: const Icon(Icons.public_outlined, size: 16),
                  label: const Text('Ver en Mis Sitios Web'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBlueprintSummaryCard(
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    final int enabledCount =
        bp.sections.where((SectionBlueprint s) => s.enabled).length;
    return AdminSectionCard(
      title: 'Editando Plan · ${bp.siteTitle}',
      subtitle: 'blueprint_id: ${bp.blueprintId} · site_id: ${bp.siteId}',
      icon: Icons.architecture_outlined,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          AdminTagChip(
            label: '$enabledCount/${bp.sections.length} Secciones Activas',
            color: AdminColors.primarySoft,
          ),
          AdminTagChip(
            label: '\$${bp.estimatedMonthlyCostUsd.toStringAsFixed(2)}/mes',
            color: AdminColors.accent,
            icon: Icons.savings_outlined,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            bp.plannerRationale,
            style: const TextStyle(color: AdminColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final bool narrow = box.maxWidth < 760;
              final List<Widget> controls = <Widget>[
                AdminLabeledDropdown<DeploymentTarget>(
                  key: const Key('designer_deployment_target_dropdown'),
                  labelText: 'Topología de Despliegue',
                  value: bp.deploymentTarget,
                  items: <DropdownMenuItem<DeploymentTarget>>[
                    for (final DeploymentTarget dt in DeploymentTarget.values)
                      DropdownMenuItem<DeploymentTarget>(
                        value: dt,
                        child: Text(deploymentTargetDisplayName(dt)),
                      ),
                  ],
                  onChanged: (DeploymentTarget? dt) {
                    if (dt != null) {
                      vm.updateDeploymentTarget(dt);
                    }
                  },
                ),
                TextField(
                  controller: _customDomainController,
                  decoration: const InputDecoration(
                    labelText: 'Dominio personalizado (opcional)',
                    hintText: 'portfolio.miweb.dev',
                  ),
                  onChanged: vm.setCustomDomain,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Publicar inmediatamente'),
                  value: vm.publishImmediately,
                  onChanged: vm.setPublishImmediately,
                ),
              ];
              if (narrow) {
                return Column(
                  children: <Widget>[
                    controls[0],
                    const SizedBox(height: 10),
                    controls[1],
                    const SizedBox(height: 6),
                    controls[2],
                  ],
                );
              }
              return Row(
                children: <Widget>[
                  Expanded(child: controls[0]),
                  const SizedBox(width: 12),
                  Expanded(child: controls[1]),
                  const SizedBox(width: 12),
                  Expanded(child: controls[2]),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(),
          ),
          const Text(
            'Seguridad y Guardarraíles de la Web',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                flex: 2,
                child: TextFormField(
                  key: ValueKey<String>('designer_rate_limit_${bp.blueprintId}'),
                  initialValue: bp.visitorRateLimitPerMin.toString(),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Rate Limit Visitantes (req/min por IP)',
                    hintText: '30',
                  ),
                  onChanged: (String raw) {
                    final int? parsed = int.tryParse(raw.trim());
                    if (parsed != null) {
                      vm.updateVisitorRateLimit(parsed);
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: AdminLabeledDropdown<String?>(
                  key: const Key('designer_guardrail_connection_dropdown'),
                  labelText: 'Guardrail System 1 (opcional)',
                  value: vm.decisionConnections.any(
                    (InferenceConnectionItem c) =>
                        c.connectionId == bp.guardrailConnectionId,
                  )
                      ? bp.guardrailConnectionId
                      : null,
                  items: <DropdownMenuItem<String?>>[
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Solo filtros deterministas (0 tokens)'),
                    ),
                    for (final InferenceConnectionItem c in vm.decisionConnections)
                      DropdownMenuItem<String?>(
                        value: c.connectionId,
                        child: Text('${c.name} (${c.modelName})'),
                      ),
                  ],
                  onChanged: vm.updateGuardrailConnection,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionsAndWidgetsPanel(
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AdminSectionCard(
          title: 'Bloques y Funciones Especiales del Plan',
          subtitle:
              'Almacenamiento 100% automático. Añade o activa bloques y define instrucciones amplias para el LLM en cada sección.',
          icon: Icons.view_quilt_outlined,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: PlannedSectionType.values.map((PlannedSectionType st) {
              SectionBlueprint? existing;
              for (final SectionBlueprint sec in bp.sections) {
                if (sec.sectionType == st) {
                  existing = sec;
                  break;
                }
              }
              final bool isActive = existing != null && existing.enabled;
              return FilterChip(
                key: Key('section_type_chip_${st.value}'),
                label: Text(
                  existing != null && existing.recommendedByAi
                      ? '${_sectionTypeLabel(st)} ★ IA'
                      : _sectionTypeLabel(st),
                ),
                selected: isActive,
                onSelected: (bool selected) {
                  if (existing == null) {
                    vm.addOrEnableSectionByType(st);
                  } else {
                    vm.toggleSectionEnabled(existing.sectionId, selected);
                  }
                },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),
        ...bp.sections.map((SectionBlueprint sec) {
          return Opacity(
            opacity: sec.enabled ? 1.0 : 0.55,
            child: Card(
              margin: const EdgeInsets.only(bottom: 14),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 10,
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
                                  Text(
                                    '${sec.order + 1}. ${sec.titleEs} / ${sec.titleEn}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  AdminTagChip(
                                    label: sec.recommendedByAi
                                        ? 'Recomendado por IA'
                                        : 'Manual',
                                    color: sec.recommendedByAi
                                        ? AdminColors.accent
                                        : AdminColors.primarySoft,
                                    icon: sec.recommendedByAi
                                        ? Icons.auto_awesome
                                        : Icons.touch_app_outlined,
                                  ),
                                  AdminTagChip(
                                    label: _autoStorageSummary(sec),
                                    color: AdminColors.textMuted,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'section_id: ${sec.sectionId} · tipo: ${sec.sectionType.value} · layout: ${sec.layoutVariant}',
                                style: const TextStyle(
                                  color: AdminColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Switch(
                                key: Key('toggle_section_${sec.sectionId}'),
                                value: sec.enabled,
                                onChanged: (bool val) =>
                                    vm.toggleSectionEnabled(sec.sectionId, val),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                sec.enabled ? 'Activa' : 'Omitida',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    AdminExpandableTextField(
                      fieldKey: Key('section_purpose_${sec.sectionId}'),
                      expandButtonKey:
                          Key('section_purpose_expand_${sec.sectionId}'),
                      syncKey: '${bp.blueprintId}::${sec.sectionId}',
                      initialValue: sec.purposeInstructions,
                      labelText:
                          'Instrucciones para el LLM (${_sectionTypeLabel(sec.sectionType)})',
                      hintText:
                          'Describe con detalle qué debe hacer, diseñar o evaluar esta sección en /build y en la web pública...',
                      minLines: 4,
                      maxLines: 10,
                      onChanged: (String text) =>
                          vm.updateSectionPurpose(sec.sectionId, text),
                    ),
                    const SizedBox(height: 14),
                    ...sec.widgets.map((WidgetBlueprint widgetSpec) {
                      final InferenceBinding? binding =
                          vm.bindingForWidget(widgetSpec);
                      if (sec.sectionType == PlannedSectionType.decisionEvaluator) {
                        return _EvaluatorSectionEditor(
                          section: sec,
                          widgetSpec: widgetSpec,
                          binding: binding,
                          decisionConnections: vm.decisionConnections,
                          enabledDecisionProviders: vm.enabledDecisionProviderIds,
                          modelCatalog: binding == null
                              ? const <DiscoveredModelInfo>[]
                              : vm.catalogForProvider(binding.primaryProvider),
                          isProbingEndpoint: binding != null &&
                              vm.isProbingProvider(binding.primaryProvider),
                          probeResult: binding == null
                              ? null
                              : vm.probeResultFor(binding.primaryProvider),
                          onConnectionChanged: binding == null
                              ? null
                              : (String? cid) =>
                                  vm.updateBindingConnection(binding, cid),
                          onProviderChanged: binding == null
                              ? null
                              : (String p) => vm.updateBindingProvider(binding, p),
                          onModelChanged: binding == null
                              ? null
                              : (String m) => vm.updateBindingModel(binding, m),
                          onProbeEndpoint: binding == null
                              ? null
                              : () => vm.probeBindingEndpoint(
                                    binding.primaryProvider,
                                    modelName: binding.modelName,
                                    connectionId: binding.connectionId,
                                  ),
                          onAddDecisionQuestion: binding == null
                              ? null
                              : (String qId, DecisionQuestionType type,
                                      String instr) =>
                                  vm.addDecisionQuestion(
                                    binding: binding,
                                    questionId: qId,
                                    type: type,
                                    instructions: instr,
                                  ),
                          onRemoveDecisionQuestion: binding == null
                              ? null
                              : (String qId) =>
                                  vm.removeDecisionQuestion(binding, qId),
                        );
                      }
                      if (sec.sectionType == PlannedSectionType.ragAssistant) {
                        return _RagWidgetEditorCard(
                          section: sec,
                          widgetSpec: widgetSpec,
                          binding: binding,
                          webConnections: vm.webConnections,
                          enabledGenerativeProviders:
                              vm.enabledGenerativeProviderIds,
                          modelCatalog: binding == null
                              ? const <DiscoveredModelInfo>[]
                              : vm.catalogForProvider(binding.primaryProvider),
                          allowedEfforts: binding == null
                              ? const <ReasoningEffort>[]
                              : vm.allowedEffortsForBinding(binding),
                          isProbingEndpoint: binding != null &&
                              vm.isProbingProvider(binding.primaryProvider),
                          probeResult: binding == null
                              ? null
                              : vm.probeResultFor(binding.primaryProvider),
                          onConnectionChanged: binding == null
                              ? null
                              : (String? cid) =>
                                  vm.updateBindingConnection(binding, cid),
                          onProviderChanged: binding == null
                              ? null
                              : (String p) => vm.updateBindingProvider(binding, p),
                          onModelChanged: binding == null
                              ? null
                              : (String m) => vm.updateBindingModel(binding, m),
                          onEffortChanged: binding == null
                              ? null
                              : (ReasoningEffort? eff) =>
                                  vm.updateBindingReasoningEffort(binding, eff),
                          onLatexModeChanged: (bool enabled) =>
                              vm.updateRagLatexMode(
                            sectionId: sec.sectionId,
                            widgetId: widgetSpec.widgetId,
                            enabled: enabled,
                          ),
                          onProbeEndpoint: binding == null
                              ? null
                              : () => vm.probeBindingEndpoint(
                                    binding.primaryProvider,
                                    modelName: binding.modelName,
                                    connectionId: binding.connectionId,
                                  ),
                        );
                      }
                      return _StaticBlockSummaryCard(widgetSpec: widgetSpec);
                    }),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCollectionsAndRagPanel(
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final bool wide = box.maxWidth >= 900;
        final Widget collectionsCard = AdminSectionCard(
          title: 'Colecciones Dinámicas en Firestore (0 Tokens)',
          countBadge: '${bp.collections.length}',
          icon: Icons.table_chart_outlined,
          iconColor: AdminColors.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ...bp.collections.map((FirestoreCollectionSchema col) {
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.table_chart_outlined,
                    color: AdminColors.accent,
                  ),
                  title: Text('${col.collectionName} (${col.fields.length} campos)'),
                  subtitle: Text(
                    '${col.firestorePathTemplate} · ${col.purpose}',
                    style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                  ),
                  trailing: AdminDangerIconButton(
                    tooltip: 'Eliminar colección',
                    onPressed: () => vm.removeCollection(col.collectionName),
                  ),
                );
              }),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('new_collection_name'),
                      controller: _newCollectionNameController,
                      decoration: const InputDecoration(
                        labelText: 'Nueva colección (ej. laptops)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _newCollectionPurposeController,
                      decoration: const InputDecoration(
                        labelText: 'Propósito en Firestore',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    key: const Key('add_collection_button'),
                    onPressed: () {
                      vm.addCollection(
                        collectionName: _newCollectionNameController.text,
                        purpose: _newCollectionPurposeController.text,
                      );
                      _newCollectionNameController.clear();
                      _newCollectionPurposeController.clear();
                    },
                    child: const Text('Añadir'),
                  ),
                ],
              ),
            ],
          ),
        );

        final Widget ragCard = AdminSectionCard(
          title: 'Índices Vectoriales (Firestore Vector Search RAG)',
          countBadge: '${bp.ragIndexes.length}',
          icon: Icons.hub_outlined,
          iconColor: AdminColors.primarySoft,
          child: bp.ragIndexes.isEmpty
              ? const Text(
                  'Sin índices RAG configurados.',
                  style: TextStyle(color: AdminColors.textMuted),
                )
              : Column(
                  children: bp.ragIndexes.map((RagIndexConfig idx) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.hub_outlined,
                        color: AdminColors.primarySoft,
                      ),
                      title: Text('${idx.indexId} · ${idx.embeddingModel}'),
                      subtitle: Text(
                        '${idx.dimensions} dims · ${idx.distanceMeasure.value} · top_k=${idx.topKDefault} · fuentes=${idx.sourceIds.length}',
                        style: const TextStyle(
                          color: AdminColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    );
                  }).toList(),
                ),
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: collectionsCard),
              const SizedBox(width: 16),
              Expanded(child: ragCard),
            ],
          );
        }
        return Column(
          children: <Widget>[
            collectionsCard,
            const SizedBox(height: 16),
            ragCard,
          ],
        );
      },
    );
  }

  Widget _buildBottomApproveBar(
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    final int enabledCount =
        bp.sections.where((SectionBlueprint s) => s.enabled).length;
    return AdminAccentFrame(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Plan "${bp.siteTitle}"',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              Text(
                'Estilo: ${bp.styleId ?? bp.recommendedTheme.value} · Secciones activas: $enabledCount · Catálogo: ${bp.catalogItems.length} fichas · Fuentes: ${bp.sources.length}',
                style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                key: const Key('save_plan_changes_button'),
                onPressed: vm.isSavingPlan || vm.isBuilding
                    ? null
                    : vm.saveCurrentPlan,
                icon: vm.isSavingPlan
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 17),
                label: const Text('Guardar Cambios'),
              ),
              FilledButton.icon(
                key: const Key('approve_and_build_button'),
                onPressed: vm.isBuilding
                    ? null
                    : () async {
                        final BuildSiteResponse? resp =
                            await vm.approveAndBuild();
                        if (resp != null && mounted) {
                          widget.onSiteBuilt(resp);
                        }
                      },
                icon: vm.isBuilding
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.rocket_launch_outlined),
                label: Text(
                  vm.isBuilding
                      ? 'Publicando SiteSpec...'
                      : 'Aprobar Plan y Publicar Web',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EvaluatorSectionEditor extends StatelessWidget {
  const _EvaluatorSectionEditor({
    required this.section,
    required this.widgetSpec,
    required this.binding,
    required this.decisionConnections,
    required this.enabledDecisionProviders,
    required this.modelCatalog,
    required this.isProbingEndpoint,
    required this.probeResult,
    required this.onConnectionChanged,
    required this.onProviderChanged,
    required this.onModelChanged,
    required this.onProbeEndpoint,
    required this.onAddDecisionQuestion,
    required this.onRemoveDecisionQuestion,
  });

  final SectionBlueprint section;
  final WidgetBlueprint widgetSpec;
  final InferenceBinding? binding;
  final List<InferenceConnectionItem> decisionConnections;
  final List<String> enabledDecisionProviders;
  final List<DiscoveredModelInfo> modelCatalog;
  final bool isProbingEndpoint;
  final EndpointProbeResponse? probeResult;
  final ValueChanged<String?>? onConnectionChanged;
  final ValueChanged<String>? onProviderChanged;
  final ValueChanged<String>? onModelChanged;
  final VoidCallback? onProbeEndpoint;
  final void Function(String qId, DecisionQuestionType type, String instructions)?
      onAddDecisionQuestion;
  final ValueChanged<String>? onRemoveDecisionQuestion;

  @override
  Widget build(BuildContext context) {
    final List<String> decOptions = enabledDecisionProviders.isNotEmpty
        ? enabledDecisionProviders
        : PrimaryProviderConstants.decisionProviders;
    final InferenceBinding? activeBinding = binding;
    final String currentProvider = activeBinding != null &&
            decOptions.contains(activeBinding.primaryProvider)
        ? activeBinding.primaryProvider
        : decOptions.first;
    final List<String> modelOptions = <String>{
      if (activeBinding != null && activeBinding.modelName.trim().isNotEmpty)
        activeBinding.modelName.trim(),
      ...modelCatalog.map((DiscoveredModelInfo m) => m.modelId),
    }.toList();
    final String? currentModel = modelOptions.isEmpty
        ? null
        : (activeBinding != null &&
                modelOptions.contains(activeBinding.modelName.trim())
            ? activeBinding.modelName.trim()
            : modelOptions.first);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '${widgetSpec.titleEs} (${widgetSpec.widgetType})',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const AdminTagChip(
                label: 'Motor de Decisión · 0 Output Tokens',
                color: AdminColors.accent,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (activeBinding != null)
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (decisionConnections.isNotEmpty)
                  SizedBox(
                    width: 280,
                    child: AdminLabeledDropdown<String?>(
                      key: Key('connection_selector_${widgetSpec.widgetId}'),
                      labelText: 'Conexión de Decisión',
                      value: decisionConnections.any(
                        (InferenceConnectionItem c) =>
                            c.connectionId == activeBinding.connectionId,
                      )
                          ? activeBinding.connectionId
                          : null,
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Manual / heredada'),
                        ),
                        for (final InferenceConnectionItem c
                            in decisionConnections)
                          DropdownMenuItem<String?>(
                            value: c.connectionId,
                            child: Text(
                              '${c.name} (${AdminRepository.providerDisplayName(c.provider)})',
                            ),
                          ),
                      ],
                      onChanged: onConnectionChanged,
                    ),
                  ),
                SizedBox(
                  width: 240,
                  child: AdminLabeledDropdown<String>(
                    key: Key('provider_selector_${widgetSpec.widgetId}'),
                    labelText: 'Proveedor de Decisión',
                    value: currentProvider,
                    items: <DropdownMenuItem<String>>[
                      for (final String p in decOptions)
                        DropdownMenuItem<String>(
                          value: p,
                          child: Text(AdminRepository.providerDisplayName(p)),
                        ),
                    ],
                    onChanged: (String? p) {
                      if (p != null) {
                        onProviderChanged?.call(p);
                      }
                    },
                  ),
                ),
                if (currentModel != null)
                  SizedBox(
                    width: 240,
                    child: AdminLabeledDropdown<String>(
                      key: Key('model_selector_${widgetSpec.widgetId}'),
                      labelText: 'Modelo',
                      value: currentModel,
                      items: <DropdownMenuItem<String>>[
                        for (final String m in modelOptions)
                          DropdownMenuItem<String>(value: m, child: Text(m)),
                      ],
                      onChanged: (String? m) {
                        if (m != null) {
                          onModelChanged?.call(m);
                        }
                      },
                    ),
                  ),
                if (onProbeEndpoint != null)
                  OutlinedButton.icon(
                    key: Key('probe_binding_${widgetSpec.widgetId}'),
                    onPressed: isProbingEndpoint ? null : onProbeEndpoint,
                    icon: isProbingEndpoint
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_outlined, size: 16),
                    label: const Text('Probar'),
                  ),
              ],
            ),
          if (probeResult != null) ...<Widget>[
            const SizedBox(height: 8),
            AdminTagChip(
              label: probeResult!.reachable
                  ? '${probeResult!.provider}: OK (${probeResult!.latencyMs.toStringAsFixed(0)} ms)'
                  : '${probeResult!.provider}: Error (${probeResult!.statusCode ?? 0})',
              color: probeResult!.reachable
                  ? AdminColors.accent
                  : AdminColors.danger,
            ),
          ],
          const SizedBox(height: 10),
          const AdminTagChip(
            label: 'Rúbricas alimentadas por el Panel de Fuentes Globales del sitio',
            color: AdminColors.textMuted,
            icon: Icons.source_outlined,
          ),
          if (activeBinding != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: AdminColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.borderSubtle),
              ),
              child: ExpansionTile(
                key: Key('evaluator_advanced_${section.sectionId}'),
                initiallyExpanded: false,
                title: Text(
                  'Avanzado · Criterios sintetizados (${activeBinding.decisionQuestions.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AdminColors.textSecondary,
                  ),
                ),
                children: <Widget>[
                  if (activeBinding.decisionQuestions.isEmpty)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Se sintetizarán criterios automáticamente en /build a partir del propósito y las Fuentes Globales.',
                        style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
                      ),
                    )
                  else
                    ...activeBinding.decisionQuestions
                        .map((DecisionQuestionSpec q) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AdminColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AdminColors.borderSubtle),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Wrap(
                                    spacing: 8,
                                    children: <Widget>[
                                      Text(
                                        q.questionId,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      AdminTagChip(
                                        label: q.type.value,
                                        color: AdminColors.primarySoft,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    q.instructions,
                                    style: const TextStyle(
                                      color: AdminColors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (onRemoveDecisionQuestion != null)
                              IconButton(
                                tooltip: 'Quitar criterio',
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () =>
                                    onRemoveDecisionQuestion!(q.questionId),
                              ),
                          ],
                        ),
                      );
                    }),
                  if (onAddDecisionQuestion != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(Icons.add, size: 16),
                        label: const Text('Añadir Criterio Manual'),
                        onPressed: () {
                          final int nextIdx =
                              activeBinding.decisionQuestions.length + 1;
                          onAddDecisionQuestion!(
                            'rubric_q$nextIdx',
                            DecisionQuestionType.score,
                            'Evaluate criterion #$nextIdx from 0 (weak) to 2 (strong).',
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RagWidgetEditorCard extends StatelessWidget {
  const _RagWidgetEditorCard({
    required this.section,
    required this.widgetSpec,
    required this.binding,
    required this.webConnections,
    required this.enabledGenerativeProviders,
    required this.modelCatalog,
    required this.allowedEfforts,
    required this.isProbingEndpoint,
    required this.probeResult,
    required this.onConnectionChanged,
    required this.onProviderChanged,
    required this.onModelChanged,
    required this.onEffortChanged,
    required this.onLatexModeChanged,
    required this.onProbeEndpoint,
  });

  final SectionBlueprint section;
  final WidgetBlueprint widgetSpec;
  final InferenceBinding? binding;
  final List<InferenceConnectionItem> webConnections;
  final List<String> enabledGenerativeProviders;
  final List<DiscoveredModelInfo> modelCatalog;
  final List<ReasoningEffort> allowedEfforts;
  final bool isProbingEndpoint;
  final EndpointProbeResponse? probeResult;
  final ValueChanged<String?>? onConnectionChanged;
  final ValueChanged<String>? onProviderChanged;
  final ValueChanged<String>? onModelChanged;
  final ValueChanged<ReasoningEffort?>? onEffortChanged;
  final ValueChanged<bool> onLatexModeChanged;
  final VoidCallback? onProbeEndpoint;

  @override
  Widget build(BuildContext context) {
    final List<String> genOptions = enabledGenerativeProviders.isNotEmpty
        ? enabledGenerativeProviders
        : PrimaryProviderConstants.generativeProviders;
    final InferenceBinding? activeBinding = binding;
    final String currentProvider = activeBinding != null &&
            genOptions.contains(activeBinding.primaryProvider)
        ? activeBinding.primaryProvider
        : genOptions.first;
    final List<String> modelOptions = <String>{
      if (activeBinding != null && activeBinding.modelName.trim().isNotEmpty)
        activeBinding.modelName.trim(),
      ...modelCatalog.map((DiscoveredModelInfo m) => m.modelId),
    }.toList();
    final String? currentModel = modelOptions.isEmpty
        ? null
        : (activeBinding != null &&
                modelOptions.contains(activeBinding.modelName.trim())
            ? activeBinding.modelName.trim()
            : modelOptions.first);
    final ReasoningEffort? currentEffort = activeBinding != null &&
            allowedEfforts.contains(activeBinding.reasoningEffort)
        ? activeBinding.reasoningEffort
        : null;
    final bool isLatexMode =
        widgetSpec.latexPdfMode || (activeBinding?.latexPdfMode ?? false);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              Text(
                '${widgetSpec.titleEs} (${widgetSpec.widgetType})',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const AdminTagChip(
                label: 'Inferencia de Webs / RAG',
                color: AdminColors.primarySoft,
              ),
              AdminTagChip(
                label: isLatexMode
                    ? 'Modo LaTeX -> PDF WASM'
                    : 'Asistente Markdown',
                color: isLatexMode ? AdminColors.warning : AdminColors.accent,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: AdminColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AdminColors.borderSubtle),
            ),
            child: CheckboxListTile(
              key: Key('rag_latex_pdf_mode_${widgetSpec.widgetId}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Modo Documento LaTeX / CV',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Actívalo solo para generación de documentos LaTeX (.tex + compilación PDF en navegador WASM). Sin marcar, responde como asistente RAG en Markdown limpio.',
                style: TextStyle(color: AdminColors.textMuted, fontSize: 11.5),
              ),
              value: isLatexMode,
              onChanged: (bool? val) {
                if (val != null) {
                  onLatexModeChanged(val);
                }
              },
            ),
          ),
          if (activeBinding != null)
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (webConnections.isNotEmpty)
                  SizedBox(
                    width: 280,
                    child: AdminLabeledDropdown<String?>(
                      key: Key('connection_selector_${widgetSpec.widgetId}'),
                      labelText: 'Conexión Web / RAG',
                      value: webConnections.any(
                        (InferenceConnectionItem c) =>
                            c.connectionId == activeBinding.connectionId,
                      )
                          ? activeBinding.connectionId
                          : null,
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Manual / heredada'),
                        ),
                        for (final InferenceConnectionItem c in webConnections)
                          DropdownMenuItem<String?>(
                            value: c.connectionId,
                            child: Text(
                              '${c.name} (${AdminRepository.providerDisplayName(c.provider)})',
                            ),
                          ),
                      ],
                      onChanged: onConnectionChanged,
                    ),
                  ),
                SizedBox(
                  width: 240,
                  child: AdminLabeledDropdown<String>(
                    key: Key('provider_selector_${widgetSpec.widgetId}'),
                    labelText: 'Proveedor Web / RAG',
                    value: currentProvider,
                    items: <DropdownMenuItem<String>>[
                      for (final String p in genOptions)
                        DropdownMenuItem<String>(
                          value: p,
                          child: Text(AdminRepository.providerDisplayName(p)),
                        ),
                    ],
                    onChanged: (String? p) {
                      if (p != null) {
                        onProviderChanged?.call(p);
                      }
                    },
                  ),
                ),
                if (currentModel != null)
                  SizedBox(
                    width: 230,
                    child: AdminLabeledDropdown<String>(
                      key: Key('model_selector_${widgetSpec.widgetId}'),
                      labelText: 'Modelo RAG',
                      value: currentModel,
                      items: <DropdownMenuItem<String>>[
                        for (final String m in modelOptions)
                          DropdownMenuItem<String>(value: m, child: Text(m)),
                      ],
                      onChanged: (String? m) {
                        if (m != null) {
                          onModelChanged?.call(m);
                        }
                      },
                    ),
                  ),
                if (allowedEfforts.isNotEmpty)
                  SizedBox(
                    width: 195,
                    child: AdminLabeledDropdown<ReasoningEffort?>(
                      key: Key('effort_selector_${widgetSpec.widgetId}'),
                      labelText: 'Esfuerzo',
                      value: currentEffort,
                      items: <DropdownMenuItem<ReasoningEffort?>>[
                        const DropdownMenuItem<ReasoningEffort?>(
                          value: null,
                          child: Text('Sin ajuste explícito'),
                        ),
                        for (final ReasoningEffort e in allowedEfforts)
                          DropdownMenuItem<ReasoningEffort?>(
                            value: e,
                            child: Text(e.value.toUpperCase()),
                          ),
                      ],
                      onChanged: (ReasoningEffort? eff) {
                        onEffortChanged?.call(eff);
                      },
                    ),
                  ),
                if (onProbeEndpoint != null)
                  OutlinedButton.icon(
                    key: Key('probe_binding_${widgetSpec.widgetId}'),
                    onPressed: isProbingEndpoint ? null : onProbeEndpoint,
                    icon: isProbingEndpoint
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_outlined, size: 16),
                    label: const Text('Probar'),
                  ),
              ],
            ),
          if (probeResult != null) ...<Widget>[
            const SizedBox(height: 8),
            AdminTagChip(
              label: probeResult!.reachable
                  ? '${probeResult!.provider}: ${probeResult!.models.length} modelos (${probeResult!.latencyMs.toStringAsFixed(0)} ms)'
                  : '${probeResult!.provider}: No accesible (${probeResult!.statusCode ?? 0})',
              color: probeResult!.reachable
                  ? AdminColors.accent
                  : AdminColors.danger,
            ),
          ],
        ],
      ),
    );
  }
}

class _StaticBlockSummaryCard extends StatelessWidget {
  const _StaticBlockSummaryCard({required this.widgetSpec});

  final WidgetBlueprint widgetSpec;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.borderSubtle),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${widgetSpec.titleEs} (${widgetSpec.widgetType})',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                widgetSpec.rationale,
                style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
              ),
            ],
          ),
          const AdminTagChip(
            label: '0 Tokens · Automático',
            color: AdminColors.accent,
          ),
        ],
      ),
    );
  }
}
