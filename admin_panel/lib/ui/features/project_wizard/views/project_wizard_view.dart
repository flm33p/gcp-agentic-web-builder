import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_file_picker.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../../../core/widgets/catalog_editor_panel.dart';
import '../../../core/widgets/theme_preview_card.dart';
import '../view_models/project_wizard_view_model.dart';
import '../widgets/harness_live_console.dart';

/// Unified 1-Step Studio View (`Crear Proyecto`): 4 Blocks + Repeatable Special Sections
/// + SSE Agentic Harness Console + Draft / No-AI Apply / AI Generate actions.
class ProjectWizardView extends StatefulWidget {
  const ProjectWizardView({
    super.key,
    required this.viewModel,
    required this.onNavigateToConfiguration,
    this.onSitePublished,
    this.onNavigateToPlans,
    this.pickFilesOverride,
  });

  final ProjectWizardViewModel viewModel;
  final VoidCallback onNavigateToConfiguration;
  final VoidCallback? onSitePublished;
  final VoidCallback? onNavigateToPlans;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;

  @override
  State<ProjectWizardView> createState() => _ProjectWizardViewState();
}

class _ProjectWizardViewState extends State<ProjectWizardView> {
  final TextEditingController _siteIdController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();
  final TextEditingController _generalSourceController = TextEditingController();
  final Map<String, TextEditingController> _syncUrlCtrls =
      <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _syncControllersFromVm();
    widget.viewModel.addListener(_onVmChanged);
  }

  @override
  void didUpdateWidget(covariant ProjectWizardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_onVmChanged);
      widget.viewModel.addListener(_onVmChanged);
      _syncControllersFromVm();
    }
  }

  void _onVmChanged() => _syncControllersFromVm();

  void _syncControllersFromVm() {
    final ProjectWizardViewModel vm = widget.viewModel;
    if (_siteIdController.text != vm.siteId) {
      _siteIdController.text = vm.siteId;
    }
    if (_titleController.text != vm.siteTitle) {
      _titleController.text = vm.siteTitle;
    }
    if (_instructionsController.text != vm.generalInstructions) {
      _instructionsController.text = vm.generalInstructions;
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onVmChanged);
    _siteIdController.dispose();
    _titleController.dispose();
    _instructionsController.dispose();
    _generalSourceController.dispose();
    for (final TextEditingController c in _syncUrlCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<List<PickedLocalFile>> _pickAnyFiles() {
    final Future<List<PickedLocalFile>> Function()? ov = widget.pickFilesOverride;
    if (ov != null) {
      return ov();
    }
    return pickLocalFiles(
      accept:
          '.pdf,.md,.txt,.csv,.json,.png,.jpg,.jpeg,.webp,.gif,.mp4,.webm,.mov',
      multiple: true,
    );
  }

  TextEditingController _syncCtrlFor(String sectionId) {
    return _syncUrlCtrls.putIfAbsent(sectionId, TextEditingController.new);
  }

  @override
  Widget build(BuildContext context) {
    final ProjectWizardViewModel vm = widget.viewModel;

    return AnimatedBuilder(
      animation: vm,
      builder: (BuildContext context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
            AdminPageHeader(
              title: 'Crear Proyecto · Estudio Unificado',
              subtitle:
                  'Configura tu web en un único flujo continuo: Identidad, Diseño & Idiomas, Conexiones IA y Secciones Especiales repetibles.',
              actions: <Widget>[
                OutlinedButton.icon(
                  key: const Key('wizard_new_project_button'),
                  onPressed: vm.isRunningHarness ? null : vm.resetForNewProject,
                  icon: const Icon(Icons.add_circle_outline, size: 17),
                  label: const Text('Nuevo Proyecto'),
                ),
                if (widget.onNavigateToPlans != null)
                  OutlinedButton.icon(
                    onPressed: widget.onNavigateToPlans,
                    icon: const Icon(Icons.folder_open_outlined, size: 17),
                    label: const Text('Borradores / Planes'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _buildTemplatesStrip(vm),
            const SizedBox(height: 16),
            if (vm.isBlockedByConfig) ...<Widget>[
              _buildMissingConnectionsBanner(vm),
              const SizedBox(height: 16),
            ],
            if (vm.errorMessage != null) ...<Widget>[
              AdminStatusBanner(
                icon: Icons.error_outline,
                message: vm.errorMessage!,
                color: AdminColors.danger,
              ),
              const SizedBox(height: 12),
            ],
            if (vm.requiresAiRegenerationPrompt) ...<Widget>[
              AdminStatusBanner(
                icon: Icons.auto_awesome,
                message:
                    'Los cambios realizados modifican instrucciones, idiomas o secciones y requieren pulsar "Generar y Publicar con IA".',
                color: AdminColors.warning,
                trailing: TextButton(
                  onPressed: vm.isRunningHarness
                      ? null
                      : () => vm.runHarness(onSitePublished: widget.onSitePublished),
                  child: const Text('Generar con IA ahora'),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (vm.statusMessage != null) ...<Widget>[
              AdminStatusBanner(
                icon: Icons.check_circle_outline,
                message: vm.statusMessage!,
                color: AdminColors.accent,
              ),
              const SizedBox(height: 12),
            ],
            _buildBlock1IdentityAndInstructions(vm),
            const SizedBox(height: 16),
            _buildBlock2DesignAndLocales(vm),
            const SizedBox(height: 16),
            _buildBlock3ConnectionsAndBudgets(vm),
            const SizedBox(height: 16),
            _buildBlock4SpecialSections(vm),
            const SizedBox(height: 16),
            HarnessLiveConsole(
              events: vm.traceEvents,
              isRunning: vm.isRunningHarness,
              currentStep: vm.currentStep,
              totalSteps: vm.totalSteps,
              inputTokens: vm.inputTokens,
              outputTokens: vm.outputTokens,
              status: vm.runStatus,
              errorMessage: vm.errorMessage,
              resumableFromStep: vm.resumableFromStep,
              onCancel: vm.cancelActiveRun,
              onResumeFromStep: vm.activeRunId == null
                  ? null
                  : (int step) => vm.runHarness(
                        resumeFromRunId: vm.activeRunId,
                        resumeFromStep: step,
                        onSitePublished: widget.onSitePublished,
                      ),
              onClear: vm.clearConsole,
            ),
            const SizedBox(height: 16),
            _buildActionBar(vm),
          ],
        ),
        );
      },
    );
  }

  Widget _buildTemplatesStrip(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Plantillas de Inicio Rápido',
      icon: Icons.auto_awesome_mosaic_outlined,
      iconColor: AdminColors.primarySoft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: PlanAndBuildUseCase.prdTemplates.map((PrdSiteTemplate tpl) {
          final bool selected = vm.selectedTemplateId == tpl.id;
          return ChoiceChip(
            key: Key('template_${tpl.id}'),
            selected: selected,
            label: Text(tpl.label),
            tooltip: tpl.subtitle,
            onSelected:
                vm.isRunningHarness ? null : (_) => vm.applyTemplate(tpl),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMissingConnectionsBanner(ProjectWizardViewModel vm) {
    return AdminAccentFrame(
      key: const Key('wizard_blocking_banner'),
      borderColor: AdminColors.warning,
      backgroundColor: AdminColors.warning.withValues(alpha: 0.10),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          const Icon(Icons.warning_amber_rounded, color: AdminColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Faltan credenciales en Configuración: ${vm.missingConfigPrerequisites.join(' · ')}.',
              style: const TextStyle(color: AdminColors.textPrimary, fontSize: 13),
            ),
          ),
          OutlinedButton(
            key: const Key('wizard_go_to_config_button'),
            onPressed: widget.onNavigateToConfiguration,
            child: const Text('Ir a Configuración'),
          ),
        ],
      ),
    );
  }

  Widget _buildBlock1IdentityAndInstructions(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Bloque 1 · Identidad (Subdominio), Topología e Instrucciones Generales',
      icon: Icons.badge_outlined,
      iconColor: AdminColors.primary,
      headerTrailing: Chip(
        avatar: Icon(
          vm.siteIdLocked ? Icons.lock : Icons.public,
          size: 14,
          color: vm.siteIdLocked ? AdminColors.warning : AdminColors.accent,
        ),
        label: Text(
          vm.siteIdLocked ? 'ID bloqueado (ya publicado)' : vm.previewPublicUrl,
          style: const TextStyle(fontSize: 11),
        ),
        visualDensity: VisualDensity.compact,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('wizard_site_id'),
                  controller: _siteIdController,
                  readOnly: vm.siteIdLocked || vm.isRunningHarness,
                  decoration: InputDecoration(
                    labelText: 'Sitio ID (Subdominio DNS unificado)',
                    hintText: 'ej. mi-portfolio',
                    suffixIcon: vm.siteIdLocked
                        ? const Tooltip(
                            message:
                                'El Sitio ID queda bloqueado tras la primera publicación para proteger URLs y colecciones.',
                            child: Icon(Icons.lock_outline, size: 18),
                          )
                        : null,
                  ),
                  onChanged: (String v) => vm.updateProjectMetadata(siteId: v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<DeploymentTarget>(
                  key: const Key('wizard_topology_dropdown'),
                  isExpanded: true,
                  value: vm.deploymentTarget,
                  decoration: const InputDecoration(labelText: 'Topología'),
                  items: DeploymentTarget.values.map((DeploymentTarget t) {
                    return DropdownMenuItem<DeploymentTarget>(
                      value: t,
                      child: Text(
                        _topologyLabel(t),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    );
                  }).toList(),
                  onChanged: vm.isRunningHarness
                      ? null
                      : (DeploymentTarget? t) {
                          if (t != null) vm.setDeploymentTarget(t);
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('wizard_site_title'),
            controller: _titleController,
            readOnly: vm.isRunningHarness,
            decoration: const InputDecoration(
              labelText: 'Título del Sitio',
              hintText: 'Ej. Estudio de Arquitectura Cloud & IA',
            ),
            onChanged: (String v) => vm.updateProjectMetadata(siteTitle: v),
          ),
          const SizedBox(height: 12),
          AdminExpandableTextField(
            fieldKey: const Key('wizard_general_instructions'),
            expandButtonKey: const Key('wizard_goal_expand_button'),
            controller: _instructionsController,
            labelText: 'Instrucciones Generales para el LLM',
            hintText:
                'Describe el tono, secciones libres, estructura narrativa o widgets interactivos que la IA puede crear libremente en HTML/CSS...',
            minLines: 4,
            maxLines: 8,
            onChanged: (String v) =>
                vm.updateProjectMetadata(generalInstructions: v),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.tonalIcon(
                key: const Key('pick_files_button'),
                onPressed: vm.isUploadingMedia || vm.isRunningHarness
                    ? null
                    : () => vm.pickAndUploadGeneralFiles(_pickAnyFiles),
                icon: const Icon(Icons.attach_file_outlined, size: 17),
                label: Text(
                  vm.isUploadingMedia
                      ? 'Subiendo a GCS...'
                      : 'Adjuntar Docs / Imágenes de Referencia',
                ),
              ),
              SizedBox(
                width: 320,
                child: TextField(
                  key: const Key('wizard_source_input'),
                  controller: _generalSourceController,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Pega URL, repo GitHub o nota de texto...',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.add_link),
                      onPressed: () {
                        final String txt = _generalSourceController.text.trim();
                        if (txt.isEmpty) return;
                        vm.addGeneralSource(
                          sourceType:
                              PlanAndBuildUseCase.autoDetectContextSourceType(txt),
                          uriOrRef: txt,
                        );
                        _generalSourceController.clear();
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (vm.sources.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: vm.sources.map((ContextSource src) {
                return InputChip(
                  avatar: Icon(
                    src.sourceType == SourceType.mediaAsset
                        ? Icons.image_outlined
                        : Icons.description_outlined,
                    size: 16,
                  ),
                  label: Text('${src.title ?? src.uriOrRef} (${src.sourceType.value})'),
                  onDeleted: vm.isRunningHarness
                      ? null
                      : () => vm.removeGeneralSource(src.sourceId),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBlock2DesignAndLocales(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Bloque 2 · Diseño Visual, Tokens CSS e Idiomas',
      icon: Icons.brush_outlined,
      iconColor: AdminColors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ThemePreviewCard(
            selectedTheme: vm.preferredTheme,
            onThemeChanged: vm.setTheme,
            selectedStyleId: vm.selectedStyleId,
            availableStyles: vm.availableStyles,
            showThemeSelector: vm.showThemeSelector,
            onStyleSelected: vm.selectCustomStyle,
            onShowThemeSelectorChanged: vm.setShowThemeSelector,
            onCreateCustomStyle: vm.createCustomStyle,
            onGenerateCustomStyleWithAi: vm.generateCustomStyleWithAi,
            onDeleteCustomStyle: vm.deleteCustomStyle,
            creationConnections: vm.creationConnections,
            customTokens: vm.designTokens,
            initialDesignMd: vm.customDesignMd,
            isImporting: vm.isImportingDesignMd,
            onImportDesignMd: vm.importDesignMd,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              const Text(
                'Idiomas del sitio:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              ChoiceChip(
                key: const Key('lang_mode_es'),
                label: const Text('Solo ES'),
                selected: vm.languageMode == StudioLanguageMode.spanishOnly,
                onSelected: (_) =>
                    vm.setLanguageMode(StudioLanguageMode.spanishOnly),
              ),
              ChoiceChip(
                key: const Key('lang_mode_en'),
                label: const Text('Solo EN'),
                selected: vm.languageMode == StudioLanguageMode.englishOnly,
                onSelected: (_) =>
                    vm.setLanguageMode(StudioLanguageMode.englishOnly),
              ),
              ChoiceChip(
                key: const Key('lang_mode_bi'),
                label: const Text('Bilingüe (ES + EN)'),
                selected: vm.languageMode == StudioLanguageMode.bilingual,
                onSelected: (_) =>
                    vm.setLanguageMode(StudioLanguageMode.bilingual),
              ),
              if (vm.supportedLocales.length > 1)
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<LocaleCode>(
                    isExpanded: true,
                    value: vm.defaultLocale,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Idioma por defecto',
                    ),
                    items: vm.supportedLocales.map((LocaleCode loc) {
                      return DropdownMenuItem<LocaleCode>(
                        value: loc,
                        child: Text(
                          loc == LocaleCode.es ? 'Español (ES)' : 'English (EN)',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      );
                    }).toList(),
                    onChanged: (LocaleCode? l) {
                      if (l != null) vm.setDefaultLocale(l);
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBlock3ConnectionsAndBudgets(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Bloque 3 · Conexiones IA, Rate Limit y Presupuesto Agéntico',
      icon: Icons.hub_outlined,
      iconColor: AdminColors.primarySoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              SizedBox(
                width: 280,
                child: DropdownButtonFormField<String?>(
                  key: const Key('wizard_creation_connection_dropdown'),
                  isExpanded: true,
                  value: vm.creationConnectionId,
                  decoration: const InputDecoration(labelText: 'Conexión Creación'),
                  items: vm.creationConnections
                      .map((InferenceConnectionItem c) => DropdownMenuItem<String?>(
                            value: c.connectionId,
                            child: Text(
                              '${c.name} (${c.modelName})',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ))
                      .toList(),
                  onChanged: vm.setCreationConnection,
                ),
              ),
              SizedBox(
                width: 280,
                child: DropdownButtonFormField<String?>(
                  key: const Key('wizard_web_connection_dropdown'),
                  isExpanded: true,
                  value: vm.webConnectionId,
                  decoration: const InputDecoration(labelText: 'Conexión Webs / RAG'),
                  items: vm.webConnections
                      .map((InferenceConnectionItem c) => DropdownMenuItem<String?>(
                            value: c.connectionId,
                            child: Text(
                              '${c.name} (${c.modelName})',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ))
                      .toList(),
                  onChanged: vm.setWebConnection,
                ),
              ),
              SizedBox(
                width: 280,
                child: DropdownButtonFormField<String?>(
                  key: const Key('wizard_decision_connection_dropdown'),
                  isExpanded: true,
                  value: vm.decisionConnectionId,
                  decoration: const InputDecoration(labelText: 'Conexión Decisiones (System 1)'),
                  items: vm.decisionConnections
                      .map((InferenceConnectionItem c) => DropdownMenuItem<String?>(
                            value: c.connectionId,
                            child: Text(
                              '${c.name} (${c.modelName})',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ))
                      .toList(),
                  onChanged: vm.setDecisionConnection,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Rate Limit visitantes: ${vm.visitorRateLimitPerMin} req/min (HTTP 429)',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Slider(
                      value: vm.visitorRateLimitPerMin.toDouble(),
                      min: 5,
                      max: 300,
                      divisions: 59,
                      onChanged: (double v) =>
                          vm.setVisitorRateLimitPerMin(v.round()),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: vm.isProbingPlanner
                    ? null
                    : () => vm.probePlannerEndpoint(runSmokeTest: true),
                icon: const Icon(Icons.wifi_tethering, size: 16),
                label: Text(vm.isProbingPlanner ? 'Probando...' : 'Probar Creación'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: vm.isProbingDecision
                    ? null
                    : () => vm.probeDecisionEndpoint(runSmokeTest: true),
                icon: const Icon(Icons.radar, size: 16),
                label: Text(vm.isProbingDecision ? 'Probando...' : 'Probar Decisiones'),
              ),
            ],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Presupuesto Harness (max ${vm.harnessLimits.maxSteps} pasos · ${vm.harnessLimits.maxTotalTokens} tokens · ${vm.harnessLimits.maxDurationSeconds}s · ${vm.harnessLimits.maxRepairAttempts} reparaciones)',
              style: const TextStyle(fontSize: 12, color: AdminColors.textMuted),
            ),
            children: <Widget>[
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: <Widget>[
                  SizedBox(
                    width: 150,
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      value: vm.harnessLimits.maxSteps,
                      decoration: const InputDecoration(isDense: true, labelText: 'Máx. Pasos'),
                      items: const <int>[7, 10, 12, 16, 20]
                          .map((int v) => DropdownMenuItem<int>(
                                value: v,
                                child: Text(
                                  '$v',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ))
                          .toList(),
                      onChanged: (int? v) => vm.updateHarnessLimits(maxSteps: v),
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      value: vm.harnessLimits.maxTotalTokens,
                      decoration: const InputDecoration(isDense: true, labelText: 'Máx. Tokens'),
                      items: const <int>[40000, 120000, 180000, 300000]
                          .map((int v) => DropdownMenuItem<int>(
                                value: v,
                                child: Text(
                                  '$v',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ))
                          .toList(),
                      onChanged: (int? v) =>
                          vm.updateHarnessLimits(maxTotalTokens: v),
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      value: vm.harnessLimits.maxRepairAttempts,
                      decoration: const InputDecoration(isDense: true, labelText: 'Reparaciones'),
                      items: const <int>[0, 1, 2, 3, 5]
                          .map((int v) => DropdownMenuItem<int>(
                                value: v,
                                child: Text(
                                  '$v',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ))
                          .toList(),
                      onChanged: (int? v) =>
                          vm.updateHarnessLimits(maxRepairAttempts: v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBlock4SpecialSections(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Bloque 4 · Secciones Especiales Repetibles (0..N instancias)',
      countBadge: '${vm.specialSections.length}',
      icon: Icons.view_module_outlined,
      iconColor: AdminColors.accent,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          FilledButton.tonalIcon(
            key: const Key('add_section_catalog'),
            onPressed: () => vm.addSpecialSection(SpecialSectionKind.catalog),
            icon: const Icon(Icons.grid_view_outlined, size: 16),
            label: const Text('+ Catálogo'),
          ),
          FilledButton.tonalIcon(
            key: const Key('add_section_evaluator'),
            onPressed: () => vm.addSpecialSection(SpecialSectionKind.evaluator),
            icon: const Icon(Icons.traffic_outlined, size: 16),
            label: const Text('+ Evaluador'),
          ),
          FilledButton.tonalIcon(
            key: const Key('add_section_rag'),
            onPressed: () => vm.addSpecialSection(SpecialSectionKind.rag),
            icon: const Icon(Icons.chat_bubble_outline, size: 16),
            label: const Text('+ Tipo RAG'),
          ),
          FilledButton.tonalIcon(
            key: const Key('add_section_sync_sources'),
            onPressed: () =>
                vm.addSpecialSection(SpecialSectionKind.syncSources),
            icon: const Icon(Icons.sync_outlined, size: 16),
            label: const Text('+ Fuentes Sync'),
          ),
        ],
      ),
      child: vm.specialSections.isEmpty
          ? const Text(
              'Opcional: la IA diseñará libremente HTML/CSS desde tus Instrucciones Generales, o puedes añadir secciones especiales individuales arriba.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 13),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int idx = 0; idx < vm.specialSections.length; idx++)
                  _buildSpecialSectionCard(vm, vm.specialSections[idx], idx),
              ],
            ),
    );
  }

  Widget _buildSpecialSectionCard(
    ProjectWizardViewModel vm,
    SpecialSectionSpec sec,
    int idx,
  ) {
    return Container(
      key: Key('special_section_${sec.sectionId}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Chip(
                label: Text(sec.kind.value.toUpperCase(),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  initialValue: sec.title,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Título de sección',
                  ),
                  onChanged: (String val) =>
                      vm.updateSpecialSection(sec.copyWith(title: val)),
                ),
              ),
              IconButton(
                tooltip: 'Subir',
                onPressed: idx == 0 ? null : () => vm.moveSpecialSection(idx, -1),
                icon: const Icon(Icons.arrow_upward, size: 17),
              ),
              IconButton(
                tooltip: 'Bajar',
                onPressed: idx == vm.specialSections.length - 1
                    ? null
                    : () => vm.moveSpecialSection(idx, 1),
                icon: const Icon(Icons.arrow_downward, size: 17),
              ),
              IconButton(
                key: Key('remove_section_${sec.sectionId}'),
                tooltip: 'Eliminar sección',
                onPressed: () => vm.removeSpecialSection(sec.sectionId),
                icon: const Icon(Icons.delete_outline,
                    size: 18, color: AdminColors.danger),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            initialValue: sec.instructions,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Instrucciones para el LLM sobre esta sección',
            ),
            onChanged: (String val) =>
                vm.updateSpecialSection(sec.copyWith(instructions: val)),
          ),
          const SizedBox(height: 10),
          if (sec.kind == SpecialSectionKind.catalog)
            _buildCatalogConfigEditor(vm, sec),
          if (sec.kind == SpecialSectionKind.evaluator)
            _buildEvaluatorConfigEditor(vm, sec),
          if (sec.kind == SpecialSectionKind.rag)
            _buildRagConfigEditor(vm, sec),
          if (sec.kind == SpecialSectionKind.syncSources)
            _buildSyncSourcesConfigEditor(vm, sec),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: () => vm.uploadFilesForSection(sec.sectionId, _pickAnyFiles),
                icon: const Icon(Icons.upload_file_outlined, size: 16),
                label: Text('Subir Refs/Docs (${sec.referenceSources.length})'),
              ),
              ...sec.referenceSources.map(
                (ContextSource r) => InputChip(
                  label: Text(r.title ?? r.uriOrRef),
                  onDeleted: () => vm.updateSpecialSection(
                    sec.copyWith(
                      referenceSources: sec.referenceSources
                          .where((ContextSource s) => s.sourceId != r.sourceId)
                          .toList(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogConfigEditor(
      ProjectWizardViewModel vm, SpecialSectionSpec sec) {
    final CatalogSectionConfig cfg =
        sec.catalogConfig ?? const CatalogSectionConfig(mode: CatalogMode.aiAuto);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            ChoiceChip(
              label: const Text('Modo IA Auto'),
              selected: cfg.mode == CatalogMode.aiAuto,
              onSelected: (_) => vm.updateSpecialSection(
                sec.copyWith(
                  catalogConfig: cfg.copyWith(mode: CatalogMode.aiAuto),
                ),
              ),
            ),
            ChoiceChip(
              label: const Text('Modo Manual (1 a 1 · 0 tokens)'),
              selected: cfg.mode == CatalogMode.manual,
              onSelected: (_) => vm.updateSpecialSection(
                sec.copyWith(
                  catalogConfig: cfg.copyWith(mode: CatalogMode.manual),
                ),
              ),
            ),
            if (cfg.mode == CatalogMode.aiAuto)
              OutlinedButton.icon(
                onPressed: () => vm.uploadFilesForSection(
                  sec.sectionId,
                  _pickAnyFiles,
                  asCatalogMedia: true,
                ),
                icon: const Icon(Icons.perm_media_outlined, size: 16),
                label: Text('Subir Fotos/Vídeos GCS (${cfg.mediaSources.length})'),
              ),
            if (cfg.mode == CatalogMode.manual)
              OutlinedButton.icon(
                onPressed: () => vm.updateSpecialSection(
                  sec.copyWith(
                    catalogConfig: cfg.copyWith(
                      manualItems: <CatalogManualItem>[
                        ...cfg.manualItems,
                        CatalogManualItem(
                          itemId:
                              'item-${cfg.manualItems.length + 1}-${DateTime.now().millisecondsSinceEpoch % 1000}',
                          title: 'Nuevo ítem ${cfg.manualItems.length + 1}',
                          description: 'Descripción editable sin coste de tokens',
                          tags: const <String>['destacado'],
                        ),
                      ],
                    ),
                  ),
                ),
                icon: const Icon(Icons.add_box_outlined, size: 16),
                label: const Text('+ Ítem Manual'),
              ),
          ],
        ),
        if (cfg.mode == CatalogMode.manual && cfg.manualItems.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          for (int i = 0; i < cfg.manualItems.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      initialValue: cfg.manualItems[i].title,
                      decoration: const InputDecoration(isDense: true, labelText: 'Título'),
                      onChanged: (String v) {
                        final List<CatalogManualItem> next =
                            List<CatalogManualItem>.from(cfg.manualItems);
                        next[i] = next[i].copyWith(title: v);
                        vm.updateSpecialSection(
                            sec.copyWith(catalogConfig: cfg.copyWith(manualItems: next)));
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      initialValue: cfg.manualItems[i].description,
                      decoration: const InputDecoration(isDense: true, labelText: 'Descripción'),
                      onChanged: (String v) {
                        final List<CatalogManualItem> next =
                            List<CatalogManualItem>.from(cfg.manualItems);
                        next[i] = next[i].copyWith(description: v);
                        vm.updateSpecialSection(
                            sec.copyWith(catalogConfig: cfg.copyWith(manualItems: next)));
                      },
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16, color: AdminColors.danger),
                    onPressed: () {
                      final List<CatalogManualItem> next =
                          List<CatalogManualItem>.from(cfg.manualItems)..removeAt(i);
                      vm.updateSpecialSection(
                          sec.copyWith(catalogConfig: cfg.copyWith(manualItems: next)));
                    },
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 12),
        CatalogEditorPanel(
          panelKey: Key('wizard_catalog_panel_${sec.sectionId}'),
          keyPrefix: 'wizard_catalog_${sec.sectionId}_',
          title:
              'Fichas de Catálogo (${cfg.collectionName.isEmpty ? sec.sectionId : cfg.collectionName})',
          subtitle:
              'Edita fichas 1 a 1 o genera columnas vacías con IA en lote sin perder manually_edited.',
          collectionName: cfg.collectionName.isEmpty
              ? sec.sectionId.replaceAll('-', '_')
              : cfg.collectionName,
          items: vm.catalogItems,
          availableMedia: vm.availableMediaRefs,
          isLoading: false,
          isBatchGenerating: vm.isGeneratingCatalogBatch,
          onSaveItem: vm.saveCatalogItem,
          onDeleteItem: vm.deleteCatalogItem,
          onBatchGenerate: vm.batchGenerateCatalog,
          onUploadMediaFile: vm.uploadCatalogMediaFile,
          pickFilesOverride: widget.pickFilesOverride,
        ),
      ],
    );
  }

  Widget _buildEvaluatorConfigEditor(
      ProjectWizardViewModel vm, SpecialSectionSpec sec) {
    final EvaluatorSectionConfig cfg =
        sec.evaluatorConfig ?? const EvaluatorSectionConfig();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          initialValue: cfg.decisionsPrompt,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText:
                'Decisiones a realizar (genera scores individuales + Score Global)',
          ),
          onChanged: (String v) => vm.updateSpecialSection(
            sec.copyWith(
                evaluatorConfig: cfg.copyWith(decisionsPrompt: v)),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: cfg.passImagesAtRuntime,
            onChanged: (bool v) => vm.updateSpecialSection(
              sec.copyWith(
                evaluatorConfig: cfg.copyWith(passImagesAtRuntime: v),
              ),
            ),
            title: const Text(
              'Enviar imágenes adjuntas también en tiempo de visita (multimodal)',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile.adaptive(
            key: Key('evaluator_comparison_switch_${sec.sectionId}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: cfg.supportsComparison,
            onChanged: (bool v) => vm.updateSpecialSection(
              sec.copyWith(
                evaluatorConfig: cfg.copyWith(supportsComparison: v),
              ),
            ),
            title: const Text(
              'Comparador A vs B (evaluación dual con ganador y GlobalDecisionScore)',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRagConfigEditor(
      ProjectWizardViewModel vm, SpecialSectionSpec sec) {
    final RagSectionConfig cfg = sec.ragConfig ??
        RagSectionConfig(
          ragIndexId: 'rag_${sec.sectionId}',
          taskGuardrailInstructions: sec.instructions,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          initialValue: cfg.taskGuardrailInstructions,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Guardrail de Tarea (<allowed_task>) — obligatorio',
            helperText:
                'Define exactamente qué puede responder este RAG; peticiones fuera de ámbito serán bloqueadas.',
          ),
          onChanged: (String v) => vm.updateSpecialSection(
            sec.copyWith(
                ragConfig: cfg.copyWith(taskGuardrailInstructions: v)),
          ),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 260,
              child: Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cfg.guardrailSystem1Enabled,
                  onChanged: (bool v) => vm.updateSpecialSection(
                    sec.copyWith(
                      ragConfig: cfg.copyWith(guardrailSystem1Enabled: v),
                    ),
                  ),
                  title: const Text('Guardrail System 1 activo',
                      style: TextStyle(fontSize: 12)),
                ),
              ),
            ),
            SizedBox(
              width: 280,
              child: Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  key: Key('rag_latex_mode_switch_${sec.sectionId}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cfg.latexPdfMode ||
                      cfg.ragMode == RagMode.latexDocument,
                  onChanged: (bool v) => vm.updateSpecialSection(
                    sec.copyWith(
                      ragConfig: cfg.copyWith(
                        latexPdfMode: v,
                        ragMode: v
                            ? RagMode.latexDocument
                            : RagMode.markdownAssistant,
                      ),
                    ),
                  ),
                  title: const Text('Modo Documento LaTeX / CV (WASM PDF)',
                      style: TextStyle(fontSize: 12)),
                ),
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<GuardrailFailurePolicy>(
                isExpanded: true,
                value: cfg.guardrailFailurePolicy,
                decoration: const InputDecoration(
                    isDense: true, labelText: 'Política ante fallo System 1'),
                items: const <DropdownMenuItem<GuardrailFailurePolicy>>[
                  DropdownMenuItem<GuardrailFailurePolicy>(
                    value: GuardrailFailurePolicy.failOpen,
                    child: Text(
                      'fail_open (Degradar al prompt)',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  DropdownMenuItem<GuardrailFailurePolicy>(
                    value: GuardrailFailurePolicy.failClosed,
                    child: Text(
                      'fail_closed (Bloquear petición)',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
                onChanged: (GuardrailFailurePolicy? p) {
                  if (p != null) {
                    vm.updateSpecialSection(
                      sec.copyWith(
                        ragConfig: cfg.copyWith(guardrailFailurePolicy: p),
                      ),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSyncSourcesConfigEditor(
      ProjectWizardViewModel vm, SpecialSectionSpec sec) {
    final SyncSourcesSectionConfig cfg =
        sec.syncConfig ?? const SyncSourcesSectionConfig();
    final TextEditingController ctrl = _syncCtrlFor(sec.sectionId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 300,
              child: TextField(
                controller: ctrl,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'URL markdown.new / GitHub repo',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.add_link),
                    onPressed: () {
                      vm.addSyncUrlToSection(sec.sectionId, ctrl.text);
                      ctrl.clear();
                    },
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<SyncInterval>(
                isExpanded: true,
                value: cfg.syncInterval,
                decoration: const InputDecoration(
                    isDense: true, labelText: 'Cadencia Auto'),
                items: SyncInterval.values.map((SyncInterval iv) {
                  return DropdownMenuItem<SyncInterval>(
                    value: iv,
                    child: Text(
                      iv.value,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  );
                }).toList(),
                onChanged: (SyncInterval? v) {
                  if (v != null) {
                    vm.updateSpecialSection(
                      sec.copyWith(
                          syncConfig: cfg.copyWith(syncInterval: v)),
                    );
                  }
                },
              ),
            ),
            SizedBox(
              width: 150,
              child: DropdownButtonFormField<int>(
                isExpanded: true,
                value: cfg.maxPatchesPerDay,
                decoration: const InputDecoration(
                    isDense: true, labelText: 'Máx. parches/día'),
                items: const <int>[1, 2, 3, 5, 10]
                    .map((int v) => DropdownMenuItem<int>(
                          value: v,
                          child: Text(
                            '$v / día',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ))
                    .toList(),
                onChanged: (int? v) {
                  if (v != null) {
                    vm.updateSpecialSection(
                      sec.copyWith(
                          syncConfig: cfg.copyWith(maxPatchesPerDay: v)),
                    );
                  }
                },
              ),
            ),
          ],
        ),
        if (cfg.sourceUrls.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: cfg.sourceUrls
                .map((ContextSource u) => InputChip(
                      label: Text(u.uriOrRef),
                      onDeleted: () =>
                          vm.removeSyncUrlFromSection(sec.sectionId, u.sourceId),
                    ))
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _buildActionBar(ProjectWizardViewModel vm) {
    return AdminAccentFrame(
      borderColor:
          vm.isBlockedByConfig ? AdminColors.border : AdminColors.primary,
      backgroundColor: AdminColors.surface,
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          OutlinedButton.icon(
            key: const Key('save_draft_button'),
            onPressed: vm.isRunningHarness || vm.isSavingDraft
                ? null
                : () async {
                    await vm.saveDraft();
                  },
            icon: vm.isSavingDraft
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: const Text('Guardar Borrador (0 tokens)'),
          ),
          if (vm.hasPublishedSite)
            FilledButton.tonalIcon(
              key: const Key('apply_config_no_ai_button'),
              onPressed: vm.isRunningHarness || vm.isApplyingConfigNoAi
                  ? null
                  : () async {
                      final ApplyConfigNoAiResponse? res =
                          await vm.applyConfigNoAi();
                      if (res != null) {
                        widget.onSitePublished?.call();
                      }
                    },
              icon: vm.isApplyingConfigNoAi
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.tune_outlined, size: 18),
              label: const Text('Aplicar Config sin IA (0 tokens)'),
            ),
          FilledButton.icon(
            key: const Key('run_harness_button'),
            onPressed: vm.isBlockedByConfig || vm.isRunningHarness
                ? null
                : () async {
                    await vm.runHarness(onSitePublished: widget.onSitePublished);
                  },
            icon: vm.isRunningHarness
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.rocket_launch_outlined, size: 18),
            label: Text(
              vm.isRunningHarness
                  ? 'Ejecutando Harness...'
                  : 'Generar y Publicar con IA',
            ),
          ),
        ],
      ),
    );
  }

  static String _topologyLabel(DeploymentTarget t) {
    return switch (t) {
      DeploymentTarget.gcpPrimary => 'GCP Primary (/sites/id)',
      DeploymentTarget.hybridLoadBalanced => 'Híbrida Load-Balanced',
    };
  }
}
