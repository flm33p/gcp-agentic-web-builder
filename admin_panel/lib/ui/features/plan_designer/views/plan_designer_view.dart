import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/plan_designer_view_model.dart';

/// View 2: Interactive /plan Design Table to review & override DB collections and AI engines.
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
                        'Ningún SiteBlueprint activo en la Mesa de Diseño',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Configura un sitio y sus fuentes en el Asistente de Proyectos y pulsa "Generar /plan de Arquitectura".',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AdminColors.textMuted),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: widget.onGoToWizard,
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Ir al Asistente de Proyectos'),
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
                  _buildHeader(context, vm, bp),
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
                  _buildSectionsAndWidgetsPanel(context, vm, bp),
                  const SizedBox(height: 16),
                  _buildCollectionsAndRagPanel(context, vm, bp),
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
    PlanDesignerViewModel vm,
    SiteBlueprint bp,
  ) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Mesa de Diseño /plan · ${bp.siteTitle}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Blueprint ${bp.blueprintId} · Subdominio ${bp.subdomain}.tudominio.com · Modifica colecciones Firestore, estrategias RAG o motores System 1/2 antes de construir.',
                style: const TextStyle(color: AdminColors.textMuted),
              ),
            ],
          ),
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
                  'Publicado: ${res.siteSpec.specId} (v${res.siteSpec.version})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AdminColors.accent,
                  ),
                ),
                Text(
                  'Colecciones: ${res.collectionsProvisioned.join(", ")} · Índices RAG: ${res.ragIndexesConfigured.join(", ")}',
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
                  label: 'Coste Estimado: \$${bp.estimatedMonthlyCostUsd.toStringAsFixed(2)}/mes',
                  color: AdminColors.accent,
                  icon: Icons.savings_outlined,
                ),
                AdminTagChip(
                  label: '${bp.sections.length} Secciones',
                  color: AdminColors.primary,
                ),
                AdminTagChip(
                  label: '${bp.collections.length} Colecciones BD',
                  color: AdminColors.warning,
                ),
                AdminTagChip(
                  label: '${bp.ragIndexes.length} Índices RAG',
                  color: AdminColors.primary,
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
                final bool narrow = box.maxWidth < 700;
                final List<Widget> controls = <Widget>[
                  AdminLabeledDropdown<StyleTheme>(
                    labelText: 'Tema Visual (Styles Refero)',
                    value: bp.recommendedTheme,
                    items: <DropdownMenuItem<StyleTheme>>[
                      for (final StyleTheme t in StyleTheme.values)
                        DropdownMenuItem<StyleTheme>(value: t, child: Text(t.value)),
                    ],
                    onChanged: (StyleTheme? t) {
                      if (t != null) {
                        vm.updateTheme(t);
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
          'Secciones y Selectores Manuales de Motor IA por Widget',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        ...bp.sections.map((SectionBlueprint sec) {
          return Card(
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
                          Text(
                            '${sec.order + 1}. ${sec.titleEs} / ${sec.titleEn}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'section_id: ${sec.sectionId} · layout: ${sec.layoutVariant}',
                            style: const TextStyle(
                              color: AdminColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(
                        width: 260,
                        child: AdminLabeledDropdown<StorageStrategy>(
                          labelText: 'Estrategia de Almacenamiento',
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
                  const SizedBox(height: 8),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Permitir modo Sandbox iframe HTML aislado'),
                    value: sec.sandboxHtmlAllowed,
                    onChanged: (bool val) =>
                        vm.updateSectionSandboxHtml(sec.sectionId, val),
                  ),
                  const Divider(height: 20),
                  ...sec.widgets.map((WidgetBlueprint widgetSpec) {
                    final InferenceBinding? binding = vm.bindingForWidget(widgetSpec);
                    return _WidgetBindingEditorCard(
                      widgetSpec: widgetSpec,
                      binding: binding,
                      onEngineChanged: (InferenceEngineType eng) =>
                          vm.updateWidgetEngine(widgetSpec.widgetId, eng),
                      onProviderChanged: binding == null
                          ? null
                          : (String p) => vm.updateBindingProvider(binding, p),
                      onTierChanged: binding == null
                          ? null
                          : (ModelTier tier) => vm.updateBindingModelTier(binding, tier),
                      onEffortChanged: binding == null
                          ? null
                          : (ReasoningEffort eff) =>
                              vm.updateBindingReasoningEffort(binding, eff),
                      onVertexChanged: binding == null
                          ? null
                          : (bool v) => vm.toggleBindingVertexAi(binding, v),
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
}

class _WidgetBindingEditorCard extends StatelessWidget {
  const _WidgetBindingEditorCard({
    required this.widgetSpec,
    required this.binding,
    required this.onEngineChanged,
    required this.onProviderChanged,
    required this.onTierChanged,
    required this.onEffortChanged,
    required this.onVertexChanged,
    required this.onByokChanged,
    required this.onAddDecisionQuestion,
  });

  final WidgetBlueprint widgetSpec;
  final InferenceBinding? binding;
  final ValueChanged<InferenceEngineType> onEngineChanged;
  final ValueChanged<String>? onProviderChanged;
  final ValueChanged<ModelTier>? onTierChanged;
  final ValueChanged<ReasoningEffort>? onEffortChanged;
  final ValueChanged<bool>? onVertexChanged;
  final ValueChanged<bool>? onByokChanged;
  final void Function(String qId, DecisionQuestionType type, String instructions)?
      onAddDecisionQuestion;

  @override
  Widget build(BuildContext context) {
    final List<String> providerOptions = switch (widgetSpec.engineType) {
      InferenceEngineType.databaseOnly => <String>[PrimaryProviderConstants.firestoreNative],
      InferenceEngineType.decisionModel => PrimaryProviderConstants.decisionProviders,
      InferenceEngineType.generativeRag => PrimaryProviderConstants.generativeProviders,
      InferenceEngineType.scheduledExtractor => PrimaryProviderConstants.generativeProviders,
    };

    final InferenceBinding? activeBinding = binding;
    final String currentProvider = activeBinding != null &&
            providerOptions.contains(activeBinding.primaryProvider)
        ? activeBinding.primaryProvider
        : providerOptions.first;

    final List<ReasoningEffort> allowedEfforts = activeBinding == null
        ? allowedEffortsForModel()
        : allowedEffortsForModel(
            modelName: activeBinding.modelName,
            modelTier: activeBinding.modelTier,
          );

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
            children: <Widget>[
              SizedBox(
                width: 240,
                child: AdminLabeledDropdown<InferenceEngineType>(
                  key: Key('engine_selector_${widgetSpec.widgetId}'),
                  labelText: 'Motor de Inferencia',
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
                  width: 240,
                  child: AdminLabeledDropdown<String>(
                    key: Key('provider_selector_${widgetSpec.widgetId}'),
                    labelText: 'Proveedor Primario',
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
                  (widgetSpec.engineType == InferenceEngineType.generativeRag ||
                      widgetSpec.engineType ==
                          InferenceEngineType.scheduledExtractor)) ...<Widget>[
                SizedBox(
                  width: 170,
                  child: AdminLabeledDropdown<ModelTier>(
                    labelText: 'ModelTier',
                    value: activeBinding.modelTier,
                    items: <DropdownMenuItem<ModelTier>>[
                      for (final ModelTier t in ModelTier.values)
                        DropdownMenuItem<ModelTier>(value: t, child: Text(t.value)),
                    ],
                    onChanged: (ModelTier? t) {
                      if (t != null) {
                        onTierChanged?.call(t);
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: AdminLabeledDropdown<ReasoningEffort>(
                    labelText: 'ReasoningEffort',
                    value: allowedEfforts.contains(activeBinding.reasoningEffort)
                        ? activeBinding.reasoningEffort
                        : ReasoningEffort.high,
                    items: <DropdownMenuItem<ReasoningEffort>>[
                      for (final ReasoningEffort eff in allowedEfforts)
                        DropdownMenuItem<ReasoningEffort>(
                          value: eff,
                          child: Text(eff.value),
                        ),
                    ],
                    onChanged: (ReasoningEffort? eff) {
                      if (eff != null) {
                        onEffortChanged?.call(eff);
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
          if (activeBinding != null &&
              (widgetSpec.engineType == InferenceEngineType.generativeRag ||
                  widgetSpec.engineType ==
                      InferenceEngineType.scheduledExtractor)) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              children: <Widget>[
                FilterChip(
                  label: Text(
                    activeBinding.useVertexAi
                        ? 'Vertex AI (Créditos GCP)'
                        : 'Google AI Studio (Free Tier)',
                  ),
                  selected: activeBinding.useVertexAi,
                  onSelected: (bool v) => onVertexChanged?.call(v),
                ),
                FilterChip(
                  label: const Text('Permitir BYOK del Visitante'),
                  selected: activeBinding.allowVisitorByok,
                  onSelected: (bool v) => onByokChanged?.call(v),
                ),
              ],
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
