import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/utils/web_browser_actions.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/monitoring_view_model.dart';

/// View 4 (`Monitor`): Persistent cookieless KPIs, AI prompt/response & download logs,
/// configurable Telegram activity alerts, external Grafana/GCP links, and Chaos testing.
class MonitoringDashboardView extends StatefulWidget {
  const MonitoringDashboardView({
    super.key,
    required this.viewModel,
  });

  final MonitoringViewModel viewModel;

  @override
  State<MonitoringDashboardView> createState() =>
      _MonitoringDashboardViewState();
}

class _MonitoringDashboardViewState extends State<MonitoringDashboardView> {
  final TextEditingController _chaosReasonController =
      TextEditingController(text: 'admin-panel-chaos-test');
  bool _notifyTelegram = true;

  bool? _draftNotifyDownload;
  bool? _draftNotifyGuardrail;
  bool? _draftNotifyAiAction;
  int? _draftCooldownSeconds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.viewModel.refreshDashboard();
    });
  }

  @override
  void dispose() {
    _chaosReasonController.dispose();
    super.dispose();
  }

  String _tierLabel(String rawTier) {
    final String lower = rawTier.trim().toLowerCase();
    if (lower.contains('1') || lower.contains('decision')) {
      return 'Decisión';
    }
    if (lower.contains('2') || lower.contains('gen')) {
      return 'Generativo / RAG';
    }
    return rawTier;
  }

  String _eventTypeLabel(TelemetryEventType kind) {
    return switch (kind) {
      TelemetryEventType.pageview => 'Visita',
      TelemetryEventType.download => 'Descarga',
      TelemetryEventType.aiAction => 'Uso IA',
      TelemetryEventType.guardrailBlocked => 'Guardrail',
      TelemetryEventType.rateLimited => 'HTTP 429',
      TelemetryEventType.providerError => 'Error IA',
    };
  }

  Color _eventTypeColor(TelemetryEventType kind) {
    return switch (kind) {
      TelemetryEventType.pageview => AdminColors.textMuted,
      TelemetryEventType.download => AdminColors.accent,
      TelemetryEventType.aiAction => AdminColors.primarySoft,
      TelemetryEventType.guardrailBlocked => AdminColors.warning,
      TelemetryEventType.rateLimited => AdminColors.warning,
      TelemetryEventType.providerError => AdminColors.danger,
    };
  }

  String _formatTimestamp(DateTime dt) {
    final DateTime local = dt.toLocal();
    final String mm = local.month.toString().padLeft(2, '0');
    final String dd = local.day.toString().padLeft(2, '0');
    final String hh = local.hour.toString().padLeft(2, '0');
    final String mi = local.minute.toString().padLeft(2, '0');
    return '$dd/$mm $hh:$mi';
  }

  void _openEventDetailsDialog(TelemetryEventItem item) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: AdminColors.surface,
          title: Row(
            children: <Widget>[
              AdminTagChip(
                label: _eventTypeLabel(item.eventType),
                color: _eventTypeColor(item.eventType),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${item.siteId} · ${_formatTimestamp(item.timestamp)}',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      AdminTagChip(
                        label: 'Hash: ${item.visitorHash}',
                        color: AdminColors.textMuted,
                      ),
                      if (item.country.isNotEmpty)
                        AdminTagChip(
                          label: 'País: ${item.country}',
                          color: AdminColors.accent,
                        ),
                      AdminTagChip(
                        label: 'Disp: ${item.deviceType}',
                        color: AdminColors.textMuted,
                      ),
                      if (item.providerUsed != null)
                        AdminTagChip(
                          label:
                              '${item.providerUsed} / ${item.modelUsed ?? ""}',
                          color: AdminColors.primarySoft,
                        ),
                      if (item.latencyMs != null)
                        AdminTagChip(
                          label: '${item.latencyMs!.toStringAsFixed(0)} ms',
                          color: AdminColors.accent,
                        ),
                      if (item.inputTokens > 0 || item.outputTokens > 0)
                        AdminTagChip(
                          label:
                              'Tokens: ${item.inputTokens} in / ${item.outputTokens} out',
                          color: AdminColors.primarySoft,
                        ),
                    ],
                  ),
                  if (item.assetKind != null || item.assetId != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      'Archivo: ${item.assetKind ?? ''} ${item.assetId ?? item.path}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (item.detail != null && item.detail!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      'Detalle: ${item.detail}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AdminColors.textMuted,
                      ),
                    ),
                  ],
                  if (item.promptText != null &&
                      item.promptText!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 14),
                    const Text(
                      'Prompt / Entrada del visitante',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AdminColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AdminColors.borderSubtle),
                      ),
                      child: SelectableText(
                        item.promptText!,
                        style: const TextStyle(fontSize: 12, height: 1.45),
                      ),
                    ),
                  ],
                  if (item.responseText != null &&
                      item.responseText!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 14),
                    const Text(
                      'Respuesta generada',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AdminColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AdminColors.borderSubtle),
                      ),
                      child: SelectableText(
                        item.responseText!,
                        style: const TextStyle(fontSize: 12, height: 1.45),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final MonitoringViewModel vm = widget.viewModel;
        final HealthResponse? health = vm.health;
        final TelemetrySummaryResponse? summary = vm.telemetrySummary;
        final AdminSettingsPayload settings = vm.settings;

        final String grafanaUrl = (summary?.grafanaDashboardUrl ?? '').isNotEmpty
            ? summary!.grafanaDashboardUrl
            : settings.grafanaDashboardUrl;
        final String gcpLogsUrl = (summary?.gcpLogsExplorerUrl ?? '').isNotEmpty
            ? summary!.gcpLogsExplorerUrl
            : settings.gcpLogsExplorerUrl;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminPageHeader(
                    title: 'Monitor Operativo y Observabilidad',
                    subtitle:
                        'Telemetría cookieless persistente (TTL 30 días), prompts/respuestas IA, descargas, alertas Telegram y Circuit Breakers a \$0/mes.',
                    actions: <Widget>[
                      if (grafanaUrl.trim().isNotEmpty)
                        OutlinedButton.icon(
                          key: const Key('open_grafana_button'),
                          onPressed: () => openExternalUrl(grafanaUrl),
                          icon: const Icon(Icons.bar_chart_rounded, size: 16),
                          label: const Text('Abrir Grafana Cloud'),
                        ),
                      if (gcpLogsUrl.trim().isNotEmpty)
                        OutlinedButton.icon(
                          key: const Key('open_gcp_logs_button'),
                          onPressed: () => openExternalUrl(gcpLogsUrl),
                          icon: const Icon(Icons.cloud_outlined, size: 16),
                          label: const Text('GCP Cloud Logging'),
                        ),
                      FilledButton.tonalIcon(
                        key: const Key('refresh_dashboard_button'),
                        onPressed: vm.isLoading ? null : vm.refreshDashboard,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Actualizar'),
                      ),
                    ],
                  ),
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
                  if (summary != null) ...<Widget>[
                    _buildTelemetryKpiCard(vm, summary),
                    const SizedBox(height: 16),
                  ],
                  _buildTelemetryEventsCard(vm),
                  const SizedBox(height: 16),
                  _buildTelegramAlertsCard(vm),
                  const SizedBox(height: 16),
                  if (health != null) ...<Widget>[
                    _buildQuotaCards(health),
                    const SizedBox(height: 16),
                    _buildProvidersCard(health),
                    const SizedBox(height: 16),
                  ],
                  _buildChaosCard(vm),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTelemetryKpiCard(
    MonitoringViewModel vm,
    TelemetrySummaryResponse summary,
  ) {
    final int cachePct = (summary.cacheHitRatio * 100).round();
    return AdminSectionCard(
      key: const Key('telemetry_kpi_card'),
      title: 'Actividad Persistente (${summary.windowDays} días · IP Anonimizada)',
      subtitle:
          'Visitas sin cookies, descargas de documentos, interacciones IA y eventos de seguridad almacenados con expiración automática a 30 días.',
      icon: Icons.analytics_outlined,
      headerTrailing: SegmentedButton<int>(
        segments: const <ButtonSegment<int>>[
          ButtonSegment<int>(value: 1, label: Text('24h')),
          ButtonSegment<int>(value: 7, label: Text('7d')),
          ButtonSegment<int>(value: 30, label: Text('30d')),
        ],
        selected: <int>{vm.windowDays},
        onSelectionChanged: (Set<int> sel) {
          if (sel.isNotEmpty) {
            vm.setFilters(windowDays: sel.first);
          }
        },
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: <Widget>[
          _MetricPill(label: 'Visitas (Pageviews)', value: '${summary.totalPageviews}'),
          _MetricPill(
            label: 'Visitantes únicos est.',
            value: '${summary.uniqueVisitorsEstimate}',
          ),
          _MetricPill(label: 'Descargas PDF / .tex / Media', value: '${summary.totalDownloads}'),
          _MetricPill(label: 'Usos de IA', value: '${summary.totalAiActions}'),
          _MetricPill(label: 'Guardrails bloqueados', value: '${summary.totalGuardrailBlocks}'),
          _MetricPill(label: 'HTTP 429 / Errores IA', value: '${summary.totalRateLimited} / ${summary.totalProviderErrors}'),
          _MetricPill(
            label: 'Tokens (in / out)',
            value: '${summary.totalInputTokens} / ${summary.totalOutputTokens}',
          ),
          _MetricPill(label: 'Cache Hit IA', value: '$cachePct%'),
        ],
      ),
    );
  }

  Widget _buildTelemetryEventsCard(MonitoringViewModel vm) {
    final List<TelemetryEventItem> events = vm.telemetryEvents;
    return AdminSectionCard(
      key: const Key('telemetry_events_card'),
      title: 'Registro de Prompts IA, Descargas y Seguridad',
      subtitle:
          'Pulsa en cualquier fila para inspeccionar el prompt completo, la respuesta generada o el archivo descargado.',
      icon: Icons.receipt_long_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String?>(
                  key: const Key('telemetry_site_filter'),
                  value: vm.selectedSiteId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Filtrar por sitio',
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<String?>>[
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'Todos los sitios',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...vm.sites.map(
                      (SiteSummary s) => DropdownMenuItem<String?>(
                        value: s.siteId,
                        child: Text(
                          s.siteId,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (String? val) => vm.setFilters(
                    siteId: val,
                    updateSiteId: true,
                  ),
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<TelemetryEventType?>(
                  key: const Key('telemetry_type_filter'),
                  value: vm.selectedEventType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de evento',
                    isDense: true,
                  ),
                  items: const <DropdownMenuItem<TelemetryEventType?>>[
                    DropdownMenuItem<TelemetryEventType?>(
                      value: null,
                      child: Text(
                        'Todos los eventos',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<TelemetryEventType?>(
                      value: TelemetryEventType.aiAction,
                      child: Text(
                        'Uso de IA (Prompts)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<TelemetryEventType?>(
                      value: TelemetryEventType.download,
                      child: Text(
                        'Descargas',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<TelemetryEventType?>(
                      value: TelemetryEventType.guardrailBlocked,
                      child: Text(
                        'Guardrails',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<TelemetryEventType?>(
                      value: TelemetryEventType.rateLimited,
                      child: Text(
                        'Rate Limit 429',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<TelemetryEventType?>(
                      value: TelemetryEventType.providerError,
                      child: Text(
                        'Errores IA',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (TelemetryEventType? val) => vm.setFilters(
                    eventType: val,
                    updateEventType: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Aún no hay eventos registrados con los filtros actuales.',
                style: TextStyle(color: AdminColors.textMuted, fontSize: 13),
              ),
            )
          else
            Column(
              children: events.take(25).map((TelemetryEventItem item) {
                final Color tagColor = _eventTypeColor(item.eventType);
                final String preview = item.promptText?.isNotEmpty == true
                    ? item.promptText!
                    : item.assetId?.isNotEmpty == true
                        ? '${item.assetKind ?? "archivo"}: ${item.assetId}'
                        : (item.detail ?? item.path);
                return InkWell(
                  onTap: () => _openEventDetailsDialog(item),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AdminColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AdminColors.borderSubtle),
                    ),
                    child: Row(
                      children: <Widget>[
                        AdminTagChip(
                          label: _eventTypeLabel(item.eventType),
                          color: tagColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.siteId} · ${_formatTimestamp(item.timestamp)}'
                                '${item.country.isNotEmpty ? " · ${item.country}" : ""}'
                                ' · ${item.deviceType}'
                                '${item.modelUsed != null ? " · ${item.modelUsed}" : ""}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AdminColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (item.latencyMs != null) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(
                            '${item.latencyMs!.toStringAsFixed(0)} ms',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AdminColors.textMuted,
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: AdminColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildTelegramAlertsCard(MonitoringViewModel vm) {
    final bool notifyDownload =
        _draftNotifyDownload ?? vm.settings.notifyTelegramOnDownload;
    final bool notifyGuardrail =
        _draftNotifyGuardrail ?? vm.settings.notifyTelegramOnGuardrail;
    final bool notifyAi =
        _draftNotifyAiAction ?? vm.settings.notifyTelegramOnAiAction;
    final int cooldown =
        _draftCooldownSeconds ?? vm.settings.telegramAlertCooldownSeconds;

    return AdminSectionCard(
      key: const Key('telegram_alerts_config_card'),
      title: 'Alertas de Actividad en Telegram',
      subtitle:
          'Configura qué eventos en tiempo real de tus webs públicas disparan un aviso en tu bot de Telegram (con cooldown anti-spam).',
      icon: Icons.notifications_active_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SwitchListTile(
            key: const Key('switch_notify_download'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Notificar descargas (PDF, .tex y archivos)'),
            value: notifyDownload,
            onChanged: (bool val) =>
                setState(() => _draftNotifyDownload = val),
          ),
          SwitchListTile(
            key: const Key('switch_notify_guardrail'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Notificar bloqueos de guardrail / inyecciones'),
            value: notifyGuardrail,
            onChanged: (bool val) =>
                setState(() => _draftNotifyGuardrail = val),
          ),
          SwitchListTile(
            key: const Key('switch_notify_ai_action'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Notificar cada uso de IA en webs públicas'),
            value: notifyAi,
            onChanged: (bool val) =>
                setState(() => _draftNotifyAiAction = val),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 240,
                child: DropdownButtonFormField<int>(
                  key: const Key('telegram_cooldown_dropdown'),
                  value: <int>{30, 120, 300, 600}.contains(cooldown)
                      ? cooldown
                      : 120,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cooldown anti-spam',
                    isDense: true,
                  ),
                  items: const <DropdownMenuItem<int>>[
                    DropdownMenuItem<int>(
                      value: 30,
                      child: Text(
                        '30 segundos',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<int>(
                      value: 120,
                      child: Text(
                        '2 minutos',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<int>(
                      value: 300,
                      child: Text(
                        '5 minutos',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem<int>(
                      value: 600,
                      child: Text(
                        '10 minutos',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (int? val) {
                    if (val != null) {
                      setState(() => _draftCooldownSeconds = val);
                    }
                  },
                ),
              ),
              FilledButton.icon(
                key: const Key('save_telegram_alerts_button'),
                onPressed: vm.isSavingAlerts
                    ? null
                    : () => vm.saveTelegramAlertPreferences(
                          notifyOnDownload: notifyDownload,
                          notifyOnGuardrail: notifyGuardrail,
                          notifyOnAiAction: notifyAi,
                          cooldownSeconds: cooldown,
                        ),
                icon: const Icon(Icons.save_outlined, size: 16),
                label: Text(
                  vm.isSavingAlerts
                      ? 'Guardando...'
                      : 'Guardar preferencias de alertas',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaCards(HealthResponse health) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final bool wide = box.maxWidth >= 760;
        final Widget controlCard = _QuotaPlaneCard(
          title: 'Plano de Control (Admin Studio)',
          subtitle: 'Cuota privada · /plan, /build, /sync',
          snapshot: health.controlPlaneQuota,
          accent: AdminColors.primarySoft,
        );
        final Widget dataCard = _QuotaPlaneCard(
          title: 'Plano de Datos (Visitantes Públicos)',
          subtitle: 'Cuota aislada · Rate Limit HTTP 429 + Caché SHA-256',
          snapshot: health.dataPlaneQuota,
          accent: AdminColors.accent,
        );
        if (wide) {
          return Row(
            children: <Widget>[
              Expanded(child: controlCard),
              const SizedBox(width: 16),
              Expanded(child: dataCard),
            ],
          );
        }
        return Column(
          children: <Widget>[
            controlCard,
            const SizedBox(height: 16),
            dataCard,
          ],
        );
      },
    );
  }

  Widget _buildProvidersCard(HealthResponse health) {
    return AdminSectionCard(
      title: 'Salud de Motores IA y Circuit Breakers',
      icon: Icons.memory_outlined,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          AdminTagChip(
            label: health.useVertexAi
                ? 'Vertex AI Activo'
                : 'Google AI Studio Free Tier',
            color: AdminColors.primarySoft,
          ),
          AdminTagChip(
            label: 'Entorno: ${health.environment}',
            color: AdminColors.accent,
          ),
        ],
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: health.providers.map((ProviderHealthStatus p) {
          final Color statusColor = p.circuitOpen
              ? AdminColors.danger
              : (p.configured ? AdminColors.accent : AdminColors.warning);
          return Container(
            width: 225,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AdminColors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: statusColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  p.providerId,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_tierLabel(p.systemTier)} · ${p.configured ? "Configurado" : "Sin clave / Fallback"}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AdminColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                AdminTagChip(
                  label: p.circuitOpen
                      ? 'CIRCUITO ABIERTO (${p.consecutiveFailures})'
                      : 'Cerrado (${p.consecutiveFailures} fallos)',
                  color: statusColor,
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildChaosCard(MonitoringViewModel vm) {
    return AdminSectionCard(
      title: 'Chaos Engineering & Verificación de Alertas Telegram',
      subtitle:
          'Dispara un error HTTP 500 controlado en /api/v1/admin/chaos/trigger-500 para validar Cloud Monitoring y el envío al bot de Telegram.',
      icon: Icons.warning_amber_rounded,
      iconColor: AdminColors.danger,
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 340,
            child: TextField(
              key: const Key('chaos_reason_field'),
              controller: _chaosReasonController,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: null,
              decoration: const InputDecoration(labelText: 'Motivo de prueba'),
            ),
          ),
          FilterChip(
            label: const Text('Notificar a Telegram'),
            selected: _notifyTelegram,
            onSelected: (bool v) => setState(() => _notifyTelegram = v),
          ),
          FilledButton.icon(
            key: const Key('chaos_trigger_button'),
            style: FilledButton.styleFrom(
              backgroundColor: AdminColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: vm.isLoading
                ? null
                : () => vm.triggerChaosAlert(
                      reason: _chaosReasonController.text,
                      notifyTelegram: _notifyTelegram,
                    ),
            icon: const Icon(Icons.bolt),
            label: const Text('Probar Alerta Telegram (HTTP 500)'),
          ),
        ],
      ),
    );
  }
}

class _QuotaPlaneCard extends StatelessWidget {
  const _QuotaPlaneCard({
    required this.title,
    required this.subtitle,
    required this.snapshot,
    required this.accent,
  });

  final String title;
  final String subtitle;
  final QuotaPlaneSnapshot snapshot;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                _MetricPill(label: 'Peticiones', value: '${snapshot.totalRequests}'),
                _MetricPill(
                    label: 'Cache Hits (0 tok)', value: '${snapshot.cacheHits}'),
                _MetricPill(
                  label: 'HTTP 429 Bloqueadas',
                  value: '${snapshot.rateLimitedRequests}',
                ),
                _MetricPill(
                    label: 'Input Tokens', value: '${snapshot.totalInputTokens}'),
                _MetricPill(
                    label: 'Output Tokens', value: '${snapshot.totalOutputTokens}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AdminColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AdminColors.textMuted),
          ),
        ],
      ),
    );
  }
}
