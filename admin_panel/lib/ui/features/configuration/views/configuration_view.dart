import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../../data/repositories/admin_repository.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
import '../view_models/configuration_view_model.dart';

/// 4-Section Control Plane Configuration View:
/// 1) Inferencia para Creación, 2) Inferencia para Webs,
/// 3) Inferencia para Decisiones, 4) Integraciones Opcionales (GitHub + Telegram).
class ConfigurationView extends StatefulWidget {
  const ConfigurationView({
    super.key,
    required this.viewModel,
  });

  final ConfigurationViewModel viewModel;

  @override
  State<ConfigurationView> createState() => _ConfigurationViewState();
}

class _ConfigurationViewState extends State<ConfigurationView> {
  final MaskedSecretController _githubTokenController =
      MaskedSecretController();
  int? _githubExpiryDays;

  final MaskedSecretController _telegramBotTokenController =
      MaskedSecretController();
  final TextEditingController _telegramChatIdController =
      TextEditingController();
  int? _telegramExpiryDays;
  final TextEditingController _passkeyLabelController =
      TextEditingController();

  final TextEditingController _maxTotalTokensController =
      TextEditingController();
  final TextEditingController _maxOutputTokensController =
      TextEditingController();
  final TextEditingController _maxDurationSecondsController =
      TextEditingController();
  final TextEditingController _streamSliceMaxSecondsController =
      TextEditingController();
  final TextEditingController _maxRepairAttemptsController =
      TextEditingController();
  final TextEditingController _requestTimeoutSecondsController =
      TextEditingController();
  final TextEditingController _streamInactivityTimeoutSecondsController =
      TextEditingController();
  final TextEditingController _legalOwnerNameController =
      TextEditingController();
  final TextEditingController _legalContactEmailController =
      TextEditingController();
  final TextEditingController _grafanaDashboardUrlController =
      TextEditingController();
  final TextEditingController _gcpLogsExplorerUrlController =
      TextEditingController();
  AdminSettingsPayload? _lastSyncedSettings;

  @override
  void initState() {
    super.initState();
    _syncLimitControllers(widget.viewModel.settings);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.viewModel.loadSettings();
    });
  }

  void _syncLimitControllers(AdminSettingsPayload s) {
    if (identical(_lastSyncedSettings, s)) {
      return;
    }
    _lastSyncedSettings = s;
    _maxTotalTokensController.text = '${s.harnessMaxTotalTokens}';
    _maxOutputTokensController.text =
        s.harnessMaxOutputTokens == null ? '' : '${s.harnessMaxOutputTokens}';
    _maxDurationSecondsController.text = '${s.harnessMaxDurationSeconds}';
    _streamSliceMaxSecondsController.text = '${s.harnessStreamSliceMaxSeconds}';
    _maxRepairAttemptsController.text = '${s.harnessMaxRepairAttempts}';
    _requestTimeoutSecondsController.text =
        s.requestTimeoutSeconds.toStringAsFixed(0);
    _streamInactivityTimeoutSecondsController.text =
        s.controlPlaneStreamInactivityTimeoutSeconds.toStringAsFixed(0);
    _legalOwnerNameController.text = s.legalOwnerName;
    _legalContactEmailController.text = s.legalContactEmail;
    _grafanaDashboardUrlController.text = s.grafanaDashboardUrl;
    _gcpLogsExplorerUrlController.text = s.gcpLogsExplorerUrl;
  }

  @override
  void dispose() {
    _githubTokenController.dispose();
    _telegramBotTokenController.dispose();
    _telegramChatIdController.dispose();
    _passkeyLabelController.dispose();
    _maxTotalTokensController.dispose();
    _maxOutputTokensController.dispose();
    _maxDurationSecondsController.dispose();
    _streamSliceMaxSecondsController.dispose();
    _maxRepairAttemptsController.dispose();
    _requestTimeoutSecondsController.dispose();
    _streamInactivityTimeoutSecondsController.dispose();
    _legalOwnerNameController.dispose();
    _legalContactEmailController.dispose();
    _grafanaDashboardUrlController.dispose();
    _gcpLogsExplorerUrlController.dispose();
    super.dispose();
  }

  DateTime? _computeExpiresAt(int? days) {
    if (days == null) {
      return null;
    }
    return DateTime.now().toUtc().add(Duration(days: days));
  }

  Future<void> _openConnectionDialog({
    required ConnectionRole role,
    InferenceConnectionItem? existing,
  }) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return _ConnectionEditorDialog(
          viewModel: widget.viewModel,
          role: role,
          existing: existing,
        );
      },
    );
    if (saved == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _saveGithubToken() async {
    final bool ok = await widget.viewModel.upsertSecret(
      secretKey: SecretProviderKey.githubToken,
      rawSecretValue: _githubTokenController.text,
      expiresAt: _computeExpiresAt(_githubExpiryDays),
    );
    if (ok && mounted) {
      _githubTokenController.clear();
    }
  }

  Future<void> _saveTelegram() async {
    final bool ok = await widget.viewModel.upsertTelegram(
      botToken: _telegramBotTokenController.text,
      chatId: _telegramChatIdController.text,
      expiresAt: _computeExpiresAt(_telegramExpiryDays),
    );
    if (ok && mounted) {
      _telegramBotTokenController.clear();
      _telegramChatIdController.clear();
    }
  }

  Future<void> _addPasskey() async {
    final bool ok = await widget.viewModel.registerPasskey(
      label: _passkeyLabelController.text,
    );
    if (ok && mounted) {
      _passkeyLabelController.clear();
    }
  }

  Future<void> _saveRuntimeLimits() async {
    final int? maxTotalTokens =
        int.tryParse(_maxTotalTokensController.text.trim());
    final String rawMaxOutput = _maxOutputTokensController.text.trim();
    final int? maxOutputTokens =
        rawMaxOutput.isEmpty ? null : int.tryParse(rawMaxOutput);
    final int? maxDuration =
        int.tryParse(_maxDurationSecondsController.text.trim());
    final int? sliceMax =
        int.tryParse(_streamSliceMaxSecondsController.text.trim());
    final int? maxRepairs =
        int.tryParse(_maxRepairAttemptsController.text.trim());
    final double? reqTimeout = double.tryParse(
        _requestTimeoutSecondsController.text.trim().replaceAll(',', '.'));
    final double? inactivityTimeout = double.tryParse(
        _streamInactivityTimeoutSecondsController.text
            .trim()
            .replaceAll(',', '.'));

    if (maxTotalTokens == null ||
        (rawMaxOutput.isNotEmpty && maxOutputTokens == null) ||
        maxDuration == null ||
        sliceMax == null ||
        maxRepairs == null ||
        reqTimeout == null ||
        inactivityTimeout == null) {
      await widget.viewModel.saveRuntimeLimits(
        harnessMaxTotalTokens: maxTotalTokens ?? -1,
        harnessMaxOutputTokens:
            rawMaxOutput.isNotEmpty && maxOutputTokens == null
                ? -1
                : maxOutputTokens,
        harnessMaxDurationSeconds: maxDuration ?? -1,
        harnessStreamSliceMaxSeconds: sliceMax ?? -1,
        harnessMaxRepairAttempts: maxRepairs ?? -1,
        requestTimeoutSeconds: reqTimeout ?? -1,
        streamInactivityTimeoutSeconds: inactivityTimeout ?? -1,
      );
      return;
    }

    await widget.viewModel.saveRuntimeLimits(
      harnessMaxTotalTokens: maxTotalTokens,
      harnessMaxOutputTokens: maxOutputTokens,
      harnessMaxDurationSeconds: maxDuration,
      harnessStreamSliceMaxSeconds: sliceMax,
      harnessMaxRepairAttempts: maxRepairs,
      requestTimeoutSeconds: reqTimeout,
      streamInactivityTimeoutSeconds: inactivityTimeout,
    );
  }

  Future<void> _saveLegalAndObservability() async {
    await widget.viewModel.saveLegalAndObservability(
      legalOwnerName: _legalOwnerNameController.text,
      legalContactEmail: _legalContactEmailController.text,
      grafanaDashboardUrl: _grafanaDashboardUrlController.text,
      gcpLogsExplorerUrl: _gcpLogsExplorerUrlController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final ConfigurationViewModel vm = widget.viewModel;
        _syncLimitControllers(vm.settings);
        final CapabilityReadiness r = vm.readiness;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminPageHeader(
                    title: 'Configuración y Conexiones de IA',
                    subtitle:
                        'Sin valores por defecto ni claves enmascaradas. Añade conexiones independientes con nombre único para Creación, Webs y Decisiones cifradas con AES-256-GCM en Firestore.',
                    actions: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('config_reload_button'),
                        onPressed: vm.isLoading ? null : vm.loadSettings,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Recargar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildReadinessOverview(r),
                  const SizedBox(height: 16),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.header,
                    key: Key(
                      vm.feedbackFor(ConfigFeedbackSection.header)?.severity ==
                              FeedbackSeverity.error
                          ? 'config_error_banner'
                          : 'config_status_banner',
                    ),
                  ),
                  _buildRoleConnectionsCard(
                    key: const Key('config_role_card_creation'),
                    vm: vm,
                    role: ConnectionRole.creation,
                    title: '1. Inferencia para Creación',
                    subtitle:
                        'Planificación (/plan), construcción (/build) y redacción inicial. Totalmente aislada de la cuota de visitantes.',
                    icon: Icons.architecture_outlined,
                    addButtonKey: const Key('add_connection_creation'),
                  ),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.creation,
                    key: const Key('config_feedback_creation'),
                    topSpacing: 10,
                  ),
                  const SizedBox(height: 16),
                  _buildRoleConnectionsCard(
                    key: const Key('config_role_card_web'),
                    vm: vm,
                    role: ConnectionRole.web,
                    title: '2. Inferencia para Webs',
                    subtitle:
                        'Embeddings RAG y síntesis generativa en tiempo de visita pública. Puede usar otra API key o endpoint distinto a Creación.',
                    icon: Icons.public_outlined,
                    addButtonKey: const Key('add_connection_web'),
                  ),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.web,
                    key: const Key('config_feedback_web'),
                    topSpacing: 10,
                  ),
                  const SizedBox(height: 16),
                  _buildRoleConnectionsCard(
                    key: const Key('config_role_card_decision'),
                    vm: vm,
                    role: ConnectionRole.decision,
                    title: '3. Inferencia para Decisiones',
                    subtitle:
                        'Evaluadores System 1 y guardarraíles semánticos opcionales (0 output tokens). Cloudflare Workers AI (Clef) solicita aquí su Account ID + Token en exclusiva.',
                    icon: Icons.speed_outlined,
                    addButtonKey: const Key('add_connection_decision'),
                  ),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.decision,
                    key: const Key('config_feedback_decision'),
                    topSpacing: 10,
                  ),
                  const SizedBox(height: 16),
                  _buildOptionalIntegrationsCard(vm),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.integrations,
                    key: const Key('config_feedback_integrations'),
                    topSpacing: 10,
                  ),
                  const SizedBox(height: 16),
                  _buildRuntimeLimitsCard(vm),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.limits,
                    key: const Key('config_feedback_limits'),
                    topSpacing: 10,
                  ),
                  const SizedBox(height: 16),
                  _buildLegalAndObservabilityCard(vm),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.legalObservability,
                    key: const Key('config_feedback_legal_observability'),
                    topSpacing: 10,
                  ),
                  const SizedBox(height: 16),
                  _buildPasskeysCard(vm),
                  _buildSectionFeedback(
                    vm,
                    ConfigFeedbackSection.passkeys,
                    key: const Key('config_feedback_passkeys'),
                    topSpacing: 10,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionFeedback(
    ConfigurationViewModel vm,
    ConfigFeedbackSection section, {
    required Key key,
    double topSpacing = 0,
  }) {
    final BlockFeedback? fb = vm.feedbackFor(section);
    if (fb == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: topSpacing, bottom: topSpacing == 0 ? 12 : 0),
      child: ContextualFeedbackBanner(
        key: key,
        feedback: fb,
        onDismiss: () => vm.clearSectionFeedback(section),
      ),
    );
  }

  Widget _buildReadinessOverview(CapabilityReadiness r) {
    return AdminAccentFrame(
      borderColor: AdminColors.of(context).border,
      backgroundColor: AdminColors.of(context).surface,
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          AdminTagChip(
            label:
                'Creación: ${r.creationConnectionsCount} (${r.creationReady ? "Lista" : "Sin conexión"})',
            color: r.creationReady ? AdminColors.of(context).accent : AdminColors.of(context).warning,
            icon: Icons.architecture_outlined,
          ),
          AdminTagChip(
            label:
                'Webs: ${r.webConnectionsCount} (${r.webReady ? "Lista" : "Opcional / Sin conexión"})',
            color: r.webReady ? AdminColors.of(context).accent : AdminColors.of(context).textMuted,
            icon: Icons.public_outlined,
          ),
          AdminTagChip(
            label:
                'Decisiones: ${r.decisionConnectionsCount} (${r.decisionReady ? "Lista" : "Sin conexión"})',
            color: r.decisionReady ? AdminColors.of(context).accent : AdminColors.of(context).textMuted,
            icon: Icons.speed_outlined,
          ),
          AdminTagChip(
            label:
                'GitHub Token: ${r.githubReady ? "Configurado" : "Público 60 req/h"}',
            color: r.githubReady ? AdminColors.of(context).accent : AdminColors.of(context).textMuted,
            icon: Icons.code_outlined,
          ),
          AdminTagChip(
            label:
                'Telegram: ${r.telegramReady ? "Activo" : "Opcional"}',
            color: r.telegramReady ? AdminColors.of(context).accent : AdminColors.of(context).textMuted,
            icon: Icons.notifications_active_outlined,
          ),
        ],
      ),
    );
  }

  Widget _buildRoleConnectionsCard({
    required Key key,
    required ConfigurationViewModel vm,
    required ConnectionRole role,
    required String title,
    required String subtitle,
    required IconData icon,
    required Key addButtonKey,
  }) {
    final List<InferenceConnectionItem> list = vm.connectionsFor(role);

    return AdminSectionCard(
      key: key,
      title: title,
      subtitle: subtitle,
      icon: icon,
      headerTrailing: FilledButton.icon(
        key: addButtonKey,
        onPressed: vm.isLoading
            ? null
            : () => _openConnectionDialog(role: role),
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Añadir conexión'),
      ),
      child: list.isEmpty
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AdminColors.of(context).surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.of(context).borderSubtle),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.info_outline,
                    size: 18,
                    color: AdminColors.of(context).textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No hay conexiones guardadas en esta sección. Pulsa "Añadir conexión" para registrar tu endpoint, API key y modelo.',
                      style: TextStyle(
                        color: AdminColors.of(context).textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Column(
              children: list.map((InferenceConnectionItem conn) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildConnectionTile(vm, conn),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildConnectionTile(
    ConfigurationViewModel vm,
    InferenceConnectionItem conn,
  ) {
    final String provLabel = AdminRepository.providerDisplayName(conn.provider);
    final Color stateColor =
        conn.configured ? AdminColors.of(context).accent : AdminColors.of(context).warning;

    return Container(
      key: Key('connection_item_${conn.connectionId}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: conn.configured
              ? AdminColors.of(context).border
              : AdminColors.of(context).warning.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      conn.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AdminColors.of(context).textPrimary,
                      ),
                    ),
                    AdminTagChip(
                      label: provLabel,
                      color: AdminColors.of(context).primarySoft,
                    ),
                    AdminTagChip(
                      label: conn.configured ? 'Configurada' : 'Incompleta',
                      color: stateColor,
                    ),
                    if (conn.reasoningEffort != null)
                      AdminTagChip(
                        label: 'Esfuerzo: ${conn.reasoningEffort!.value}',
                        color: AdminColors.of(context).textSecondary,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: <Widget>[
                    Text(
                      'Modelo: ${conn.modelName}',
                      style: TextStyle(
                        color: AdminColors.of(context).textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (conn.endpointUrl != null &&
                        conn.endpointUrl!.trim().isNotEmpty)
                      Text(
                        'Endpoint: ${conn.endpointUrl}',
                        style: TextStyle(
                          color: AdminColors.of(context).textMuted,
                          fontSize: 12,
                        ),
                      ),
                    if (conn.hasApiKey)
                      Text(
                        'Secreto cifrado en bóveda AES-256-GCM',
                        style: TextStyle(
                          color: AdminColors.of(context).accent,
                          fontSize: 12,
                        ),
                      ),
                    if (!conn.configured &&
                        conn.missingRequirements.isNotEmpty)
                      Text(
                        'Falta: ${conn.missingRequirements.join(", ")}',
                        style: TextStyle(
                          color: AdminColors.of(context).warning,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            key: Key('edit_connection_${conn.connectionId}'),
            onPressed: vm.isLoading
                ? null
                : () => _openConnectionDialog(
                      role: conn.role,
                      existing: conn,
                    ),
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: const Text('Editar'),
          ),
          const SizedBox(width: 6),
          AdminDangerIconButton(
            key: Key('delete_connection_${conn.connectionId}'),
            tooltip: 'Eliminar conexión',
            onPressed: vm.isLoading ? null : () => vm.deleteConnection(conn),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionalIntegrationsCard(ConfigurationViewModel vm) {
    final SecretStatusItem ghStatus =
        vm.statusFor(SecretProviderKey.githubToken);
    final SecretStatusItem botStatus =
        vm.statusFor(SecretProviderKey.telegramBotToken);
    final SecretStatusItem chatStatus =
        vm.statusFor(SecretProviderKey.telegramChatId);

    return AdminSectionCard(
      key: const Key('config_integrations_card'),
      title: '4. Integraciones Opcionales',
      subtitle:
          'Opcionales para el funcionamiento base: ingesta GitHub avanzada y alertas operativas a Telegram.',
      icon: Icons.extension_outlined,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool twoCols = constraints.maxWidth >= 820;

          final Widget githubCard = Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AdminColors.of(context).surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.of(context).border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.code_outlined,
                      size: 18,
                      color: AdminColors.of(context).primarySoft,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'GitHub Token (Opcional)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    AdminTagChip(
                      label: vm.githubConfigured ? 'Configurada' : 'Opcional',
                      color: vm.githubConfigured
                          ? AdminColors.of(context).accent
                          : AdminColors.of(context).textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Solo necesario para leer repositorios privados o superar el límite anónimo de 60 req/h. Para repos públicos puedes dejarlo vacío.',
                  style: TextStyle(
                    color: AdminColors.of(context).textMuted,
                    fontSize: 12,
                  ),
                ),
                if (ghStatus.fingerprintSha256.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Huella SHA-256: ${ghStatus.fingerprintSha256}',
                    style: TextStyle(
                      color: AdminColors.of(context).textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                AdminSecretTextField(
                  fieldKey: const Key('github_token_input'),
                  controller: _githubTokenController,
                  labelText: vm.githubConfigured
                      ? 'Nuevo GitHub PAT (reemplazar)'
                      : 'GitHub Personal Access Token',
                  hintText: 'ghp_... o github_pat_...',
                ),
                const SizedBox(height: 10),
                AdminLabeledDropdown<int?>(
                  key: const Key('github_expiry_dropdown'),
                  labelText: 'Caducidad',
                  value: _githubExpiryDays,
                  items: const <DropdownMenuItem<int?>>[
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Sin fecha de expiración'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 30,
                      child: Text('30 días'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 90,
                      child: Text('90 días'),
                    ),
                  ],
                  onChanged: (int? v) => setState(() => _githubExpiryDays = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      key: const Key('github_save_button'),
                      onPressed: vm.isLoading ? null : _saveGithubToken,
                      icon: const Icon(Icons.lock_outline, size: 16),
                      label: const Text('Guardar Token'),
                    ),
                    if (vm.githubConfigured)
                      OutlinedButton.icon(
                        key: const Key('github_delete_button'),
                        onPressed: vm.isLoading
                            ? null
                            : () => vm.deleteSecret(
                                  SecretProviderKey.githubToken,
                                ),
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Purgar'),
                      ),
                  ],
                ),
              ],
            ),
          );

          final Widget telegramCard = Container(
            key: const Key('telegram_unified_card'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AdminColors.of(context).surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.of(context).border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.send_outlined,
                      size: 18,
                      color: AdminColors.of(context).accent,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Telegram (Auditoría MCP & Alertas)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    AdminTagChip(
                      label: vm.telegramConfigured
                          ? 'Configurada'
                          : (vm.telegramBotConfigured ||
                                  vm.telegramChatConfigured)
                              ? 'Parcial'
                              : 'Opcional',
                      color: vm.telegramConfigured
                          ? AdminColors.of(context).accent
                          : (vm.telegramBotConfigured ||
                                  vm.telegramChatConfigured)
                              ? AdminColors.of(context).warning
                              : AdminColors.of(context).textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Unifica Bot Token y Chat ID en un único bloque. Notifica publicaciones /build, llamadas MCP y fallos Chaos 500.',
                  style: TextStyle(
                    color: AdminColors.of(context).textMuted,
                    fontSize: 12,
                  ),
                ),
                if (botStatus.configured || chatStatus.configured) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Bot Token: ${botStatus.configured ? "Cifrado" : "Falta"} · Chat ID: ${chatStatus.configured ? "Cifrado" : "Falta"}',
                    style: TextStyle(
                      color: AdminColors.of(context).textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                AdminSecretTextField(
                  fieldKey: const Key('telegram_bot_token_input'),
                  controller: _telegramBotTokenController,
                  labelText: vm.telegramBotConfigured
                      ? 'Bot Token (dejar vacío para conservar)'
                      : 'Telegram Bot Token',
                  hintText: '123456:ABC-DEF...',
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('telegram_chat_id_input'),
                  controller: _telegramChatIdController,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: null,
                  decoration: InputDecoration(
                    labelText: vm.telegramChatConfigured
                        ? 'Chat ID (dejar vacío para conservar)'
                        : 'Telegram Chat ID',
                    hintText: '-100123456789',
                  ),
                ),
                const SizedBox(height: 10),
                AdminLabeledDropdown<int?>(
                  key: const Key('telegram_expiry_dropdown'),
                  labelText: 'Caducidad',
                  value: _telegramExpiryDays,
                  items: const <DropdownMenuItem<int?>>[
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Sin fecha de expiración'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 30,
                      child: Text('30 días'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 90,
                      child: Text('90 días'),
                    ),
                  ],
                  onChanged: (int? v) =>
                      setState(() => _telegramExpiryDays = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      key: const Key('telegram_save_button'),
                      onPressed: vm.isLoading ? null : _saveTelegram,
                      icon: const Icon(Icons.lock_outline, size: 16),
                      label: const Text('Guardar Telegram'),
                    ),
                    if (vm.telegramBotConfigured || vm.telegramChatConfigured)
                      OutlinedButton.icon(
                        key: const Key('telegram_delete_button'),
                        onPressed:
                            vm.isLoading ? null : vm.deleteTelegram,
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Eliminar Telegram'),
                      ),
                  ],
                ),
              ],
            ),
          );

          if (twoCols) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: githubCard),
                const SizedBox(width: 16),
                Expanded(child: telegramCard),
              ],
            );
          }
          return Column(
            children: <Widget>[
              githubCard,
              const SizedBox(height: 16),
              telegramCard,
            ],
          );
        },
      ),
    );
  }

  Widget _buildRuntimeLimitsCard(ConfigurationViewModel vm) {
    return AdminSectionCard(
      key: const Key('config_runtime_limits_card'),
      title: '5. Límites de Tokens y Tiempos',
      subtitle:
          'Variables globales del Harness y Gateways aplicadas al instante en Firestore (sin redeploy). Cloud Run soporta hasta 1.800s por petición y el auto-resume por tramos SSE enlaza ejecuciones más largas automáticamente.',
      icon: Icons.tune_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: <Widget>[
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_max_total_tokens_input'),
                  controller: _maxTotalTokensController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Máx. tokens totales (Harness)',
                    helperText: '4.000 – 2.000.000 tokens acumulados',
                    prefixIcon: Icon(Icons.token_outlined),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_max_output_tokens_input'),
                  controller: _maxOutputTokensController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Máx. tokens salida / llamada',
                    hintText: 'Vacío = Auto por paso',
                    helperText: 'Vacío o 1.024 – 65.536 (ej. 16384 / 32768)',
                    prefixIcon: Icon(Icons.output_outlined),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_max_duration_seconds_input'),
                  controller: _maxDurationSecondsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Duración máxima total (s)',
                    helperText: '30 – 3.600 s (acumulada entre tramos)',
                    prefixIcon: Icon(Icons.timer_outlined),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_stream_slice_seconds_input'),
                  controller: _streamSliceMaxSecondsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Ventana tramo SSE / auto-resume (s)',
                    helperText: '60 – 1.500 s antes de relevo limpio',
                    prefixIcon: Icon(Icons.sync_alt),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_max_repair_attempts_input'),
                  controller: _maxRepairAttemptsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Reparaciones JSON máx.',
                    helperText: '0 – 5 reintentos por llamada',
                    prefixIcon: Icon(Icons.healing_outlined),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_request_timeout_input'),
                  controller: _requestTimeoutSecondsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Timeout HTTP general (s)',
                    helperText: '5 – 600 s para peticiones síncronas',
                    prefixIcon: Icon(Icons.http_outlined),
                  ),
                ),
              ),
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('limits_stream_inactivity_timeout_input'),
                  controller: _streamInactivityTimeoutSecondsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Timeout inactividad stream (s)',
                    helperText: '15 – 900 s esperando tokens/thinking',
                    prefixIcon: Icon(Icons.hourglass_bottom_outlined),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('save_runtime_limits_button'),
              onPressed: vm.isLoading ? null : _saveRuntimeLimits,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Guardar Límites'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegalAndObservabilityCard(ConfigurationViewModel vm) {
    return AdminSectionCard(
      key: const Key('config_legal_observability_card'),
      title: '6. Privacidad, Aviso Legal y Observabilidad',
      subtitle:
          'Titular/contacto opcional mostrado en el modal de Privacidad de tus webs públicas y enlaces directos a Grafana Cloud / GCP Cloud Logging en Monitor.',
      icon: Icons.gavel_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              SizedBox(
                width: 280,
                child: TextField(
                  key: const Key('config_legal_owner_input'),
                  controller: _legalOwnerNameController,
                  decoration: const InputDecoration(
                    labelText: 'Titular / Alias público (opcional)',
                    hintText: 'Ej. Nombre o portfolio',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
              ),
              SizedBox(
                width: 280,
                child: TextField(
                  key: const Key('config_legal_email_input'),
                  controller: _legalContactEmailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email de contacto RGPD (opcional)',
                    hintText: 'contacto@tudominio.com',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
              ),
              SizedBox(
                width: 340,
                child: TextField(
                  key: const Key('config_grafana_url_input'),
                  controller: _grafanaDashboardUrlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'URL Dashboard Grafana Cloud (opcional)',
                    hintText: 'https://tu-org.grafana.net/d/...',
                    prefixIcon: Icon(Icons.bar_chart_rounded),
                  ),
                ),
              ),
              SizedBox(
                width: 340,
                child: TextField(
                  key: const Key('config_gcp_logs_url_input'),
                  controller: _gcpLogsExplorerUrlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'URL GCP Logs Explorer (opcional)',
                    hintText: 'https://console.cloud.google.com/logs/query...',
                    prefixIcon: Icon(Icons.cloud_outlined),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('save_legal_observability_button'),
              onPressed: vm.isLoading ? null : _saveLegalAndObservability,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Guardar Privacidad y Observabilidad'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPasskeysCard(ConfigurationViewModel vm) {
    return AdminSectionCard(
      key: const Key('config_passkeys_card'),
      title: '7. Acceso con Passkeys',
      subtitle:
          'Inicia sesión en studio sin depender de Google usando huella, Face ID o llave de seguridad.',
      icon: Icons.fingerprint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('config_passkey_label_input'),
                  controller: _passkeyLabelController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del dispositivo (opcional)',
                    hintText: 'Ej. MacBook Touch ID o Llave USB',
                    prefixIcon: Icon(Icons.devices_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                key: const Key('config_add_passkey_button'),
                onPressed: (vm.isManagingPasskey || !vm.passkeySupported)
                    ? null
                    : _addPasskey,
                icon: vm.isManagingPasskey
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.fingerprint, size: 18),
                label: Text(
                  vm.isManagingPasskey ? 'Registrando...' : 'Añadir passkey',
                ),
              ),
            ],
          ),
          if (!vm.passkeySupported) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              'Disponible en navegadores web compatibles con WebAuthn.',
              style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12),
            ),
          ],
          if (vm.passkeys.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            for (final PasskeyItem item in vm.passkeys) ...<Widget>[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AdminColors.of(context).surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.of(context).border),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: AdminColors.of(context).accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.lastUsedAt != null
                                ? '${item.email} · Último uso: ${item.lastUsedAt!.toLocal().toString().split('.').first}'
                                : '${item.email} · Creada: ${item.createdAt.toLocal().toString().split('.').first}',
                            style: TextStyle(
                              color: AdminColors.of(context).textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AdminDangerIconButton(
                      key: Key('delete_passkey_${item.passkeyId}'),
                      tooltip: 'Revocar passkey',
                      onPressed: vm.isManagingPasskey
                          ? null
                          : () => vm.deletePasskey(item.passkeyId),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ConnectionEditorDialog extends StatefulWidget {
  const _ConnectionEditorDialog({
    required this.viewModel,
    required this.role,
    this.existing,
  });

  final ConfigurationViewModel viewModel;
  final ConnectionRole role;
  final InferenceConnectionItem? existing;

  @override
  State<_ConnectionEditorDialog> createState() =>
      _ConnectionEditorDialogState();
}

class _ConnectionEditorDialogState extends State<_ConnectionEditorDialog> {
  late String _provider;
  late TextEditingController _nameController;
  late TextEditingController _endpointController;
  late MaskedSecretController _apiKeyController;
  late MaskedSecretController _cfAccountController;
  late TextEditingController _gcpProjectController;
  late TextEditingController _gcpRegionController;
  late TextEditingController _modelController;

  ReasoningEffort? _effort;
  int? _expiryDays;
  EndpointProbeResponse? _probeResult;
  bool _probing = false;
  bool _saving = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    final InferenceConnectionItem? ex = widget.existing;
    final List<RoleProviderOption> options =
        ConfigurationViewModel.providersForRole(widget.role);
    _provider = ex?.provider ?? options.first.id;
    _nameController = TextEditingController(text: ex?.name ?? '');
    _endpointController =
        TextEditingController(text: ex?.endpointUrl ?? '');
    _apiKeyController = MaskedSecretController();
    _cfAccountController = MaskedSecretController();
    _gcpProjectController =
        TextEditingController(text: ex?.gcpProjectId ?? '');
    _gcpRegionController = TextEditingController(text: ex?.gcpRegion ?? '');
    _modelController = TextEditingController(text: ex?.modelName ?? '');
    _effort = ex?.reasoningEffort;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _endpointController.dispose();
    _apiKeyController.dispose();
    _cfAccountController.dispose();
    _gcpProjectController.dispose();
    _gcpRegionController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  bool get _needsUrl =>
      _provider == 'ollama_local' ||
      _provider == 'byok_openai_compatible' ||
      _provider == 'jev_api';

  bool get _needsApiKey =>
      _provider == 'gemini_ai_studio' ||
      _provider == 'gemini_decisions' ||
      _provider == 'byok_openai_compatible' ||
      _provider == 'jev_api' ||
      _provider == 'cloudflare_clef';

  bool get _needsCloudflareAccount => _provider == 'cloudflare_clef';

  bool get _isVertex => _provider == 'vertex_ai';

  bool get _usesFixedAutomaticModel =>
      _provider == 'gemini_decisions' || _provider == 'calibrated_fallback';

  String get _fixedAutomaticModelId => _provider == 'gemini_decisions'
      ? 'gemini-decision-1'
      : 'calibrated-rubric-heuristic-v1';

  List<DiscoveredModelInfo> get _probedModels =>
      _probeResult?.models ?? const <DiscoveredModelInfo>[];

  List<ReasoningEffort> get _supportedEfforts {
    return widget.viewModel.supportedEffortsFor(
      provider: _provider,
      modelName: _modelController.text,
      probedModels: _probedModels,
    );
  }

  void _syncEffortWithSupported() {
    final List<ReasoningEffort> allowed = _supportedEfforts;
    if (allowed.isEmpty) {
      _effort = null;
    } else if (_effort != null && !allowed.contains(_effort)) {
      _effort = null;
    }
  }

  Future<void> _probeEndpoint() async {
    setState(() {
      _probing = true;
      _localError = null;
    });
    final EndpointProbeResponse? resp =
        await widget.viewModel.probeConnection(
      provider: _provider,
      role: widget.role,
      connectionId: widget.existing?.connectionId,
      endpointUrl: _needsUrl ? _endpointController.text : null,
      apiKeyOverride: _apiKeyController.text,
      cloudflareAccountId:
          _needsCloudflareAccount ? _cfAccountController.text : null,
      modelName: _modelController.text,
      reasoningEffort: _effort,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _probing = false;
      _probeResult = resp;
      if (resp != null &&
          resp.reachable &&
          resp.models.isNotEmpty &&
          _modelController.text.trim().isEmpty) {
        _modelController.text = resp.models.first.modelId;
      }
      _syncEffortWithSupported();
    });
  }

  Future<void> _submit() async {
    final String name = _nameController.text.trim();
    final String rawModel = _modelController.text.trim();
    final String model = _usesFixedAutomaticModel
        ? (rawModel.isEmpty ? _fixedAutomaticModelId : rawModel)
        : rawModel;
    if (name.isEmpty) {
      setState(() => _localError = 'Introduce un nombre único para la conexión.');
      return;
    }
    if (model.isEmpty) {
      setState(
        () => _localError =
            'Selecciona o escribe el ID de modelo que utilizará esta conexión.',
      );
      return;
    }

    _syncEffortWithSupported();
    final DateTime? expiresAt = _expiryDays == null
        ? null
        : DateTime.now().toUtc().add(Duration(days: _expiryDays!));
    final UpsertConnectionRequest req = UpsertConnectionRequest(
      name: name,
      role: widget.role,
      provider: _provider,
      endpointUrl:
          _needsUrl && _endpointController.text.trim().isNotEmpty
              ? _endpointController.text.trim()
              : null,
      modelName: model,
      reasoningEffort: _supportedEfforts.isEmpty ? null : _effort,
      apiKey: _apiKeyController.text.trim().isEmpty
          ? null
          : _apiKeyController.text.trim(),
      cloudflareAccountId:
          _needsCloudflareAccount && _cfAccountController.text.trim().isNotEmpty
              ? _cfAccountController.text.trim()
              : null,
      gcpProjectId:
          _isVertex && _gcpProjectController.text.trim().isNotEmpty
              ? _gcpProjectController.text.trim()
              : null,
      gcpRegion: _isVertex && _gcpRegionController.text.trim().isNotEmpty
          ? _gcpRegionController.text.trim()
          : null,
      expiresAt: expiresAt,
    );

    setState(() {
      _saving = true;
      _localError = null;
    });
    final bool ok = widget.existing == null
        ? await widget.viewModel.createConnection(req)
        : await widget.viewModel.updateConnection(
            widget.existing!.connectionId,
            req,
          );
    if (!mounted) {
      return;
    }
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _localError = widget.viewModel.errorMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<RoleProviderOption> providers =
        ConfigurationViewModel.providersForRole(widget.role);
    final List<DiscoveredModelInfo> discovered = _probedModels;
    final List<String> discoveredIds =
        discovered.map((DiscoveredModelInfo m) => m.modelId).toList();
    final List<ReasoningEffort> allowedEfforts = _supportedEfforts;
    final bool editing = widget.existing != null;

    return AlertDialog(
      backgroundColor: AdminColors.of(context).surface,
      title: Text(
        editing
            ? 'Editar conexión · ${AdminRepository.roleDisplayName(widget.role)}'
            : 'Nueva conexión · ${AdminRepository.roleDisplayName(widget.role)}',
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_localError != null) ...<Widget>[
                AdminStatusBanner(
                  message: _localError!,
                  color: AdminColors.of(context).danger,
                  icon: Icons.error_outline,
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                key: const Key('connection_name_input'),
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nombre único de conexión *',
                  hintText: 'Ej. Gemini Creación Personal / Ollama Oficina',
                ),
              ),
              const SizedBox(height: 12),
              AdminLabeledDropdown<String>(
                key: const Key('connection_provider_dropdown'),
                labelText: 'Proveedor / Endpoint',
                value: providers.any((RoleProviderOption p) => p.id == _provider)
                    ? _provider
                    : providers.first.id,
                items: providers.map((RoleProviderOption p) {
                  return DropdownMenuItem<String>(
                    value: p.id,
                    child: Text(p.label),
                  );
                }).toList(),
                onChanged: (String? next) {
                  if (next == null) {
                    return;
                  }
                  setState(() {
                    final String prev = _provider;
                    _provider = next;
                    _probeResult = null;
                    _effort = null;
                    if (prev == 'gemini_decisions' ||
                        prev == 'calibrated_fallback') {
                      if (_modelController.text.trim() == 'gemini-decision-1' ||
                          _modelController.text.trim() ==
                              'calibrated-rubric-heuristic-v1') {
                        _modelController.clear();
                      }
                    }
                    _syncEffortWithSupported();
                  });
                },
              ),
              const SizedBox(height: 12),
              if (_needsUrl) ...<Widget>[
                TextField(
                  key: const Key('connection_endpoint_url_input'),
                  controller: _endpointController,
                  decoration: InputDecoration(
                    labelText: _provider == 'ollama_local'
                        ? 'URL del servidor Ollama *'
                        : (_provider == 'jev_api'
                            ? 'URL de Jev Decision API *'
                            : 'Base URL / Endpoint OpenAI-Compatible *'),
                    hintText: _provider == 'ollama_local'
                        ? 'https://mi-ollama.ejemplo.com'
                        : (_provider == 'jev_api'
                            ? 'https://api.jev.ai/v1/decide'
                            : 'https://api.openai.com/v1'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_needsCloudflareAccount) ...<Widget>[
                AdminSecretTextField(
                  fieldKey: const Key('connection_cf_account_input'),
                  controller: _cfAccountController,
                  labelText: widget.existing?.hasCloudflareAccountId ?? false
                      ? 'Cloudflare Account ID (vacío = conservar)'
                      : 'Cloudflare Account ID *',
                  hintText: 'Solo requerido para Workers AI (Clef)',
                ),
                const SizedBox(height: 12),
              ],
              if (_needsApiKey) ...<Widget>[
                AdminSecretTextField(
                  fieldKey: const Key('connection_api_key_input'),
                  controller: _apiKeyController,
                  labelText: widget.existing?.hasApiKey ?? false
                      ? 'API Key / Token (vacío = conservar secreto cifrado)'
                      : (_needsCloudflareAccount
                          ? 'Cloudflare API Token *'
                          : 'API Key *'),
                  hintText: _needsCloudflareAccount
                      ? 'Token con permiso Workers AI'
                      : 'Se cifrará con AES-256-GCM sin valor enmascarado',
                ),
                const SizedBox(height: 12),
              ],
              if (_isVertex) ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        key: const Key('connection_gcp_project_input'),
                        controller: _gcpProjectController,
                        decoration: const InputDecoration(
                          labelText: 'GCP Project ID (opcional)',
                          hintText: 'Usa IAM de Cloud Run si está vacío',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const Key('connection_gcp_region_input'),
                        controller: _gcpRegionController,
                        decoration: const InputDecoration(
                          labelText: 'Región GCP (opcional)',
                          hintText: 'Ej. us-central1',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    key: const Key('connection_probe_button'),
                    onPressed: _probing ? null : _probeEndpoint,
                    icon: _probing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_outlined, size: 16),
                    label: Text(
                      _probing
                          ? 'Probando...'
                          : (_usesFixedAutomaticModel
                              ? 'Probar conexión'
                              : 'Probar y cargar modelos'),
                    ),
                  ),
                  if (_probeResult != null)
                    AdminTagChip(
                      label: _probeResult!.reachable
                          ? (_usesFixedAutomaticModel
                              ? 'OK · Conectado'
                              : 'OK · ${discovered.length} modelo(s)')
                          : 'Sin catálogo automático',
                      color: _probeResult!.reachable
                          ? AdminColors.of(context).accent
                          : AdminColors.of(context).warning,
                    ),
                ],
              ),
              if (_probeResult != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _probeResult!.message,
                  style: TextStyle(
                    color: _probeResult!.reachable
                        ? AdminColors.of(context).textSecondary
                        : AdminColors.of(context).warning,
                    fontSize: 12,
                  ),
                ),
              ],
              if (_usesFixedAutomaticModel) ...<Widget>[
                const SizedBox(height: 12),
                AdminStatusBanner(
                  message:
                      'Modelo asignado automáticamente: $_fixedAutomaticModelId (no requiere especificar nombre de modelo).',
                  color: AdminColors.of(context).accent,
                  icon: Icons.auto_awesome_outlined,
                ),
              ] else ...<Widget>[
                if (discoveredIds.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  AdminLabeledDropdown<String>(
                    key: const Key('connection_discovered_model_dropdown'),
                    labelText: 'Modelos detectados en el endpoint',
                    value: discoveredIds.contains(_modelController.text.trim())
                        ? _modelController.text.trim()
                        : discoveredIds.first,
                    items: discovered.map((DiscoveredModelInfo m) {
                      return DropdownMenuItem<String>(
                        value: m.modelId,
                        child: Text(m.displayName),
                      );
                    }).toList(),
                    onChanged: (String? selected) {
                      if (selected == null) {
                        return;
                      }
                      setState(() {
                        _modelController.text = selected;
                        _syncEffortWithSupported();
                      });
                    },
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('connection_model_input'),
                  controller: _modelController,
                  onChanged: (_) => setState(_syncEffortWithSupported),
                  decoration: const InputDecoration(
                    labelText: 'ID de Modelo (manual o seleccionado) *',
                    hintText:
                        'Escribe el modelo exacto si el endpoint no lista catálogo',
                  ),
                ),
              ],
              if (allowedEfforts.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                AdminLabeledDropdown<ReasoningEffort?>(
                  key: const Key('connection_effort_dropdown'),
                  labelText: 'Esfuerzo (soportado por este modelo)',
                  value: allowedEfforts.contains(_effort) ? _effort : null,
                  items: <DropdownMenuItem<ReasoningEffort?>>[
                    const DropdownMenuItem<ReasoningEffort?>(
                      value: null,
                      child: Text('Sin ajuste explícito'),
                    ),
                    for (final ReasoningEffort e in allowedEfforts)
                      DropdownMenuItem<ReasoningEffort?>(
                        value: e,
                        child: Text(e.value.toUpperCase()),
                      ),
                  ],
                  onChanged: (ReasoningEffort? val) {
                    setState(() => _effort = val);
                  },
                ),
              ],
              const SizedBox(height: 12),
              AdminLabeledDropdown<int?>(
                key: const Key('connection_expiry_dropdown'),
                labelText: 'Caducidad de la conexión',
                value: _expiryDays,
                items: const <DropdownMenuItem<int?>>[
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Sin fecha de expiración'),
                  ),
                  DropdownMenuItem<int?>(
                    value: 7,
                    child: Text('7 días'),
                  ),
                  DropdownMenuItem<int?>(
                    value: 30,
                    child: Text('30 días'),
                  ),
                  DropdownMenuItem<int?>(
                    value: 90,
                    child: Text('90 días'),
                  ),
                ],
                onChanged: (int? v) => setState(() => _expiryDays = v),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          key: const Key('connection_save_button'),
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.save_outlined, size: 16),
          label: Text(_saving ? 'Guardando...' : 'Guardar conexión'),
        ),
      ],
    );
  }
}
