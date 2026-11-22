import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/monitoring_view_model.dart';

/// View 3: Isolated Control/Data plane quotas, provider health, ETag/SHA-256 sync, ZIP export, and Chaos testing.
class MonitoringDashboardView extends StatefulWidget {
  const MonitoringDashboardView({
    super.key,
    required this.viewModel,
  });

  final MonitoringViewModel viewModel;

  @override
  State<MonitoringDashboardView> createState() => _MonitoringDashboardViewState();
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final MonitoringViewModel vm = widget.viewModel;
        final HealthResponse? health = vm.health;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Dashboard Operativo, Cuotas y Exportación',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Monitorización estricta de Control Plane vs. Data Plane, Circuit Breakers, Sync ETag/SHA-256 y exportación .zip.',
                            style: TextStyle(color: AdminColors.textMuted),
                          ),
                        ],
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('refresh_dashboard_button'),
                        onPressed: vm.isLoading ? null : vm.refreshDashboard,
                        icon: const Icon(Icons.refresh),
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
                    _buildQuotaCards(context, health),
                    const SizedBox(height: 16),
                    _buildProvidersCard(context, health),
                    const SizedBox(height: 16),
                  ],
                  _buildManagedSitesCard(context, vm),
                  const SizedBox(height: 16),
                  if (vm.inspectedSpec != null) ...<Widget>[
                    _buildSpecPreviewCard(context, vm),
                    const SizedBox(height: 16),
                  ],
                  _buildChaosCard(context, vm),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuotaCards(BuildContext context, HealthResponse health) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final bool wide = box.maxWidth >= 760;
        final Widget controlCard = _QuotaPlaneCard(
          title: 'Plano de Control (Admin Flutter)',
          subtitle: 'Cuota privada · /plan, /build, /sync',
          snapshot: health.controlPlaneQuota,
          accent: AdminColors.primary,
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

  Widget _buildProvidersCard(BuildContext context, HealthResponse health) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                const Text(
                  'Proveedores IA & Estado Circuit Breaker',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                AdminTagChip(
                  label: health.useVertexAi
                      ? 'Vertex AI Activo'
                      : 'Google AI Studio Free Tier',
                  color: AdminColors.primary,
                ),
                AdminTagChip(
                  label: 'Entorno: ${health.environment}',
                  color: AdminColors.accent,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: health.providers.map((ProviderHealthStatus p) {
                final Color statusColor = p.circuitOpen
                    ? AdminColors.danger
                    : (p.configured ? AdminColors.accent : AdminColors.warning);
                return Container(
                  width: 225,
                  padding: const EdgeInsets.all(12),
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
                        '${p.systemTier} · ${p.configured ? "Configurado" : "Sin clave / Fallback"}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AdminColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        p.circuitOpen
                            ? 'CIRCUITO ABIERTO (${p.consecutiveFailures} fallos)'
                            : 'Circuito Cerrado (${p.consecutiveFailures} fallos)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildManagedSitesCard(BuildContext context, MonitoringViewModel vm) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Sitios Gestionados (${vm.sites.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            if (vm.sites.isEmpty)
              const Text(
                'Aún no hay sitios registrados.',
                style: TextStyle(color: AdminColors.textMuted),
              )
            else
              ...vm.sites.map((SiteSummary site) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AdminColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AdminColors.border),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            site.siteTitle,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: <Widget>[
                              AdminTagChip(
                                label: site.status.value,
                                color: site.status == SiteStatus.published
                                    ? AdminColors.accent
                                    : AdminColors.warning,
                              ),
                              AdminTagChip(
                                label: 'tema: ${site.theme.value}',
                                color: AdminColors.primary,
                              ),
                              AdminTagChip(
                                label:
                                    '${site.subdomain}.tudominio.com · \$${site.estimatedMonthlyCostUsd.toStringAsFixed(2)}/mes',
                                color: AdminColors.textMuted,
                              ),
                            ],
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            key: Key('sync_site_${site.siteId}'),
                            onPressed: vm.isLoading
                                ? null
                                : () => vm.syncSite(site.siteId),
                            icon: const Icon(Icons.sync, size: 16),
                            label: const Text('Sync ETag/SHA-256'),
                          ),
                          OutlinedButton.icon(
                            key: Key('spec_site_${site.siteId}'),
                            onPressed: () => vm.inspectSpec(site.siteId),
                            icon: const Icon(Icons.code, size: 16),
                            label: const Text('Ver SiteSpec'),
                          ),
                          FilledButton.tonalIcon(
                            key: Key('export_zip_${site.siteId}'),
                            onPressed: () => vm.exportSiteZip(site.siteId),
                            icon: const Icon(Icons.archive_outlined, size: 16),
                            label: const Text('Exportar .zip'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecPreviewCard(BuildContext context, MonitoringViewModel vm) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Inspector SiteSpec JSON · ${vm.inspectedSpec!.siteId}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: vm.clearInspectedSpec,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 280),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminColors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  vm.formattedInspectedSpec,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChaosCard(BuildContext context, MonitoringViewModel vm) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.warning_amber_rounded, color: AdminColors.danger),
                SizedBox(width: 8),
                Text(
                  'Chaos Engineering & Verificación de Alertas Telegram',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Dispara un error HTTP 500 controlado en /api/v1/admin/chaos/trigger-500 para validar Cloud Monitoring y el envío inmediato al bot de Telegram.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: 340,
                  child: TextField(
                    key: const Key('chaos_reason_field'),
                    controller: _chaosReasonController,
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
          ],
        ),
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
                _MetricPill(label: 'Cache Hits (0 tok)', value: '${snapshot.cacheHits}'),
                _MetricPill(
                  label: 'HTTP 429 Bloqueadas',
                  value: '${snapshot.rateLimitedRequests}',
                ),
                _MetricPill(label: 'Input Tokens', value: '${snapshot.totalInputTokens}'),
                _MetricPill(label: 'Output Tokens', value: '${snapshot.totalOutputTokens}'),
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
        border: Border.all(color: AdminColors.border),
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
