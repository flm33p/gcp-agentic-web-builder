import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_file_picker.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/project_wizard_view_model.dart';

/// View 1 (`Crear Proyecto`): Project creation wizard, auto-detected context sources,
/// real browser file picker / OS dropzone for GCS Signed URLs, and bottom `/plan` trigger.
class ProjectWizardView extends StatefulWidget {
  const ProjectWizardView({
    super.key,
    required this.viewModel,
    required this.onPlanGenerated,
    this.pickFilesOverride,
  });

  final ProjectWizardViewModel viewModel;
  final ValueChanged<PlanSiteResponse> onPlanGenerated;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;

  @override
  State<ProjectWizardView> createState() => _ProjectWizardViewState();
}

class _ProjectWizardViewState extends State<ProjectWizardView> {
  final TextEditingController _siteIdController = TextEditingController();
  final TextEditingController _subdomainController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _goalController = TextEditingController();
  final TextEditingController _sourceUriController = TextEditingController();

  SourceType _detectedPreviewType = SourceType.githubRepo;
  bool _isFileHovering = false;
  VoidCallback? _disposeDropHandlers;

  @override
  void initState() {
    super.initState();
    _syncControllersFromVm();
    _sourceUriController.addListener(_onSourceInputChanged);
    _disposeDropHandlers = registerBrowserFileDropHandlers(
      onHoverChanged: (bool hovering) {
        if (mounted && _isFileHovering != hovering) {
          setState(() => _isFileHovering = hovering);
        }
      },
      onFilesDropped: (List<PickedLocalFile> files) {
        widget.viewModel.ingestLocalFiles(files);
      },
    );
  }

  Future<void> _openRealFilePicker() async {
    final Future<List<PickedLocalFile>> Function() picker =
        widget.pickFilesOverride ?? pickLocalFiles;
    final List<PickedLocalFile> files = await picker();
    if (files.isNotEmpty) {
      await widget.viewModel.ingestLocalFiles(files);
    }
  }

  void _onSourceInputChanged() {
    final String text = _sourceUriController.text.trim();
    final SourceType nextType = text.isEmpty
        ? SourceType.githubRepo
        : PlanAndBuildUseCase.autoDetectContextSourceType(text);
    if (nextType != _detectedPreviewType && mounted) {
      setState(() => _detectedPreviewType = nextType);
    }
  }

  void _syncControllersFromVm() {
    final ProjectWizardViewModel vm = widget.viewModel;
    _siteIdController.text = vm.siteId;
    _subdomainController.text = vm.subdomain;
    _titleController.text = vm.siteTitle;
    _goalController.text = vm.goalPrompt;
  }

  @override
  void dispose() {
    _disposeDropHandlers?.call();
    _sourceUriController.removeListener(_onSourceInputChanged);
    _siteIdController.dispose();
    _subdomainController.dispose();
    _titleController.dispose();
    _goalController.dispose();
    _sourceUriController.dispose();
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

  String _deploymentTargetLabel(DeploymentTarget target) {
    return switch (target) {
      DeploymentTarget.gcpPrimary => 'GCP Host Principal (Cloud Run + GCS CDN)',
      DeploymentTarget.cloudflareEdge => 'Cloudflare Edge (Pages + Workers AI)',
      DeploymentTarget.hybridLoadBalanced =>
        'Load Balancer Híbrido (GCP + Cloudflare Multi-Cloud)',
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final ProjectWizardViewModel vm = widget.viewModel;
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= 960;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildHeader(context),
                      const SizedBox(height: 16),
                      _buildTemplateBar(context, vm),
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
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              flex: 6,
                              child: _buildMetadataAndControlCard(context, vm),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 5,
                              child: _buildSourcesAndMediaColumn(context, vm),
                            ),
                          ],
                        )
                      else ...<Widget>[
                        _buildMetadataAndControlCard(context, vm),
                        const SizedBox(height: 16),
                        _buildSourcesAndMediaColumn(context, vm),
                      ],
                      const SizedBox(height: 24),
                      _buildBottomGeneratePlanBar(context, vm),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              'Crear Proyecto',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const AdminTagChip(
              label: 'Plantilla por defecto: 0. Vacío',
              color: AdminColors.primary,
              icon: Icons.note_add_outlined,
            ),
            const AdminTagChip(
              label: 'Auto-detección de Fuentes & Multimedia IA',
              color: AdminColors.accent,
              icon: Icons.auto_fix_high_outlined,
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Define la identidad del sitio, arrastra o pega tus fuentes de contexto (detección automática) y sube contenido multimedia por Signed URLs para que la IA lo integre en la web antes de generar el plan al final.',
          style: TextStyle(color: AdminColors.textMuted),
        ),
      ],
    );
  }

  Widget _buildTemplateBar(BuildContext context, ProjectWizardViewModel vm) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Plantilla inicial (0. Vacío por defecto o 4 Casos de Uso del PRD):',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PlanAndBuildUseCase.prdTemplates.map((PrdSiteTemplate tpl) {
                final bool selected = vm.selectedTemplateId == tpl.id;
                return ChoiceChip(
                  key: Key('template_${tpl.id}'),
                  label: Text(tpl.label),
                  selected: selected,
                  onSelected: (_) {
                    vm.applyTemplate(tpl);
                    _syncControllersFromVm();
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetadataAndControlCard(
    BuildContext context,
    ProjectWizardViewModel vm,
  ) {
    final List<GenerativeProvider> enabledGen = vm.availableGenerativeProviders;
    final List<DecisionProvider> enabledDec = vm.availableDecisionProviders;
    final DecisionProvider activeDec = enabledDec.contains(vm.preferredDecisionProvider)
        ? vm.preferredDecisionProvider
        : enabledDec.first;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.web_asset, color: AdminColors.primary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '1. Identidad del Proyecto y Configuración del Control',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('wizard_site_id'),
                    controller: _siteIdController,
                    decoration: const InputDecoration(
                      labelText: 'site_id',
                      hintText: 'ej. portfolio o mi-proyecto',
                    ),
                    onChanged: (String v) => vm.updateProjectMetadata(siteId: v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('wizard_subdomain'),
                    controller: _subdomainController,
                    decoration: const InputDecoration(
                      labelText: 'Subdominio (*.tudominio.com)',
                      hintText: 'ej. portfolio',
                    ),
                    onChanged: (String v) => vm.updateProjectMetadata(subdomain: v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wizard_site_title'),
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Título del Sitio',
                hintText: 'ej. Portfolio Cloud & AI Architect',
              ),
              onChanged: (String v) => vm.updateProjectMetadata(siteTitle: v),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wizard_goal_prompt'),
              controller: _goalController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Objetivo y requisitos para el Agente /plan',
                hintText: 'Describe qué quieres mostrar, evaluar o sintetizar en el sitio web...',
              ),
              onChanged: (String v) => vm.updateProjectMetadata(goalPrompt: v),
            ),
            const SizedBox(height: 16),
            const Text(
              'Estilo Visual Inicial (Styles Refero) e Idiomas:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final StyleTheme theme in StyleTheme.values)
                  ChoiceChip(
                    label: Text(theme.value),
                    selected: vm.preferredTheme == theme,
                    onSelected: (_) => vm.setTheme(theme),
                  ),
                const SizedBox(width: 8),
                for (final LocaleCode loc in LocaleCode.values)
                  FilterChip(
                    label: Text(loc.value.toUpperCase()),
                    selected: vm.supportedLocales.contains(loc),
                    onSelected: (_) => vm.toggleLocale(loc),
                  ),
              ],
            ),
            const Divider(height: 28),
            const Text(
              'Secciones de la Web (Detección IA vs Selección Manual Previa):',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('sections_mode_auto'),
                  label: const Text('Automático (IA detecta según plan y multimedia)'),
                  selected: vm.autoDetectSections,
                  onSelected: (_) => vm.setAutoDetectSections(true),
                ),
                ChoiceChip(
                  key: const Key('sections_mode_manual'),
                  label: const Text('Seleccionar secciones antes del plan'),
                  selected: !vm.autoDetectSections,
                  onSelected: (_) => vm.setAutoDetectSections(false),
                ),
              ],
            ),
            if (!vm.autoDetectSections) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: PlannedSectionType.values.map((PlannedSectionType st) {
                  final bool selected = vm.manualSections.contains(st);
                  return FilterChip(
                    key: Key('preselect_section_${st.value}'),
                    label: Text(_sectionTypeLabel(st)),
                    selected: selected,
                    onSelected: (bool val) => vm.toggleManualSection(st, val),
                  );
                }).toList(),
              ),
            ],
            const Divider(height: 28),
            const Text(
              'Configuración del Control (Opciones habilitadas en Configuración):',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Los parámetros técnicos avanzados (ModelTier, esfuerzo, URLs y API keys) están preconfigurados en la pestaña "Configuración".',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            AdminLabeledDropdown<DeploymentTarget>(
              labelText: 'Topología de Despliegue en Producción',
              value: vm.deploymentTarget,
              items: DeploymentTarget.values.map((DeploymentTarget t) {
                return DropdownMenuItem<DeploymentTarget>(
                  value: t,
                  child: Text(_deploymentTargetLabel(t)),
                );
              }).toList(),
              onChanged: (DeploymentTarget? next) {
                if (next != null) {
                  vm.setDeploymentTarget(next);
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: AdminLabeledDropdown<GenerativeProvider?>(
                    key: const Key('wizard_planner_provider_dropdown'),
                    labelText: 'Endpoint Generativo (/plan)',
                    value: vm.plannerProvider != null && enabledGen.contains(vm.plannerProvider)
                        ? vm.plannerProvider
                        : null,
                    items: <DropdownMenuItem<GenerativeProvider?>>[
                      const DropdownMenuItem<GenerativeProvider?>(
                        value: null,
                        child: Text('Automático (Preconfigurado)'),
                      ),
                      for (final GenerativeProvider p in enabledGen)
                        DropdownMenuItem<GenerativeProvider?>(
                          value: p,
                          child: Text(p.value),
                        ),
                    ],
                    onChanged: vm.setPlannerProvider,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AdminLabeledDropdown<DecisionProvider>(
                    key: const Key('wizard_decision_provider_dropdown'),
                    labelText: 'Motor System 1 (0 Output Tokens)',
                    value: activeDec,
                    items: <DropdownMenuItem<DecisionProvider>>[
                      for (final DecisionProvider dp in enabledDec)
                        DropdownMenuItem<DecisionProvider>(
                          value: dp,
                          child: Text(dp.value),
                        ),
                    ],
                    onChanged: (DecisionProvider? dp) {
                      if (dp != null) {
                        vm.setPreferredDecisionProvider(dp);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (BuildContext context) {
                final List<DiscoveredModelInfo> catalog = vm.plannerCatalog;
                final List<String> modelOptions = <String>[
                  '',
                  ...<String>{
                    if (vm.plannerModelOverride.trim().isNotEmpty)
                      vm.plannerModelOverride.trim(),
                    ...catalog.map((DiscoveredModelInfo m) => m.modelId),
                  },
                ];
                final String currentModelVal =
                    modelOptions.contains(vm.plannerModelOverride.trim())
                        ? vm.plannerModelOverride.trim()
                        : '';
                final List<ReasoningEffort> allowedEfforts = vm.allowedEfforts;
                final ReasoningEffort safeEffort =
                    allowedEfforts.contains(vm.plannerEffort)
                        ? vm.plannerEffort
                        : allowedEfforts.first;
                final EndpointProbeResponse? plannerProbe = vm.plannerProbeResult;
                final EndpointProbeResponse? decProbe = vm.decisionProbeResult;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          flex: 3,
                          child: AdminLabeledDropdown<String>(
                            key: const Key('wizard_planner_model_dropdown'),
                            labelText:
                                'Modelo de ${vm.effectivePlannerProviderId} (según endpoint)',
                            value: currentModelVal,
                            items: <DropdownMenuItem<String>>[
                              DropdownMenuItem<String>(
                                value: '',
                                child: Text(
                                  'Por defecto (${vm.plannerModelTier.value.toUpperCase()})',
                                ),
                              ),
                              for (final String id in modelOptions.where((String s) => s.isNotEmpty))
                                DropdownMenuItem<String>(
                                  value: id,
                                  child: Text(id),
                                ),
                            ],
                            onChanged: (String? next) {
                              if (next != null) {
                                vm.setPlannerModelOverride(next);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: AdminLabeledDropdown<ReasoningEffort>(
                            key: const Key('wizard_planner_effort_dropdown'),
                            labelText: 'Esfuerzo (según modelo)',
                            value: safeEffort,
                            items: <DropdownMenuItem<ReasoningEffort>>[
                              for (final ReasoningEffort eff in allowedEfforts)
                                DropdownMenuItem<ReasoningEffort>(
                                  value: eff,
                                  child: Text(eff.value.toUpperCase()),
                                ),
                            ],
                            onChanged: (ReasoningEffort? eff) {
                              if (eff != null) {
                                vm.setPlannerEffort(eff);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        OutlinedButton.icon(
                          key: const Key('wizard_probe_planner_button'),
                          onPressed: vm.isProbingPlanner
                              ? null
                              : () => vm.probePlannerEndpoint(runSmokeTest: true),
                          icon: vm.isProbingPlanner
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.radar_outlined, size: 16),
                          label: Text('Probar ${vm.effectivePlannerProviderId}'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('wizard_probe_decision_button'),
                          onPressed: vm.isProbingDecision
                              ? null
                              : () => vm.probeDecisionEndpoint(runSmokeTest: true),
                          icon: vm.isProbingDecision
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.bolt_outlined, size: 16),
                          label: Text('Probar System 1 (${activeDec.value})'),
                        ),
                        if (plannerProbe != null)
                          AdminTagChip(
                            label: plannerProbe.reachable
                                ? '${plannerProbe.provider}: ${plannerProbe.models.length} modelos (${plannerProbe.latencyMs.toStringAsFixed(0)} ms)'
                                : '${plannerProbe.provider}: Error',
                            color: plannerProbe.reachable
                                ? AdminColors.accent
                                : AdminColors.danger,
                          ),
                        if (decProbe != null)
                          AdminTagChip(
                            label: decProbe.reachable
                                ? '${decProbe.provider}: OK (${decProbe.latencyMs.toStringAsFixed(0)} ms)'
                                : '${decProbe.provider}: Error',
                            color: decProbe.reachable
                                ? AdminColors.accent
                                : AdminColors.danger,
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  IconData _sourceIcon(ContextSource src) {
    final String mime = (src.metadata['mime_type'] ?? '').toLowerCase();
    if (src.sourceType == SourceType.pdfDocument || mime == 'application/pdf') {
      return Icons.picture_as_pdf_outlined;
    }
    if (src.sourceType == SourceType.mediaAsset) {
      return mime.startsWith('video/')
          ? Icons.videocam_outlined
          : Icons.image_outlined;
    }
    if (src.sourceType == SourceType.githubRepo) {
      return Icons.code;
    }
    if (src.sourceType == SourceType.markdownUrl) {
      return Icons.link;
    }
    return Icons.description_outlined;
  }

  Widget _buildSourcesAndMediaColumn(
    BuildContext context,
    ProjectWizardViewModel vm,
  ) {
    final bool hasGalleryMedia = vm.uploadedMedia
        .any((UploadedMediaRecord rec) => rec.asset.mimeType != 'application/pdf');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.source_outlined, color: AdminColors.accent),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '2. Fuentes y Multimedia (Auto-Detección)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Sube archivos locales o pega un enlace/texto. PDFs, imágenes y vídeos suben por Signed URL V4 directo a GCS.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('context_media_drop_zone'),
                borderRadius: BorderRadius.circular(12),
                onTap: vm.isUploadingMedia ? null : _openRealFilePicker,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                  decoration: BoxDecoration(
                    color: _isFileHovering
                        ? AdminColors.primary.withValues(alpha: 0.16)
                        : AdminColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _isFileHovering ? AdminColors.primary : AdminColors.border,
                      width: _isFileHovering ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      Icon(
                        _isFileHovering
                            ? Icons.file_download_outlined
                            : Icons.upload_file_outlined,
                        color: AdminColors.accent,
                        size: 30,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isFileHovering
                            ? 'Suelta tus archivos aquí'
                            : 'Arrastra aquí tus archivos o pulsa para seleccionar',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'PDF (CV / Docs) · Vídeos (.mp4, .webm) · Imágenes (.webp, .png, .jpg) · Texto (.md, .txt)',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AdminColors.textMuted, fontSize: 11),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('pick_files_button'),
                        onPressed: vm.isUploadingMedia ? null : _openRealFilePicker,
                        icon: vm.isUploadingMedia
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.folder_open_outlined, size: 18),
                        label: Text(
                          vm.isUploadingMedia
                              ? 'Subiendo a GCS...'
                              : 'Seleccionar Archivo(s)',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('wizard_source_uri'),
                    controller: _sourceUriController,
                    onSubmitted: (String value) {
                      if (value.trim().isNotEmpty) {
                        vm.addAutoDetectedSource(value);
                        _sourceUriController.clear();
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'URL (GitHub / web) o texto breve',
                      hintText: 'https://github.com/usuario/repo o https://...',
                      suffixIcon: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            _detectedPreviewType.value,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: const Key('add_source_button'),
                  onPressed: () {
                    vm.addAutoDetectedSource(_sourceUriController.text);
                    _sourceUriController.clear();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Añadir'),
                ),
              ],
            ),
            const Divider(height: 24),
            if (hasGalleryMedia) ...<Widget>[
              const AdminTagChip(
                label: 'Se mostrará automáticamente en MediaGalleryIsland de la web',
                color: AdminColors.accent,
                icon: Icons.visibility_outlined,
              ),
              const SizedBox(height: 8),
            ],
            if (vm.sources.isEmpty)
              const Text(
                'No hay fuentes ni archivos añadidos todavía.',
                style: TextStyle(color: AdminColors.textMuted),
              )
            else
              ...vm.sources.map((ContextSource src) {
                final String? mime = src.metadata['mime_type'];
                final String subtitle = mime != null && mime.isNotEmpty
                    ? '$mime · ${src.uriOrRef}'
                    : '${src.sourceType.value} · ${src.uriOrRef}';
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_sourceIcon(src), color: AdminColors.accent, size: 20),
                  title: Text(
                    src.title ?? src.uriOrRef,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => vm.removeContextSource(src.sourceId),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomGeneratePlanBar(
    BuildContext context,
    ProjectWizardViewModel vm,
  ) {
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
                const Text(
                  '¿Listo para generar la arquitectura del sitio?',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Text(
                  'Fuentes adjuntas: ${vm.sources.length} · Multimedia CDN: ${vm.uploadedMedia.length} · Topología: ${vm.deploymentTarget.value}',
                  style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                ),
              ],
            ),
            FilledButton.icon(
              key: const Key('generate_plan_button'),
              onPressed: vm.isGeneratingPlan
                  ? null
                  : () async {
                      final PlanSiteResponse? resp = await vm.generatePlan();
                      if (resp != null && mounted) {
                        widget.onPlanGenerated(resp);
                      }
                    },
              icon: vm.isGeneratingPlan
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(
                vm.isGeneratingPlan ? 'Analizando /plan...' : 'Generar Plan de Arquitectura',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
