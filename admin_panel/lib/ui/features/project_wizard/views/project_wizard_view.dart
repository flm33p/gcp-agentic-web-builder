import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../../domain/use_cases/plan_and_build_use_case.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/project_wizard_view_model.dart';

/// View 1: Project creation wizard, context sources, GCS Signed URLs, and /plan trigger.
class ProjectWizardView extends StatefulWidget {
  const ProjectWizardView({
    super.key,
    required this.viewModel,
    required this.onPlanGenerated,
  });

  final ProjectWizardViewModel viewModel;
  final ValueChanged<PlanSiteResponse> onPlanGenerated;

  @override
  State<ProjectWizardView> createState() => _ProjectWizardViewState();
}

class _ProjectWizardViewState extends State<ProjectWizardView> {
  final TextEditingController _siteIdController = TextEditingController();
  final TextEditingController _subdomainController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _goalController = TextEditingController();
  final TextEditingController _modelOverrideController = TextEditingController();

  SourceType _newSourceType = SourceType.githubRepo;
  final TextEditingController _sourceUriController = TextEditingController();
  final TextEditingController _sourceTitleController = TextEditingController();
  final TextEditingController _sourceRawContentController = TextEditingController();

  final TextEditingController _mediaFilenameController =
      TextEditingController(text: 'demo-architecture.mp4');
  String _mediaContentType = 'video/mp4';
  final TextEditingController _mediaAltEsController =
      TextEditingController(text: 'Demostración del proyecto');
  final TextEditingController _mediaAltEnController =
      TextEditingController(text: 'Project architecture demo');

  @override
  void initState() {
    super.initState();
    _syncControllersFromVm();
  }

  void _syncControllersFromVm() {
    final ProjectWizardViewModel vm = widget.viewModel;
    _siteIdController.text = vm.siteId;
    _subdomainController.text = vm.subdomain;
    _titleController.text = vm.siteTitle;
    _goalController.text = vm.goalPrompt;
    _modelOverrideController.text = vm.plannerModelOverride;
  }

  @override
  void dispose() {
    _siteIdController.dispose();
    _subdomainController.dispose();
    _titleController.dispose();
    _goalController.dispose();
    _modelOverrideController.dispose();
    _sourceUriController.dispose();
    _sourceTitleController.dispose();
    _sourceRawContentController.dispose();
    _mediaFilenameController.dispose();
    _mediaAltEsController.dispose();
    _mediaAltEnController.dispose();
    super.dispose();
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
                      _buildHeader(context, vm),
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
                              child: _buildMetadataAndPlannerCard(context, vm),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 5,
                              child: _buildSourcesAndMediaColumn(context, vm),
                            ),
                          ],
                        )
                      else ...<Widget>[
                        _buildMetadataAndPlannerCard(context, vm),
                        const SizedBox(height: 16),
                        _buildSourcesAndMediaColumn(context, vm),
                      ],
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

  Widget _buildHeader(BuildContext context, ProjectWizardViewModel vm) {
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
                'Asistente de Proyectos & Ingesta Multimedia',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Adjunta repositorios GitHub, PDFs, URLs (markdown.new) y sube vídeos/imágenes directo a Cloud Storage mediante Signed URLs antes de ejecutar /plan.',
                style: TextStyle(color: AdminColors.textMuted),
              ),
            ],
          ),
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
            vm.isGeneratingPlan ? 'Analizando /plan...' : 'Generar /plan de Arquitectura',
          ),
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
              'Plantillas rápidas de los 4 Casos de Uso del PRD (100% genéricas):',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PlanAndBuildUseCase.prdTemplates.map((PrdSiteTemplate tpl) {
                final bool selected = vm.siteId == tpl.request.siteId;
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

  Widget _buildMetadataAndPlannerCard(
    BuildContext context,
    ProjectWizardViewModel vm,
  ) {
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
                    '1. Identidad, Tema (Styles Refero) y Motor /plan',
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
                    decoration: const InputDecoration(labelText: 'site_id'),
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
              decoration: const InputDecoration(labelText: 'Título del Sitio'),
              onChanged: (String v) => vm.updateProjectMetadata(siteTitle: v),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wizard_goal_prompt'),
              controller: _goalController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Objetivo y requisitos para el Agente /plan',
              ),
              onChanged: (String v) => vm.updateProjectMetadata(goalPrompt: v),
            ),
            const SizedBox(height: 16),
            const Text(
              'Estilo Visual (Styles Refero) e Idiomas:',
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
              'Configuración Control Plane (/plan) & System 1 por defecto',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            AdminLabeledDropdown<GenerativeProvider?>(
              labelText: 'Proveedor Generativo del Planeador (Control Plane)',
              value: vm.plannerProvider,
              items: <DropdownMenuItem<GenerativeProvider?>>[
                const DropdownMenuItem<GenerativeProvider?>(
                  value: null,
                  child: Text('Automático (según configuración del backend)'),
                ),
                for (final GenerativeProvider p in GenerativeProvider.values)
                  DropdownMenuItem<GenerativeProvider?>(
                    value: p,
                    child: Text(p.value),
                  ),
              ],
              onChanged: vm.setPlannerProvider,
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: AdminLabeledDropdown<ModelTier>(
                    labelText: 'ModelTier (low=hydrogen, mid=argon, high=carbon)',
                    value: vm.plannerModelTier,
                    items: <DropdownMenuItem<ModelTier>>[
                      for (final ModelTier tier in ModelTier.values)
                        DropdownMenuItem<ModelTier>(
                          value: tier,
                          child: Text(tier.value),
                        ),
                    ],
                    onChanged: (ModelTier? tier) {
                      if (tier != null) {
                        vm.setPlannerModelTier(tier);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AdminLabeledDropdown<ReasoningEffort>(
                    labelText: 'ReasoningEffort (xhigh/minimal solo hydrogen)',
                    value: vm.plannerEffort,
                    items: <DropdownMenuItem<ReasoningEffort>>[
                      for (final ReasoningEffort effort in vm.allowedEfforts)
                        DropdownMenuItem<ReasoningEffort>(
                          value: effort,
                          child: Text(effort.value),
                        ),
                    ],
                    onChanged: (ReasoningEffort? effort) {
                      if (effort != null) {
                        vm.setPlannerEffort(effort);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AdminLabeledDropdown<DecisionProvider>(
              labelText: 'Proveedor System 1 preferido (0 output tokens)',
              value: vm.preferredDecisionProvider,
              items: <DropdownMenuItem<DecisionProvider>>[
                for (final DecisionProvider dp in DecisionProvider.values)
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
            const SizedBox(height: 12),
            TextField(
              controller: _modelOverrideController,
              decoration: const InputDecoration(
                labelText: 'Override explícito de modelo (opcional, ej. gemma3:4b o gpt-6-luna)',
              ),
              onChanged: vm.setPlannerModelOverride,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourcesAndMediaColumn(
    BuildContext context,
    ProjectWizardViewModel vm,
  ) {
    return Column(
      children: <Widget>[
        Card(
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
                        '2. Fuentes Heterogéneas de Contexto',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AdminLabeledDropdown<SourceType>(
                  labelText: 'Tipo de fuente',
                  value: _newSourceType,
                  items: <DropdownMenuItem<SourceType>>[
                    for (final SourceType st in SourceType.values)
                      DropdownMenuItem<SourceType>(
                        value: st,
                        child: Text(st.value),
                      ),
                  ],
                  onChanged: (SourceType? st) {
                    if (st != null) {
                      setState(() => _newSourceType = st);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('wizard_source_uri'),
                  controller: _sourceUriController,
                  decoration: const InputDecoration(
                    labelText: 'URL GitHub / Web (markdown.new) / GCS PDF / Ref',
                    hintText: 'https://github.com/usuario/repo',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _sourceTitleController,
                  decoration: const InputDecoration(
                    labelText: 'Título descriptivo (opcional)',
                  ),
                ),
                if (_newSourceType == SourceType.rawText) ...<Widget>[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _sourceRawContentController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Contenido Markdown / Rúbrica inline',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    key: const Key('add_source_button'),
                    onPressed: () {
                      vm.addContextSource(
                        sourceType: _newSourceType,
                        uriOrRef: _sourceUriController.text,
                        title: _sourceTitleController.text,
                        rawContent: _sourceRawContentController.text,
                      );
                      _sourceUriController.clear();
                      _sourceTitleController.clear();
                      _sourceRawContentController.clear();
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir Fuente'),
                  ),
                ),
                const Divider(height: 24),
                if (vm.sources.isEmpty)
                  const Text(
                    'No hay fuentes añadidas todavía.',
                    style: TextStyle(color: AdminColors.textMuted),
                  )
                else
                  ...vm.sources.map((ContextSource src) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: AdminTagChip(label: src.sourceType.value),
                      title: Text(
                        src.title ?? src.uriOrRef,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        src.uriOrRef,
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
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(Icons.cloud_upload_outlined, color: AdminColors.warning),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '3. Subida Multimedia Directa a GCS (Signed URLs V4)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Solicita una Signed URL temporal y realiza HTTP PUT directo al bucket sin consumir límite de 32 MB ni CPU de Cloud Run.',
                  style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: TextField(
                        key: const Key('media_filename'),
                        controller: _mediaFilenameController,
                        decoration: const InputDecoration(labelText: 'Archivo'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AdminLabeledDropdown<String>(
                        labelText: 'MIME',
                        value: _mediaContentType,
                        items: const <DropdownMenuItem<String>>[
                          DropdownMenuItem<String>(value: 'video/mp4', child: Text('video/mp4')),
                          DropdownMenuItem<String>(value: 'image/webp', child: Text('image/webp')),
                          DropdownMenuItem<String>(value: 'image/png', child: Text('image/png')),
                          DropdownMenuItem<String>(
                            value: 'application/pdf',
                            child: Text('application/pdf'),
                          ),
                        ],
                        onChanged: (String? v) {
                          if (v != null) {
                            setState(() => _mediaContentType = v);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _mediaAltEsController,
                        decoration: const InputDecoration(labelText: 'Alt text (ES)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _mediaAltEnController,
                        decoration: const InputDecoration(labelText: 'Alt text (EN)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('upload_signed_url_button'),
                    onPressed: vm.isUploadingMedia
                        ? null
                        : () => vm.uploadMediaFile(
                              filename: _mediaFilenameController.text,
                              contentType: _mediaContentType,
                              altTextEs: _mediaAltEsController.text,
                              altTextEn: _mediaAltEnController.text,
                            ),
                    icon: const Icon(Icons.upload_file),
                    label: Text(
                      vm.isUploadingMedia
                          ? 'Subiendo a GCS...'
                          : 'Subir directo con Signed URL',
                    ),
                  ),
                ),
                if (vm.uploadedMedia.isNotEmpty) ...<Widget>[
                  const Divider(height: 20),
                  ...vm.uploadedMedia.map((UploadedMediaRecord rec) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        rec.asset.mimeType.startsWith('video/')
                            ? Icons.videocam_outlined
                            : (rec.asset.mimeType == 'application/pdf'
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined),
                        color: AdminColors.accent,
                      ),
                      title: Text(rec.filename),
                      subtitle: Text(
                        '${rec.asset.mimeType} · ${rec.asset.cdnUrl}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AdminColors.textMuted),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
