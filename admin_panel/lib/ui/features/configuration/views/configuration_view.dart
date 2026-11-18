import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../view_models/configuration_view_model.dart';

/// Expiration presets for API keys stored in the Control Plane Secret Vault.
enum SecretTtlPreset {
  never('Sin expiración', null),
  fiveSeconds('5 segundos (Test purga local)', Duration(seconds: 5)),
  oneHour('1 hora', Duration(hours: 1)),
  oneDay('24 horas', Duration(hours: 24)),
  sevenDays('7 días', Duration(days: 7)),
  thirtyDays('30 días', Duration(days: 30));

  const SecretTtlPreset(this.label, this.duration);
  final String label;
  final Duration? duration;
}

/// Control Plane Configuration View: Encrypted API Key Vault + Preconfigured Technical Options.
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
  final Map<SecretProviderKey, TextEditingController> _secretControllers =
      <SecretProviderKey, TextEditingController>{};
  final Map<SecretProviderKey, SecretStorageTarget> _selectedTargets =
      <SecretProviderKey, SecretStorageTarget>{};
  final Map<SecretProviderKey, SecretTtlPreset> _selectedTtls =
      <SecretProviderKey, SecretTtlPreset>{};

  late final TextEditingController _ollamaUrlCtrl;
  late final TextEditingController _ollamaModelCtrl;
  late final TextEditingController _byokUrlCtrl;
  late final TextEditingController _byokModelCtrl;
  late final TextEditingController _jevUrlCtrl;

  @override
  void initState() {
    super.initState();
    for (final SecretKeyMetadata meta in SecretKeyMetadata.catalog) {
      _secretControllers[meta.key] = TextEditingController();
      _selectedTargets[meta.key] = widget.viewModel.defaultSecretStorage;
      _selectedTtls[meta.key] = SecretTtlPreset.never;
    }
    _ollamaUrlCtrl = TextEditingController(text: widget.viewModel.ollamaBaseUrl);
    _ollamaModelCtrl = TextEditingController(text: widget.viewModel.ollamaDefaultModel);
    _byokUrlCtrl = TextEditingController(text: widget.viewModel.byokOpenaiBaseUrl);
    _byokModelCtrl = TextEditingController(text: widget.viewModel.byokDefaultModel);
    _jevUrlCtrl = TextEditingController(text: widget.viewModel.jevApiUrl);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.viewModel.loadSettings();
      if (!mounted) return;
      _syncEndpointControllers();
    });
  }

  void _syncEndpointControllers() {
    _ollamaUrlCtrl.text = widget.viewModel.ollamaBaseUrl;
    _ollamaModelCtrl.text = widget.viewModel.ollamaDefaultModel;
    _byokUrlCtrl.text = widget.viewModel.byokOpenaiBaseUrl;
    _byokModelCtrl.text = widget.viewModel.byokDefaultModel;
    _jevUrlCtrl.text = widget.viewModel.jevApiUrl;
  }

  @override
  void dispose() {
    for (final TextEditingController ctrl in _secretControllers.values) {
      ctrl.dispose();
    }
    _ollamaUrlCtrl.dispose();
    _ollamaModelCtrl.dispose();
    _byokUrlCtrl.dispose();
    _byokModelCtrl.dispose();
    _jevUrlCtrl.dispose();
    super.dispose();
  }

  String _storageLabel(SecretStorageTarget target) {
    return switch (target) {
      SecretStorageTarget.backendLocal => 'Bóveda Local Cifrada (AES-256-GCM)',
      SecretStorageTarget.gcp => 'GCP Secret Manager / Firestore Vault',
      SecretStorageTarget.cloudflare => 'Cloudflare Encrypted Secrets',
      SecretStorageTarget.hybridSync => 'Sincronizado Híbrido (GCP + Cloudflare)',
    };
  }

  String _deploymentLabel(DeploymentTarget target) {
    return switch (target) {
      DeploymentTarget.gcpPrimary => 'GCP Primary (Cloud Run + Firestore + GCS CDN)',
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
        final ConfigurationViewModel vm = widget.viewModel;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  const Text(
                    'Configuración y Bóveda de Seguridad',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const AdminTagChip(
                    label: 'AES-256-GCM At-Rest',
                    color: AdminColors.accent,
                    icon: Icons.enhanced_encryption_outlined,
                  ),
                  const AdminTagChip(
                    label: 'Zero Plaintext Readback',
                    color: AdminColors.primary,
                    icon: Icons.visibility_off_outlined,
                  ),
                  OutlinedButton.icon(
                    key: const Key('refresh_vault_button'),
                    onPressed: vm.isLoading ? null : vm.loadSettings,
                    icon: const Icon(Icons.sync, size: 16),
                    label: const Text('Verificar Expiraciones y Sincronizar'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Al arrancar el backend (.env) solo se requieren los parámetros base de GCP y MCP_ADMIN_TOKEN. Todas las API keys de IA, Cloudflare, GitHub y Telegram se introducen aquí, se cifran con AES-256-GCM (PBKDF2 120k iteraciones + nonce aleatorio) y se purgan automáticamente al cumplirse su fecha de expiración.',
                style: TextStyle(color: AdminColors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              if (vm.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AdminColors.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AdminColors.danger),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(Icons.error_outline, color: AdminColors.danger),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            vm.errorMessage!,
                            style: const TextStyle(color: AdminColors.danger),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (vm.statusBanner != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    key: const Key('config_status_banner'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AdminColors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AdminColors.accent),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(Icons.verified_user_outlined, color: AdminColors.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            vm.statusBanner!,
                            style: const TextStyle(color: AdminColors.accent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              _buildVaultCard(vm),
              const SizedBox(height: 18),
              _buildTechnicalPresetsCard(vm),
              const SizedBox(height: 18),
              _buildProductionTopologyCard(vm),
            ],
          ),
        );
      },
    );
  }

  Widget _buildVaultCard(ConfigurationViewModel vm) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.vpn_key_outlined, color: AdminColors.accent),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '1. Bóveda de API Keys (IA, Cloudflare, GitHub, Telegram)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                DropdownButton<SecretStorageTarget>(
                  key: const Key('default_secret_storage_dropdown'),
                  value: vm.defaultSecretStorage,
                  onChanged: (SecretStorageTarget? val) {
                    if (val != null) {
                      vm.setDefaultSecretStorage(val);
                    }
                  },
                  items: SecretStorageTarget.values.map((SecretStorageTarget t) {
                    return DropdownMenuItem<SecretStorageTarget>(
                      value: t,
                      child: Text('Destino por defecto: ${_storageLabel(t)}'),
                    );
                  }).toList(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...SecretKeyMetadata.catalog.map((SecretKeyMetadata meta) {
              final SecretStatusItem status = vm.statusFor(meta.key);
              final TextEditingController ctrl = _secretControllers[meta.key]!;
              final SecretStorageTarget target =
                  _selectedTargets[meta.key] ?? vm.defaultSecretStorage;
              final SecretTtlPreset ttlPreset =
                  _selectedTtls[meta.key] ?? SecretTtlPreset.never;

              return Container(
                key: Key('secret_row_${meta.key.value}'),
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AdminColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: status.configured ? AdminColors.accent : AdminColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          meta.title,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        AdminTagChip(
                          label: status.configured
                              ? 'Cifrada: ${status.maskedValue}'
                              : 'No configurada',
                          color: status.configured ? AdminColors.accent : AdminColors.textMuted,
                          icon: status.configured ? Icons.lock : Icons.lock_open,
                        ),
                        if (status.configured)
                          AdminTagChip(
                            label: 'Target: ${status.storageTarget.value}',
                            color: AdminColors.primary,
                          ),
                        if (status.configured && status.fingerprintSha256.isNotEmpty)
                          AdminTagChip(
                            label: status.fingerprintSha256,
                            color: AdminColors.warning,
                          ),
                        if (status.expiresAt != null)
                          AdminTagChip(
                            label:
                                'Expira: ${status.expiresAt!.toIso8601String().substring(0, 19)}Z',
                            color: AdminColors.warning,
                            icon: Icons.timer_outlined,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta.description,
                      style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        SizedBox(
                          width: 280,
                          child: TextField(
                            key: Key('secret_input_${meta.key.value}'),
                            controller: ctrl,
                            obscureText: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: status.configured
                                  ? 'Rotar / reemplazar clave (${meta.key.value})'
                                  : 'Introducir clave (${meta.placeholder})',
                              isDense: true,
                            ),
                          ),
                        ),
                        DropdownButton<SecretStorageTarget>(
                          key: Key('secret_target_${meta.key.value}'),
                          value: target,
                          onChanged: (SecretStorageTarget? next) {
                            if (next != null) {
                              setState(() => _selectedTargets[meta.key] = next);
                            }
                          },
                          items: SecretStorageTarget.values.map((SecretStorageTarget t) {
                            return DropdownMenuItem<SecretStorageTarget>(
                              value: t,
                              child: Text(t.value),
                            );
                          }).toList(),
                        ),
                        DropdownButton<SecretTtlPreset>(
                          key: Key('secret_ttl_${meta.key.value}'),
                          value: ttlPreset,
                          onChanged: (SecretTtlPreset? next) {
                            if (next != null) {
                              setState(() => _selectedTtls[meta.key] = next);
                            }
                          },
                          items: SecretTtlPreset.values.map((SecretTtlPreset p) {
                            return DropdownMenuItem<SecretTtlPreset>(
                              value: p,
                              child: Text(p.label),
                            );
                          }).toList(),
                        ),
                        FilledButton.icon(
                          key: Key('save_secret_${meta.key.value}'),
                          onPressed: vm.isLoading
                              ? null
                              : () async {
                                  final DateTime? expiresAt = ttlPreset.duration != null
                                      ? DateTime.now().toUtc().add(ttlPreset.duration!)
                                      : null;
                                  final bool ok = await vm.upsertSecret(
                                    secretKey: meta.key,
                                    rawSecretValue: ctrl.text,
                                    storageTarget: target,
                                    expiresAt: expiresAt,
                                  );
                                  if (ok) {
                                    // Immediately scrub plaintext secret from UI controller memory
                                    ctrl.clear();
                                  }
                                },
                          icon: const Icon(Icons.lock_outline, size: 16),
                          label: const Text('Guardar Cifrada'),
                        ),
                        if (status.configured)
                          OutlinedButton.icon(
                            key: Key('delete_secret_${meta.key.value}'),
                            onPressed: vm.isLoading ? null : () => vm.deleteSecret(meta.key),
                            icon: const Icon(Icons.delete_forever, size: 16),
                            label: const Text('Purgar'),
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

  Widget _buildTechnicalPresetsCard(ConfigurationViewModel vm) {
    final String activeGeminiProvider = vm.useVertexAi
        ? GenerativeProvider.vertexAi.value
        : GenerativeProvider.geminiAiStudio.value;
    final List<ReasoningEffort> defaultEfforts = vm.supportedEffortsFor(
      provider: activeGeminiProvider,
    );
    final ReasoningEffort safeDefaultEffort =
        defaultEfforts.contains(vm.defaultReasoningEffort)
            ? vm.defaultReasoningEffort
            : defaultEfforts.first;

    final List<DiscoveredModelInfo> ollamaCatalog = vm.catalogFor('ollama_local');
    final List<String> ollamaModelOptions = <String>{
      if (vm.ollamaDefaultModel.trim().isNotEmpty) vm.ollamaDefaultModel.trim(),
      ...ollamaCatalog.map((DiscoveredModelInfo m) => m.modelId),
    }.toList();

    final List<DiscoveredModelInfo> byokCatalog =
        vm.catalogFor('byok_openai_compatible');
    final List<String> byokModelOptions = <String>{
      if (vm.byokDefaultModel.trim().isNotEmpty) vm.byokDefaultModel.trim(),
      ...byokCatalog.map((DiscoveredModelInfo m) => m.modelId),
    }.toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.tune_outlined, color: AdminColors.primary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '2. Decisiones Técnicas Preconfiguradas (Motores y Endpoints)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Selecciona qué proveedores de System 1 y System 2 estarán habilitados en "Crear Proyecto" y "Revisar Plan", prueba tus endpoints y carga dinámicamente sus modelos y niveles de esfuerzo soportados.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            const Text(
              'Proveedores Generativos Habilitados (System 2):',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: GenerativeProvider.values.map((GenerativeProvider p) {
                final bool enabled = vm.enabledGenerativeProviders.contains(p);
                return FilterChip(
                  key: Key('enable_gen_provider_${p.value}'),
                  label: Text(p.value),
                  selected: enabled,
                  onSelected: (bool val) => vm.toggleGenerativeProvider(p, val),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            const Text(
              'Proveedores de Decisión Habilitados (System 1 · 0 Output Tokens):',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 4),
            const Text(
              'Incluye ollama_local (evaluación JSON local sin output facturado) y calibrated_fallback (respaldo heurístico determinista local de 0 tokens cuando fallan los endpoints externos).',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 11),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: DecisionProvider.values.map((DecisionProvider p) {
                final bool enabled = vm.enabledDecisionProviders.contains(p);
                return FilterChip(
                  key: Key('enable_dec_provider_${p.value}'),
                  label: Text(p.value),
                  selected: enabled,
                  onSelected: (bool val) => vm.toggleDecisionProvider(p, val),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                DropdownButton<ModelTier>(
                  key: const Key('config_default_model_tier'),
                  value: vm.defaultModelTier,
                  onChanged: (ModelTier? tier) {
                    if (tier != null) {
                      vm.setDefaultModelTier(tier);
                    }
                  },
                  items: ModelTier.values.map((ModelTier t) {
                    return DropdownMenuItem<ModelTier>(
                      value: t,
                      child: Text('Tier por defecto: ${t.value.toUpperCase()}'),
                    );
                  }).toList(),
                ),
                DropdownButton<ReasoningEffort>(
                  key: const Key('config_default_effort'),
                  value: safeDefaultEffort,
                  onChanged: (ReasoningEffort? eff) {
                    if (eff != null) {
                      vm.setDefaultReasoningEffort(eff);
                    }
                  },
                  items: defaultEfforts.map((ReasoningEffort e) {
                    return DropdownMenuItem<ReasoningEffort>(
                      value: e,
                      child: Text('Esfuerzo por defecto: ${e.value.toUpperCase()}'),
                    );
                  }).toList(),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Switch(
                      key: const Key('config_use_vertex_switch'),
                      value: vm.useVertexAi,
                      onChanged: vm.setUseVertexAi,
                    ),
                    const Text('USE_VERTEX_AI (Créditos GCP vs AI Studio Free Tier)'),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildEndpointTesterBlock(
              vm: vm,
              providerId: 'ollama_local',
              title: 'Ollama Local (System 2 Generativo + System 1 Decisión)',
              urlKey: const Key('config_ollama_url_input'),
              urlController: _ollamaUrlCtrl,
              urlLabel: 'Ollama Local URL',
              onUrlChanged: (String v) => vm.ollamaBaseUrl = v,
              modelKey: const Key('config_ollama_model_input'),
              modelController: _ollamaModelCtrl,
              modelLabel: 'Modelo Ollama por defecto',
              onModelTextChanged: (String v) => vm.ollamaDefaultModel = v,
              modelDropdownKey: const Key('config_ollama_model_dropdown'),
              modelOptions: ollamaModelOptions,
              selectedModel: vm.ollamaDefaultModel.trim(),
              onModelDropdownSelected: (String m) {
                vm.setOllamaDefaultModel(m);
                _ollamaModelCtrl.text = m;
              },
              catalog: ollamaCatalog,
            ),
            const SizedBox(height: 12),
            _buildEndpointTesterBlock(
              vm: vm,
              providerId: 'byok_openai_compatible',
              title: 'BYOK OpenAI-Compatible (OpenAI / OpenRouter / Groq / vLLM)',
              urlKey: const Key('config_byok_url_input'),
              urlController: _byokUrlCtrl,
              urlLabel: 'BYOK Endpoint URL (OpenAI/OpenRouter/Groq)',
              onUrlChanged: (String v) => vm.byokOpenaiBaseUrl = v,
              modelKey: const Key('config_byok_model_input'),
              modelController: _byokModelCtrl,
              modelLabel: 'Modelo BYOK por defecto',
              onModelTextChanged: (String v) => vm.byokDefaultModel = v,
              modelDropdownKey: const Key('config_byok_model_dropdown'),
              modelOptions: byokModelOptions,
              selectedModel: vm.byokDefaultModel.trim(),
              onModelDropdownSelected: (String m) {
                vm.setByokDefaultModel(m);
                _byokModelCtrl.text = m;
              },
              catalog: byokCatalog,
            ),
            const SizedBox(height: 12),
            _buildEndpointTesterBlock(
              vm: vm,
              providerId: 'jev_api',
              title: 'Jev Decision API (System 1 Fallback · 0 Output Tokens)',
              urlKey: const Key('config_jev_url_input'),
              urlController: _jevUrlCtrl,
              urlLabel: 'Jev Decision API URL (System 1)',
              onUrlChanged: (String v) => vm.jevApiUrl = v,
              catalog: vm.catalogFor('jev_api'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                const Text(
                  'Probar otros endpoints:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                for (final String p in const <String>[
                  'gemini_ai_studio',
                  'gemini_decisions',
                  'vertex_ai',
                  'cloudflare_clef',
                  'calibrated_fallback',
                ])
                  OutlinedButton.icon(
                    key: Key('probe_endpoint_$p'),
                    onPressed: vm.probingProviders.contains(p)
                        ? null
                        : () => vm.probeEndpoint(
                              provider: p,
                              testPrompt: 'Responde OK.',
                            ),
                    icon: vm.probingProviders.contains(p)
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_check_outlined, size: 16),
                    label: Text(p),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEndpointTesterBlock({
    required ConfigurationViewModel vm,
    required String providerId,
    required String title,
    required Key urlKey,
    required TextEditingController urlController,
    required String urlLabel,
    required ValueChanged<String> onUrlChanged,
    Key? modelKey,
    TextEditingController? modelController,
    String? modelLabel,
    ValueChanged<String>? onModelTextChanged,
    Key? modelDropdownKey,
    List<String> modelOptions = const <String>[],
    String? selectedModel,
    ValueChanged<String>? onModelDropdownSelected,
    List<DiscoveredModelInfo> catalog = const <DiscoveredModelInfo>[],
  }) {
    final bool isProbing = vm.probingProviders.contains(providerId);
    final EndpointProbeResponse? probe = vm.probeResultFor(providerId);
    final List<ReasoningEffort> activeEfforts = vm.supportedEffortsFor(
      provider: providerId,
      modelName: selectedModel,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: probe == null
              ? AdminColors.border
              : (probe.reachable ? AdminColors.accent : AdminColors.danger),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              if (probe != null)
                AdminTagChip(
                  label: probe.reachable
                      ? 'OK (${probe.statusCode ?? 200}) · ${probe.latencyMs.toStringAsFixed(0)} ms · ${probe.models.length} modelos'
                      : 'Error (${probe.statusCode ?? 0})',
                  color: probe.reachable ? AdminColors.accent : AdminColors.danger,
                  icon: probe.reachable
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 300,
                child: TextField(
                  key: urlKey,
                  controller: urlController,
                  onChanged: onUrlChanged,
                  decoration: InputDecoration(
                    labelText: urlLabel,
                    isDense: true,
                  ),
                ),
              ),
              if (modelController != null && modelKey != null)
                SizedBox(
                  width: 210,
                  child: TextField(
                    key: modelKey,
                    controller: modelController,
                    onChanged: onModelTextChanged,
                    decoration: InputDecoration(
                      labelText: modelLabel ?? 'Modelo por defecto',
                      isDense: true,
                    ),
                  ),
                ),
              if (modelOptions.isNotEmpty && onModelDropdownSelected != null)
                DropdownButton<String>(
                  key: modelDropdownKey,
                  value: modelOptions.contains(selectedModel)
                      ? selectedModel
                      : modelOptions.first,
                  onChanged: (String? next) {
                    if (next != null) {
                      onModelDropdownSelected(next);
                    }
                  },
                  items: modelOptions.map((String id) {
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text(id),
                    );
                  }).toList(),
                ),
              FilledButton.tonalIcon(
                key: Key('probe_endpoint_$providerId'),
                onPressed: isProbing
                    ? null
                    : () async {
                        final EndpointProbeResponse? resp = await vm.probeEndpoint(
                          provider: providerId,
                          endpointUrl: urlController.text,
                          modelName: modelController?.text,
                        );
                        if (resp != null && mounted) {
                          if (providerId == 'ollama_local') {
                            _ollamaModelCtrl.text = vm.ollamaDefaultModel;
                          } else if (providerId == 'byok_openai_compatible') {
                            _byokModelCtrl.text = vm.byokDefaultModel;
                          }
                        }
                      },
                icon: isProbing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar_outlined, size: 16),
                label: const Text('Probar y Cargar Modelos'),
              ),
              OutlinedButton.icon(
                key: Key('smoke_test_endpoint_$providerId'),
                onPressed: isProbing
                    ? null
                    : () => vm.probeEndpoint(
                          provider: providerId,
                          endpointUrl: urlController.text,
                          modelName: modelController?.text,
                          reasoningEffort: activeEfforts.first,
                          testPrompt: 'Responde OK.',
                        ),
                icon: const Icon(Icons.play_arrow_outlined, size: 16),
                label: const Text('Probar Inferencia'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Esfuerzos soportados para este endpoint/modelo: ${activeEfforts.map((ReasoningEffort e) => e.value).join(", ")}'
            '${catalog.isNotEmpty ? " · Catálogo (${catalog.length}): ${catalog.take(5).map((DiscoveredModelInfo m) => m.modelId).join(", ")}" : ""}',
            style: const TextStyle(color: AdminColors.textMuted, fontSize: 11),
          ),
          if (probe?.smokeTestOutput != null &&
              probe!.smokeTestOutput!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Smoke test: ${probe.smokeTestOutput}',
              style: const TextStyle(color: AdminColors.accent, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProductionTopologyCard(ConfigurationViewModel vm) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.cloud_sync_outlined, color: AdminColors.accent),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '3. Topología de Producción: GCP Host Principal, Load Balancer Portfolio y Red Demo Aislada',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Host Principal por defecto (Webs y Panel de Control):',
                      style: TextStyle(fontSize: 12, color: AdminColors.textMuted),
                    ),
                    DropdownButton<DeploymentTarget>(
                      key: const Key('config_default_deployment_target'),
                      value: vm.defaultDeploymentTarget,
                      onChanged: (DeploymentTarget? next) {
                        if (next != null) {
                          vm.setDefaultDeploymentTarget(next);
                        }
                      },
                      items: DeploymentTarget.values.map((DeploymentTarget t) {
                        return DropdownMenuItem<DeploymentTarget>(
                          value: t,
                          child: Text(_deploymentLabel(t)),
                        );
                      }).toList(),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Topología de Mi Portfolio (site_id = portfolio):',
                      style: TextStyle(fontSize: 12, color: AdminColors.textMuted),
                    ),
                    DropdownButton<DeploymentTarget>(
                      key: const Key('config_portfolio_deployment_target'),
                      value: vm.portfolioDeploymentTarget,
                      onChanged: (DeploymentTarget? next) {
                        if (next != null) {
                          vm.setPortfolioDeploymentTarget(next);
                        }
                      },
                      items: DeploymentTarget.values.map((DeploymentTarget t) {
                        return DropdownMenuItem<DeploymentTarget>(
                          value: t,
                          child: Text(_deploymentLabel(t)),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              key: const Key('config_isolated_demo_network_locked'),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AdminColors.accent.withValues(alpha: 0.45),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.vpn_lock_outlined, color: AdminColors.accent, size: 22),
                  SizedBox(width: 12),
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
                              'Panel de Control Demo en Red Separada (Aislamiento VPC)',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            AdminTagChip(
                              label: 'SIEMPRE ACTIVO · 2 URLs en Fase 4',
                              color: AdminColors.accent,
                              icon: Icons.lock_outline,
                            ),
                          ],
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Obligatorio por arquitectura: al desplegar el proyecto en Fase 4 se levantan dos URLs independientes — (1) Panel Admin Privado y (2) Panel Demo en red/subdominio separado sin acceso a secretos ni cuotas reales de GCP.',
                          style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('save_admin_settings_button'),
                onPressed: vm.isLoading ? null : vm.saveSettings,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Guardar Configuración Global'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
