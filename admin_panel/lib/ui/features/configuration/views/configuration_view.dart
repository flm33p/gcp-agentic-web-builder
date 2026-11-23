import 'package:flutter/material.dart';

import '../../../../data/models/openapi_models.dart';
import '../../../core/theme/admin_theme.dart';
import '../../../core/widgets/admin_widgets.dart';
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

/// Control Plane Configuration View structured in 5 ordered blocks with AES-256-GCM Vault.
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
  final Map<SecretProviderKey, SecretTtlPreset> _selectedTtls =
      <SecretProviderKey, SecretTtlPreset>{};

  late final TextEditingController _ollamaUrlCtrl;
  late final TextEditingController _ollamaModelCtrl;
  late final TextEditingController _byokUrlCtrl;
  late final TextEditingController _byokModelCtrl;
  late final TextEditingController _jevUrlCtrl;
  late final TextEditingController _rateLimitCtrl;

  @override
  void initState() {
    super.initState();
    for (final SecretKeyMetadata meta in SecretKeyMetadata.catalog) {
      _secretControllers[meta.key] = TextEditingController();
      _selectedTtls[meta.key] = SecretTtlPreset.never;
    }
    _ollamaUrlCtrl = TextEditingController(text: widget.viewModel.ollamaBaseUrl);
    _ollamaModelCtrl =
        TextEditingController(text: widget.viewModel.ollamaDefaultModel);
    _byokUrlCtrl =
        TextEditingController(text: widget.viewModel.byokOpenaiBaseUrl);
    _byokModelCtrl =
        TextEditingController(text: widget.viewModel.byokDefaultModel);
    _jevUrlCtrl = TextEditingController(text: widget.viewModel.jevApiUrl);
    _rateLimitCtrl = TextEditingController(
      text: widget.viewModel.dataPlaneRateLimitPerMin.toString(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.viewModel.loadSettings();
      if (!mounted) {
        return;
      }
      _syncEndpointControllers();
    });
  }

  void _syncEndpointControllers() {
    _ollamaUrlCtrl.text = widget.viewModel.ollamaBaseUrl;
    _ollamaModelCtrl.text = widget.viewModel.ollamaDefaultModel;
    _byokUrlCtrl.text = widget.viewModel.byokOpenaiBaseUrl;
    _byokModelCtrl.text = widget.viewModel.byokDefaultModel;
    _jevUrlCtrl.text = widget.viewModel.jevApiUrl;
    _rateLimitCtrl.text = widget.viewModel.dataPlaneRateLimitPerMin.toString();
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
    _rateLimitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, _) {
        final ConfigurationViewModel vm = widget.viewModel;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminPageHeader(
                    title: 'Configuración y Bóveda de Seguridad',
                    subtitle:
                        'Almacenamiento único cifrado AES-256-GCM en Firestore con llave maestra en GCP Secret Manager (\$0/mes). Las claves jamás vuelven en texto plano.',
                    badges: const <Widget>[
                      AdminTagChip(
                        label: 'Firestore AES-256-GCM',
                        color: AdminColors.accent,
                        icon: Icons.enhanced_encryption_outlined,
                      ),
                      AdminTagChip(
                        label: 'Zero Plaintext Readback',
                        color: AdminColors.primarySoft,
                        icon: Icons.visibility_off_outlined,
                      ),
                    ],
                    actions: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('refresh_vault_button'),
                        onPressed: vm.isLoading ? null : vm.loadSettings,
                        icon: const Icon(Icons.sync, size: 16),
                        label: const Text('Sincronizar Bóveda'),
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
                  if (vm.statusBanner != null) ...<Widget>[
                    AdminStatusBanner(
                      key: const Key('config_status_banner'),
                      message: vm.statusBanner!,
                      color: AdminColors.accent,
                      icon: Icons.verified_user_outlined,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildGoogleSection(vm),
                  const SizedBox(height: 16),
                  _buildCloudflareSection(vm),
                  const SizedBox(height: 16),
                  _buildInferenceEnginesSection(vm),
                  const SizedBox(height: 16),
                  _buildDecisionEngineSection(vm),
                  const SizedBox(height: 16),
                  _buildOptionalIntegrationsSection(vm),
                  const SizedBox(height: 20),
                  _buildSaveBar(vm),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGoogleSection(ConfigurationViewModel vm) {
    final bool ready = vm.useVertexAi ||
        vm.statusFor(SecretProviderKey.geminiApiKey).configured;

    return AdminSectionCard(
      key: const Key('config_section_google'),
      title: '1. Google / GCP',
      subtitle:
          'Credencial de Gemini AI Studio / Decisions API o modo Vertex AI mediante IAM Keyless.',
      icon: Icons.cloud_outlined,
      iconColor: AdminColors.primarySoft,
      headerTrailing: AdminTagChip(
        label: ready ? 'Listo' : 'Pendiente',
        color: ready ? AdminColors.accent : AdminColors.warning,
        icon: ready ? Icons.check_circle_outline : Icons.schedule,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildSecretRow(vm, SecretKeyMetadata.byKey(SecretProviderKey.geminiApiKey)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AdminColors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.borderSubtle),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Switch(
                      key: const Key('config_use_vertex_switch'),
                      value: vm.useVertexAi,
                      onChanged: vm.setUseVertexAi,
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'USE_VERTEX_AI (Créditos GCP IAM vs AI Studio Free Tier)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    _buildProbeChipButton(
                      vm,
                      providerId: 'gemini_ai_studio',
                      label: 'Probar Gemini AI Studio',
                    ),
                    _buildProbeChipButton(
                      vm,
                      providerId: 'vertex_ai',
                      label: 'Probar Vertex AI',
                    ),
                  ],
                ),
              ],
            ),
          ),
          _buildInlineProbeBanner(vm, 'gemini_ai_studio'),
          _buildInlineProbeBanner(vm, 'vertex_ai'),
        ],
      ),
    );
  }

  Widget _buildCloudflareSection(ConfigurationViewModel vm) {
    final bool ready = vm.readiness.cloudflareReady ||
        (vm.statusFor(SecretProviderKey.cloudflareAccountId).configured &&
            vm.statusFor(SecretProviderKey.cloudflareApiToken).configured);

    return AdminSectionCard(
      key: const Key('config_section_cloudflare'),
      title: '2. Cloudflare',
      subtitle:
          'Requerido para publicar en topología Cloudflare Edge / Híbrido (*.${vm.readiness.publicBaseDomain ?? 'flm33p.com'}) y Workers AI (Clef).',
      icon: Icons.public_outlined,
      iconColor: AdminColors.warning,
      headerTrailing: AdminTagChip(
        label: ready ? 'Listo' : 'Pendiente',
        color: ready ? AdminColors.accent : AdminColors.warning,
        icon: ready ? Icons.check_circle_outline : Icons.schedule,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildSecretRow(
            vm,
            SecretKeyMetadata.byKey(SecretProviderKey.cloudflareAccountId),
          ),
          _buildSecretRow(
            vm,
            SecretKeyMetadata.byKey(SecretProviderKey.cloudflareApiToken),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _buildProbeChipButton(
                vm,
                providerId: 'cloudflare_clef',
                label: 'Probar Workers AI / Cloudflare',
              ),
              if (vm.readiness.publicBaseDomain != null)
                AdminTagChip(
                  label: 'Dominio Wildcard: *.${vm.readiness.publicBaseDomain}',
                  color: AdminColors.primarySoft,
                ),
            ],
          ),
          _buildInlineProbeBanner(vm, 'cloudflare_clef'),
        ],
      ),
    );
  }

  Widget _buildInferenceEnginesSection(ConfigurationViewModel vm) {
    final List<String> creationModels = <String>{
      if (vm.defaultCreationModel.trim().isNotEmpty) vm.defaultCreationModel.trim(),
      ...vm.catalogFor(vm.defaultCreationProvider.value).map((DiscoveredModelInfo m) => m.modelId),
    }.toList();
    final List<ReasoningEffort> creationEfforts = vm.supportedEffortsFor(
      provider: vm.defaultCreationProvider.value,
      modelName: vm.defaultCreationModel,
    );
    final ReasoningEffort safeCreationEffort =
        creationEfforts.contains(vm.defaultCreationEffort)
            ? vm.defaultCreationEffort
            : creationEfforts.first;

    final List<String> ragModels = <String>{
      if (vm.defaultRagModel.trim().isNotEmpty) vm.defaultRagModel.trim(),
      ...vm.catalogFor(vm.defaultRagProvider.value).map((DiscoveredModelInfo m) => m.modelId),
    }.toList();
    final List<ReasoningEffort> ragEfforts = vm.supportedEffortsFor(
      provider: vm.defaultRagProvider.value,
      modelName: vm.defaultRagModel,
    );
    final ReasoningEffort safeRagEffort = ragEfforts.contains(vm.defaultRagEffort)
        ? vm.defaultRagEffort
        : ragEfforts.first;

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

    return AdminSectionCard(
      key: const Key('config_section_inference'),
      title: '3. Motor de Inferencia (Creación + RAG)',
      subtitle:
          'Define por separado los valores por defecto de Inferencia para Creación (/plan y /build) e Inferencia de RAG (asistentes documentales).',
      icon: Icons.psychology_outlined,
      iconColor: AdminColors.accent,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          AdminTagChip(
            label: vm.readiness.creationReady ? 'Creación: Lista' : 'Creación: Pendiente',
            color: vm.readiness.creationReady ? AdminColors.accent : AdminColors.warning,
          ),
          AdminTagChip(
            label: vm.readiness.ragReady ? 'RAG: Listo' : 'RAG: Pendiente',
            color: vm.readiness.ragReady ? AdminColors.accent : AdminColors.warning,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Proveedores habilitados para Creación y RAG:',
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
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final bool wide = box.maxWidth >= 820;
              final Widget creationPanel = _buildDefaultEngineBox(
                title: 'Inferencia para Creación (/plan y /build)',
                subtitle: 'Genera el SiteBlueprint, copy bilingüe, criterios y Sandbox.',
                accent: AdminColors.primarySoft,
                child: Column(
                  children: <Widget>[
                    AdminLabeledDropdown<GenerativeProvider>(
                      key: const Key('config_default_creation_provider'),
                      labelText: 'Proveedor de Creación',
                      value: vm.defaultCreationProvider,
                      items: GenerativeProvider.values
                          .map(
                            (GenerativeProvider p) =>
                                DropdownMenuItem<GenerativeProvider>(
                              value: p,
                              child: Text(p.value),
                            ),
                          )
                          .toList(),
                      onChanged: (GenerativeProvider? p) {
                        if (p != null) {
                          vm.setDefaultCreationProvider(p);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          flex: 3,
                          child: AdminLabeledDropdown<String>(
                            key: const Key('config_default_creation_model'),
                            labelText: 'Modelo Creación',
                            value: creationModels.contains(vm.defaultCreationModel)
                                ? vm.defaultCreationModel
                                : creationModels.first,
                            items: creationModels
                                .map(
                                  (String m) => DropdownMenuItem<String>(
                                    value: m,
                                    child: Text(m),
                                  ),
                                )
                                .toList(),
                            onChanged: (String? m) {
                              if (m != null) {
                                vm.setDefaultCreationModel(m);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: AdminLabeledDropdown<ReasoningEffort>(
                            key: const Key('config_default_effort'),
                            labelText: 'Esfuerzo',
                            value: safeCreationEffort,
                            items: creationEfforts
                                .map(
                                  (ReasoningEffort e) =>
                                      DropdownMenuItem<ReasoningEffort>(
                                    value: e,
                                    child: Text(e.value.toUpperCase()),
                                  ),
                                )
                                .toList(),
                            onChanged: (ReasoningEffort? eff) {
                              if (eff != null) {
                                vm.setDefaultCreationEffort(eff);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              final Widget ragPanel = _buildDefaultEngineBox(
                title: 'Inferencia de RAG (Visitantes)',
                subtitle: 'Síntesis documental conectada a Firestore Vector Search.',
                accent: AdminColors.accent,
                child: Column(
                  children: <Widget>[
                    AdminLabeledDropdown<GenerativeProvider>(
                      key: const Key('config_default_rag_provider'),
                      labelText: 'Proveedor de RAG',
                      value: vm.defaultRagProvider,
                      items: GenerativeProvider.values
                          .map(
                            (GenerativeProvider p) =>
                                DropdownMenuItem<GenerativeProvider>(
                              value: p,
                              child: Text(p.value),
                            ),
                          )
                          .toList(),
                      onChanged: (GenerativeProvider? p) {
                        if (p != null) {
                          vm.setDefaultRagProvider(p);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          flex: 3,
                          child: AdminLabeledDropdown<String>(
                            key: const Key('config_default_rag_model'),
                            labelText: 'Modelo RAG',
                            value: ragModels.contains(vm.defaultRagModel)
                                ? vm.defaultRagModel
                                : ragModels.first,
                            items: ragModels
                                .map(
                                  (String m) => DropdownMenuItem<String>(
                                    value: m,
                                    child: Text(m),
                                  ),
                                )
                                .toList(),
                            onChanged: (String? m) {
                              if (m != null) {
                                vm.setDefaultRagModel(m);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: AdminLabeledDropdown<ReasoningEffort>(
                            key: const Key('config_default_rag_effort'),
                            labelText: 'Esfuerzo',
                            value: safeRagEffort,
                            items: ragEfforts
                                .map(
                                  (ReasoningEffort e) =>
                                      DropdownMenuItem<ReasoningEffort>(
                                    value: e,
                                    child: Text(e.value.toUpperCase()),
                                  ),
                                )
                                .toList(),
                            onChanged: (ReasoningEffort? eff) {
                              if (eff != null) {
                                vm.setDefaultRagEffort(eff);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: creationPanel),
                    const SizedBox(width: 14),
                    Expanded(child: ragPanel),
                  ],
                );
              }
              return Column(
                children: <Widget>[
                  creationPanel,
                  const SizedBox(height: 12),
                  ragPanel,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          _buildEndpointTesterBlock(
            vm: vm,
            providerId: 'ollama_local',
            title: 'Ollama Local (Creación, RAG y Decisión Local)',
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
          _buildSecretRow(vm, SecretKeyMetadata.byKey(SecretProviderKey.byokApiKey)),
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
          SizedBox(
            width: 280,
            child: TextField(
              key: const Key('config_rate_limit_input'),
              controller: _rateLimitCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Rate Limit Visitantes (req/min por IP)',
                isDense: true,
                prefixIcon: Icon(Icons.speed_outlined, size: 18),
              ),
              onChanged: (String val) {
                final int? parsed = int.tryParse(val.trim());
                if (parsed != null) {
                  vm.setDataPlaneRateLimit(parsed);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDecisionEngineSection(ConfigurationViewModel vm) {
    final List<String> decisionModels = <String>{
      if (vm.defaultDecisionModel.trim().isNotEmpty) vm.defaultDecisionModel.trim(),
      ...vm.catalogFor(vm.defaultDecisionProvider.value).map((DiscoveredModelInfo m) => m.modelId),
    }.toList();

    return AdminSectionCard(
      key: const Key('config_section_decision'),
      title: '4. Motor de Decisión',
      subtitle:
          'Evaluación instantánea de rúbricas (noul / choice / score) a 0 tokens de salida con probabilidades calibradas.',
      icon: Icons.bolt_outlined,
      iconColor: AdminColors.accent,
      headerTrailing: AdminTagChip(
        label: vm.readiness.decisionReady ? 'Listo' : 'Pendiente',
        color: vm.readiness.decisionReady ? AdminColors.accent : AdminColors.warning,
        icon: vm.readiness.decisionReady ? Icons.check_circle_outline : Icons.schedule,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Proveedores de Decisión Habilitados (0 Output Tokens):',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              SizedBox(
                width: 280,
                child: AdminLabeledDropdown<DecisionProvider>(
                  key: const Key('config_default_decision_provider'),
                  labelText: 'Motor de Decisión por defecto',
                  value: vm.defaultDecisionProvider,
                  items: DecisionProvider.values
                      .map(
                        (DecisionProvider p) =>
                            DropdownMenuItem<DecisionProvider>(
                          value: p,
                          child: Text(p.value),
                        ),
                      )
                      .toList(),
                  onChanged: (DecisionProvider? p) {
                    if (p != null) {
                      vm.setDefaultDecisionProvider(p);
                    }
                  },
                ),
              ),
              SizedBox(
                width: 300,
                child: AdminLabeledDropdown<String>(
                  key: const Key('config_default_decision_model'),
                  labelText: 'Modelo de Decisión por defecto',
                  value: decisionModels.contains(vm.defaultDecisionModel)
                      ? vm.defaultDecisionModel
                      : decisionModels.first,
                  items: decisionModels
                      .map(
                        (String m) => DropdownMenuItem<String>(
                          value: m,
                          child: Text(m),
                        ),
                      )
                      .toList(),
                  onChanged: (String? m) {
                    if (m != null) {
                      vm.setDefaultDecisionModel(m);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildSecretRow(vm, SecretKeyMetadata.byKey(SecretProviderKey.jevApiKey)),
          _buildEndpointTesterBlock(
            vm: vm,
            providerId: 'jev_api',
            title: 'Jev Decision API (Endpoint Externo)',
            urlKey: const Key('config_jev_url_input'),
            urlController: _jevUrlCtrl,
            urlLabel: 'Jev Decision API URL',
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
                'Prueba en vivo:',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              _buildProbeChipButton(
                vm,
                providerId: 'gemini_decisions',
                label: 'Probar gemini-decision-1',
              ),
              _buildProbeChipButton(
                vm,
                providerId: 'calibrated_fallback',
                label: 'Probar calibrated_fallback',
              ),
            ],
          ),
          _buildInlineProbeBanner(vm, 'gemini_decisions'),
          _buildInlineProbeBanner(vm, 'calibrated_fallback'),
        ],
      ),
    );
  }

  Widget _buildOptionalIntegrationsSection(ConfigurationViewModel vm) {
    return AdminSectionCard(
      key: const Key('config_section_integrations'),
      title: '5. Integraciones Opcionales (GitHub / Telegram)',
      subtitle:
          'Tokens opcionales para evitar límites anónimos en repositorios GitHub y recibir auditoría en Telegram.',
      icon: Icons.extension_outlined,
      iconColor: AdminColors.primarySoft,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: <Widget>[
          AdminTagChip(
            label: vm.readiness.githubReady ? 'GitHub: Conectado' : 'GitHub: Opcional',
            color: vm.readiness.githubReady ? AdminColors.accent : AdminColors.textMuted,
          ),
          AdminTagChip(
            label:
                vm.readiness.telegramReady ? 'Telegram: Conectado' : 'Telegram: Opcional',
            color:
                vm.readiness.telegramReady ? AdminColors.accent : AdminColors.textMuted,
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          _buildSecretRow(vm, SecretKeyMetadata.byKey(SecretProviderKey.githubToken)),
          _buildSecretRow(
            vm,
            SecretKeyMetadata.byKey(SecretProviderKey.telegramBotToken),
          ),
          _buildSecretRow(
            vm,
            SecretKeyMetadata.byKey(SecretProviderKey.telegramChatId),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveBar(ConfigurationViewModel vm) {
    return AdminAccentFrame(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Guardar motores por defecto y límites de cuota',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              SizedBox(height: 2),
              Text(
                'Los cambios se persisten cifrados en Firestore y actualizan al instante el bloqueo inteligente de Crear Proyecto.',
                style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
              ),
            ],
          ),
          FilledButton.icon(
            key: const Key('save_admin_settings_button'),
            onPressed: vm.isLoading ? null : vm.saveSettings,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Guardar Configuración Global'),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultEngineBox({
    required String title,
    required String subtitle,
    required Color accent,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: AdminColors.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildProbeChipButton(
    ConfigurationViewModel vm, {
    required String providerId,
    required String label,
  }) {
    final bool isProbing = vm.probingProviders.contains(providerId);
    return OutlinedButton.icon(
      key: Key('probe_endpoint_$providerId'),
      onPressed: isProbing
          ? null
          : () => vm.probeEndpoint(
                provider: providerId,
                testPrompt: 'Responde OK.',
              ),
      icon: isProbing
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.network_check_outlined, size: 16),
      label: Text(label),
    );
  }

  Widget _buildInlineProbeBanner(ConfigurationViewModel vm, String providerId) {
    final EndpointProbeResponse? probe = vm.probeResultFor(providerId);
    if (probe == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: AdminTagChip(
        label: probe.reachable
            ? '${probe.provider}: OK (${probe.latencyMs.toStringAsFixed(0)} ms · ${probe.models.length} modelos)'
            : '${probe.provider}: Error (${probe.statusCode ?? 0}) · ${probe.message}',
        color: probe.reachable ? AdminColors.accent : AdminColors.danger,
        icon: probe.reachable ? Icons.check_circle_outline : Icons.error_outline,
      ),
    );
  }

  Widget _buildSecretRow(ConfigurationViewModel vm, SecretKeyMetadata meta) {
    final SecretStatusItem status = vm.statusFor(meta.key);
    final TextEditingController ctrl = _secretControllers[meta.key]!;
    final SecretTtlPreset ttlPreset =
        _selectedTtls[meta.key] ?? SecretTtlPreset.never;

    return Container(
      key: Key('secret_row_${meta.key.value}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: status.configured
              ? AdminColors.accent.withValues(alpha: 0.65)
              : AdminColors.border,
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
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              AdminTagChip(
                label: status.configured
                    ? 'Cifrada: ${status.maskedValue}'
                    : 'No configurada',
                color: status.configured ? AdminColors.accent : AdminColors.textMuted,
                icon: status.configured ? Icons.lock : Icons.lock_open,
              ),
              if (status.configured && status.fingerprintSha256.isNotEmpty)
                AdminTagChip(
                  label: status.fingerprintSha256,
                  color: AdminColors.primarySoft,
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
                        ? 'Rotar clave (${meta.key.value})'
                        : 'Introducir clave (${meta.placeholder})',
                    isDense: true,
                  ),
                ),
              ),
              DropdownButton<SecretTtlPreset>(
                key: Key('secret_ttl_${meta.key.value}'),
                value: ttlPreset,
                dropdownColor: AdminColors.surfaceElevated,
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
                          expiresAt: expiresAt,
                        );
                        if (ok && mounted) {
                          ctrl.clear();
                        }
                      },
                icon: const Icon(Icons.lock_outline, size: 16),
                label: const Text('Guardar Cifrada'),
              ),
              if (status.configured)
                OutlinedButton.icon(
                  key: Key('delete_secret_${meta.key.value}'),
                  onPressed:
                      vm.isLoading ? null : () => vm.deleteSecret(meta.key),
                  icon: const Icon(Icons.delete_forever, size: 16),
                  label: const Text('Purgar'),
                ),
            ],
          ),
        ],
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
      padding: const EdgeInsets.all(14),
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
                  dropdownColor: AdminColors.surfaceElevated,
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
                        final EndpointProbeResponse? resp =
                            await vm.probeEndpoint(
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
            'Esfuerzos soportados: ${activeEfforts.map((ReasoningEffort e) => e.value).join(", ")}'
            '${catalog.isNotEmpty ? " · Catálogo (${catalog.length}): ${catalog.take(5).map((DiscoveredModelInfo m) => m.modelId).join(", ")}" : ""}',
            style: const TextStyle(color: AdminColors.textMuted, fontSize: 11),
          ),
          if (probe != null &&
              (probe.smokeTestOutput?.trim().isNotEmpty ?? false)) ...<Widget>[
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
}
