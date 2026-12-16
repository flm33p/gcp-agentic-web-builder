import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';

/// Collapsible real-time console displaying SSE step progress, live LLM streaming telemetry,
/// tokens, repair attempts & resume controls without repetitive heartbeat spam.
class HarnessLiveConsole extends StatefulWidget {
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
    this.elapsedSeconds = 0,
    this.liveStreamPhase,
    this.liveStreamWidgetId,
    this.liveStreamModel,
    this.liveStreamOutputTokens = 0,
    this.liveStreamThinkingTokens = 0,
    this.liveStreamTokPerSec = 0.0,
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
  final int elapsedSeconds;
  final String? liveStreamPhase;
  final String? liveStreamWidgetId;
  final String? liveStreamModel;
  final int liveStreamOutputTokens;
  final int liveStreamThinkingTokens;
  final double liveStreamTokPerSec;
  final VoidCallback? onCancel;
  final ValueChanged<int>? onResumeFromStep;
  final VoidCallback? onClear;

  @override
  State<HarnessLiveConsole> createState() => _HarnessLiveConsoleState();
}

class _HarnessLiveConsoleState extends State<HarnessLiveConsole> {
  final ScrollController _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant HarnessLiveConsole oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.events.length != oldWidget.events.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Color _statusColor() {
    if (widget.isRunning || widget.status == HarnessRunStatus.running) {
      return AdminColors.of(context).primary;
    }
    return switch (widget.status) {
      HarnessRunStatus.completed => AdminColors.of(context).accent,
      HarnessRunStatus.failed => AdminColors.of(context).danger,
      HarnessRunStatus.cancelled ||
      HarnessRunStatus.interrupted =>
        AdminColors.of(context).warning,
      _ => AdminColors.of(context).textMuted,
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
      HarnessEventKind.handoff => Icons.sync_alt,
      HarnessEventKind.warning => Icons.warning_amber_outlined,
      HarnessEventKind.error => Icons.error_outline,
      HarnessEventKind.runCompleted => Icons.verified_outlined,
    };
  }

  Color _eventColor(HarnessEventKind kind) {
    return switch (kind) {
      HarnessEventKind.runCompleted ||
      HarnessEventKind.checkpointSaved ||
      HarnessEventKind.toolResult ||
      HarnessEventKind.handoff =>
        AdminColors.of(context).accent,
      HarnessEventKind.error => AdminColors.of(context).danger,
      HarnessEventKind.warning ||
      HarnessEventKind.repairAttempt =>
        AdminColors.of(context).warning,
      HarnessEventKind.heartbeat => AdminColors.of(context).textMuted,
      _ => AdminColors.of(context).primarySoft,
    };
  }

  static String _formatElapsed(int seconds) {
    if (seconds < 60) {
      return '${seconds}s';
    }
    final int mins = seconds ~/ 60;
    final int rem = seconds % 60;
    return '${mins}m ${rem.toString().padLeft(2, '0')}s';
  }

  static String _formatLatency(double latencyMs) {
    if (latencyMs >= 1000.0) {
      return '${(latencyMs / 1000.0).toStringAsFixed(1)} s';
    }
    return '${latencyMs.toStringAsFixed(0)} ms';
  }

  String _formatEventMetadata(HarnessTraceEvent ev) {
    final List<String> parts = <String>[];
    if (ev.provider != null && ev.provider!.isNotEmpty) {
      final String modelSuffix =
          (ev.modelName != null && ev.modelName!.isNotEmpty)
              ? '/${ev.modelName}'
              : '';
      parts.add('${ev.provider}$modelSuffix');
    }
    final int totalTok = ev.inputTokens + ev.outputTokens;
    if (totalTok > 0) {
      parts.add('$totalTok tok (${ev.inputTokens} in / ${ev.outputTokens} out)');
    }
    if (ev.latencyMs > 0) {
      parts.add(_formatLatency(ev.latencyMs));
    }
    return parts.join(' · ');
  }

  Widget _buildLiveActivityCard() {
    final String phase = widget.liveStreamPhase ?? 'waiting';
    final (String phaseText, IconData phaseIcon, Color phaseColor) =
        switch (phase) {
      'thinking' => (
          'Razonando…',
          Icons.psychology_outlined,
          AdminColors.of(context).primarySoft,
        ),
      'generating' => (
          'Generando respuesta…',
          Icons.auto_awesome_outlined,
          AdminColors.of(context).accent,
        ),
      'retrying' => (
          'Reintentando conexión…',
          Icons.sync_problem_outlined,
          AdminColors.of(context).warning,
        ),
      _ => (
          'Esperando respuesta del modelo…',
          Icons.hourglass_top_outlined,
          AdminColors.of(context).primarySoft,
        ),
    };

    final List<String> telemetryParts = <String>[];
    if (widget.liveStreamWidgetId != null &&
        widget.liveStreamWidgetId!.isNotEmpty) {
      telemetryParts.add(widget.liveStreamWidgetId!);
    }
    if (widget.liveStreamModel != null && widget.liveStreamModel!.isNotEmpty) {
      telemetryParts.add(widget.liveStreamModel!);
    }
    if (widget.liveStreamThinkingTokens > 0) {
      telemetryParts.add('~${widget.liveStreamThinkingTokens} tok razonamiento');
    }
    if (widget.liveStreamOutputTokens > 0) {
      telemetryParts.add('~${widget.liveStreamOutputTokens} tok salida');
    }
    if (widget.liveStreamTokPerSec > 0) {
      telemetryParts
          .add('${widget.liveStreamTokPerSec.toStringAsFixed(1)} tok/s');
    }

    return Container(
      key: const Key('harness_live_activity_card'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: phaseColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: phaseColor.withValues(alpha: 0.40)),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(phaseColor),
            ),
          ),
          const SizedBox(width: 10),
          Icon(phaseIcon, size: 16, color: phaseColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  phaseText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: phaseColor,
                  ),
                ),
                if (telemetryParts.isNotEmpty)
                  Text(
                    telemetryParts.join(' · '),
                    style: TextStyle(
                      fontSize: 11,
                      color: AdminColors.of(context).textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<HarnessTraceEvent> visibleEvents = widget.events
        .where((HarnessTraceEvent e) => e.kind != HarnessEventKind.heartbeat)
        .toList(growable: false);

    if (visibleEvents.isEmpty &&
        !widget.isRunning &&
        widget.errorMessage == null &&
        widget.status != HarnessRunStatus.failed &&
        widget.status != HarnessRunStatus.interrupted &&
        widget.status != HarnessRunStatus.cancelled) {
      return const SizedBox.shrink();
    }
    final Color statusColor = _statusColor();
    final double progress = widget.totalSteps > 0
        ? (widget.currentStep / widget.totalSteps).clamp(0.0, 1.0)
        : 0.0;
    final int resumeStep =
        (widget.resumableFromStep ?? (widget.currentStep > 1 ? widget.currentStep : 1))
            .clamp(1, 7);
    final bool canResume = !widget.isRunning &&
        (widget.status == HarnessRunStatus.failed ||
            widget.status == HarnessRunStatus.interrupted ||
            widget.status == HarnessRunStatus.cancelled);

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
          widget.isRunning ? Icons.terminal : Icons.memory_outlined,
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
                widget.isRunning
                    ? 'RUNNING · Paso ${widget.currentStep}/${widget.totalSteps}'
                    : '${(widget.status?.value ?? 'idle').toUpperCase()} · ${widget.currentStep}/${widget.totalSteps}',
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
                '${widget.inputTokens + widget.outputTokens} tokens (${widget.inputTokens} in / ${widget.outputTokens} out)',
                style: const TextStyle(fontSize: 11),
              ),
              visualDensity: VisualDensity.compact,
            ),
            if (widget.isRunning || widget.elapsedSeconds > 0)
              Chip(
                key: const Key('harness_connection_chip'),
                avatar: Icon(
                  widget.isRunning ? Icons.sensors : Icons.timer_outlined,
                  size: 14,
                  color: widget.isRunning
                      ? AdminColors.of(context).accent
                      : AdminColors.of(context).textMuted,
                ),
                label: Text(
                  widget.isRunning
                      ? 'Conexión activa · ${_formatElapsed(widget.elapsedSeconds)}'
                      : 'Duración · ${_formatElapsed(widget.elapsedSeconds)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: widget.isRunning
                        ? AdminColors.of(context).accent
                        : AdminColors.of(context).textMuted,
                  ),
                ),
                backgroundColor: (widget.isRunning
                        ? AdminColors.of(context).accent
                        : AdminColors.of(context).textMuted)
                    .withValues(alpha: 0.10),
                side: BorderSide(
                  color: (widget.isRunning
                          ? AdminColors.of(context).accent
                          : AdminColors.of(context).textMuted)
                      .withValues(alpha: 0.30),
                ),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        trailing: Wrap(
          spacing: 8,
          children: <Widget>[
            if (widget.isRunning && widget.onCancel != null)
              OutlinedButton.icon(
                key: const Key('harness_cancel_button'),
                onPressed: widget.onCancel,
                icon: Icon(Icons.stop_circle_outlined,
                    size: 16, color: AdminColors.of(context).danger),
                label: const Text('Cancelar'),
              ),
            if (canResume && widget.onResumeFromStep != null)
              FilledButton.icon(
                key: const Key('harness_resume_button'),
                onPressed: () => widget.onResumeFromStep!(resumeStep),
                icon: const Icon(Icons.replay_circle_filled_outlined, size: 16),
                label: Text('Reanudar paso $resumeStep'),
              ),
            if (!widget.isRunning && widget.onClear != null)
              IconButton(
                tooltip: 'Limpiar consola',
                onPressed: widget.onClear,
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
                  value: widget.isRunning && progress == 0 ? null : progress,
                  minHeight: 5,
                  backgroundColor: AdminColors.of(context).surfaceHighlight,
                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                ),
                if (widget.isRunning && widget.liveStreamPhase != null)
                  _buildLiveActivityCard(),
                if (widget.errorMessage != null &&
                    widget.errorMessage!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AdminColors.of(context).danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: AdminColors.of(context).danger.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      widget.errorMessage!,
                      style: TextStyle(
                        color: AdminColors.of(context).danger,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                if (visibleEvents.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 260),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AdminColors.of(context).background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AdminColors.of(context).border),
                    ),
                    child: ListView.separated(
                      controller: _scrollController,
                      shrinkWrap: true,
                      itemCount: visibleEvents.length,
                      separatorBuilder: (_, __) => const Divider(height: 8),
                      itemBuilder: (_, int i) {
                        final HarnessTraceEvent ev = visibleEvents[i];
                        final Color color = _eventColor(ev.kind);
                        final String meta = _formatEventMetadata(ev);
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
                                    '[${ev.stepIndex}/${widget.totalSteps} · ${ev.stepName}] ${ev.message}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AdminColors.of(context).textPrimary,
                                    ),
                                  ),
                                  if (meta.isNotEmpty)
                                    Text(
                                      meta,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AdminColors.of(context).textMuted,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
