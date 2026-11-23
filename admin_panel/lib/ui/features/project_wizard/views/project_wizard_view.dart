import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/picked_local_file.dart';
import '../../../core/utils/web_file_picker.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/project_wizard_view_model.dart';

/// View 1 (`Crear Proyecto`): Smart capability blocking, conditional subdomain,
/// 3 separated engines (Creation, RAG, Decision), and GCS Signed URL uploads.
class ProjectWizardView extends StatefulWidget {
  const ProjectWizardView({
    super.key,
    required this.viewModel,
    required this.onPlanGenerated,
    required this.onGoToConfig,
    this.pickFilesOverride,
  });

  final ProjectWizardViewModel viewModel;
  final ValueChanged<PlanSiteResponse> onPlanGenerated;
  final VoidCallback onGoToConfig;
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
  final TextEditingController _rateLimitController = TextEditingController();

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.viewModel.refreshReadiness();
    });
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
    _rateLimitController.text = vm.visitorRateLimitPerMin.toString();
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
    _rateLimitController.dispose();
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

  String _deploymentTargetLabel(DeploymentTarget target) {
    return switch (target) {
      DeploymentTarget.gcpPrimary => 'GCP Primary (Cloud Run /sites/<id>)',
      DeploymentTarget.cloudflareEdge => 'Cloudflare Edge (Workers Wildcard)',
      DeploymentTarget.hybridLoadBalanced =>
        'Load Balancer Híbrido (GCP + Cloudflare)',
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
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const AdminPageHeader(
                        title: 'Crear Proyecto',
                        subtitle:
                            'Define el proyecto, adjunta fuentes y multimedia (Signed URLs V4) y genera un SiteBlueprint real con Inferencia para Creación.',
                        badges: <Widget>[
                          AdminTagChip(
                            label: 'Plantilla por defecto: 0. Vacío',
                            color: AdminColors.primarySoft,
                            icon: Icons.note_add_outlined,
                          ),
                          AdminTagChip(
                            label: 'Auto-detección de Fuentes & Multimedia',
                            color: AdminColors.accent,
                            icon: Icons.auto_fix_high_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (vm.isBlockedByConfig) ...<Widget>[
                        _buildBlockingBanner(vm),
                        const SizedBox(height: 16),
                      ],
                      _buildTemplateBar(vm),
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
                              child: _buildMetadataAndControlCard(vm),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 5,
                              child: _buildSourcesAndMediaColumn(vm),
                            ),
                          ],
                        )
                      else ...<Widget>[
                        _buildMetadataAndControlCard(vm),
                        const SizedBox(height: 16),
                        _buildSourcesAndMediaColumn(vm),
                      ],
                      const SizedBox(height: 20),
                      _buildBottomGeneratePlanBar(vm),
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

  Widget _buildBlockingBanner(ProjectWizardViewModel vm) {
    return AdminAccentFrame(
      key: const Key('wizard_blocking_banner'),
      borderColor: AdminColors.warning,
      backgroundColor: AdminColors.warning.withValues(alpha: 0.10),
      child: Wrap(
        spacing: 14,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.lock_outline,
                    color: AdminColors.warning,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Faltan prerequisitos en Configuración para generar este proyecto',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AdminColors.warning,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        vm.missingConfigPrerequisites.join(' · '),
                        style: const TextStyle(
                          color: AdminColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            key: const Key('wizard_go_to_config_button'),
            onPressed: widget.onGoToConfig,
            icon: const Icon(Icons.tune_outlined, size: 16),
            label: const Text('Ir a Configuración'),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateBar(ProjectWizardViewModel vm) {
    return AdminSectionCard(
      title: 'Plantilla Inicial',
      subtitle:
          'Parte de 0. Vacío o pre-carga uno de los 4 casos de uso de referencia.',
      icon: Icons.layers_outlined,
      padding: const EdgeInsets.all(16),
      child: Wrap(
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
    );
  }

  Widget _buildMetadataAndControlCard(ProjectWizardViewModel vm) {
    final List<InferenceConnectionItem> creationConns = vm.creationConnections;
    final List<InferenceConnectionItem> webConns = vm.webConnections;
    final List<InferenceConnectionItem> decConns = vm.decisionConnections;
    final InferenceConnectionItem? selCreation = vm.selectedCreationConnection;
    final InferenceConnectionItem? selWeb = vm.selectedWebConnection;
    final InferenceConnectionItem? selDecision = vm.selectedDecisionConnection;

    return AdminSectionCard(
      title: '1. Identidad, Topología y Conexiones de IA',
      icon: Icons.web_asset,
      iconColor: AdminColors.primarySoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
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
                child: AdminLabeledDropdown<DeploymentTarget>(
                  key: const Key('wizard_deployment_target_dropdown'),
                  labelText: 'Topología de Despliegue',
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
                      _subdomainController.text = vm.subdomain;
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (vm.requiresSubdomain) ...<Widget>[
            TextField(
              key: const Key('wizard_subdomain'),
              controller: _subdomainController,
              decoration: InputDecoration(
                labelText: 'Subdominio obligatorio (*.${vm.publicBaseDomain})',
                hintText: 'ej. portfolio',
                suffixText: '.${vm.publicBaseDomain}',
                errorText: vm.isMissingRequiredSubdomain
                    ? 'Obligatorio para ${vm.deploymentTarget.value}'
                    : null,
              ),
              onChanged: (String v) => vm.updateProjectMetadata(subdomain: v),
            ),
            const SizedBox(height: 12),
          ] else ...<Widget>[
            AdminTagChip(
              key: const Key('wizard_gcp_path_info'),
              label:
                  'URL en Cloud Run: /sites/${vm.siteId.isEmpty ? '<site_id>' : vm.siteId} (sin subdominio requerido)',
              color: AdminColors.accent,
              icon: Icons.route_outlined,
            ),
            const SizedBox(height: 12),
          ],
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
              labelText: 'Objetivo y requisitos para /plan',
              hintText:
                  'Describe qué quieres mostrar, evaluar o sintetizar en la web...',
            ),
            onChanged: (String v) => vm.updateProjectMetadata(goalPrompt: v),
          ),
          const SizedBox(height: 16),
          const Text(
            'Estilo Visual Inicial (Styles Refero) e Idiomas:',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(),
          ),
          const Text(
            'Secciones de la Web:',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 8),
          AdminSegmentedBar<bool>(
            selected: vm.autoDetectSections,
            onChanged: vm.setAutoDetectSections,
            options: const <({bool value, String label, Key? key})>[
              (
                value: true,
                label: 'Automático (IA)',
                key: Key('sections_mode_auto'),
              ),
              (
                value: false,
                label: 'Selección Manual',
                key: Key('sections_mode_manual'),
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
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(),
          ),
          const Text(
            'Conexiones del Proyecto (por nombre único de Configuración):',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (creationConns.isEmpty)
            const AdminStatusBanner(
              message:
                  'Sin conexiones en "1. Inferencia para Creación". Añade una en Configuración antes de generar un plan.',
              color: AdminColors.warning,
              icon: Icons.warning_amber_rounded,
            )
          else
            AdminLabeledDropdown<String>(
              key: const Key('wizard_creation_connection_dropdown'),
              labelText: 'Conexión de Creación (/plan y /build)',
              value: selCreation?.connectionId ?? creationConns.first.connectionId,
              items: creationConns.map((InferenceConnectionItem c) {
                return DropdownMenuItem<String>(
                  value: c.connectionId,
                  child: Text(
                    '${c.name} · ${AdminRepository.providerDisplayName(c.provider)} · ${c.modelName}',
                  ),
                );
              }).toList(),
              onChanged: vm.setCreationConnection,
            ),
          if (vm.allowedEfforts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            AdminLabeledDropdown<ReasoningEffort?>(
              key: const Key('wizard_planner_effort_dropdown'),
              labelText: 'Esfuerzo Creación (soportado por este endpoint)',
              value: vm.allowedEfforts.contains(vm.plannerEffort)
                  ? vm.plannerEffort
                  : null,
              items: <DropdownMenuItem<ReasoningEffort?>>[
                const DropdownMenuItem<ReasoningEffort?>(
                  value: null,
                  child: Text('Sin ajuste explícito'),
                ),
                for (final ReasoningEffort eff in vm.allowedEfforts)
                  DropdownMenuItem<ReasoningEffort?>(
                    value: eff,
                    child: Text(eff.value.toUpperCase()),
                  ),
              ],
              onChanged: vm.setPlannerEffort,
            ),
          ],
          const SizedBox(height: 12),
          if (webConns.isNotEmpty) ...<Widget>[
            AdminLabeledDropdown<String>(
              key: const Key('wizard_web_connection_dropdown'),
              labelText: 'Conexión para Webs (RAG & síntesis pública)',
              value: selWeb?.connectionId ?? webConns.first.connectionId,
              items: webConns.map((InferenceConnectionItem c) {
                return DropdownMenuItem<String>(
                  value: c.connectionId,
                  child: Text(
                    '${c.name} · ${AdminRepository.providerDisplayName(c.provider)} · ${c.modelName}',
                  ),
                );
              }).toList(),
              onChanged: vm.setWebConnection,
            ),
            if (vm.allowedRagEfforts.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              AdminLabeledDropdown<ReasoningEffort?>(
                key: const Key('wizard_rag_effort_dropdown'),
                labelText: 'Esfuerzo Web / RAG',
                value: vm.allowedRagEfforts.contains(vm.ragEffort)
                    ? vm.ragEffort
                    : null,
                items: <DropdownMenuItem<ReasoningEffort?>>[
                  const DropdownMenuItem<ReasoningEffort?>(
                    value: null,
                    child: Text('Sin ajuste explícito'),
                  ),
                  for (final ReasoningEffort eff in vm.allowedRagEfforts)
                    DropdownMenuItem<ReasoningEffort?>(
                      value: eff,
                      child: Text(eff.value.toUpperCase()),
                    ),
                ],
                onChanged: vm.setRagEffort,
              ),
            ],
            const SizedBox(height: 12),
          ],
          if (decConns.isNotEmpty) ...<Widget>[
            AdminLabeledDropdown<String>(
              key: const Key('wizard_decision_connection_dropdown'),
              labelText: 'Conexión de Decisiones (System 1 · 0 Output)',
              value: selDecision?.connectionId ?? decConns.first.connectionId,
              items: decConns.map((InferenceConnectionItem c) {
                return DropdownMenuItem<String>(
                  value: c.connectionId,
                  child: Text(
                    '${c.name} · ${AdminRepository.providerDisplayName(c.provider)} · ${c.modelName}',
                  ),
                );
              }).toList(),
              onChanged: vm.setDecisionConnection,
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (selCreation != null)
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
                  label: Text('Probar "${selCreation.name}"'),
                ),
              if (selDecision != null)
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
                  label: Text('Probar "${selDecision.name}"'),
                ),
              if (vm.plannerProbeResult != null)
                AdminTagChip(
                  label: vm.plannerProbeResult!.reachable
                      ? '${vm.plannerProbeResult!.provider}: ${vm.plannerProbeResult!.models.length} modelos (${vm.plannerProbeResult!.latencyMs.toStringAsFixed(0)} ms)'
                      : '${vm.plannerProbeResult!.provider}: Error',
                  color: vm.plannerProbeResult!.reachable
                      ? AdminColors.accent
                      : AdminColors.danger,
                ),
              if (vm.decisionProbeResult != null)
                AdminTagChip(
                  label: vm.decisionProbeResult!.reachable
                      ? '${vm.decisionProbeResult!.provider}: OK (${vm.decisionProbeResult!.latencyMs.toStringAsFixed(0)} ms)'
                      : '${vm.decisionProbeResult!.provider}: Error',
                  color: vm.decisionProbeResult!.reachable
                      ? AdminColors.accent
                      : AdminColors.danger,
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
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
                child: TextField(
                  key: const Key('wizard_visitor_rate_limit_input'),
                  controller: _rateLimitController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Rate Limit Visitantes (req/min por IP)',
                    hintText: '30',
                  ),
                  onChanged: (String raw) {
                    final int? parsed = int.tryParse(raw.trim());
                    if (parsed != null) {
                      vm.setVisitorRateLimitPerMin(parsed);
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: AdminLabeledDropdown<String?>(
                  key: const Key('wizard_guardrail_connection_dropdown'),
                  labelText: 'Guardrail System 1 (opcional)',
                  value: decConns.any(
                    (InferenceConnectionItem c) =>
                        c.connectionId == vm.guardrailConnectionId,
                  )
                      ? vm.guardrailConnectionId
                      : null,
                  items: <DropdownMenuItem<String?>>[
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Solo filtros deterministas (0 tokens)'),
                    ),
                    for (final InferenceConnectionItem c in decConns)
                      DropdownMenuItem<String?>(
                        value: c.connectionId,
                        child: Text('${c.name} (${c.modelName})'),
                      ),
                  ],
                  onChanged: vm.setGuardrailConnection,
                ),
              ),
            ],
          ),
        ],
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

  Widget _buildSourcesAndMediaColumn(ProjectWizardViewModel vm) {
    final bool hasGalleryMedia = vm.uploadedMedia
        .any((UploadedMediaRecord rec) => rec.asset.mimeType != 'application/pdf');

    return AdminSectionCard(
      title: '2. Fuentes y Multimedia (Auto-Detección)',
      subtitle:
          'Sube archivos locales o pega un enlace/texto. PDFs, imágenes y vídeos suben por Signed URL V4 directo a GCS.',
      icon: Icons.source_outlined,
      iconColor: AdminColors.accent,
      countBadge: '${vm.sources.length}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('context_media_drop_zone'),
              borderRadius: BorderRadius.circular(10),
              onTap: vm.isUploadingMedia ? null : _openRealFilePicker,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                decoration: BoxDecoration(
                  color: _isFileHovering
                      ? AdminColors.primary.withValues(alpha: 0.16)
                      : AdminColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _isFileHovering
                        ? AdminColors.primary
                        : AdminColors.border,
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
                      'PDF · Vídeos (.mp4, .webm) · Imágenes (.webp, .png, .jpg) · Texto (.md, .txt, .csv, .json)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AdminColors.textMuted, fontSize: 11),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('pick_files_button'),
                      onPressed:
                          vm.isUploadingMedia ? null : _openRealFilePicker,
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
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(),
          ),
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
                trailing: AdminDangerIconButton(
                  tooltip: 'Eliminar fuente',
                  onPressed: () => vm.removeContextSource(src.sourceId),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildBottomGeneratePlanBar(ProjectWizardViewModel vm) {
    return AdminAccentFrame(
      borderColor: vm.isBlockedByConfig ? AdminColors.border : AdminColors.primary,
      backgroundColor:
          vm.isBlockedByConfig ? AdminColors.surface : AdminColors.surfaceHighlight,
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
                vm.isBlockedByConfig
                    ? 'Generación bloqueada por falta de prerequisitos'
                    : '¿Listo para generar la arquitectura del sitio?',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 2),
              Text(
                'Fuentes: ${vm.sources.length} · Multimedia: ${vm.uploadedMedia.length} · Topología: ${vm.deploymentTarget.value}',
                style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
              ),
            ],
          ),
          FilledButton.icon(
            key: const Key('generate_plan_button'),
            onPressed: !vm.canGeneratePlan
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
              vm.isGeneratingPlan
                  ? 'Analizando /plan...'
                  : 'Generar Plan de Arquitectura',
            ),
          ),
        ],
      ),
    );
  }
}
