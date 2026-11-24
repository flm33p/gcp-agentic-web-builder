import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';

/// Collapsible real-time console displaying SSE step progress, tokens, repair attempts & resume controls.
class HarnessLiveConsole extends StatelessWidget {
  const HarnessLiveConsole({
    super.key,
    required this.events,
    required this.isRunning,
    required this.currentStep,
    required this.totalSteps,
    required this.inputTokens,
    required this.outputTokens,
    this.status,
    this.errorMessage,
    this.resumableFromStep,
    this.onCancel,
    this.onResumeFromStep,
    this.onClear,
  });

  final List<HarnessTraceEvent> events;
  final bool isRunning;
  final int currentStep;
  final int totalSteps;
  final int inputTokens;
  final int outputTokens;
  final HarnessRunStatus? status;
  final String? errorMessage;
  final int? resumableFromStep;
  final VoidCallback? onCancel;
  final ValueChanged<int>? onResumeFromStep;
  final VoidCallback? onClear;

  Color _statusColor() {
    if (isRunning || status == HarnessRunStatus.running) {
      return AdminColors.primary;
    }
    return switch (status) {
      HarnessRunStatus.completed => AdminColors.accent,
      HarnessRunStatus.failed => AdminColors.danger,
      HarnessRunStatus.cancelled ||
      HarnessRunStatus.interrupted =>
        AdminColors.warning,
      _ => AdminColors.textMuted,
    };
  }

  IconData _eventIcon(HarnessEventKind kind) {
    return switch (kind) {
      HarnessEventKind.runStarted => Icons.play_circle_outline,
      HarnessEventKind.stepStarted => Icons.arrow_forward_outlined,
      HarnessEventKind.thinking => Icons.psychology_outlined,
      HarnessEventKind.toolCall => Icons.build_circle_outlined,
      HarnessEventKind.toolResult => Icons.data_object,
      HarnessEventKind.checkpointSaved => Icons.bookmark_added_outlined,
      HarnessEventKind.repairAttempt => Icons.healing_outlined,
      HarnessEventKind.heartbeat => Icons.favorite_outline,
      HarnessEventKind.warning => Icons.warning_amber_outlined,
      HarnessEventKind.error => Icons.error_outline,
      HarnessEventKind.runCompleted => Icons.verified_outlined,
    };
  }

  Color _eventColor(HarnessEventKind kind) {
    return switch (kind) {
      HarnessEventKind.runCompleted ||
      HarnessEventKind.checkpointSaved ||
      HarnessEventKind.toolResult =>
        AdminColors.accent,
      HarnessEventKind.error => AdminColors.danger,
      HarnessEventKind.warning ||
      HarnessEventKind.repairAttempt =>
        AdminColors.warning,
      HarnessEventKind.heartbeat => AdminColors.textMuted,
      _ => AdminColors.primarySoft,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty && !isRunning && errorMessage == null) {
      return const SizedBox.shrink();
    }
    final Color statusColor = _statusColor();
    final double progress =
        totalSteps > 0 ? (currentStep / totalSteps).clamp(0.0, 1.0) : 0.0;
    final int resumeStep =
        (resumableFromStep ?? (currentStep > 1 ? currentStep : 1)).clamp(1, 7);
    final bool canResume = !isRunning &&
        (status == HarnessRunStatus.failed ||
            status == HarnessRunStatus.interrupted ||
            status == HarnessRunStatus.cancelled);

    return Card(
      key: const Key('harness_live_console'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: statusColor.withValues(alpha: 0.45)),
      ),
      child: ExpansionTile(
        initiallyExpanded: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Icon(
          isRunning ? Icons.terminal : Icons.memory_outlined,
          color: statusColor,
        ),
        title: Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            const Text(
              'Consola Agéntica SSE',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            Chip(
              label: Text(
                isRunning
                    ? 'RUNNING · Paso $currentStep/$totalSteps'
                    : '${(status?.value ?? 'idle').toUpperCase()} · $currentStep/$totalSteps',
                style: TextStyle(
                  color: statusColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              backgroundColor: statusColor.withValues(alpha: 0.14),
              side: BorderSide(color: statusColor.withValues(alpha: 0.35)),
              visualDensity: VisualDensity.compact,
            ),
            Chip(
              label: Text(
                '${inputTokens + outputTokens} tokens ($inputTokens in / $outputTokens out)',
                style: const TextStyle(fontSize: 11),
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        trailing: Wrap(
          spacing: 8,
          children: <Widget>[
            if (isRunning && onCancel != null)
              OutlinedButton.icon(
                key: const Key('harness_cancel_button'),
                onPressed: onCancel,
                icon: const Icon(Icons.stop_circle_outlined,
                    size: 16, color: AdminColors.danger),
                label: const Text('Cancelar'),
              ),
            if (canResume && onResumeFromStep != null)
              FilledButton.icon(
                key: const Key('harness_resume_button'),
                onPressed: () => onResumeFromStep!(resumeStep),
                icon: const Icon(Icons.replay_circle_filled_outlined, size: 16),
                label: Text('Reanudar paso $resumeStep'),
              ),
            if (!isRunning && onClear != null)
              IconButton(
                tooltip: 'Limpiar consola',
                onPressed: onClear,
                icon: const Icon(Icons.clear_all, size: 18),
              ),
          ],
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                LinearProgressIndicator(
                  value: isRunning && progress == 0 ? null : progress,
                  minHeight: 5,
                  backgroundColor: AdminColors.surfaceHighlight,
                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                ),
                if (errorMessage != null && errorMessage!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AdminColors.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: AdminColors.danger.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(
                        color: AdminColors.danger,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  constraints: const BoxConstraints(maxHeight: 260),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AdminColors.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AdminColors.border),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: events.length,
                    separatorBuilder: (_, __) => const Divider(height: 8),
                    itemBuilder: (_, int i) {
                      final HarnessTraceEvent ev = events[i];
                      final Color color = _eventColor(ev.kind);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(_eventIcon(ev.kind), size: 15, color: color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '[${ev.stepIndex}/$totalSteps · ${ev.stepName}] ${ev.message}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AdminColors.textPrimary,
                                  ),
                                ),
                                if (ev.provider != null ||
                                    ev.inputTokens > 0 ||
                                    ev.latencyMs > 0)
                                  Text(
                                    '${ev.provider ?? ''}${ev.modelName != null ? '/${ev.modelName}' : ''} · ${ev.inputTokens + ev.outputTokens} tok · ${ev.latencyMs.toStringAsFixed(0)} ms',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AdminColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
