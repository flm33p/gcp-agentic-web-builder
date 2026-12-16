import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/plan_designer_view_model.dart';

/// View 2 (`Revisar Planes`): Persisted Drafts, Failed/Interrupted Runs & Saved Blueprints library.
/// Opens projects directly in the unified 1-Step Studio (Tab 0) or inspects harness traces.
class PlanDesignerView extends StatelessWidget {
  const PlanDesignerView({
    super.key,
    required this.viewModel,
    this.onNavigateToWizard,
    this.onOpenInEditor,
  });

  final PlanDesignerViewModel viewModel;
  final VoidCallback? onNavigateToWizard;
  final Future<void> Function(
    SiteBlueprint blueprint, {
    String? resumeRunId,
    int? resumeStep,
    bool hasPublishedSite,
  })? onOpenInEditor;

  Color _runStatusColor(BuildContext context, HarnessRunStatus? status) {
    final AdminPalette colors = AdminColors.of(context);
    return switch (status) {
      HarnessRunStatus.completed => colors.accent,
      HarnessRunStatus.failed => colors.danger,
      HarnessRunStatus.cancelled ||
      HarnessRunStatus.interrupted =>
        colors.warning,
      HarnessRunStatus.running => colors.primary,
      null => colors.textMuted,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (BuildContext context, _) {
        final List<PlanSummary> plans = viewModel.plans;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AdminPageHeader(
              title: 'Revisar Planes y Borradores',
              subtitle:
                  'Biblioteca persistida en Firestore de borradores, ejecuciones fallidas/interrumpidas y proyectos listos para editar o reanudar en el Estudio.',
              actions: <Widget>[
                OutlinedButton.icon(
                  key: const Key('refresh_plans_button'),
                  onPressed:
                      viewModel.isLoadingPlans ? null : viewModel.loadPlans,
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Recargar Lista'),
                ),
                if (onNavigateToWizard != null)
                  FilledButton.tonalIcon(
                    onPressed: onNavigateToWizard,
                    icon: const Icon(Icons.edit_note_outlined, size: 17),
                    label: const Text('Ir al Estudio'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (viewModel.errorMessage != null) ...<Widget>[
              AdminStatusBanner(
                icon: Icons.error_outline,
                message: viewModel.errorMessage!,
                color: AdminColors.of(context).danger,
              ),
              const SizedBox(height: 12),
            ],
            if (viewModel.statusMessage != null) ...<Widget>[
              AdminStatusBanner(
                icon: Icons.check_circle_outline,
                message: viewModel.statusMessage!,
                color: AdminColors.of(context).accent,
              ),
              const SizedBox(height: 12),
            ],
            AdminSectionCard(
              title: 'Borradores y Planes Guardados',
              countBadge: '${plans.length}',
              icon: Icons.library_books_outlined,
              iconColor: AdminColors.of(context).primarySoft,
              child: viewModel.isLoadingPlans && plans.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : plans.isEmpty
                      ? Text(
                          'No hay borradores ni planes guardados todavía. Pulsa "Guardar Borrador" o ejecuta el Harness en Crear Proyecto.',
                          style: TextStyle(color: AdminColors.of(context).textMuted),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: plans
                              .map((PlanSummary p) => _buildPlanCard(context, p))
                              .toList(),
                        ),
            ),
            if (viewModel.inspectedRun != null) ...<Widget>[
              const SizedBox(height: 16),
              _buildRunTraceCard(context, viewModel.inspectedRun!),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPlanCard(BuildContext context, PlanSummary summary) {
    final Color runColor = _runStatusColor(context, summary.lastRunStatus);
    final bool canResume = summary.lastRunId != null &&
        (summary.lastRunStatus == HarnessRunStatus.failed ||
            summary.lastRunStatus == HarnessRunStatus.interrupted ||
            summary.lastRunStatus == HarnessRunStatus.cancelled);

    return Container(
      key: Key('plan_card_${summary.blueprintId}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: summary.lastRunStatus == HarnessRunStatus.failed
              ? AdminColors.of(context).danger.withValues(alpha: 0.45)
              : AdminColors.of(context).border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (summary.siteIdLocked) ...<Widget>[
                        Icon(Icons.lock_outline,
                            size: 15, color: AdminColors.of(context).warning),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        summary.siteTitle,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'site_id: ${summary.siteId} · ${summary.recommendedTheme.value} · ${summary.specialSectionsCount > 0 ? '${summary.specialSectionsCount} secciones especiales' : '${summary.sectionsCount} secciones'} · ${summary.sourcesCount} fuentes',
                    style: TextStyle(
                        color: AdminColors.of(context).textMuted, fontSize: 12),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  Chip(
                    label: Text(
                      summary.status.value.toUpperCase(),
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (summary.lastRunStatus != null)
                    Chip(
                      label: Text(
                        'Harness: ${summary.lastRunStatus!.value}',
                        style: TextStyle(
                            color: runColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: runColor.withValues(alpha: 0.14),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ),
          if (summary.lastRunError != null &&
              summary.lastRunError!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              'Último error guardado: ${summary.lastRunError!}',
              style: TextStyle(color: AdminColors.of(context).danger, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                key: Key('plan_open_${summary.blueprintId}'),
                onPressed: () async {
                  final SiteBlueprint? bp =
                      await viewModel.fetchBlueprintForEditor(summary.blueprintId);
                  if (bp != null && onOpenInEditor != null) {
                    await onOpenInEditor!(
                      bp,
                      hasPublishedSite: summary.hasPublishedSite,
                    );
                  }
                },
                icon: const Icon(Icons.open_in_browser_outlined, size: 16),
                label: const Text('Abrir en Editor'),
              ),
              if (canResume)
                FilledButton.tonalIcon(
                  key: Key('plan_resume_${summary.blueprintId}'),
                  onPressed: () async {
                    final SiteBlueprint? bp = await viewModel
                        .fetchBlueprintForEditor(summary.blueprintId);
                    if (bp != null && onOpenInEditor != null) {
                      await onOpenInEditor!(
                        bp,
                        resumeRunId: summary.lastRunId,
                        hasPublishedSite: summary.hasPublishedSite,
                      );
                    }
                  },
                  icon: const Icon(Icons.replay, size: 16),
                  label: const Text('Reanudar en Estudio'),
                ),
              if (summary.lastRunId != null)
                OutlinedButton.icon(
                  key: Key('plan_trace_${summary.blueprintId}'),
                  onPressed: viewModel.isLoadingRun
                      ? null
                      : () => viewModel.inspectRunTrace(summary.lastRunId!),
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: const Text('Ver Traza'),
                ),
              OutlinedButton.icon(
                key: Key('plan_duplicate_${summary.blueprintId}'),
                onPressed: () => viewModel.duplicatePlan(summary.blueprintId),
                icon: const Icon(Icons.copy_outlined, size: 16),
                label: const Text('Duplicar'),
              ),
              AdminDangerIconButton(
                key: Key('plan_delete_${summary.blueprintId}'),
                tooltip: 'Eliminar borrador/plan',
                onPressed: () => viewModel.deletePlan(summary.blueprintId),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRunTraceCard(BuildContext context, HarnessRunRecord run) {
    return AdminSectionCard(
      title:
          'Traza Harness ${run.runId} (${run.status.value.toUpperCase()} · ${run.totalInputTokens + run.totalOutputTokens} tokens)',
      icon: Icons.terminal,
      iconColor: _runStatusColor(context, run.status),
      headerTrailing: IconButton(
        onPressed: viewModel.clearInspectedRun,
        icon: const Icon(Icons.close),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (run.errorMessage != null && run.errorMessage!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Error: ${run.errorMessage}',
                style: TextStyle(color: AdminColors.of(context).danger, fontSize: 12),
              ),
            ),
          Container(
            constraints: const BoxConstraints(maxHeight: 240),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AdminColors.of(context).background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AdminColors.of(context).border),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: run.events.length,
              itemBuilder: (_, int i) {
                final HarnessTraceEvent ev = run.events[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    '[Paso ${ev.stepIndex}/${run.totalStepsEstimate} · ${ev.kind.value}] ${ev.message}',
                    style: const TextStyle(fontSize: 12),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
