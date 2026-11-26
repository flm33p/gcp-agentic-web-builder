import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/monitoring_view_model.dart';

/// View 4 (`Monitor`): Isolated Control/Data plane quotas, provider health, and Chaos testing.
/// Site management lives in the dedicated `Mis Sitios Web` tab.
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final MonitoringViewModel vm = widget.viewModel;
        final HealthResponse? health = vm.health;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminPageHeader(
                    title: 'Monitor Operativo y Resiliencia',
                    subtitle:
                        'Telemetría estrictamente aislada entre Plano de Control (Admin) y Plano de Datos (Visitantes), estado de Circuit Breakers y Chaos Engineering.',
                    actions: <Widget>[
                      FilledButton.tonalIcon(
                        key: const Key('refresh_dashboard_button'),
                        onPressed: vm.isLoading ? null : vm.refreshDashboard,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Actualizar Métricas'),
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
