import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_file_picker.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../../../core/widgets/catalog_editor_panel.dart';
import '../../../core/widgets/evaluator_rubric_editor.dart';
import '../../../core/widgets/site_content_editor_dialog.dart';
import '../../../core/widgets/theme_preview_card.dart';
import '../../../core/widgets/visual_effects_selector.dart';
import '../view_models/project_wizard_view_model.dart';
import '../widgets/harness_live_console.dart';
import '../widgets/latex_template_analyzer.dart';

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
  final TextEditingController _iterationInstructionsController =
      TextEditingController();
  final TextEditingController _generalSourceController = TextEditingController();
  final Map<String, TextEditingController> _syncUrlCtrls =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _latexTemplateCtrls =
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
    if (_iterationInstructionsController.text != vm.iterationInstructions) {
      _iterationInstructionsController.text = vm.iterationInstructions;
    }
    final Set<String> activeSectionIds =
        vm.specialSections.map((SpecialSectionSpec s) => s.sectionId).toSet();
    final List<String> staleSectionIds = _syncUrlCtrls.keys
        .where((String id) => !activeSectionIds.contains(id))
        .toList();
    for (final String staleId in staleSectionIds) {
      _syncUrlCtrls.remove(staleId)?.dispose();
    }
    final List<String> staleLatexIds = _latexTemplateCtrls.keys
        .where((String id) => !activeSectionIds.contains(id))
        .toList();
    for (final String staleId in staleLatexIds) {
      _latexTemplateCtrls.remove(staleId)?.dispose();
    }
    for (final SpecialSectionSpec sec in vm.specialSections) {
      final TextEditingController? ctrl = _latexTemplateCtrls[sec.sectionId];
      final String nextTex = sec.ragConfig?.latexTemplate ?? '';
      if (ctrl != null && ctrl.text != nextTex) {
        ctrl.text = nextTex;
      }
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onVmChanged);
    _siteIdController.dispose();
    _titleController.dispose();
    _instructionsController.dispose();
    _iterationInstructionsController.dispose();
    _generalSourceController.dispose();
    for (final TextEditingController c in _syncUrlCtrls.values) {
      c.dispose();
    }
    for (final TextEditingController c in _latexTemplateCtrls.values) {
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

  Future<List<PickedLocalFile>> _pickReferenceImages() {
    final Future<List<PickedLocalFile>> Function()? ov = widget.pickFilesOverride;
    if (ov != null) {
      return ov();
    }
    return pickLocalFiles(
      accept: '.png,.jpg,.jpeg,.webp,.gif,image/*',
      multiple: true,
    );
  }

  Future<List<PickedLocalFile>> _pickLatexTemplateFile() {
    final Future<List<PickedLocalFile>> Function()? ov = widget.pickFilesOverride;
    if (ov != null) {
      return ov();
    }
    return pickLocalFiles(
      accept: '.tex,.txt,text/plain',
      multiple: false,
    );
  }

  TextEditingController _syncCtrlFor(String sectionId) {
    return _syncUrlCtrls.putIfAbsent(sectionId, TextEditingController.new);
  }

  TextEditingController _latexTemplateCtrlFor(
    String sectionId,
    String initialValue,
  ) {
    return _latexTemplateCtrls.putIfAbsent(
      sectionId,
      () => TextEditingController(text: initialValue),
    );
  }

  Future<void> _showLatexStructurePreviewDialog(String rawTex) async {
    final LatexTemplateAnalysis analysis = analyzeLatexTemplate(rawTex);
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Row(
            children: <Widget>[
              Icon(Icons.article_outlined, size: 20),
              SizedBox(width: 8),
              Text('Vista previa de estructura LaTeX'),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (analysis.isSafe
                              ? AdminColors.of(context).accent
                              : AdminColors.of(context).danger)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: analysis.isSafe
                            ? AdminColors.of(context).accent
                            : AdminColors.of(context).danger,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          analysis.isSafe
                              ? 'Validación de estructura y seguridad: OK'
                              : 'Se encontraron advertencias en la plantilla:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: analysis.isSafe
                                ? AdminColors.of(context).accent
                                : AdminColors.of(context).danger,
                          ),
                        ),
                        for (final String err in analysis.safetyErrors)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '• $err',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      Chip(
                        label: Text('Clase: ${analysis.documentClass}',
                            style: const TextStyle(fontSize: 12)),
                      ),
                      Chip(
                        label: Text('Estilo: ${analysis.style}',
                            style: const TextStyle(fontSize: 12)),
                      ),
                      Chip(
                        label: Text('Color: ${analysis.color}',
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (analysis.headerFields.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    const Text(
                      'Metadatos de cabecera detectados:',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    for (final MapEntry<String, String> entry
                        in analysis.headerFields.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '${entry.key}: ${entry.value}',
                          style: const TextStyle(
                              fontSize: 12, fontFamily: 'monospace'),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  const Text(
                    'Secciones (\\section):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  if (analysis.sections.isEmpty)
                    Text(
                      'No se detectaron bloques \\section{...}.',
                      style: TextStyle(fontSize: 12, color: AdminColors.of(context).textMuted),
                    )
                  else
                    for (int i = 0; i < analysis.sections.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '${i + 1}. ${analysis.sections[i]}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ProjectWizardViewModel vm = widget.viewModel;

    return ListenableBuilder(
      listenable: vm,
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
            _buildBlockFeedback(
              vm,
              WizardFeedbackBlock.header,
              key: const Key('wizard_feedback_header'),
            ),
            _buildBlock1IdentityAndInstructions(vm),
            _buildBlockFeedback(
              vm,
              WizardFeedbackBlock.block1Identity,
              key: const Key('wizard_feedback_block1'),
              topSpacing: 10,
            ),
            const SizedBox(height: 16),
            _buildBlock2DesignAndLocales(vm),
            _buildBlockFeedback(
              vm,
              WizardFeedbackBlock.block2Design,
              key: const Key('wizard_feedback_block2'),
              topSpacing: 10,
            ),
            const SizedBox(height: 16),
            _buildBlock3ConnectionsAndBudgets(vm),
            _buildBlockFeedback(
              vm,
              WizardFeedbackBlock.block3Connections,
              key: const Key('wizard_feedback_block3'),
              topSpacing: 10,
            ),
            const SizedBox(height: 16),
            _buildBlock4SpecialSections(vm),
            _buildBlockFeedback(
              vm,
              WizardFeedbackBlock.block4SpecialSections,
              key: const Key('wizard_feedback_block4'),
              topSpacing: 10,
            ),
            const SizedBox(height: 16),
            HarnessLiveConsole(
              events: vm.traceEvents,
              isRunning: vm.isRunningHarness,
              currentStep: vm.currentStep,
              totalSteps: vm.totalSteps,
              inputTokens: vm.inputTokens,
              outputTokens: vm.outputTokens,
              status: vm.runStatus,
              errorMessage: vm.runErrorMessage,
              resumableFromStep: vm.resumableFromStep,
              elapsedSeconds: vm.elapsedSeconds,
              liveStreamPhase: vm.liveStreamPhase,
              liveStreamWidgetId: vm.liveStreamWidgetId,
              liveStreamModel: vm.liveStreamModel,
              liveStreamOutputTokens: vm.liveStreamOutputTokens,
              liveStreamThinkingTokens: vm.liveStreamThinkingTokens,
              liveStreamTokPerSec: vm.liveStreamTokPerSec,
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
            if (vm.requiresAiRegenerationPrompt) ...<Widget>[
              const SizedBox(height: 12),
              AdminStatusBanner(
                key: const Key('wizard_requires_ai_banner'),
                icon: Icons.auto_awesome,
                message:
                    'Los cambios realizados modifican instrucciones, idiomas o secciones y requieren pulsar "Generar y Publicar con IA".',
                color: AdminColors.of(context).warning,
                onDismiss: vm.dismissRegenerationPrompt,
                trailing: TextButton(
                  onPressed: vm.isRunningHarness
                      ? null
                      : () => vm.runHarness(onSitePublished: widget.onSitePublished),
                  child: const Text('Generar con IA ahora'),
                ),
              ),
            ],
            _buildBlockFeedback(
              vm,
              WizardFeedbackBlock.actions,
              key: const Key('wizard_feedback_actions'),
              topSpacing: 12,
            ),
          ],
        ),
        );
      },
    );
  }

  Widget _buildBlockFeedback(
    ProjectWizardViewModel vm,
    WizardFeedbackBlock block, {
    required Key key,
    double topSpacing = 0,
  }) {
    final BlockFeedback? fb = vm.feedbackFor(block);
    if (fb == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: topSpacing, bottom: topSpacing == 0 ? 12 : 0),
      child: ContextualFeedbackBanner(
        key: key,
        feedback: fb,
        onDismiss: () => vm.clearBlockFeedback(block),
      ),
    );
  }

  Widget _buildTemplatesStrip(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Plantillas de Inicio Rápido',
      icon: Icons.auto_awesome_mosaic_outlined,
      iconColor: AdminColors.of(context).primarySoft,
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
      borderColor: AdminColors.of(context).warning,
      backgroundColor: AdminColors.of(context).warning.withValues(alpha: 0.10),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          Icon(Icons.warning_amber_rounded, color: AdminColors.of(context).warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Faltan credenciales en Configuración: ${vm.missingConfigPrerequisites.join(' · ')}.',
              style: TextStyle(color: AdminColors.of(context).textPrimary, fontSize: 13),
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
      title: 'Bloque 1 · Identidad, Instrucciones, Medios y Conexión de Creación',
      icon: Icons.badge_outlined,
      iconColor: AdminColors.of(context).primary,
      headerTrailing: Chip(
        avatar: Icon(
          vm.siteIdLocked ? Icons.lock : Icons.public,
          size: 14,
          color: vm.siteIdLocked ? AdminColors.of(context).warning : AdminColors.of(context).accent,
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
          if (vm.hasPublishedSite) ...<Widget>[
            const SizedBox(height: 12),
            AdminExpandableTextField(
              fieldKey: const Key('wizard_iteration_instructions'),
              controller: _iterationInstructionsController,
              labelText: 'Instrucciones de iteración / cambios sobre la web actual',
              hintText:
                  'Ej. Actualiza el hero con el nuevo enlace de mi CV PDF y haz la sección de experiencia más visual manteniendo el catálogo.',
              minLines: 3,
              maxLines: 6,
              onChanged: vm.setIterationInstructions,
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              OutlinedButton.icon(
                key: const Key('pick_reference_images_button'),
                onPressed: vm.isRunningHarness
                    ? null
                    : () async {
                        final List<PickedLocalFile> files =
                            await _pickReferenceImages();
                        vm.addEphemeralReferenceImages(files);
                      },
                icon: const Icon(Icons.style_outlined, size: 17),
                label: Text(
                  vm.ephemeralReferenceImages.isEmpty
                      ? 'Imágenes de Referencia (no se guardan)'
                      : 'Imágenes de Referencia (${vm.ephemeralReferenceImages.length})',
                ),
              ),
              FilledButton.tonalIcon(
                key: const Key('pick_files_button'),
                onPressed: vm.isUploadingMedia || vm.isRunningHarness
                    ? null
                    : () => vm.pickAndUploadGeneralFiles(_pickAnyFiles),
                icon: const Icon(Icons.upload_file_outlined, size: 17),
                label: Text(
                  vm.isUploadingMedia
                      ? 'Subiendo a GCS...'
                      : 'Medios y Documentos para la Web',
                ),
              ),
              SizedBox(
                width: 300,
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
          if (vm.ephemeralReferenceImages.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                AdminTagChip(
                  label: 'Solo inspiración visual · no se suben ni persisten',
                  color: AdminColors.of(context).warning,
                ),
                ...vm.ephemeralReferenceImages.map(
                  (MultimodalAttachment att) => InputChip(
                    avatar: const Icon(Icons.style_outlined, size: 15),
                    label: Text(att.altText.isEmpty ? att.sourceId : att.altText),
                    onDeleted: vm.isRunningHarness
                        ? null
                        : () => vm.removeEphemeralReferenceImage(att.sourceId),
                  ),
                ),
              ],
            ),
          ],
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
                        : src.sourceType == SourceType.pdfDocument
                            ? Icons.picture_as_pdf_outlined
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
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 290,
                child: DropdownButtonFormField<String?>(
                  key: const Key('wizard_creation_connection_dropdown'),
                  isExpanded: true,
                  value: vm.creationConnectionId,
                  decoration:
                      const InputDecoration(labelText: 'Conexión Creación'),
                  items: vm.creationConnections
                      .map((InferenceConnectionItem c) =>
                          DropdownMenuItem<String?>(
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
              OutlinedButton.icon(
                onPressed: vm.isProbingPlanner
                    ? null
                    : () => vm.probePlannerEndpoint(runSmokeTest: true),
                icon: const Icon(Icons.wifi_tethering, size: 16),
                label: Text(
                    vm.isProbingPlanner ? 'Probando...' : 'Probar Creación'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Presupuesto Creación (max ${vm.harnessLimits.maxTotalTokens} tok · salida ${vm.harnessLimits.maxOutputTokensPerCall?.toString() ?? 'Auto'} · ${vm.harnessLimits.maxDurationSeconds}s · tramo ${vm.harnessLimits.streamSliceMaxSeconds}s · ${vm.harnessLimits.maxRepairAttempts} rep.)',
              style:
                  TextStyle(fontSize: 12, color: AdminColors.of(context).textMuted),
            ),
            children: <Widget>[
              Builder(
                builder: (BuildContext context) {
                  final List<int> maxTokensOptions = <int>{
                    40000,
                    120000,
                    180000,
                    300000,
                    600000,
                    1000000,
                    2000000,
                    vm.harnessLimits.maxTotalTokens,
                  }.toList()
                    ..sort();
                  final List<int> nonNullOutputOptions = <int>{
                    8192,
                    16384,
                    24576,
                    32768,
                    65536,
                    if (vm.harnessLimits.maxOutputTokensPerCall != null)
                      vm.harnessLimits.maxOutputTokensPerCall!,
                  }.toList()
                    ..sort();
                  final List<int?> outputTokensOptions = <int?>[
                    null,
                    ...nonNullOutputOptions,
                  ];
                  final List<int> durationOptions = <int>{
                    300,
                    600,
                    900,
                    1200,
                    1800,
                    3600,
                    vm.harnessLimits.maxDurationSeconds,
                  }.toList()
                    ..sort();
                  final List<int> sliceOptions = <int>{
                    300,
                    480,
                    600,
                    900,
                    1200,
                    vm.harnessLimits.streamSliceMaxSeconds,
                  }.toList()
                    ..sort();
                  final List<int> repairOptions = <int>{
                    0,
                    1,
                    2,
                    3,
                    5,
                    vm.harnessLimits.maxRepairAttempts,
                  }.toList()
                    ..sort();

                  return Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: <Widget>[
                      SizedBox(
                        width: 170,
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          value: vm.harnessLimits.maxTotalTokens,
                          decoration: const InputDecoration(
                              isDense: true, labelText: 'Máx. Tokens'),
                          items: maxTokensOptions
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
                        width: 170,
                        child: DropdownButtonFormField<int?>(
                          isExpanded: true,
                          value: vm.harnessLimits.maxOutputTokensPerCall,
                          decoration: const InputDecoration(
                              isDense: true, labelText: 'Salida máx./llamada'),
                          items: outputTokensOptions
                              .map((int? v) => DropdownMenuItem<int?>(
                                    value: v,
                                    child: Text(
                                      v == null ? 'Auto (por paso)' : '$v',
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (int? v) => vm.updateHarnessLimits(
                            maxOutputTokensPerCall: v,
                            clearMaxOutputTokensPerCall: v == null,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 155,
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          value: vm.harnessLimits.maxDurationSeconds,
                          decoration: const InputDecoration(
                              isDense: true, labelText: 'Duración máx. (s)'),
                          items: durationOptions
                              .map((int v) => DropdownMenuItem<int>(
                                    value: v,
                                    child: Text(
                                      '${v}s',
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (int? v) =>
                              vm.updateHarnessLimits(maxDurationSeconds: v),
                        ),
                      ),
                      SizedBox(
                        width: 155,
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          value: vm.harnessLimits.streamSliceMaxSeconds,
                          decoration: const InputDecoration(
                              isDense: true, labelText: 'Tramo SSE (s)'),
                          items: sliceOptions
                              .map((int v) => DropdownMenuItem<int>(
                                    value: v,
                                    child: Text(
                                      '${v}s',
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ))
                              .toList(),
                          onChanged: (int? v) =>
                              vm.updateHarnessLimits(streamSliceMaxSeconds: v),
                        ),
                      ),
                      SizedBox(
                        width: 135,
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          value: vm.harnessLimits.maxRepairAttempts,
                          decoration: const InputDecoration(
                              isDense: true, labelText: 'Reparaciones'),
                          items: repairOptions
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
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSystemThemeAndLayoutPanel(ProjectWizardViewModel vm) {
    final List<CustomStyleTheme> lightStyles = vm.availableStyles
        .where((CustomStyleTheme s) => s.colorScheme == ColorSchemeMode.light)
        .toList();
    final List<CustomStyleTheme> darkStyles = vm.availableStyles
        .where((CustomStyleTheme s) => s.colorScheme == ColorSchemeMode.dark)
        .toList();
    final String? safeLightId =
        lightStyles.any((CustomStyleTheme s) => s.styleId == vm.lightStyleId)
            ? vm.lightStyleId
            : null;
    final String? safeDarkId =
        darkStyles.any((CustomStyleTheme s) => s.styleId == vm.darkStyleId)
            ? vm.darkStyleId
            : null;

    final CustomStyleTheme? activeSelectedStyle = vm.availableStyles
        .cast<CustomStyleTheme?>()
        .firstWhere(
          (CustomStyleTheme? s) => s?.styleId == vm.selectedStyleId,
          orElse: () => null,
        );
    final bool activeIsLight =
        (activeSelectedStyle?.colorScheme ?? vm.designTokens.colorScheme) ==
            ColorSchemeMode.light;
    final String themeMode = vm.autoSystemTheme
        ? 'system'
        : (activeIsLight ? 'force_light' : 'force_dark');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.brightness_auto_outlined,
                  size: 18, color: AdminColors.of(context).primarySoft),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Comportamiento del Tema por Defecto (Claro / Oscuro) y Layout',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ChoiceChip(
                key: const Key('wizard_theme_mode_system'),
                label: const Text('◐ Automático (Sistema)'),
                selected: themeMode == 'system',
                onSelected: (_) => vm.setAutoSystemTheme(true),
              ),
              ChoiceChip(
                key: const Key('wizard_theme_mode_force_light'),
                label: const Text('☀ Forzar Claro'),
                selected: themeMode == 'force_light',
                onSelected: (_) {
                  vm.setAutoSystemTheme(false);
                  if (!activeIsLight && lightStyles.isNotEmpty) {
                    final CustomStyleTheme pick = lightStyles.firstWhere(
                      (CustomStyleTheme s) => s.styleId == safeLightId,
                      orElse: () => lightStyles.first,
                    );
                    vm.selectCustomStyle(pick);
                  }
                },
              ),
              ChoiceChip(
                key: const Key('wizard_theme_mode_force_dark'),
                label: const Text('☾ Forzar Oscuro'),
                selected: themeMode == 'force_dark',
                onSelected: (_) {
                  vm.setAutoSystemTheme(false);
                  if (activeIsLight && darkStyles.isNotEmpty) {
                    final CustomStyleTheme pick = darkStyles.firstWhere(
                      (CustomStyleTheme s) => s.styleId == safeDarkId,
                      orElse: () => darkStyles.first,
                    );
                    vm.selectCustomStyle(pick);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            themeMode == 'system'
                ? 'La web detecta el modo claro/oscuro del sistema del visitante sin flash (anti-FOUC) y aplica el tema por defecto que elijas en cada grupo.'
                : themeMode == 'force_light'
                    ? 'La web se abrirá siempre con el tema claro elegido abajo, ignorando el modo oscuro del sistema.'
                    : 'La web se abrirá siempre con el tema oscuro elegido abajo, ignorando el modo claro del sistema.',
            style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (themeMode == 'system')
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: <Widget>[
                SizedBox(
                  width: 260,
                  child: DropdownButtonFormField<String?>(
                    key: const Key('wizard_light_style_dropdown'),
                    isExpanded: true,
                    value: safeLightId,
                    decoration: const InputDecoration(
                      labelText: '☀ Tema Claro por defecto',
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String?>>[
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Automático (primer claro disponible)'),
                      ),
                      for (final CustomStyleTheme st in lightStyles)
                        DropdownMenuItem<String?>(
                          value: st.styleId,
                          child: Text(st.name),
                        ),
                    ],
                    onChanged: vm.setLightStyleId,
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: DropdownButtonFormField<String?>(
                    key: const Key('wizard_dark_style_dropdown'),
                    isExpanded: true,
                    value: safeDarkId,
                    decoration: const InputDecoration(
                      labelText: '☾ Tema Oscuro por defecto',
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String?>>[
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Automático (primer oscuro disponible)'),
                      ),
                      for (final CustomStyleTheme st in darkStyles)
                        DropdownMenuItem<String?>(
                          value: st.styleId,
                          child: Text(st.name),
                        ),
                    ],
                    onChanged: vm.setDarkStyleId,
                  ),
                ),
              ],
            )
          else if (themeMode == 'force_light' && lightStyles.isNotEmpty)
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<String>(
                key: const Key('wizard_forced_light_dropdown'),
                isExpanded: true,
                value: lightStyles.any(
                        (CustomStyleTheme s) => s.styleId == vm.selectedStyleId)
                    ? vm.selectedStyleId
                    : lightStyles.first.styleId,
                decoration: const InputDecoration(
                  labelText: '☀ Tema Claro fijo por defecto',
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  for (final CustomStyleTheme st in lightStyles)
                    DropdownMenuItem<String>(
                      value: st.styleId,
                      child: Text(st.name),
                    ),
                ],
                onChanged: (String? id) {
                  if (id == null) return;
                  final CustomStyleTheme pick = lightStyles.firstWhere(
                    (CustomStyleTheme s) => s.styleId == id,
                    orElse: () => lightStyles.first,
                  );
                  vm.selectCustomStyle(pick);
                },
              ),
            )
          else if (themeMode == 'force_dark' && darkStyles.isNotEmpty)
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<String>(
                key: const Key('wizard_forced_dark_dropdown'),
                isExpanded: true,
                value: darkStyles.any(
                        (CustomStyleTheme s) => s.styleId == vm.selectedStyleId)
                    ? vm.selectedStyleId
                    : darkStyles.first.styleId,
                decoration: const InputDecoration(
                  labelText: '☾ Tema Oscuro fijo por defecto',
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  for (final CustomStyleTheme st in darkStyles)
                    DropdownMenuItem<String>(
                      value: st.styleId,
                      child: Text(st.name),
                    ),
                ],
                onChanged: (String? id) {
                  if (id == null) return;
                  final CustomStyleTheme pick = darkStyles.firstWhere(
                    (CustomStyleTheme s) => s.styleId == id,
                    orElse: () => darkStyles.first,
                  );
                  vm.selectCustomStyle(pick);
                },
              ),
            ),
          const Divider(height: 22),
          const Text(
            'Layout y Estructura en Escritorio (aplicable también sin IA):',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: <Widget>[
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<LayoutWidthMode>(
                  key: const Key('wizard_layout_width_dropdown'),
                  isExpanded: true,
                  value: vm.layoutWidth,
                  decoration: const InputDecoration(
                    labelText: 'Ancho del lienzo',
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
                    if (v != null) vm.setLayoutWidth(v);
                  },
                ),
              ),
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<LayoutDensityMode>(
                  key: const Key('wizard_layout_density_dropdown'),
                  isExpanded: true,
                  value: vm.layoutDensity,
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
                    if (v != null) vm.setLayoutDensity(v);
                  },
                ),
              ),
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<DesktopLayoutMode>(
                  key: const Key('wizard_desktop_layout_dropdown'),
                  isExpanded: true,
                  value: vm.desktopLayout,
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
                    if (v != null) vm.setDesktopLayout(v);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBlock2DesignAndLocales(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Bloque 2 · Diseño Visual, Tokens CSS e Idiomas',
      icon: Icons.brush_outlined,
      iconColor: AdminColors.of(context).accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ThemePreviewCard(
            selectedTheme: vm.preferredTheme,
            onThemeChanged: vm.setTheme,
            selectedStyleId: vm.selectedStyleId,
            availableStyles: vm.availableStyles,
            showThemeSelector: vm.showThemeSelector,
            selectableStyleIds: vm.selectableStyleIds,
            onStyleSelected: vm.selectCustomStyle,
            onShowThemeSelectorChanged: vm.setShowThemeSelector,
            onSelectableStyleIdsChanged: vm.setSelectableStyleIds,
            onCreateCustomStyle: vm.createCustomStyle,
            onGenerateCustomStyleWithAi: vm.generateCustomStyleWithAi,
            onParseDesignMd: vm.parseDesignMd,
            onDeleteCustomStyle: vm.deleteCustomStyle,
            creationConnections: vm.creationConnections,
            customTokens: vm.designTokens,
            initialDesignMd: vm.customDesignMd,
            isImporting: vm.isImportingDesignMd,
            onImportDesignMd: vm.importDesignMd,
          ),
          const SizedBox(height: 12),
          _buildSystemThemeAndLayoutPanel(vm),
          const SizedBox(height: 12),
          VisualEffectsSelector(
            catalog: vm.visualEffectsCatalog,
            mode: vm.visualEffectsMode,
            enabledEffectIds: vm.enabledVisualEffects,
            themeId: vm.preferredTheme.value,
            previewBaseUrl: vm.visualEffectsPreviewBaseUrl,
            isDemoMode: vm.isDemoMode,
            onModeChanged: vm.setVisualEffectsMode,
            onEnabledEffectsChanged: vm.setEnabledVisualEffects,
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
    final List<String?> webSlots = vm.webConnectionSlots;
    final Set<String> validWebIds = vm.webConnections
        .map((InferenceConnectionItem c) => c.connectionId)
        .toSet();
    return AdminSectionCard(
      title: 'Bloque 3 · Conexiones de la Web Pública (Visitantes)',
      icon: Icons.hub_outlined,
      iconColor: AdminColors.of(context).primarySoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (int i = 0; i < webSlots.length; i++)
                SizedBox(
                  width: i == 0 ? 280 : 316,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          key: i == 0
                              ? const Key('wizard_web_connection_dropdown')
                              : Key('wizard_web_connection_dropdown_$i'),
                          isExpanded: true,
                          value: (webSlots[i] != null &&
                                  validWebIds.contains(webSlots[i]))
                              ? webSlots[i]
                              : null,
                          decoration: InputDecoration(
                            labelText: i == 0
                                ? (webSlots.length > 1
                                    ? 'Conexión Webs / RAG #1'
                                    : 'Conexión Webs / RAG')
                                : 'Conexión Webs / RAG #${i + 1}',
                          ),
                          items: <DropdownMenuItem<String?>>[
                            if (i > 0)
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  'Sin asignar (opcional)',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            ...vm.webConnections.map(
                              (InferenceConnectionItem c) =>
                                  DropdownMenuItem<String?>(
                                value: c.connectionId,
                                child: Text(
                                  '${c.name} (${c.modelName})',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (String? v) => vm.setWebConnectionAt(i, v),
                        ),
                      ),
                      if (i > 0) ...<Widget>[
                        const SizedBox(width: 4),
                        IconButton(
                          key: Key('wizard_remove_web_connection_$i'),
                          tooltip: 'Quitar modelo Web/RAG #${i + 1}',
                          onPressed: () => vm.removeWebConnectionSlot(i),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                      ],
                    ],
                  ),
                ),
              if (vm.canAddWebConnection)
                TextButton.icon(
                  key: const Key('wizard_add_web_connection_button'),
                  onPressed: vm.addWebConnectionSlot,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Añadir modelo Web/RAG (máx. 3)'),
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
          if (webSlots.length > 1) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Pool Web/RAG activo (hasta 3 modelos): las consultas públicas reparten carga en round-robin y conmutan automáticamente si un proveedor falla.',
              style: TextStyle(fontSize: 11.5, color: AdminColors.of(context).textMuted),
            ),
          ],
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
              const SizedBox(width: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    key: const Key('wizard_probe_web_button'),
                    onPressed: vm.isProbingWeb
                        ? null
                        : () => vm.probeWebEndpoint(runSmokeTest: true),
                    icon: const Icon(Icons.wifi_tethering, size: 16),
                    label: Text(
                      vm.isProbingWeb ? 'Probando...' : 'Probar Conexión Web',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: vm.isProbingDecision
                        ? null
                        : () => vm.probeDecisionEndpoint(runSmokeTest: true),
                    icon: const Icon(Icons.radar, size: 16),
                    label: Text(
                      vm.isProbingDecision ? 'Probando...' : 'Probar Decisiones',
                    ),
                  ),
                ],
              ),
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
      iconColor: AdminColors.of(context).accent,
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
          ? Text(
              'Opcional: la IA diseñará libremente HTML/CSS desde tus Instrucciones Generales, o puedes añadir secciones especiales individuales arriba.',
              style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 13),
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
        color: AdminColors.of(context).surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.of(context).border),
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
                icon: Icon(Icons.delete_outline,
                    size: 18, color: AdminColors.of(context).danger),
              ),
            ],
          ),
          if (sec.kind != SpecialSectionKind.catalog) ...<Widget>[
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
          ],
          const SizedBox(height: 10),
          if (sec.kind == SpecialSectionKind.catalog)
            _buildCatalogConfigEditor(vm, sec),
          if (sec.kind == SpecialSectionKind.evaluator)
            _buildEvaluatorConfigEditor(vm, sec),
          if (sec.kind == SpecialSectionKind.rag)
            _buildRagConfigEditor(vm, sec),
          if (sec.kind == SpecialSectionKind.syncSources)
            _buildSyncSourcesConfigEditor(vm, sec),
          if (sec.kind != SpecialSectionKind.catalog) ...<Widget>[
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
        ],
      ),
    );
  }

  static const List<(CatalogGeneratableField, String)> _translatableCatalogOptions =
      <(CatalogGeneratableField, String)>[
    (CatalogGeneratableField.title, 'Título'),
    (CatalogGeneratableField.category, 'Categoría'),
    (CatalogGeneratableField.summary, 'Resumen'),
    (CatalogGeneratableField.description, 'Descripción'),
    (CatalogGeneratableField.tags, 'Etiquetas'),
  ];

  Widget _buildCatalogConfigEditor(
      ProjectWizardViewModel vm, SpecialSectionSpec sec) {
    final CatalogSectionConfig cfg =
        sec.catalogConfig ?? const CatalogSectionConfig(mode: CatalogMode.aiAuto);
    final String colName = cfg.collectionName.trim().isNotEmpty
        ? cfg.collectionName.trim()
        : sec.sectionId.replaceAll('-', '_');
    final List<CatalogItem> sectionItems = vm.catalogItems
        .where((CatalogItem it) => it.collectionName == colName)
        .toList();
    final CatalogEditorPanel editor = CatalogEditorPanel(
      panelKey: Key('wizard_catalog_panel_${sec.sectionId}'),
      keyPrefix: 'wizard_catalog_${sec.sectionId}_',
      title: 'Fichas de Catálogo ($colName)',
      subtitle:
          'Añade tus fichas con título, categoría y etiquetas; usa la generación IA en lote debajo para rellenar campos con vista previa.',
      collectionName: colName,
      items: sectionItems,
      availableMedia: vm.availableMediaRefs,
      isLoading: false,
      isBatchGenerating: vm.isGeneratingCatalogBatch,
      onSaveItem: vm.saveCatalogItem,
      onDeleteItem: vm.deleteCatalogItem,
      onBatchGenerate: vm.batchGenerateCatalog,
      onUploadMediaFile: vm.uploadCatalogMediaFile,
      pickFilesOverride: widget.pickFilesOverride,
    );
    const List<(String, String)> detailModeOptions = <(String, String)>[
      ('auto', 'Automático'),
      ('always', 'Siempre'),
      ('never', 'Oculto'),
    ];
    final Widget detailModeBar = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: <Widget>[
          Text(
            'Botón "Ver detalle":',
            style: TextStyle(fontSize: 12, color: AdminColors.of(context).textMuted),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: detailModeOptions.map(((String, String) opt) {
                final bool selected = cfg.detailModalMode == opt.$1;
                return ChoiceChip(
                  key: Key('catalog_detail_mode_${sec.sectionId}_${opt.$1}'),
                  label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                  selected: selected,
                  onSelected: (_) {
                    vm.updateSpecialSection(
                      sec.copyWith(
                        catalogConfig: cfg.copyWith(detailModalMode: opt.$1),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
    if (vm.supportedLocales.length <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          detailModeBar,
          editor,
        ],
      );
    }
    final Set<CatalogGeneratableField> selectedTranslate =
        cfg.translatableFields.toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        detailModeBar,
        Text(
          'Campos a traducir al generar (ES ↔ EN · por defecto se conservan Título y Etiquetas):',
          style: TextStyle(fontSize: 12, color: AdminColors.of(context).textMuted),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _translatableCatalogOptions.map(
            ((CatalogGeneratableField, String) entry) {
              final CatalogGeneratableField field = entry.$1;
              final String label = entry.$2;
              final bool isSelected = selectedTranslate.contains(field);
              return FilterChip(
                key: Key('catalog_translate_chip_${sec.sectionId}_${field.toJson()}'),
                label: Text(label, style: const TextStyle(fontSize: 12)),
                selected: isSelected,
                onSelected: (bool selected) {
                  final List<CatalogGeneratableField> nextFields =
                      _translatableCatalogOptions
                          .map((e) => e.$1)
                          .where(
                            (CatalogGeneratableField f) => f == field
                                ? selected
                                : selectedTranslate.contains(f),
                          )
                          .toList();
                  vm.updateSpecialSection(
                    sec.copyWith(
                      catalogConfig: cfg.copyWith(translatableFields: nextFields),
                    ),
                  );
                },
              );
            },
          ).toList(),
        ),
        const SizedBox(height: 10),
        editor,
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
        EvaluatorRubricEditor(
          sectionId: sec.sectionId,
          config: cfg,
          isCompiling: vm.isCompilingRubricFor(sec.sectionId),
          onConfigChanged: (EvaluatorSectionConfig nextCfg) =>
              vm.updateSpecialSection(sec.copyWith(evaluatorConfig: nextCfg)),
          onCompileRubric: () =>
              vm.compileEvaluatorRubricForSection(sec.sectionId),
        ),
        const SizedBox(height: 6),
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
        LiveWebSubmodulesExpansion(
          sectionId: sec.sectionId,
          config: cfg.webContextConfig,
          onChanged: (WebContextSubmodulesConfig nextWeb) =>
              vm.updateSpecialSection(
            sec.copyWith(
              evaluatorConfig: cfg.copyWith(webContextConfig: nextWeb),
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
                  key: Key('rag_include_sync_switch_${sec.sectionId}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cfg.includeSyncSources,
                  onChanged: (bool v) => vm.updateSpecialSection(
                    sec.copyWith(
                      ragConfig: cfg.copyWith(includeSyncSources: v),
                    ),
                  ),
                  title: const Text('Leer fuentes sincronizadas (sync_sources)',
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
        LiveWebSubmodulesExpansion(
          sectionId: sec.sectionId,
          config: cfg.webContextConfig,
          onChanged: (WebContextSubmodulesConfig nextWeb) =>
              vm.updateSpecialSection(
            sec.copyWith(
              ragConfig: cfg.copyWith(webContextConfig: nextWeb),
            ),
          ),
        ),
        if (cfg.latexPdfMode || cfg.ragMode == RagMode.latexDocument) ...<Widget>[
          const SizedBox(height: 10),
          _buildLatexTemplateEditor(vm, sec, cfg),
        ],
      ],
    );
  }

  Widget _buildLatexTemplateEditor(
    ProjectWizardViewModel vm,
    SpecialSectionSpec sec,
    RagSectionConfig cfg,
  ) {
    final TextEditingController ctrl =
        _latexTemplateCtrlFor(sec.sectionId, cfg.latexTemplate);
    return Container(
      key: Key('rag_latex_template_card_${sec.sectionId}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.description_outlined,
                  size: 16, color: AdminColors.of(context).accent),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Plantilla LaTeX base (.tex / .txt)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Pega tu plantilla o carga un archivo .tex/.txt. La IA conservará el preámbulo, clase (ej. moderncv), datos personales y comandos, modificando únicamente el contenido para adaptarlo a cada consulta.',
            style: TextStyle(fontSize: 11.5, color: AdminColors.of(context).textMuted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              OutlinedButton.icon(
                key: Key('rag_latex_upload_btn_${sec.sectionId}'),
                onPressed: () async {
                  final List<PickedLocalFile> files =
                      await _pickLatexTemplateFile();
                  if (files.isEmpty) return;
                  final String content =
                      utf8.decode(files.first.bytes, allowMalformed: true);
                  ctrl.text = content;
                  vm.updateSpecialSection(
                    sec.copyWith(
                      ragConfig: cfg.copyWith(latexTemplate: content),
                    ),
                  );
                },
                icon: const Icon(Icons.upload_file_outlined, size: 15),
                label: const Text('Cargar .tex / .txt',
                    style: TextStyle(fontSize: 11.5)),
              ),
              OutlinedButton.icon(
                key: Key('rag_latex_preview_btn_${sec.sectionId}'),
                onPressed: () => _showLatexStructurePreviewDialog(ctrl.text),
                icon: const Icon(Icons.visibility_outlined, size: 15),
                label: const Text('Vista previa de estructura',
                    style: TextStyle(fontSize: 11.5)),
              ),
              TextButton.icon(
                key: Key('rag_latex_clear_${sec.sectionId}'),
                onPressed: ctrl.text.trim().isEmpty
                    ? null
                    : () {
                        ctrl.clear();
                        vm.updateSpecialSection(
                          sec.copyWith(
                            ragConfig: cfg.copyWith(latexTemplate: ''),
                          ),
                        );
                      },
                icon: const Icon(Icons.clear, size: 15),
                label: const Text('Limpiar', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: Key('rag_latex_template_field_${sec.sectionId}'),
            controller: ctrl,
            minLines: 8,
            maxLines: 16,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            decoration: const InputDecoration(
              labelText: 'Código LaTeX de plantilla (.tex)',
              hintText:
                  r'\documentclass[11pt,a4paper,sans]{moderncv} ... \begin{document} ... \end{document}',
              alignLabelWithHint: true,
            ),
            onChanged: (String v) => vm.updateSpecialSection(
              sec.copyWith(
                ragConfig: cfg.copyWith(latexTemplate: v),
              ),
            ),
          ),
        ],
      ),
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
          vm.isBlockedByConfig ? AdminColors.of(context).border : AdminColors.of(context).primary,
      backgroundColor: AdminColors.of(context).surface,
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
          if (vm.hasPublishedSite) ...<Widget>[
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
            OutlinedButton.icon(
              key: const Key('edit_site_content_button'),
              onPressed: vm.isRunningHarness || vm.isLoadingPublishedSpec
                  ? null
                  : () async {
                      final SiteSpec? spec =
                          await vm.fetchCurrentPublishedSpec();
                      if (spec == null || !mounted) return;
                      final UpdateSiteContentResponse? saved =
                          await showSiteContentEditorDialog(
                        context,
                        spec: spec,
                        onSave: vm.updatePublishedSiteContent,
                      );
                      if (saved != null) {
                        widget.onSitePublished?.call();
                      }
                    },
              icon: vm.isLoadingPublishedSpec
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.edit_note, size: 18),
              label: const Text('Editar Contenido / Código'),
            ),
            OutlinedButton.icon(
              key: const Key('regenerate_from_scratch_button'),
              onPressed: vm.isBlockedByConfig || vm.isRunningHarness
                  ? null
                  : () async {
                      final bool? confirmed = await showDialog<bool>(
                        context: context,
                        builder: (BuildContext ctx) => AlertDialog(
                          title: const Text('Regenerar web desde cero'),
                          content: const Text(
                            'Se volverá a diseñar toda la página desde las instrucciones generales (manteniendo los ítems del catálogo e historial de versiones para rollback). ¿Continuar?',
                          ),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('Cancelar'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('Regenerar desde Cero'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await vm.runHarness(
                          iterationModeOverride: HarnessRunMode.regenerate,
                          onSitePublished: widget.onSitePublished,
                        );
                      }
                    },
              icon: const Icon(Icons.restart_alt, size: 18),
              label: const Text('Regenerar desde Cero'),
            ),
          ],
          FilledButton.icon(
            key: const Key('run_harness_button'),
            onPressed: vm.isBlockedByConfig || vm.isRunningHarness
                ? null
                : () async {
                    await vm.runHarness(onSitePublished: widget.onSitePublished);
                  },
            icon: vm.isRunningHarness
                ? SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AdminColors.of(context).onPrimary,
                    ),
                  )
                : Icon(
                    vm.hasPublishedSite
                        ? Icons.auto_fix_high
                        : Icons.rocket_launch_outlined,
                    size: 18,
                  ),
            label: Text(
              vm.isRunningHarness
                  ? 'Ejecutando Harness...'
                  : (vm.hasPublishedSite
                      ? 'Iterar sobre Web Actual'
                      : 'Generar y Publicar con IA'),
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
