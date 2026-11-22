import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../../../core/widgets/theme_preview_card.dart';
import '../view_models/plan_designer_view_model.dart';

/// View 2 (`Revisar Plan`): Interactive `/plan` Review, Theme Preview, Section Manager & Bottom Build Publisher.
class PlanDesignerView extends StatefulWidget {
  const PlanDesignerView({
    super.key,
    required this.viewModel,
    required this.onGoToWizard,
    required this.onSiteBuilt,
  });

  final PlanDesignerViewModel viewModel;
  final VoidCallback onGoToWizard;
  final ValueChanged<BuildSiteResponse> onSiteBuilt;

  @override
  State<PlanDesignerView> createState() => _PlanDesignerViewState();
}

class _PlanDesignerViewState extends State<PlanDesignerView> {
  final TextEditingController _customDomainController = TextEditingController();
  final TextEditingController _newCollectionNameController = TextEditingController();
  final TextEditingController _newCollectionPurposeController = TextEditingController();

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
      PlannedSectionType.decisionEvaluator => 'Evaluador System 1 (0 Output)',
      PlannedSectionType.ragAssistant => 'Asistente RAG System 2',
      PlannedSectionType.mediaGallery => 'Galería Multimedia CDN',
      PlannedSectionType.sandboxHtml => 'Sandbox HTML Aislado',
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final PlanDesignerViewModel vm = widget.viewModel;
        final SiteBlueprint? bp = vm.blueprint;
        if (bp == null) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                margin: const EdgeInsets.all(24),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.architecture, size: 48, color: AdminColors.primary),
                      const SizedBox(height: 12),
                      const Text(
                        'Ningún SiteBlueprint activo en Revisar Plan',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Configura un sitio y sus fuentes en "Crear Proyecto" y pulsa "Generar Plan de Arquitectura".',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AdminColors.textMuted),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: widget.onGoToWizard,
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Ir a Crear Proyecto'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildHeader(context, bp),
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
                  if (vm.buildResult != null) ...<Widget>[
                    _buildResultBanner(context, vm.buildResult!),
                    const SizedBox(height: 16),
                  ],
                  _buildBlueprintSummaryCard(context, vm, bp),
                  const SizedBox(height: 16),
                  ThemePreviewCard(
                    selectedTheme: bp.recommendedTheme,
                    siteTitle: bp.siteTitle,
                    onThemeSelected: vm.updateTheme,
                  ),
                  const SizedBox(height: 16),
                  _buildSectionsAndWidgetsPanel(context, vm, bp),
                  const SizedBox(height: 16),
                  _buildCollectionsAndRagPanel(context, vm, bp),
                  const SizedBox(height: 24),
                  _buildBottomApproveBar(context, vm, bp),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    SiteBlueprint bp,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              'Revisar Plan · ${bp.siteTitle}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            AdminTagChip(
              label: 'Topología: ${bp.deploymentTarget.value}',
              color: AdminColors.primary,
              icon: Icons.cloud_done_outlined,
            ),
            AdminTagChip(
              label: 'Coste Estimado: \$${bp.estimatedMonthlyCostUsd.toStringAsFixed(2)}/mes',
              color: AdminColors.accent,
              icon: Icons.savings_outlined,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Blueprint ${bp.blueprintId} · Subdominio ${bp.subdomain}.tudominio.com · Previsualiza el tema visual, revisa las secciones recomendadas por la IA y ajusta los motores preconfigurados antes de aprobar el plan al final.',
          style: const TextStyle(color: AdminColors.textMuted),
        ),
      ],
    );
  }

  Widget _buildResultBanner(BuildContext context, BuildSiteResponse res) {
    return Card(
      color: AdminColors.accent.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                  style: const TextStyle(color: AdminColors.textMuted, fontSize: 13),
                ),
              ],
            ),
            AdminTagChip(
              label: res.telegramNotified ? 'Telegram Notificado' : 'Build Local',
              icon: Icons.send_outlined,
              color: AdminColors.accent,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBlueprintSummaryCard(
    BuildContext context,
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    final int enabledCount = bp.sections.where((SectionBlueprint s) => s.enabled).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                AdminTagChip(
                  label: '$enabledCount/${bp.sections.length} Secciones Activas',
                  color: AdminColors.primary,
                ),
                AdminTagChip(
                  label: '${bp.collections.length} Colecciones BD (0 Tokens)',
                  color: AdminColors.warning,
                ),
                AdminTagChip(
                  label: '${bp.ragIndexes.length} Índices RAG',
                  color: AdminColors.primary,
                ),
                AdminTagChip(
                  label:
                      '${bp.sources.where((ContextSource s) => s.sourceType == SourceType.mediaAsset).length} Activos Multimedia CDN',
                  color: AdminColors.accent,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Racional del Agente Planeador:',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              bp.plannerRationale,
              style: const TextStyle(color: AdminColors.textMuted),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final bool narrow = box.maxWidth < 760;
                final List<Widget> controls = <Widget>[
                  AdminLabeledDropdown<DeploymentTarget>(
                    labelText: 'Topología de Despliegue',
                    value: bp.deploymentTarget,
                    items: <DropdownMenuItem<DeploymentTarget>>[
                      for (final DeploymentTarget dt in DeploymentTarget.values)
                        DropdownMenuItem<DeploymentTarget>(value: dt, child: Text(dt.value)),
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
          ],
        ),
      ),
    );
  }

  Widget _buildSectionsAndWidgetsPanel(
    BuildContext context,
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'Secciones Recomendadas por la IA y Selectores de Motor Preconfigurados',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Activa, desactiva o añade secciones al plan. Los proveedores mostrados en cada widget corresponden a las opciones habilitadas en la pestaña "Configuración".',
          style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        Card(
          color: AdminColors.surfaceElevated,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Mapa Rápido de Secciones Disponibles (clic para añadir o activar/desactivar):',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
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
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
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
                    Wrap(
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
                                      : 'Añadido Manualmente',
                                  color: sec.recommendedByAi
                                      ? AdminColors.accent
                                      : AdminColors.primary,
                                  icon: sec.recommendedByAi
                                      ? Icons.auto_awesome
                                      : Icons.touch_app_outlined,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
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
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Switch(
                                  key: Key('toggle_section_${sec.sectionId}'),
                                  value: sec.enabled,
                                  onChanged: (bool val) =>
                                      vm.toggleSectionEnabled(sec.sectionId, val),
                                ),
                                Text(sec.enabled ? 'Activa' : 'Omitida'),
                              ],
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 220,
                              child: AdminLabeledDropdown<StorageStrategy>(
                                labelText: 'Almacenamiento',
                                value: sec.storageStrategy,
                                items: <DropdownMenuItem<StorageStrategy>>[
                                  for (final StorageStrategy st in StorageStrategy.values)
                                    DropdownMenuItem<StorageStrategy>(
                                      value: st,
                                      child: Text(st.value),
                                    ),
                                ],
                                onChanged: (StorageStrategy? st) {
                                  if (st != null) {
                                    vm.updateSectionStorageStrategy(sec.sectionId, st);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Permitir modo Sandbox iframe HTML aislado'),
                      value: sec.sandboxHtmlAllowed,
                      onChanged: (bool val) =>
                          vm.updateSectionSandboxHtml(sec.sectionId, val),
                    ),
                    const Divider(height: 18),
                    ...sec.widgets.map((WidgetBlueprint widgetSpec) {
                      final InferenceBinding? binding = vm.bindingForWidget(widgetSpec);
                      return _WidgetBindingEditorCard(
                        widgetSpec: widgetSpec,
                        binding: binding,
                        enabledGenerativeProviders: vm.enabledGenerativeProviderIds,
                        enabledDecisionProviders: vm.enabledDecisionProviderIds,
                        modelCatalog: binding == null
                            ? const <DiscoveredModelInfo>[]
                            : vm.catalogForProvider(binding.primaryProvider),
                        allowedEfforts: binding == null
                            ? const <ReasoningEffort>[ReasoningEffort.medium]
                            : vm.allowedEffortsForBinding(binding),
                        isProbingEndpoint: binding != null &&
                            vm.isProbingProvider(binding.primaryProvider),
                        probeResult: binding == null
                            ? null
                            : vm.probeResultFor(binding.primaryProvider),
                        onEngineChanged: (InferenceEngineType eng) =>
                            vm.updateWidgetEngine(widgetSpec.widgetId, eng),
                        onProviderChanged: binding == null
                            ? null
                            : (String p) => vm.updateBindingProvider(binding, p),
                        onModelChanged: binding == null
                            ? null
                            : (String m) => vm.updateBindingModel(binding, m),
                        onEffortChanged: binding == null
                            ? null
                            : (ReasoningEffort eff) =>
                                vm.updateBindingReasoningEffort(binding, eff),
                        onProbeEndpoint: binding == null
                            ? null
                            : () => vm.probeBindingEndpoint(
                                  binding.primaryProvider,
                                  modelName: binding.modelName,
                                ),
                        onByokChanged: binding == null
                            ? null
                            : (bool v) => vm.toggleBindingVisitorByok(binding, v),
                        onAddDecisionQuestion: binding == null
                            ? null
                            : (String qId, DecisionQuestionType type, String instr) =>
                                vm.addDecisionQuestion(
                                  binding: binding,
                                  questionId: qId,
                                  type: type,
                                  instructions: instr,
                                ),
                      );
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
    BuildContext context,
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final bool wide = box.maxWidth >= 900;
        final Widget collectionsCard = Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Colecciones Dinámicas en Firestore (0 Tokens)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                ...bp.collections.map((FirestoreCollectionSchema col) {
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.table_chart_outlined, color: AdminColors.accent),
                    title: Text('${col.collectionName} (${col.fields.length} campos)'),
                    subtitle: Text(
                      '${col.firestorePathTemplate} · ${col.purpose}',
                      style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => vm.removeCollection(col.collectionName),
                    ),
                  );
                }),
                const Divider(height: 20),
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
          ),
        );

        final Widget ragCard = Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Índices Vectoriales (Firestore Vector Search RAG)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                if (bp.ragIndexes.isEmpty)
                  const Text(
                    'Sin índices RAG configurados.',
                    style: TextStyle(color: AdminColors.textMuted),
                  )
                else
                  ...bp.ragIndexes.map((RagIndexConfig idx) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.hub_outlined, color: AdminColors.primary),
                      title: Text('${idx.indexId} · ${idx.embeddingModel}'),
                      subtitle: Text(
                        '${idx.dimensions} dims · ${idx.distanceMeasure.value} · top_k=${idx.topKDefault} · fuentes=${idx.sourceIds.length}',
                        style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                      ),
                    );
                  }),
              ],
            ),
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
    BuildContext context,
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    final int enabledCount = bp.sections.where((SectionBlueprint s) => s.enabled).length;
    return Card(
      color: AdminColors.surfaceElevated,
      child: Padding(
        padding: const EdgeInsets.all(18),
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
                  '¿Aprobar Plan "${bp.siteTitle}" y publicar SiteSpec?',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Text(
                  'Tema: ${bp.recommendedTheme.value} · Secciones activas: $enabledCount · Despliegue: ${bp.deploymentTarget.value}',
                  style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                ),
              ],
            ),
            FilledButton.icon(
              key: const Key('approve_and_build_button'),
              onPressed: vm.isBuilding
                  ? null
                  : () async {
                      final BuildSiteResponse? resp = await vm.approveAndBuild();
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
                vm.isBuilding ? 'Publicando SiteSpec...' : 'Aprobar Plan y Publicar Web',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WidgetBindingEditorCard extends StatelessWidget {
  const _WidgetBindingEditorCard({
    required this.widgetSpec,
    required this.binding,
    required this.enabledGenerativeProviders,
    required this.enabledDecisionProviders,
    required this.modelCatalog,
    required this.allowedEfforts,
    required this.isProbingEndpoint,
    required this.probeResult,
    required this.onEngineChanged,
    required this.onProviderChanged,
    required this.onModelChanged,
    required this.onEffortChanged,
    required this.onProbeEndpoint,
    required this.onByokChanged,
    required this.onAddDecisionQuestion,
  });

  final WidgetBlueprint widgetSpec;
  final InferenceBinding? binding;
  final List<String> enabledGenerativeProviders;
  final List<String> enabledDecisionProviders;
  final List<DiscoveredModelInfo> modelCatalog;
  final List<ReasoningEffort> allowedEfforts;
  final bool isProbingEndpoint;
  final EndpointProbeResponse? probeResult;
  final ValueChanged<InferenceEngineType> onEngineChanged;
  final ValueChanged<String>? onProviderChanged;
  final ValueChanged<String>? onModelChanged;
  final ValueChanged<ReasoningEffort>? onEffortChanged;
  final VoidCallback? onProbeEndpoint;
  final ValueChanged<bool>? onByokChanged;
  final void Function(String qId, DecisionQuestionType type, String instructions)?
      onAddDecisionQuestion;

  @override
  Widget build(BuildContext context) {
    final List<String> genOptions = enabledGenerativeProviders.isNotEmpty
        ? enabledGenerativeProviders
        : PrimaryProviderConstants.generativeProviders;
    final List<String> decOptions = enabledDecisionProviders.isNotEmpty
        ? enabledDecisionProviders
        : PrimaryProviderConstants.decisionProviders;

    final List<String> providerOptions = switch (widgetSpec.engineType) {
      InferenceEngineType.databaseOnly => <String>[PrimaryProviderConstants.firestoreNative],
      InferenceEngineType.decisionModel => decOptions,
      InferenceEngineType.generativeRag => genOptions,
      InferenceEngineType.scheduledExtractor => genOptions,
    };

    final InferenceBinding? activeBinding = binding;
    final String currentProvider = activeBinding != null &&
            providerOptions.contains(activeBinding.primaryProvider)
        ? activeBinding.primaryProvider
        : providerOptions.first;

    final List<String> modelOptions = <String>{
      if (activeBinding != null && activeBinding.modelName.trim().isNotEmpty)
        activeBinding.modelName.trim(),
      ...modelCatalog.map((DiscoveredModelInfo m) => m.modelId),
    }.toList();
    final String? currentModel = modelOptions.isEmpty
        ? null
        : (activeBinding != null && modelOptions.contains(activeBinding.modelName.trim())
            ? activeBinding.modelName.trim()
            : modelOptions.first);

    final List<ReasoningEffort> effortOptions = allowedEfforts.isNotEmpty
        ? allowedEfforts
        : const <ReasoningEffort>[ReasoningEffort.medium];
    final ReasoningEffort currentEffort = activeBinding != null &&
            effortOptions.contains(activeBinding.reasoningEffort)
        ? activeBinding.reasoningEffort
        : effortOptions.first;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                '${widgetSpec.titleEs} (${widgetSpec.widgetType})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              AdminTagChip(
                label: 'widget: ${widgetSpec.widgetId}',
                color: AdminColors.primary,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            widgetSpec.rationale,
            style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 240,
                child: AdminLabeledDropdown<InferenceEngineType>(
                  key: Key('engine_selector_${widgetSpec.widgetId}'),
                  labelText: 'Categoría de Motor',
                  value: widgetSpec.engineType,
                  items: <DropdownMenuItem<InferenceEngineType>>[
                    for (final InferenceEngineType eng in InferenceEngineType.values)
                      DropdownMenuItem<InferenceEngineType>(
                        value: eng,
                        child: Text(eng.value),
                      ),
                  ],
                  onChanged: (InferenceEngineType? eng) {
                    if (eng != null) {
                      onEngineChanged(eng);
                    }
                  },
                ),
              ),
              if (activeBinding != null)
                SizedBox(
                  width: 250,
                  child: AdminLabeledDropdown<String>(
                    key: Key('provider_selector_${widgetSpec.widgetId}'),
                    labelText: 'Endpoint / Proveedor',
                    value: currentProvider,
                    items: <DropdownMenuItem<String>>[
                      for (final String p in providerOptions)
                        DropdownMenuItem<String>(value: p, child: Text(p)),
                    ],
                    onChanged: (String? p) {
                      if (p != null) {
                        onProviderChanged?.call(p);
                      }
                    },
                  ),
                ),
              if (activeBinding != null &&
                  widgetSpec.engineType != InferenceEngineType.databaseOnly &&
                  currentModel != null)
                SizedBox(
                  width: 240,
                  child: AdminLabeledDropdown<String>(
                    key: Key('model_selector_${widgetSpec.widgetId}'),
                    labelText: 'Modelo (según Endpoint)',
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
              if (activeBinding != null &&
                  widgetSpec.engineType != InferenceEngineType.databaseOnly)
                SizedBox(
                  width: 185,
                  child: AdminLabeledDropdown<ReasoningEffort>(
                    key: Key('effort_selector_${widgetSpec.widgetId}'),
                    labelText: 'Esfuerzo (según Modelo)',
                    value: currentEffort,
                    items: <DropdownMenuItem<ReasoningEffort>>[
                      for (final ReasoningEffort e in effortOptions)
                        DropdownMenuItem<ReasoningEffort>(
                          value: e,
                          child: Text(e.value.toUpperCase()),
                        ),
                    ],
                    onChanged: (ReasoningEffort? eff) {
                      if (eff != null) {
                        onEffortChanged?.call(eff);
                      }
                    },
                  ),
                ),
              if (activeBinding != null &&
                  widgetSpec.engineType != InferenceEngineType.databaseOnly &&
                  onProbeEndpoint != null)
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
                  label: const Text('Probar / Modelos'),
                ),
              if (activeBinding != null &&
                  (widgetSpec.engineType == InferenceEngineType.generativeRag ||
                      widgetSpec.engineType == InferenceEngineType.scheduledExtractor))
                FilterChip(
                  label: const Text('Permitir BYOK del Visitante'),
                  selected: activeBinding.allowVisitorByok,
                  onSelected: (bool v) => onByokChanged?.call(v),
                ),
            ],
          ),
          if (probeResult != null &&
              widgetSpec.engineType != InferenceEngineType.databaseOnly) ...<Widget>[
            const SizedBox(height: 8),
            AdminTagChip(
              label: probeResult!.reachable
                  ? '${probeResult!.provider}: ${probeResult!.models.length} modelos (${probeResult!.latencyMs.toStringAsFixed(0)} ms)'
                  : '${probeResult!.provider}: No accesible (${probeResult!.statusCode ?? 0})',
              color: probeResult!.reachable ? AdminColors.accent : AdminColors.danger,
            ),
          ],
          if (activeBinding != null &&
              widgetSpec.engineType == InferenceEngineType.decisionModel) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  'Preguntas System 1 (${activeBinding.decisionQuestions.length}):',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                for (final DecisionQuestionSpec q in activeBinding.decisionQuestions)
                  AdminTagChip(
                    label: '${q.questionId} (${q.type.value})',
                    color: AdminColors.accent,
                  ),
                if (onAddDecisionQuestion case final addQuestion?)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: const Text('Añadir Rúbrica'),
                    onPressed: () {
                      final int nextIdx = activeBinding.decisionQuestions.length + 1;
                      addQuestion(
                        'rubric_q$nextIdx',
                        DecisionQuestionType.score,
                        'Evaluate criterion #$nextIdx from 0 (weak) to 2 (strong).',
                      );
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
