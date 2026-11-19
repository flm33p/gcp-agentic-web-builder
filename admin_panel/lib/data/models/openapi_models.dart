// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated deterministically from backend/openapi.json (OpenAPI 3.1.0).
//
// Keep 1:1 parity with FastAPI / Pydantic v2 schemas via:
//   python backend/scripts/generate_dart_models.py
//   dart run tool/generate_openapi_models.dart

const Object _unset = Object();

/// Supported field types for dynamic Firestore collections.
enum CollectionFieldType {
  string('string'),
  number('number'),
  boolean('boolean'),
  stringArray('string_array'),
  datetime('datetime'),
  url('url');

  const CollectionFieldType(this.value);
  final String value;

  String toJson() => value;

  static CollectionFieldType fromJson(String raw) {
    for (final CollectionFieldType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'CollectionFieldType', 'Unknown CollectionFieldType value: $raw');
  }
}

/// Supported System 1 decision model providers (0 output tokens).
enum DecisionProvider {
  geminiDecisions('gemini_decisions'),
  cloudflareClef('cloudflare_clef'),
  jevApi('jev_api'),
  ollamaLocal('ollama_local'),
  calibratedFallback('calibrated_fallback');

  const DecisionProvider(this.value);
  final String value;

  String toJson() => value;

  static DecisionProvider fromJson(String raw) {
    for (final DecisionProvider item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'DecisionProvider', 'Unknown DecisionProvider value: $raw');
  }
}

/// Typed question modes supported by Gemini Decisions API, Clef, and Jev.
enum DecisionQuestionType {
  noul('noul'),
  choice('choice'),
  score('score');

  const DecisionQuestionType(this.value);
  final String value;

  String toJson() => value;

  static DecisionQuestionType fromJson(String raw) {
    for (final DecisionQuestionType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'DecisionQuestionType', 'Unknown DecisionQuestionType value: $raw');
  }
}

/// Target hosting & edge routing strategy per site or platform.
enum DeploymentTarget {
  gcpPrimary('gcp_primary'),
  cloudflareEdge('cloudflare_edge'),
  hybridLoadBalanced('hybrid_load_balanced');

  const DeploymentTarget(this.value);
  final String value;

  String toJson() => value;

  static DeploymentTarget fromJson(String raw) {
    for (final DeploymentTarget item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'DeploymentTarget', 'Unknown DeploymentTarget value: $raw');
  }
}

/// Supported System 2 generative and embedding providers.
enum GenerativeProvider {
  geminiAiStudio('gemini_ai_studio'),
  vertexAi('vertex_ai'),
  ollamaLocal('ollama_local'),
  byokOpenaiCompatible('byok_openai_compatible');

  const GenerativeProvider(this.value);
  final String value;

  String toJson() => value;

  static GenerativeProvider fromJson(String raw) {
    for (final GenerativeProvider item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'GenerativeProvider', 'Unknown GenerativeProvider value: $raw');
  }
}

/// Execution engine assigned to a site widget.
enum InferenceEngineType {
  databaseOnly('DATABASE_ONLY'),
  decisionModel('DECISION_MODEL'),
  generativeRag('GENERATIVE_RAG'),
  scheduledExtractor('SCHEDULED_EXTRACTOR');

  const InferenceEngineType(this.value);
  final String value;

  String toJson() => value;

  static InferenceEngineType fromJson(String raw) {
    for (final InferenceEngineType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'InferenceEngineType', 'Unknown InferenceEngineType value: $raw');
  }
}

/// Strict isolation planes separating admin quota from public visitor traffic.
enum InferencePlane {
  controlPlane('control_plane'),
  dataPlane('data_plane');

  const InferencePlane(this.value);
  final String value;

  String toJson() => value;

  static InferencePlane fromJson(String raw) {
    for (final InferencePlane item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'InferencePlane', 'Unknown InferencePlane value: $raw');
  }
}

/// Supported presentation and generation locales.
enum LocaleCode {
  es('es'),
  en('en');

  const LocaleCode(this.value);
  final String value;

  String toJson() => value;

  static LocaleCode fromJson(String raw) {
    for (final LocaleCode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'LocaleCode', 'Unknown LocaleCode value: $raw');
  }
}

/// Generic model capacity tier (low=hydrogen default, mid=argon, high=carbon).
enum ModelTier {
  low('low'),
  mid('mid'),
  high('high');

  const ModelTier(this.value);
  final String value;

  String toJson() => value;

  static ModelTier fromJson(String raw) {
    for (final ModelTier item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'ModelTier', 'Unknown ModelTier value: $raw');
  }
}

/// Architectural section kinds selectable before /plan or recommended by AI.
enum PlannedSectionType {
  catalogDb('catalog_db'),
  decisionEvaluator('decision_evaluator'),
  ragAssistant('rag_assistant'),
  mediaGallery('media_gallery'),
  sandboxHtml('sandbox_html');

  const PlannedSectionType(this.value);
  final String value;

  String toJson() => value;

  static PlannedSectionType fromJson(String raw) {
    for (final PlannedSectionType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'PlannedSectionType', 'Unknown PlannedSectionType value: $raw');
  }
}

/// Vector distance metrics supported by Firestore Vector Search.
enum RagDistanceMeasure {
  cosine('COSINE'),
  euclidean('EUCLIDEAN'),
  dotProduct('DOT_PRODUCT');

  const RagDistanceMeasure(this.value);
  final String value;

  String toJson() => value;

  static RagDistanceMeasure fromJson(String raw) {
    for (final RagDistanceMeasure item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'RagDistanceMeasure', 'Unknown RagDistanceMeasure value: $raw');
  }
}

/// Per-model thinking/reasoning effort mapped to google.genai.types.ThinkingLevel.
enum ReasoningEffort {
  minimal('minimal'),
  low('low'),
  medium('medium'),
  high('high'),
  xhigh('xhigh');

  const ReasoningEffort(this.value);
  final String value;

  String toJson() => value;

  static ReasoningEffort fromJson(String raw) {
    for (final ReasoningEffort item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'ReasoningEffort', 'Unknown ReasoningEffort value: $raw');
  }
}

/// Supported runtime API keys managed from the Control Plane Configuration tab.
enum SecretProviderKey {
  geminiApiKey('gemini_api_key'),
  cloudflareAccountId('cloudflare_account_id'),
  cloudflareApiToken('cloudflare_api_token'),
  jevApiKey('jev_api_key'),
  byokApiKey('byok_api_key'),
  githubToken('github_token'),
  telegramBotToken('telegram_bot_token'),
  telegramChatId('telegram_chat_id');

  const SecretProviderKey(this.value);
  final String value;

  String toJson() => value;

  static SecretProviderKey fromJson(String raw) {
    for (final SecretProviderKey item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SecretProviderKey', 'Unknown SecretProviderKey value: $raw');
  }
}

/// Selectable encrypted storage backend for Control Plane API keys and secrets.
enum SecretStorageTarget {
  backendLocal('backend_local'),
  gcp('gcp'),
  cloudflare('cloudflare'),
  hybridSync('hybrid_sync');

  const SecretStorageTarget(this.value);
  final String value;

  String toJson() => value;

  static SecretStorageTarget fromJson(String raw) {
    for (final SecretStorageTarget item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SecretStorageTarget', 'Unknown SecretStorageTarget value: $raw');
  }
}

/// Calibrated visual indicator levels for System 1 evaluations.
enum SemaphoreLevel {
  strong('strong'),
  medium('medium'),
  weak('weak');

  const SemaphoreLevel(this.value);
  final String value;

  String toJson() => value;

  static SemaphoreLevel fromJson(String raw) {
    for (final SemaphoreLevel item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SemaphoreLevel', 'Unknown SemaphoreLevel value: $raw');
  }
}

/// Lifecycle states of a managed website.
enum SiteStatus {
  draft('draft'),
  planned('planned'),
  building('building'),
  published('published'),
  archived('archived'),
  error('error');

  const SiteStatus(this.value);
  final String value;

  String toJson() => value;

  static SiteStatus fromJson(String raw) {
    for (final SiteStatus item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SiteStatus', 'Unknown SiteStatus value: $raw');
  }
}

/// Supported heterogeneous context source types ingested from Flutter Admin.
enum SourceType {
  githubRepo('github_repo'),
  pdfDocument('pdf_document'),
  markdownUrl('markdown_url'),
  rawText('raw_text'),
  mediaAsset('media_asset');

  const SourceType(this.value);
  final String value;

  String toJson() => value;

  static SourceType fromJson(String raw) {
    for (final SourceType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SourceType', 'Unknown SourceType value: $raw');
  }
}

/// Data persistence strategy chosen during /plan.
enum StorageStrategy {
  firestoreCollection('firestore_collection'),
  firestoreVectorRag('firestore_vector_rag'),
  staticCdn('static_cdn');

  const StorageStrategy(this.value);
  final String value;

  String toJson() => value;

  static StorageStrategy fromJson(String raw) {
    for (final StorageStrategy item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'StorageStrategy', 'Unknown StorageStrategy value: $raw');
  }
}

/// Styles Refero design token presets for Astro + React output.
enum StyleTheme {
  minimal('minimal'),
  terminal('terminal'),
  bento('bento'),
  brutalist('brutalist');

  const StyleTheme(this.value);
  final String value;

  String toJson() => value;

  static StyleTheme fromJson(String raw) {
    for (final StyleTheme item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'StyleTheme', 'Unknown StyleTheme value: $raw');
  }
}

/// Supported values for `InferenceBinding.primaryProvider`.
abstract final class PrimaryProviderConstants {
  static const String firestoreNative = 'firestore_native';

  static final List<String> decisionProviders = <String>[
    for (final DecisionProvider p in DecisionProvider.values) p.value,
  ];

  static final List<String> generativeProviders = <String>[
    for (final GenerativeProvider p in GenerativeProvider.values) p.value,
  ];

  static final List<String> allValues = <String>[
    firestoreNative,
    ...decisionProviders,
    ...generativeProviders,
  ];
}

/// Returns true when [modelName] or [modelTier] resolves to argon/carbon.
bool isArgonOrCarbonModel({
  String? modelName,
  ModelTier modelTier = ModelTier.low,
}) {
  if (modelName != null && modelName.trim().isNotEmpty) {
    final String lower = modelName.toLowerCase();
    return lower.contains('argon') || lower.contains('carbon');
  }
  return modelTier == ModelTier.mid || modelTier == ModelTier.high;
}

/// Returns supported [ReasoningEffort] levels for a given model/tier/endpoint.
List<ReasoningEffort> allowedEffortsForModel({
  String? modelName,
  ModelTier modelTier = ModelTier.low,
  String? provider,
}) {
  final String lower = (modelName ?? '').trim().toLowerCase();
  final String providerLower = (provider ?? '').trim().toLowerCase();
  if (lower.contains('gemini-decision') ||
      lower.contains('clef') ||
      lower.contains('jev-decision') ||
      lower.contains('calibrated-rubric') ||
      providerLower == 'gemini_decisions' ||
      providerLower == 'cloudflare_clef' ||
      providerLower == 'jev_api' ||
      providerLower == 'calibrated_fallback') {
    return const <ReasoningEffort>[ReasoningEffort.minimal, ReasoningEffort.low];
  }
  if (isArgonOrCarbonModel(modelName: modelName, modelTier: modelTier) ||
      lower.contains('o1')) {
    return const <ReasoningEffort>[
      ReasoningEffort.low,
      ReasoningEffort.medium,
      ReasoningEffort.high,
    ];
  }
  if (providerLower == 'ollama_local' || lower.contains(':')) {
    return const <ReasoningEffort>[
      ReasoningEffort.minimal,
      ReasoningEffort.low,
      ReasoningEffort.medium,
      ReasoningEffort.high,
    ];
  }
  if (lower.contains('hydrogen') ||
      lower.contains('flash') ||
      lower.contains('lite') ||
      lower.contains('gpt-5') ||
      lower.contains('gpt-6') ||
      lower.contains('o3') ||
      lower.contains('o4') ||
      lower.contains('deepseek-r1') ||
      lower.contains('qwq') ||
      lower.contains('thinking')) {
    return const <ReasoningEffort>[
      ReasoningEffort.minimal,
      ReasoningEffort.low,
      ReasoningEffort.medium,
      ReasoningEffort.high,
      ReasoningEffort.xhigh,
    ];
  }
  if (lower.startsWith('gpt-4') ||
      lower.startsWith('claude') ||
      lower.startsWith('llama') ||
      lower.startsWith('mistral') ||
      lower.startsWith('mixtral')) {
    return const <ReasoningEffort>[
      ReasoningEffort.low,
      ReasoningEffort.medium,
      ReasoningEffort.high,
    ];
  }
  return const <ReasoningEffort>[
    ReasoningEffort.minimal,
    ReasoningEffort.low,
    ReasoningEffort.medium,
    ReasoningEffort.high,
    ReasoningEffort.xhigh,
  ];
}

/// Validates that [reasoningEffort] is supported by [modelName] / [modelTier].
/// Mirrors `validate_model_and_effort` in `backend/app/schemas/inference.py`.
void validateModelAndEffort({
  String? modelName,
  required ModelTier modelTier,
  required ReasoningEffort reasoningEffort,
  String? provider,
}) {
  final List<ReasoningEffort> allowed = allowedEffortsForModel(
    modelName: modelName,
    modelTier: modelTier,
    provider: provider,
  );
  if (!allowed.contains(reasoningEffort)) {
    final String target = (modelName != null && modelName.trim().isNotEmpty)
        ? modelName
        : 'tier:${modelTier.value}';
    if (isArgonOrCarbonModel(modelName: modelName, modelTier: modelTier)) {
      throw ArgumentError.value(
        reasoningEffort.value,
        'reasoningEffort',
        "Reasoning effort '${reasoningEffort.value}' is only supported on "
            "hydrogen (low tier), not on '$target'.",
      );
    }
    throw ArgumentError.value(
      reasoningEffort.value,
      'reasoningEffort',
      "Reasoning effort '${reasoningEffort.value}' is not supported on '$target'.",
    );
  }
}

/// Pre-configured technical decisions and active providers managed in Configuration.
class AdminSettingsPayload {
  const AdminSettingsPayload({
    this.byokDefaultModel = 'gpt-6-luna',
    this.byokOpenaiBaseUrl = 'https://api.openai.com/v1/chat/completions',
    this.dataPlaneRateLimitPerMin = 30,
    this.defaultDecisionProvider = DecisionProvider.geminiDecisions,
    this.defaultDeploymentTarget = DeploymentTarget.gcpPrimary,
    this.defaultGenerativeProvider = GenerativeProvider.geminiAiStudio,
    this.defaultModelTier = ModelTier.low,
    this.defaultReasoningEffort = ReasoningEffort.high,
    this.defaultSecretStorage = SecretStorageTarget.gcp,
    this.demoPanelIsolatedNetwork = true,
    this.enabledDecisionProviders = const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback],
    this.enabledGenerativeProviders = const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible],
    this.enabledThemes = const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist],
    this.jevApiUrl = 'https://api.jev.ai/v1/decide',
    this.ollamaBaseUrl = 'http://localhost:11434',
    this.ollamaDefaultModel = 'gemma3:4b',
    this.portfolioDeploymentTarget = DeploymentTarget.hybridLoadBalanced,
    this.useVertexAi = false,
  });

  final String byokDefaultModel;
  final String byokOpenaiBaseUrl;
  final int dataPlaneRateLimitPerMin;
  final DecisionProvider defaultDecisionProvider;
  final DeploymentTarget defaultDeploymentTarget;
  final GenerativeProvider defaultGenerativeProvider;
  final ModelTier defaultModelTier;
  final ReasoningEffort defaultReasoningEffort;
  final SecretStorageTarget defaultSecretStorage;
  final bool demoPanelIsolatedNetwork;
  final List<DecisionProvider> enabledDecisionProviders;
  final List<GenerativeProvider> enabledGenerativeProviders;
  final List<StyleTheme> enabledThemes;
  final String jevApiUrl;
  final String ollamaBaseUrl;
  final String ollamaDefaultModel;
  final DeploymentTarget portfolioDeploymentTarget;
  final bool useVertexAi;

  factory AdminSettingsPayload.fromJson(Map<String, dynamic> json) {
    return AdminSettingsPayload(
      byokDefaultModel: json['byok_default_model'] as String? ?? 'gpt-6-luna',
      byokOpenaiBaseUrl: json['byok_openai_base_url'] as String? ?? 'https://api.openai.com/v1/chat/completions',
      dataPlaneRateLimitPerMin: (json['data_plane_rate_limit_per_min'] as num?)?.toInt() ?? 30,
      defaultDecisionProvider: json['default_decision_provider'] == null ? DecisionProvider.geminiDecisions : DecisionProvider.fromJson(json['default_decision_provider'] as String),
      defaultDeploymentTarget: json['default_deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['default_deployment_target'] as String),
      defaultGenerativeProvider: json['default_generative_provider'] == null ? GenerativeProvider.geminiAiStudio : GenerativeProvider.fromJson(json['default_generative_provider'] as String),
      defaultModelTier: json['default_model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['default_model_tier'] as String),
      defaultReasoningEffort: json['default_reasoning_effort'] == null ? ReasoningEffort.high : ReasoningEffort.fromJson(json['default_reasoning_effort'] as String),
      defaultSecretStorage: json['default_secret_storage'] == null ? SecretStorageTarget.gcp : SecretStorageTarget.fromJson(json['default_secret_storage'] as String),
      demoPanelIsolatedNetwork: json['demo_panel_isolated_network'] as bool? ?? true,
      enabledDecisionProviders: json['enabled_decision_providers'] == null ? const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback] : (json['enabled_decision_providers'] as List<dynamic>).map<DecisionProvider>((dynamic e) => DecisionProvider.fromJson(e as String)).toList(),
      enabledGenerativeProviders: json['enabled_generative_providers'] == null ? const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible] : (json['enabled_generative_providers'] as List<dynamic>).map<GenerativeProvider>((dynamic e) => GenerativeProvider.fromJson(e as String)).toList(),
      enabledThemes: json['enabled_themes'] == null ? const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist] : (json['enabled_themes'] as List<dynamic>).map<StyleTheme>((dynamic e) => StyleTheme.fromJson(e as String)).toList(),
      jevApiUrl: json['jev_api_url'] as String? ?? 'https://api.jev.ai/v1/decide',
      ollamaBaseUrl: json['ollama_base_url'] as String? ?? 'http://localhost:11434',
      ollamaDefaultModel: json['ollama_default_model'] as String? ?? 'gemma3:4b',
      portfolioDeploymentTarget: json['portfolio_deployment_target'] == null ? DeploymentTarget.hybridLoadBalanced : DeploymentTarget.fromJson(json['portfolio_deployment_target'] as String),
      useVertexAi: json['use_vertex_ai'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'byok_default_model': byokDefaultModel,
      'byok_openai_base_url': byokOpenaiBaseUrl,
      'data_plane_rate_limit_per_min': dataPlaneRateLimitPerMin,
      'default_decision_provider': defaultDecisionProvider.toJson(),
      'default_deployment_target': defaultDeploymentTarget.toJson(),
      'default_generative_provider': defaultGenerativeProvider.toJson(),
      'default_model_tier': defaultModelTier.toJson(),
      'default_reasoning_effort': defaultReasoningEffort.toJson(),
      'default_secret_storage': defaultSecretStorage.toJson(),
      'demo_panel_isolated_network': demoPanelIsolatedNetwork,
      'enabled_decision_providers': enabledDecisionProviders.map((DecisionProvider e) => e.toJson()).toList(),
      'enabled_generative_providers': enabledGenerativeProviders.map((GenerativeProvider e) => e.toJson()).toList(),
      'enabled_themes': enabledThemes.map((StyleTheme e) => e.toJson()).toList(),
      'jev_api_url': jevApiUrl,
      'ollama_base_url': ollamaBaseUrl,
      'ollama_default_model': ollamaDefaultModel,
      'portfolio_deployment_target': portfolioDeploymentTarget.toJson(),
      'use_vertex_ai': useVertexAi,
    };
  }

  AdminSettingsPayload copyWith({
    String? byokDefaultModel,
    String? byokOpenaiBaseUrl,
    int? dataPlaneRateLimitPerMin,
    DecisionProvider? defaultDecisionProvider,
    DeploymentTarget? defaultDeploymentTarget,
    GenerativeProvider? defaultGenerativeProvider,
    ModelTier? defaultModelTier,
    ReasoningEffort? defaultReasoningEffort,
    SecretStorageTarget? defaultSecretStorage,
    bool? demoPanelIsolatedNetwork,
    List<DecisionProvider>? enabledDecisionProviders,
    List<GenerativeProvider>? enabledGenerativeProviders,
    List<StyleTheme>? enabledThemes,
    String? jevApiUrl,
    String? ollamaBaseUrl,
    String? ollamaDefaultModel,
    DeploymentTarget? portfolioDeploymentTarget,
    bool? useVertexAi,
  }) {
    return AdminSettingsPayload(
      byokDefaultModel: byokDefaultModel ?? this.byokDefaultModel,
      byokOpenaiBaseUrl: byokOpenaiBaseUrl ?? this.byokOpenaiBaseUrl,
      dataPlaneRateLimitPerMin: dataPlaneRateLimitPerMin ?? this.dataPlaneRateLimitPerMin,
      defaultDecisionProvider: defaultDecisionProvider ?? this.defaultDecisionProvider,
      defaultDeploymentTarget: defaultDeploymentTarget ?? this.defaultDeploymentTarget,
      defaultGenerativeProvider: defaultGenerativeProvider ?? this.defaultGenerativeProvider,
      defaultModelTier: defaultModelTier ?? this.defaultModelTier,
      defaultReasoningEffort: defaultReasoningEffort ?? this.defaultReasoningEffort,
      defaultSecretStorage: defaultSecretStorage ?? this.defaultSecretStorage,
      demoPanelIsolatedNetwork: demoPanelIsolatedNetwork ?? this.demoPanelIsolatedNetwork,
      enabledDecisionProviders: enabledDecisionProviders ?? this.enabledDecisionProviders,
      enabledGenerativeProviders: enabledGenerativeProviders ?? this.enabledGenerativeProviders,
      enabledThemes: enabledThemes ?? this.enabledThemes,
      jevApiUrl: jevApiUrl ?? this.jevApiUrl,
      ollamaBaseUrl: ollamaBaseUrl ?? this.ollamaBaseUrl,
      ollamaDefaultModel: ollamaDefaultModel ?? this.ollamaDefaultModel,
      portfolioDeploymentTarget: portfolioDeploymentTarget ?? this.portfolioDeploymentTarget,
      useVertexAi: useVertexAi ?? this.useVertexAi,
    );
  }
}

/// Complete Control Plane configuration and masked secret vault state.
class AdminSettingsResponse {
  const AdminSettingsResponse({
    this.purgedExpiredKeys = const <SecretProviderKey>[],
    required this.secrets,
    required this.settings,
    required this.updatedAt,
  });

  final List<SecretProviderKey> purgedExpiredKeys;
  final List<SecretStatusItem> secrets;
  final AdminSettingsPayload settings;
  final DateTime updatedAt;

  factory AdminSettingsResponse.fromJson(Map<String, dynamic> json) {
    return AdminSettingsResponse(
      purgedExpiredKeys: json['purged_expired_keys'] == null ? const <SecretProviderKey>[] : (json['purged_expired_keys'] as List<dynamic>).map<SecretProviderKey>((dynamic e) => SecretProviderKey.fromJson(e as String)).toList(),
      secrets: (json['secrets'] as List<dynamic>).map<SecretStatusItem>((dynamic e) => SecretStatusItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      settings: AdminSettingsPayload.fromJson(Map<String, dynamic>.from(json['settings'] as Map<dynamic, dynamic>)),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'purged_expired_keys': purgedExpiredKeys.map((SecretProviderKey e) => e.toJson()).toList(),
      'secrets': secrets.map((SecretStatusItem e) => e.toJson()).toList(),
      'settings': settings.toJson(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  AdminSettingsResponse copyWith({
    List<SecretProviderKey>? purgedExpiredKeys,
    List<SecretStatusItem>? secrets,
    AdminSettingsPayload? settings,
    DateTime? updatedAt,
  }) {
    return AdminSettingsResponse(
      purgedExpiredKeys: purgedExpiredKeys ?? this.purgedExpiredKeys,
      secrets: secrets ?? this.secrets,
      settings: settings ?? this.settings,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Approved (possibly user-modified) SiteBlueprint submitted to build a SiteSpec.
class BuildSiteRequest {
  const BuildSiteRequest({
    required this.blueprint,
    this.customDomain,
    this.publishImmediately = true,
  });

  final SiteBlueprint blueprint;
  final String? customDomain;
  final bool publishImmediately;

  factory BuildSiteRequest.fromJson(Map<String, dynamic> json) {
    return BuildSiteRequest(
      blueprint: SiteBlueprint.fromJson(Map<String, dynamic>.from(json['blueprint'] as Map<dynamic, dynamic>)),
      customDomain: json['custom_domain'] as String?,
      publishImmediately: json['publish_immediately'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint': blueprint.toJson(),
      if (customDomain case final v?) 'custom_domain': v,
      'publish_immediately': publishImmediately,
    };
  }

  BuildSiteRequest copyWith({
    SiteBlueprint? blueprint,
    Object? customDomain = _unset,
    bool? publishImmediately,
  }) {
    return BuildSiteRequest(
      blueprint: blueprint ?? this.blueprint,
      customDomain: identical(customDomain, _unset) ? this.customDomain : customDomain as String?,
      publishImmediately: publishImmediately ?? this.publishImmediately,
    );
  }
}

/// Published SiteSpec and summary of provisioned collections/indexes.
class BuildSiteResponse {
  const BuildSiteResponse({
    required this.collectionsProvisioned,
    required this.ragIndexesConfigured,
    required this.siteSpec,
    this.telegramNotified = false,
  });

  final List<String> collectionsProvisioned;
  final List<String> ragIndexesConfigured;
  final SiteSpec siteSpec;
  final bool telegramNotified;

  factory BuildSiteResponse.fromJson(Map<String, dynamic> json) {
    return BuildSiteResponse(
      collectionsProvisioned: (json['collections_provisioned'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      ragIndexesConfigured: (json['rag_indexes_configured'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      telegramNotified: json['telegram_notified'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collections_provisioned': collectionsProvisioned,
      'rag_indexes_configured': ragIndexesConfigured,
      'site_spec': siteSpec.toJson(),
      'telegram_notified': telegramNotified,
    };
  }

  BuildSiteResponse copyWith({
    List<String>? collectionsProvisioned,
    List<String>? ragIndexesConfigured,
    SiteSpec? siteSpec,
    bool? telegramNotified,
  }) {
    return BuildSiteResponse(
      collectionsProvisioned: collectionsProvisioned ?? this.collectionsProvisioned,
      ragIndexesConfigured: ragIndexesConfigured ?? this.ragIndexesConfigured,
      siteSpec: siteSpec ?? this.siteSpec,
      telegramNotified: telegramNotified ?? this.telegramNotified,
    );
  }
}

/// SHA-256 deterministic response cache settings.
class CachePolicy {
  const CachePolicy({
    this.enabled = true,
    this.hashAlgorithm = 'sha256',
    this.ttlSeconds = 3600,
  });

  final bool enabled;
  final String hashAlgorithm;
  final int ttlSeconds;

  factory CachePolicy.fromJson(Map<String, dynamic> json) {
    return CachePolicy(
      enabled: json['enabled'] as bool? ?? true,
      hashAlgorithm: json['hash_algorithm'] as String? ?? 'sha256',
      ttlSeconds: (json['ttl_seconds'] as num?)?.toInt() ?? 3600,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'enabled': enabled,
      'hash_algorithm': hashAlgorithm,
      'ttl_seconds': ttlSeconds,
    };
  }

  CachePolicy copyWith({
    bool? enabled,
    String? hashAlgorithm,
    int? ttlSeconds,
  }) {
    return CachePolicy(
      enabled: enabled ?? this.enabled,
      hashAlgorithm: hashAlgorithm ?? this.hashAlgorithm,
      ttlSeconds: ttlSeconds ?? this.ttlSeconds,
    );
  }
}

/// Controlled fault-injection payload for Chaos Engineering tests.
class ChaosTriggerRequest {
  const ChaosTriggerRequest({
    this.notifyTelegram = true,
    this.reason = 'chaos-test-500',
  });

  final bool notifyTelegram;
  final String reason;

  factory ChaosTriggerRequest.fromJson(Map<String, dynamic> json) {
    return ChaosTriggerRequest(
      notifyTelegram: json['notify_telegram'] as bool? ?? true,
      reason: json['reason'] as String? ?? 'chaos-test-500',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'notify_telegram': notifyTelegram,
      'reason': reason,
    };
  }

  ChaosTriggerRequest copyWith({
    bool? notifyTelegram,
    String? reason,
  }) {
    return ChaosTriggerRequest(
      notifyTelegram: notifyTelegram ?? this.notifyTelegram,
      reason: reason ?? this.reason,
    );
  }
}

/// Diagnostic payload when chaos fault simulation completes or is suppressed.
class ChaosTriggerResponse {
  const ChaosTriggerResponse({
    required this.reason,
    required this.timestamp,
    required this.triggered,
  });

  final String reason;
  final DateTime timestamp;
  final bool triggered;

  factory ChaosTriggerResponse.fromJson(Map<String, dynamic> json) {
    return ChaosTriggerResponse(
      reason: json['reason'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      triggered: json['triggered'] as bool,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'reason': reason,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'triggered': triggered,
    };
  }

  ChaosTriggerResponse copyWith({
    String? reason,
    DateTime? timestamp,
    bool? triggered,
  }) {
    return ChaosTriggerResponse(
      reason: reason ?? this.reason,
      timestamp: timestamp ?? this.timestamp,
      triggered: triggered ?? this.triggered,
    );
  }
}

/// Typed field schema for a dynamic Firestore collection.
class CollectionFieldSpec {
  const CollectionFieldSpec({
    this.description = '',
    required this.fieldType,
    this.filterable = false,
    required this.name,
    this.required = true,
    this.sortable = false,
  });

  final String description;
  final CollectionFieldType fieldType;
  final bool filterable;
  final String name;
  final bool required;
  final bool sortable;

  factory CollectionFieldSpec.fromJson(Map<String, dynamic> json) {
    return CollectionFieldSpec(
      description: json['description'] as String? ?? '',
      fieldType: CollectionFieldType.fromJson(json['field_type'] as String),
      filterable: json['filterable'] as bool? ?? false,
      name: json['name'] as String,
      required: json['required'] as bool? ?? true,
      sortable: json['sortable'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'description': description,
      'field_type': fieldType.toJson(),
      'filterable': filterable,
      'name': name,
      'required': required,
      'sortable': sortable,
    };
  }

  CollectionFieldSpec copyWith({
    String? description,
    CollectionFieldType? fieldType,
    bool? filterable,
    String? name,
    bool? required,
    bool? sortable,
  }) {
    return CollectionFieldSpec(
      description: description ?? this.description,
      fieldType: fieldType ?? this.fieldType,
      filterable: filterable ?? this.filterable,
      name: name ?? this.name,
      required: required ?? this.required,
      sortable: sortable ?? this.sortable,
    );
  }
}

/// Zero-token Firestore collection query payload served to Astro + React.
class CollectionQueryResponse {
  const CollectionQueryResponse({
    required this.collectionName,
    required this.items,
    required this.siteId,
    this.tokensConsumed = 0,
    required this.total,
  });

  final String collectionName;
  final List<Map<String, dynamic>> items;
  final String siteId;
  final int tokensConsumed;
  final int total;

  factory CollectionQueryResponse.fromJson(Map<String, dynamic> json) {
    return CollectionQueryResponse(
      collectionName: json['collection_name'] as String,
      items: (json['items'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      siteId: json['site_id'] as String,
      tokensConsumed: (json['tokens_consumed'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'items': items,
      'site_id': siteId,
      'tokens_consumed': tokensConsumed,
      'total': total,
    };
  }

  CollectionQueryResponse copyWith({
    String? collectionName,
    List<Map<String, dynamic>>? items,
    String? siteId,
    int? tokensConsumed,
    int? total,
  }) {
    return CollectionQueryResponse(
      collectionName: collectionName ?? this.collectionName,
      items: items ?? this.items,
      siteId: siteId ?? this.siteId,
      tokensConsumed: tokensConsumed ?? this.tokensConsumed,
      total: total ?? this.total,
    );
  }
}

/// Validated React island or static Astro component specification.
class ComponentSpec {
  const ComponentSpec({
    required this.bindingId,
    this.collectionName,
    required this.componentId,
    required this.componentKind,
    required this.engineType,
    this.props = const <String, dynamic>{},
    this.sandboxIframe,
    required this.widgetId,
  });

  final String bindingId;
  final String? collectionName;
  final String componentId;
  final String componentKind;
  final InferenceEngineType engineType;
  final Map<String, dynamic> props;
  final SandboxIframeConfig? sandboxIframe;
  final String widgetId;

  factory ComponentSpec.fromJson(Map<String, dynamic> json) {
    return ComponentSpec(
      bindingId: json['binding_id'] as String,
      collectionName: json['collection_name'] as String?,
      componentId: json['component_id'] as String,
      componentKind: json['component_kind'] as String,
      engineType: InferenceEngineType.fromJson(json['engine_type'] as String),
      props: json['props'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['props'] as Map<dynamic, dynamic>),
      sandboxIframe: json['sandbox_iframe'] == null ? null : SandboxIframeConfig.fromJson(Map<String, dynamic>.from(json['sandbox_iframe'] as Map<dynamic, dynamic>)),
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'binding_id': bindingId,
      if (collectionName case final v?) 'collection_name': v,
      'component_id': componentId,
      'component_kind': componentKind,
      'engine_type': engineType.toJson(),
      'props': props,
      if (sandboxIframe case final v?) 'sandbox_iframe': v.toJson(),
      'widget_id': widgetId,
    };
  }

  ComponentSpec copyWith({
    String? bindingId,
    Object? collectionName = _unset,
    String? componentId,
    String? componentKind,
    InferenceEngineType? engineType,
    Map<String, dynamic>? props,
    Object? sandboxIframe = _unset,
    String? widgetId,
  }) {
    return ComponentSpec(
      bindingId: bindingId ?? this.bindingId,
      collectionName: identical(collectionName, _unset) ? this.collectionName : collectionName as String?,
      componentId: componentId ?? this.componentId,
      componentKind: componentKind ?? this.componentKind,
      engineType: engineType ?? this.engineType,
      props: props ?? this.props,
      sandboxIframe: identical(sandboxIframe, _unset) ? this.sandboxIframe : sandboxIframe as SandboxIframeConfig?,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Heterogeneous source attached by Admin (GitHub repo, PDF, URL, media).
class ContextSource {
  const ContextSource({
    this.contentSha256,
    this.etag,
    this.metadata = const <String, String>{},
    required this.sourceId,
    required this.sourceType,
    this.title,
    required this.uriOrRef,
  });

  final String? contentSha256;
  final String? etag;
  final Map<String, String> metadata;
  final String sourceId;
  final SourceType sourceType;
  final String? title;
  final String uriOrRef;

  factory ContextSource.fromJson(Map<String, dynamic> json) {
    return ContextSource(
      contentSha256: json['content_sha256'] as String?,
      etag: json['etag'] as String?,
      metadata: json['metadata'] == null ? const <String, String>{} : (json['metadata'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      sourceId: json['source_id'] as String,
      sourceType: SourceType.fromJson(json['source_type'] as String),
      title: json['title'] as String?,
      uriOrRef: json['uri_or_ref'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (contentSha256 case final v?) 'content_sha256': v,
      if (etag case final v?) 'etag': v,
      'metadata': metadata,
      'source_id': sourceId,
      'source_type': sourceType.toJson(),
      if (title case final v?) 'title': v,
      'uri_or_ref': uriOrRef,
    };
  }

  ContextSource copyWith({
    Object? contentSha256 = _unset,
    Object? etag = _unset,
    Map<String, String>? metadata,
    String? sourceId,
    SourceType? sourceType,
    Object? title = _unset,
    String? uriOrRef,
  }) {
    return ContextSource(
      contentSha256: identical(contentSha256, _unset) ? this.contentSha256 : contentSha256 as String?,
      etag: identical(etag, _unset) ? this.etag : etag as String?,
      metadata: metadata ?? this.metadata,
      sourceId: sourceId ?? this.sourceId,
      sourceType: sourceType ?? this.sourceType,
      title: identical(title, _unset) ? this.title : title as String?,
      uriOrRef: uriOrRef ?? this.uriOrRef,
    );
  }
}

/// Calibrated result for a single System 1 decision question.
class DecisionAnswerResult {
  const DecisionAnswerResult({
    required this.confidence,
    this.expectedScore,
    required this.normalizedScore,
    this.noulProbability,
    this.probabilities = const <DecisionOptionProbability>[],
    required this.questionId,
    required this.semaphore,
    required this.type,
    required this.winningOption,
  });

  final double confidence;
  final double? expectedScore;
  final double normalizedScore;
  final double? noulProbability;
  final List<DecisionOptionProbability> probabilities;
  final String questionId;
  final SemaphoreLevel semaphore;
  final DecisionQuestionType type;
  final String winningOption;

  factory DecisionAnswerResult.fromJson(Map<String, dynamic> json) {
    return DecisionAnswerResult(
      confidence: (json['confidence'] as num).toDouble(),
      expectedScore: (json['expected_score'] as num?)?.toDouble(),
      normalizedScore: (json['normalized_score'] as num).toDouble(),
      noulProbability: (json['noul_probability'] as num?)?.toDouble(),
      probabilities: json['probabilities'] == null ? const <DecisionOptionProbability>[] : (json['probabilities'] as List<dynamic>).map<DecisionOptionProbability>((dynamic e) => DecisionOptionProbability.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      questionId: json['question_id'] as String,
      semaphore: SemaphoreLevel.fromJson(json['semaphore'] as String),
      type: DecisionQuestionType.fromJson(json['type'] as String),
      winningOption: json['winning_option'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'confidence': confidence,
      if (expectedScore case final v?) 'expected_score': v,
      'normalized_score': normalizedScore,
      if (noulProbability case final v?) 'noul_probability': v,
      'probabilities': probabilities.map((DecisionOptionProbability e) => e.toJson()).toList(),
      'question_id': questionId,
      'semaphore': semaphore.toJson(),
      'type': type.toJson(),
      'winning_option': winningOption,
    };
  }

  DecisionAnswerResult copyWith({
    double? confidence,
    Object? expectedScore = _unset,
    double? normalizedScore,
    Object? noulProbability = _unset,
    List<DecisionOptionProbability>? probabilities,
    String? questionId,
    SemaphoreLevel? semaphore,
    DecisionQuestionType? type,
    String? winningOption,
  }) {
    return DecisionAnswerResult(
      confidence: confidence ?? this.confidence,
      expectedScore: identical(expectedScore, _unset) ? this.expectedScore : expectedScore as double?,
      normalizedScore: normalizedScore ?? this.normalizedScore,
      noulProbability: identical(noulProbability, _unset) ? this.noulProbability : noulProbability as double?,
      probabilities: probabilities ?? this.probabilities,
      questionId: questionId ?? this.questionId,
      semaphore: semaphore ?? this.semaphore,
      type: type ?? this.type,
      winningOption: winningOption ?? this.winningOption,
    );
  }
}

/// Input payload for System 1 parallel decision evaluation.
class DecisionEvaluationRequest {
  const DecisionEvaluationRequest({
    this.clientIp,
    this.fallbackProviders = const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback],
    required this.inputText,
    this.modelName,
    this.plane = InferencePlane.dataPlane,
    this.provider,
    required this.questions,
    this.siteId = 'global',
    this.useCache = true,
    this.widgetId = 'decision-widget',
  });

  final String? clientIp;
  final List<DecisionProvider> fallbackProviders;
  final String inputText;
  final String? modelName;
  final InferencePlane plane;
  final DecisionProvider? provider;
  final List<DecisionQuestionSpec> questions;
  final String siteId;
  final bool useCache;
  final String widgetId;

  factory DecisionEvaluationRequest.fromJson(Map<String, dynamic> json) {
    return DecisionEvaluationRequest(
      clientIp: json['client_ip'] as String?,
      fallbackProviders: json['fallback_providers'] == null ? const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback] : (json['fallback_providers'] as List<dynamic>).map<DecisionProvider>((dynamic e) => DecisionProvider.fromJson(e as String)).toList(),
      inputText: json['input_text'] as String,
      modelName: json['model_name'] as String?,
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      provider: json['provider'] == null ? null : DecisionProvider.fromJson(json['provider'] as String),
      questions: (json['questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      siteId: json['site_id'] as String? ?? 'global',
      useCache: json['use_cache'] as bool? ?? true,
      widgetId: json['widget_id'] as String? ?? 'decision-widget',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (clientIp case final v?) 'client_ip': v,
      'fallback_providers': fallbackProviders.map((DecisionProvider e) => e.toJson()).toList(),
      'input_text': inputText,
      if (modelName case final v?) 'model_name': v,
      'plane': plane.toJson(),
      if (provider case final v?) 'provider': v.toJson(),
      'questions': questions.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      'site_id': siteId,
      'use_cache': useCache,
      'widget_id': widgetId,
    };
  }

  DecisionEvaluationRequest copyWith({
    Object? clientIp = _unset,
    List<DecisionProvider>? fallbackProviders,
    String? inputText,
    Object? modelName = _unset,
    InferencePlane? plane,
    Object? provider = _unset,
    List<DecisionQuestionSpec>? questions,
    String? siteId,
    bool? useCache,
    String? widgetId,
  }) {
    return DecisionEvaluationRequest(
      clientIp: identical(clientIp, _unset) ? this.clientIp : clientIp as String?,
      fallbackProviders: fallbackProviders ?? this.fallbackProviders,
      inputText: inputText ?? this.inputText,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      plane: plane ?? this.plane,
      provider: identical(provider, _unset) ? this.provider : provider as DecisionProvider?,
      questions: questions ?? this.questions,
      siteId: siteId ?? this.siteId,
      useCache: useCache ?? this.useCache,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Unified output from Gemini Decisions API, Clef, Jev, or Calibrated Fallback.
class DecisionEvaluationResponse {
  const DecisionEvaluationResponse({
    required this.answers,
    required this.cacheKeySha256,
    this.cached = false,
    this.fallbackTriggered = false,
    this.inputTokens = 0,
    required this.latencyMs,
    required this.modelUsed,
    this.outputTokens = 0,
    required this.plane,
    required this.providerUsed,
    required this.requestId,
  });

  final Map<String, DecisionAnswerResult> answers;
  final String cacheKeySha256;
  final bool cached;
  final bool fallbackTriggered;
  final int inputTokens;
  final double latencyMs;
  final String modelUsed;
  final int outputTokens;
  final InferencePlane plane;
  final DecisionProvider providerUsed;
  final String requestId;

  factory DecisionEvaluationResponse.fromJson(Map<String, dynamic> json) {
    return DecisionEvaluationResponse(
      answers: (json['answers'] as Map<dynamic, dynamic>).map<String, DecisionAnswerResult>((dynamic k, dynamic v) => MapEntry<String, DecisionAnswerResult>(k as String, DecisionAnswerResult.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>)))),
      cacheKeySha256: json['cache_key_sha256'] as String,
      cached: json['cached'] as bool? ?? false,
      fallbackTriggered: json['fallback_triggered'] as bool? ?? false,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num).toDouble(),
      modelUsed: json['model_used'] as String,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      plane: InferencePlane.fromJson(json['plane'] as String),
      providerUsed: DecisionProvider.fromJson(json['provider_used'] as String),
      requestId: json['request_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'answers': answers.map<String, dynamic>((String k, DecisionAnswerResult v) => MapEntry<String, dynamic>(k, v.toJson())),
      'cache_key_sha256': cacheKeySha256,
      'cached': cached,
      'fallback_triggered': fallbackTriggered,
      'input_tokens': inputTokens,
      'latency_ms': latencyMs,
      'model_used': modelUsed,
      'output_tokens': outputTokens,
      'plane': plane.toJson(),
      'provider_used': providerUsed.toJson(),
      'request_id': requestId,
    };
  }

  DecisionEvaluationResponse copyWith({
    Map<String, DecisionAnswerResult>? answers,
    String? cacheKeySha256,
    bool? cached,
    bool? fallbackTriggered,
    int? inputTokens,
    double? latencyMs,
    String? modelUsed,
    int? outputTokens,
    InferencePlane? plane,
    DecisionProvider? providerUsed,
    String? requestId,
  }) {
    return DecisionEvaluationResponse(
      answers: answers ?? this.answers,
      cacheKeySha256: cacheKeySha256 ?? this.cacheKeySha256,
      cached: cached ?? this.cached,
      fallbackTriggered: fallbackTriggered ?? this.fallbackTriggered,
      inputTokens: inputTokens ?? this.inputTokens,
      latencyMs: latencyMs ?? this.latencyMs,
      modelUsed: modelUsed ?? this.modelUsed,
      outputTokens: outputTokens ?? this.outputTokens,
      plane: plane ?? this.plane,
      providerUsed: providerUsed ?? this.providerUsed,
      requestId: requestId ?? this.requestId,
    );
  }
}

/// Calibrated probability associated with a candidate choice or rubric level.
class DecisionOptionProbability {
  const DecisionOptionProbability({
    this.label,
    required this.optionId,
    required this.probability,
  });

  final String? label;
  final String optionId;
  final double probability;

  factory DecisionOptionProbability.fromJson(Map<String, dynamic> json) {
    return DecisionOptionProbability(
      label: json['label'] as String?,
      optionId: json['option_id'] as String,
      probability: (json['probability'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (label case final v?) 'label': v,
      'option_id': optionId,
      'probability': probability,
    };
  }

  DecisionOptionProbability copyWith({
    Object? label = _unset,
    String? optionId,
    double? probability,
  }) {
    return DecisionOptionProbability(
      label: identical(label, _unset) ? this.label : label as String?,
      optionId: optionId ?? this.optionId,
      probability: probability ?? this.probability,
    );
  }
}

/// Structured decision question compatible with gemini-decision-1, Clef, and Jev.
class DecisionQuestionSpec {
  const DecisionQuestionSpec({
    this.choiceCriteria,
    required this.instructions,
    this.noulFalseDescription,
    this.noulTrueDescription,
    required this.questionId,
    this.scoreCriteria,
    required this.type,
  });

  final Map<String, String>? choiceCriteria;
  final String instructions;
  final String? noulFalseDescription;
  final String? noulTrueDescription;
  final String questionId;
  final List<String>? scoreCriteria;
  final DecisionQuestionType type;

  factory DecisionQuestionSpec.fromJson(Map<String, dynamic> json) {
    return DecisionQuestionSpec(
      choiceCriteria: json['choice_criteria'] == null ? null : (json['choice_criteria'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      instructions: json['instructions'] as String,
      noulFalseDescription: json['noul_false_description'] as String?,
      noulTrueDescription: json['noul_true_description'] as String?,
      questionId: json['question_id'] as String,
      scoreCriteria: json['score_criteria'] == null ? null : (json['score_criteria'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      type: DecisionQuestionType.fromJson(json['type'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (choiceCriteria case final v?) 'choice_criteria': v,
      'instructions': instructions,
      if (noulFalseDescription case final v?) 'noul_false_description': v,
      if (noulTrueDescription case final v?) 'noul_true_description': v,
      'question_id': questionId,
      if (scoreCriteria case final v?) 'score_criteria': v,
      'type': type.toJson(),
    };
  }

  DecisionQuestionSpec copyWith({
    Object? choiceCriteria = _unset,
    String? instructions,
    Object? noulFalseDescription = _unset,
    Object? noulTrueDescription = _unset,
    String? questionId,
    Object? scoreCriteria = _unset,
    DecisionQuestionType? type,
  }) {
    return DecisionQuestionSpec(
      choiceCriteria: identical(choiceCriteria, _unset) ? this.choiceCriteria : choiceCriteria as Map<String, String>?,
      instructions: instructions ?? this.instructions,
      noulFalseDescription: identical(noulFalseDescription, _unset) ? this.noulFalseDescription : noulFalseDescription as String?,
      noulTrueDescription: identical(noulTrueDescription, _unset) ? this.noulTrueDescription : noulTrueDescription as String?,
      questionId: questionId ?? this.questionId,
      scoreCriteria: identical(scoreCriteria, _unset) ? this.scoreCriteria : scoreCriteria as List<String>?,
      type: type ?? this.type,
    );
  }
}

/// Styles Refero visual token configuration shared with Astro + Tailwind.
class DesignTokens {
  const DesignTokens({
    this.accentColor = '#10B981',
    this.backgroundColor = '#0B0F19',
    this.borderRadiusPx = 12,
    this.fontBody = 'Inter',
    this.fontHeading = 'Inter',
    this.primaryColor = '#2563EB',
    this.surfaceColor = '#111827',
    this.theme = StyleTheme.bento,
  });

  final String accentColor;
  final String backgroundColor;
  final int borderRadiusPx;
  final String fontBody;
  final String fontHeading;
  final String primaryColor;
  final String surfaceColor;
  final StyleTheme theme;

  factory DesignTokens.fromJson(Map<String, dynamic> json) {
    return DesignTokens(
      accentColor: json['accent_color'] as String? ?? '#10B981',
      backgroundColor: json['background_color'] as String? ?? '#0B0F19',
      borderRadiusPx: (json['border_radius_px'] as num?)?.toInt() ?? 12,
      fontBody: json['font_body'] as String? ?? 'Inter',
      fontHeading: json['font_heading'] as String? ?? 'Inter',
      primaryColor: json['primary_color'] as String? ?? '#2563EB',
      surfaceColor: json['surface_color'] as String? ?? '#111827',
      theme: json['theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['theme'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accent_color': accentColor,
      'background_color': backgroundColor,
      'border_radius_px': borderRadiusPx,
      'font_body': fontBody,
      'font_heading': fontHeading,
      'primary_color': primaryColor,
      'surface_color': surfaceColor,
      'theme': theme.toJson(),
    };
  }

  DesignTokens copyWith({
    String? accentColor,
    String? backgroundColor,
    int? borderRadiusPx,
    String? fontBody,
    String? fontHeading,
    String? primaryColor,
    String? surfaceColor,
    StyleTheme? theme,
  }) {
    return DesignTokens(
      accentColor: accentColor ?? this.accentColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
      fontBody: fontBody ?? this.fontBody,
      fontHeading: fontHeading ?? this.fontHeading,
      primaryColor: primaryColor ?? this.primaryColor,
      surfaceColor: surfaceColor ?? this.surfaceColor,
      theme: theme ?? this.theme,
    );
  }
}

/// Model metadata and supported ReasoningEffort levels discovered from an endpoint.
class DiscoveredModelInfo {
  const DiscoveredModelInfo({
    this.contextWindow,
    this.defaultEffort = ReasoningEffort.medium,
    required this.displayName,
    required this.modelId,
    this.parameterSize,
    this.supportedEfforts = const <ReasoningEffort>[ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high],
    this.supportsDecision = false,
    this.supportsGenerative = true,
  });

  final int? contextWindow;
  final ReasoningEffort defaultEffort;
  final String displayName;
  final String modelId;
  final String? parameterSize;
  final List<ReasoningEffort> supportedEfforts;
  final bool supportsDecision;
  final bool supportsGenerative;

  factory DiscoveredModelInfo.fromJson(Map<String, dynamic> json) {
    return DiscoveredModelInfo(
      contextWindow: (json['context_window'] as num?)?.toInt(),
      defaultEffort: json['default_effort'] == null ? ReasoningEffort.medium : ReasoningEffort.fromJson(json['default_effort'] as String),
      displayName: json['display_name'] as String,
      modelId: json['model_id'] as String,
      parameterSize: json['parameter_size'] as String?,
      supportedEfforts: json['supported_efforts'] == null ? const <ReasoningEffort>[ReasoningEffort.low, ReasoningEffort.medium, ReasoningEffort.high] : (json['supported_efforts'] as List<dynamic>).map<ReasoningEffort>((dynamic e) => ReasoningEffort.fromJson(e as String)).toList(),
      supportsDecision: json['supports_decision'] as bool? ?? false,
      supportsGenerative: json['supports_generative'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (contextWindow case final v?) 'context_window': v,
      'default_effort': defaultEffort.toJson(),
      'display_name': displayName,
      'model_id': modelId,
      if (parameterSize case final v?) 'parameter_size': v,
      'supported_efforts': supportedEfforts.map((ReasoningEffort e) => e.toJson()).toList(),
      'supports_decision': supportsDecision,
      'supports_generative': supportsGenerative,
    };
  }

  DiscoveredModelInfo copyWith({
    Object? contextWindow = _unset,
    ReasoningEffort? defaultEffort,
    String? displayName,
    String? modelId,
    Object? parameterSize = _unset,
    List<ReasoningEffort>? supportedEfforts,
    bool? supportsDecision,
    bool? supportsGenerative,
  }) {
    return DiscoveredModelInfo(
      contextWindow: identical(contextWindow, _unset) ? this.contextWindow : contextWindow as int?,
      defaultEffort: defaultEffort ?? this.defaultEffort,
      displayName: displayName ?? this.displayName,
      modelId: modelId ?? this.modelId,
      parameterSize: identical(parameterSize, _unset) ? this.parameterSize : parameterSize as String?,
      supportedEfforts: supportedEfforts ?? this.supportedEfforts,
      supportsDecision: supportsDecision ?? this.supportsDecision,
      supportsGenerative: supportsGenerative ?? this.supportsGenerative,
    );
  }
}

/// Input payload for generating vector embeddings.
class EmbeddingRequest {
  const EmbeddingRequest({
    this.modelName,
    this.plane = InferencePlane.controlPlane,
    this.provider,
    this.siteId = 'global',
    required this.texts,
    this.useVertexAi,
  });

  final String? modelName;
  final InferencePlane plane;
  final GenerativeProvider? provider;
  final String siteId;
  final List<String> texts;
  final bool? useVertexAi;

  factory EmbeddingRequest.fromJson(Map<String, dynamic> json) {
    return EmbeddingRequest(
      modelName: json['model_name'] as String?,
      plane: json['plane'] == null ? InferencePlane.controlPlane : InferencePlane.fromJson(json['plane'] as String),
      provider: json['provider'] == null ? null : GenerativeProvider.fromJson(json['provider'] as String),
      siteId: json['site_id'] as String? ?? 'global',
      texts: (json['texts'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      useVertexAi: json['use_vertex_ai'] as bool?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (modelName case final v?) 'model_name': v,
      'plane': plane.toJson(),
      if (provider case final v?) 'provider': v.toJson(),
      'site_id': siteId,
      'texts': texts,
      if (useVertexAi case final v?) 'use_vertex_ai': v,
    };
  }

  EmbeddingRequest copyWith({
    Object? modelName = _unset,
    InferencePlane? plane,
    Object? provider = _unset,
    String? siteId,
    List<String>? texts,
    Object? useVertexAi = _unset,
  }) {
    return EmbeddingRequest(
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      plane: plane ?? this.plane,
      provider: identical(provider, _unset) ? this.provider : provider as GenerativeProvider?,
      siteId: siteId ?? this.siteId,
      texts: texts ?? this.texts,
      useVertexAi: identical(useVertexAi, _unset) ? this.useVertexAi : useVertexAi as bool?,
    );
  }
}

/// Vector embedding output payload.
class EmbeddingResponse {
  const EmbeddingResponse({
    required this.dimensions,
    required this.latencyMs,
    required this.modelUsed,
    required this.providerUsed,
    required this.vectors,
  });

  final int dimensions;
  final double latencyMs;
  final String modelUsed;
  final GenerativeProvider providerUsed;
  final List<List<double>> vectors;

  factory EmbeddingResponse.fromJson(Map<String, dynamic> json) {
    return EmbeddingResponse(
      dimensions: (json['dimensions'] as num).toInt(),
      latencyMs: (json['latency_ms'] as num).toDouble(),
      modelUsed: json['model_used'] as String,
      providerUsed: GenerativeProvider.fromJson(json['provider_used'] as String),
      vectors: (json['vectors'] as List<dynamic>).map<List<double>>((dynamic row) => (row as List<dynamic>).map<double>((dynamic v) => (v as num).toDouble()).toList()).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'dimensions': dimensions,
      'latency_ms': latencyMs,
      'model_used': modelUsed,
      'provider_used': providerUsed.toJson(),
      'vectors': vectors,
    };
  }

  EmbeddingResponse copyWith({
    int? dimensions,
    double? latencyMs,
    String? modelUsed,
    GenerativeProvider? providerUsed,
    List<List<double>>? vectors,
  }) {
    return EmbeddingResponse(
      dimensions: dimensions ?? this.dimensions,
      latencyMs: latencyMs ?? this.latencyMs,
      modelUsed: modelUsed ?? this.modelUsed,
      providerUsed: providerUsed ?? this.providerUsed,
      vectors: vectors ?? this.vectors,
    );
  }
}

/// Request to test an AI provider endpoint and discover available models + efforts.
class EndpointProbeRequest {
  const EndpointProbeRequest({
    this.apiKeyOverride,
    this.endpointUrl,
    this.modelName,
    required this.provider,
    this.reasoningEffort,
    this.testPrompt,
  });

  final String? apiKeyOverride;
  final String? endpointUrl;
  final String? modelName;
  final String provider;
  final ReasoningEffort? reasoningEffort;
  final String? testPrompt;

  factory EndpointProbeRequest.fromJson(Map<String, dynamic> json) {
    return EndpointProbeRequest(
      apiKeyOverride: json['api_key_override'] as String?,
      endpointUrl: json['endpoint_url'] as String?,
      modelName: json['model_name'] as String?,
      provider: json['provider'] as String,
      reasoningEffort: json['reasoning_effort'] == null ? null : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      testPrompt: json['test_prompt'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (apiKeyOverride case final v?) 'api_key_override': v,
      if (endpointUrl case final v?) 'endpoint_url': v,
      if (modelName case final v?) 'model_name': v,
      'provider': provider,
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      if (testPrompt case final v?) 'test_prompt': v,
    };
  }

  EndpointProbeRequest copyWith({
    Object? apiKeyOverride = _unset,
    Object? endpointUrl = _unset,
    Object? modelName = _unset,
    String? provider,
    Object? reasoningEffort = _unset,
    Object? testPrompt = _unset,
  }) {
    return EndpointProbeRequest(
      apiKeyOverride: identical(apiKeyOverride, _unset) ? this.apiKeyOverride : apiKeyOverride as String?,
      endpointUrl: identical(endpointUrl, _unset) ? this.endpointUrl : endpointUrl as String?,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      provider: provider ?? this.provider,
      reasoningEffort: identical(reasoningEffort, _unset) ? this.reasoningEffort : reasoningEffort as ReasoningEffort?,
      testPrompt: identical(testPrompt, _unset) ? this.testPrompt : testPrompt as String?,
    );
  }
}

/// Live connectivity result, smoke-test output, and discovered models from an endpoint.
class EndpointProbeResponse {
  const EndpointProbeResponse({
    required this.configured,
    required this.endpointUrl,
    required this.latencyMs,
    required this.message,
    this.models = const <DiscoveredModelInfo>[],
    required this.provider,
    required this.reachable,
    this.smokeTestOutput,
    this.statusCode,
  });

  final bool configured;
  final String endpointUrl;
  final double latencyMs;
  final String message;
  final List<DiscoveredModelInfo> models;
  final String provider;
  final bool reachable;
  final String? smokeTestOutput;
  final int? statusCode;

  factory EndpointProbeResponse.fromJson(Map<String, dynamic> json) {
    return EndpointProbeResponse(
      configured: json['configured'] as bool,
      endpointUrl: json['endpoint_url'] as String,
      latencyMs: (json['latency_ms'] as num).toDouble(),
      message: json['message'] as String,
      models: json['models'] == null ? const <DiscoveredModelInfo>[] : (json['models'] as List<dynamic>).map<DiscoveredModelInfo>((dynamic e) => DiscoveredModelInfo.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      provider: json['provider'] as String,
      reachable: json['reachable'] as bool,
      smokeTestOutput: json['smoke_test_output'] as String?,
      statusCode: (json['status_code'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'configured': configured,
      'endpoint_url': endpointUrl,
      'latency_ms': latencyMs,
      'message': message,
      'models': models.map((DiscoveredModelInfo e) => e.toJson()).toList(),
      'provider': provider,
      'reachable': reachable,
      if (smokeTestOutput case final v?) 'smoke_test_output': v,
      if (statusCode case final v?) 'status_code': v,
    };
  }

  EndpointProbeResponse copyWith({
    bool? configured,
    String? endpointUrl,
    double? latencyMs,
    String? message,
    List<DiscoveredModelInfo>? models,
    String? provider,
    bool? reachable,
    Object? smokeTestOutput = _unset,
    Object? statusCode = _unset,
  }) {
    return EndpointProbeResponse(
      configured: configured ?? this.configured,
      endpointUrl: endpointUrl ?? this.endpointUrl,
      latencyMs: latencyMs ?? this.latencyMs,
      message: message ?? this.message,
      models: models ?? this.models,
      provider: provider ?? this.provider,
      reachable: reachable ?? this.reachable,
      smokeTestOutput: identical(smokeTestOutput, _unset) ? this.smokeTestOutput : smokeTestOutput as String?,
      statusCode: identical(statusCode, _unset) ? this.statusCode : statusCode as int?,
    );
  }
}

/// Static export and deployment target flags.
class ExportConfig {
  const ExportConfig({
    this.cloudflarePagesReady = true,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.githubPagesReady = true,
    this.zipExportEnabled = true,
  });

  final bool cloudflarePagesReady;
  final DeploymentTarget deploymentTarget;
  final bool githubPagesReady;
  final bool zipExportEnabled;

  factory ExportConfig.fromJson(Map<String, dynamic> json) {
    return ExportConfig(
      cloudflarePagesReady: json['cloudflare_pages_ready'] as bool? ?? true,
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      githubPagesReady: json['github_pages_ready'] as bool? ?? true,
      zipExportEnabled: json['zip_export_enabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cloudflare_pages_ready': cloudflarePagesReady,
      'deployment_target': deploymentTarget.toJson(),
      'github_pages_ready': githubPagesReady,
      'zip_export_enabled': zipExportEnabled,
    };
  }

  ExportConfig copyWith({
    bool? cloudflarePagesReady,
    DeploymentTarget? deploymentTarget,
    bool? githubPagesReady,
    bool? zipExportEnabled,
  }) {
    return ExportConfig(
      cloudflarePagesReady: cloudflarePagesReady ?? this.cloudflarePagesReady,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      githubPagesReady: githubPagesReady ?? this.githubPagesReady,
      zipExportEnabled: zipExportEnabled ?? this.zipExportEnabled,
    );
  }
}

/// Circuit-breaker and failover policy across providers.
class FallbackPolicy {
  const FallbackPolicy({
    this.circuitBreakerEnabled = true,
    this.cooldownSeconds = 60,
    this.failureThreshold = 3,
    this.fallbackProviders = const <String>[],
  });

  final bool circuitBreakerEnabled;
  final int cooldownSeconds;
  final int failureThreshold;
  final List<String> fallbackProviders;

  factory FallbackPolicy.fromJson(Map<String, dynamic> json) {
    return FallbackPolicy(
      circuitBreakerEnabled: json['circuit_breaker_enabled'] as bool? ?? true,
      cooldownSeconds: (json['cooldown_seconds'] as num?)?.toInt() ?? 60,
      failureThreshold: (json['failure_threshold'] as num?)?.toInt() ?? 3,
      fallbackProviders: json['fallback_providers'] == null ? const <String>[] : (json['fallback_providers'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'circuit_breaker_enabled': circuitBreakerEnabled,
      'cooldown_seconds': cooldownSeconds,
      'failure_threshold': failureThreshold,
      'fallback_providers': fallbackProviders,
    };
  }

  FallbackPolicy copyWith({
    bool? circuitBreakerEnabled,
    int? cooldownSeconds,
    int? failureThreshold,
    List<String>? fallbackProviders,
  }) {
    return FallbackPolicy(
      circuitBreakerEnabled: circuitBreakerEnabled ?? this.circuitBreakerEnabled,
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      failureThreshold: failureThreshold ?? this.failureThreshold,
      fallbackProviders: fallbackProviders ?? this.fallbackProviders,
    );
  }
}

/// Dynamic NoSQL collection specification provisioned per site.
class FirestoreCollectionSchema {
  const FirestoreCollectionSchema({
    required this.collectionName,
    this.fields = const <CollectionFieldSpec>[],
    required this.firestorePathTemplate,
    required this.purpose,
    this.zeroTokenRuntime = true,
  });

  final String collectionName;
  final List<CollectionFieldSpec> fields;
  final String firestorePathTemplate;
  final String purpose;
  final bool zeroTokenRuntime;

  factory FirestoreCollectionSchema.fromJson(Map<String, dynamic> json) {
    return FirestoreCollectionSchema(
      collectionName: json['collection_name'] as String,
      fields: json['fields'] == null ? const <CollectionFieldSpec>[] : (json['fields'] as List<dynamic>).map<CollectionFieldSpec>((dynamic e) => CollectionFieldSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      firestorePathTemplate: json['firestore_path_template'] as String,
      purpose: json['purpose'] as String,
      zeroTokenRuntime: json['zero_token_runtime'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'fields': fields.map((CollectionFieldSpec e) => e.toJson()).toList(),
      'firestore_path_template': firestorePathTemplate,
      'purpose': purpose,
      'zero_token_runtime': zeroTokenRuntime,
    };
  }

  FirestoreCollectionSchema copyWith({
    String? collectionName,
    List<CollectionFieldSpec>? fields,
    String? firestorePathTemplate,
    String? purpose,
    bool? zeroTokenRuntime,
  }) {
    return FirestoreCollectionSchema(
      collectionName: collectionName ?? this.collectionName,
      fields: fields ?? this.fields,
      firestorePathTemplate: firestorePathTemplate ?? this.firestorePathTemplate,
      purpose: purpose ?? this.purpose,
      zeroTokenRuntime: zeroTokenRuntime ?? this.zeroTokenRuntime,
    );
  }
}

/// Input payload for System 2 generative synthesis (Gemini / Vertex / Ollama / BYOK).
class GenerativeSynthesisRequest {
  const GenerativeSynthesisRequest({
    this.byokApiKey,
    this.clientIp,
    this.fallbackProviders = const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal],
    this.maxOutputTokens = 1024,
    this.modelName,
    this.modelTier = ModelTier.low,
    this.plane = InferencePlane.dataPlane,
    required this.prompt,
    this.provider,
    this.ragContext = const <String>[],
    this.reasoningEffort = ReasoningEffort.medium,
    this.responseLocale = LocaleCode.es,
    this.siteId = 'global',
    this.systemInstruction,
    this.temperature = 0.2,
    this.useCache = true,
    this.useVertexAi,
    this.widgetId = 'generative-widget',
  });

  final String? byokApiKey;
  final String? clientIp;
  final List<GenerativeProvider> fallbackProviders;
  final int maxOutputTokens;
  final String? modelName;
  final ModelTier modelTier;
  final InferencePlane plane;
  final String prompt;
  final GenerativeProvider? provider;
  final List<String> ragContext;
  final ReasoningEffort reasoningEffort;
  final LocaleCode responseLocale;
  final String siteId;
  final String? systemInstruction;
  final double temperature;
  final bool useCache;
  final bool? useVertexAi;
  final String widgetId;

  factory GenerativeSynthesisRequest.fromJson(Map<String, dynamic> json) {
    return GenerativeSynthesisRequest(
      byokApiKey: json['byok_api_key'] as String?,
      clientIp: json['client_ip'] as String?,
      fallbackProviders: json['fallback_providers'] == null ? const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal] : (json['fallback_providers'] as List<dynamic>).map<GenerativeProvider>((dynamic e) => GenerativeProvider.fromJson(e as String)).toList(),
      maxOutputTokens: (json['max_output_tokens'] as num?)?.toInt() ?? 1024,
      modelName: json['model_name'] as String?,
      modelTier: json['model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['model_tier'] as String),
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      prompt: json['prompt'] as String,
      provider: json['provider'] == null ? null : GenerativeProvider.fromJson(json['provider'] as String),
      ragContext: json['rag_context'] == null ? const <String>[] : (json['rag_context'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      reasoningEffort: json['reasoning_effort'] == null ? ReasoningEffort.medium : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      responseLocale: json['response_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['response_locale'] as String),
      siteId: json['site_id'] as String? ?? 'global',
      systemInstruction: json['system_instruction'] as String?,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.2,
      useCache: json['use_cache'] as bool? ?? true,
      useVertexAi: json['use_vertex_ai'] as bool?,
      widgetId: json['widget_id'] as String? ?? 'generative-widget',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (byokApiKey case final v?) 'byok_api_key': v,
      if (clientIp case final v?) 'client_ip': v,
      'fallback_providers': fallbackProviders.map((GenerativeProvider e) => e.toJson()).toList(),
      'max_output_tokens': maxOutputTokens,
      if (modelName case final v?) 'model_name': v,
      'model_tier': modelTier.toJson(),
      'plane': plane.toJson(),
      'prompt': prompt,
      if (provider case final v?) 'provider': v.toJson(),
      'rag_context': ragContext,
      'reasoning_effort': reasoningEffort.toJson(),
      'response_locale': responseLocale.toJson(),
      'site_id': siteId,
      if (systemInstruction case final v?) 'system_instruction': v,
      'temperature': temperature,
      'use_cache': useCache,
      if (useVertexAi case final v?) 'use_vertex_ai': v,
      'widget_id': widgetId,
    };
  }

  GenerativeSynthesisRequest copyWith({
    Object? byokApiKey = _unset,
    Object? clientIp = _unset,
    List<GenerativeProvider>? fallbackProviders,
    int? maxOutputTokens,
    Object? modelName = _unset,
    ModelTier? modelTier,
    InferencePlane? plane,
    String? prompt,
    Object? provider = _unset,
    List<String>? ragContext,
    ReasoningEffort? reasoningEffort,
    LocaleCode? responseLocale,
    String? siteId,
    Object? systemInstruction = _unset,
    double? temperature,
    bool? useCache,
    Object? useVertexAi = _unset,
    String? widgetId,
  }) {
    return GenerativeSynthesisRequest(
      byokApiKey: identical(byokApiKey, _unset) ? this.byokApiKey : byokApiKey as String?,
      clientIp: identical(clientIp, _unset) ? this.clientIp : clientIp as String?,
      fallbackProviders: fallbackProviders ?? this.fallbackProviders,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      modelTier: modelTier ?? this.modelTier,
      plane: plane ?? this.plane,
      prompt: prompt ?? this.prompt,
      provider: identical(provider, _unset) ? this.provider : provider as GenerativeProvider?,
      ragContext: ragContext ?? this.ragContext,
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
      responseLocale: responseLocale ?? this.responseLocale,
      siteId: siteId ?? this.siteId,
      systemInstruction: identical(systemInstruction, _unset) ? this.systemInstruction : systemInstruction as String?,
      temperature: temperature ?? this.temperature,
      useCache: useCache ?? this.useCache,
      useVertexAi: identical(useVertexAi, _unset) ? this.useVertexAi : useVertexAi as bool?,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Output payload returned by System 2 generative providers.
class GenerativeSynthesisResponse {
  const GenerativeSynthesisResponse({
    required this.cacheKeySha256,
    this.cached = false,
    this.fallbackTriggered = false,
    this.inputTokens = 0,
    required this.latencyMs,
    required this.modelUsed,
    required this.outputText,
    this.outputTokens = 0,
    required this.plane,
    required this.providerUsed,
    required this.requestId,
  });

  final String cacheKeySha256;
  final bool cached;
  final bool fallbackTriggered;
  final int inputTokens;
  final double latencyMs;
  final String modelUsed;
  final String outputText;
  final int outputTokens;
  final InferencePlane plane;
  final GenerativeProvider providerUsed;
  final String requestId;

  factory GenerativeSynthesisResponse.fromJson(Map<String, dynamic> json) {
    return GenerativeSynthesisResponse(
      cacheKeySha256: json['cache_key_sha256'] as String,
      cached: json['cached'] as bool? ?? false,
      fallbackTriggered: json['fallback_triggered'] as bool? ?? false,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num).toDouble(),
      modelUsed: json['model_used'] as String,
      outputText: json['output_text'] as String,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      plane: InferencePlane.fromJson(json['plane'] as String),
      providerUsed: GenerativeProvider.fromJson(json['provider_used'] as String),
      requestId: json['request_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cache_key_sha256': cacheKeySha256,
      'cached': cached,
      'fallback_triggered': fallbackTriggered,
      'input_tokens': inputTokens,
      'latency_ms': latencyMs,
      'model_used': modelUsed,
      'output_text': outputText,
      'output_tokens': outputTokens,
      'plane': plane.toJson(),
      'provider_used': providerUsed.toJson(),
      'request_id': requestId,
    };
  }

  GenerativeSynthesisResponse copyWith({
    String? cacheKeySha256,
    bool? cached,
    bool? fallbackTriggered,
    int? inputTokens,
    double? latencyMs,
    String? modelUsed,
    String? outputText,
    int? outputTokens,
    InferencePlane? plane,
    GenerativeProvider? providerUsed,
    String? requestId,
  }) {
    return GenerativeSynthesisResponse(
      cacheKeySha256: cacheKeySha256 ?? this.cacheKeySha256,
      cached: cached ?? this.cached,
      fallbackTriggered: fallbackTriggered ?? this.fallbackTriggered,
      inputTokens: inputTokens ?? this.inputTokens,
      latencyMs: latencyMs ?? this.latencyMs,
      modelUsed: modelUsed ?? this.modelUsed,
      outputText: outputText ?? this.outputText,
      outputTokens: outputTokens ?? this.outputTokens,
      plane: plane ?? this.plane,
      providerUsed: providerUsed ?? this.providerUsed,
      requestId: requestId ?? this.requestId,
    );
  }
}

class HTTPValidationError {
  const HTTPValidationError({
    this.detail = const <ValidationError>[],
  });

  final List<ValidationError> detail;

  factory HTTPValidationError.fromJson(Map<String, dynamic> json) {
    return HTTPValidationError(
      detail: json['detail'] == null ? const <ValidationError>[] : (json['detail'] as List<dynamic>).map<ValidationError>((dynamic e) => ValidationError.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'detail': detail.map((ValidationError e) => e.toJson()).toList(),
    };
  }

  HTTPValidationError copyWith({
    List<ValidationError>? detail,
  }) {
    return HTTPValidationError(
      detail: detail ?? this.detail,
    );
  }
}

/// Service healthcheck payload for Cloud Run and Admin dashboard.
class HealthResponse {
  const HealthResponse({
    required this.controlPlaneQuota,
    required this.dataPlaneQuota,
    required this.environment,
    required this.providers,
    this.service = 'gcp-agentic-web-builder-backend',
    this.status = 'ok',
    required this.timestamp,
    required this.useVertexAi,
    this.version = '0.1.0',
  });

  final QuotaPlaneSnapshot controlPlaneQuota;
  final QuotaPlaneSnapshot dataPlaneQuota;
  final String environment;
  final List<ProviderHealthStatus> providers;
  final String service;
  final String status;
  final DateTime timestamp;
  final bool useVertexAi;
  final String version;

  factory HealthResponse.fromJson(Map<String, dynamic> json) {
    return HealthResponse(
      controlPlaneQuota: QuotaPlaneSnapshot.fromJson(Map<String, dynamic>.from(json['control_plane_quota'] as Map<dynamic, dynamic>)),
      dataPlaneQuota: QuotaPlaneSnapshot.fromJson(Map<String, dynamic>.from(json['data_plane_quota'] as Map<dynamic, dynamic>)),
      environment: json['environment'] as String,
      providers: (json['providers'] as List<dynamic>).map<ProviderHealthStatus>((dynamic e) => ProviderHealthStatus.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      service: json['service'] as String? ?? 'gcp-agentic-web-builder-backend',
      status: json['status'] as String? ?? 'ok',
      timestamp: DateTime.parse(json['timestamp'] as String),
      useVertexAi: json['use_vertex_ai'] as bool,
      version: json['version'] as String? ?? '0.1.0',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'control_plane_quota': controlPlaneQuota.toJson(),
      'data_plane_quota': dataPlaneQuota.toJson(),
      'environment': environment,
      'providers': providers.map((ProviderHealthStatus e) => e.toJson()).toList(),
      'service': service,
      'status': status,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'use_vertex_ai': useVertexAi,
      'version': version,
    };
  }

  HealthResponse copyWith({
    QuotaPlaneSnapshot? controlPlaneQuota,
    QuotaPlaneSnapshot? dataPlaneQuota,
    String? environment,
    List<ProviderHealthStatus>? providers,
    String? service,
    String? status,
    DateTime? timestamp,
    bool? useVertexAi,
    String? version,
  }) {
    return HealthResponse(
      controlPlaneQuota: controlPlaneQuota ?? this.controlPlaneQuota,
      dataPlaneQuota: dataPlaneQuota ?? this.dataPlaneQuota,
      environment: environment ?? this.environment,
      providers: providers ?? this.providers,
      service: service ?? this.service,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      useVertexAi: useVertexAi ?? this.useVertexAi,
      version: version ?? this.version,
    );
  }
}

/// Per-widget inference routing, quota, fallback, and cache specification.
class InferenceBinding {
  const InferenceBinding({
    this.allowVisitorByok = false,
    required this.bindingId,
    this.cache = const CachePolicy(),
    this.decisionQuestions = const <DecisionQuestionSpec>[],
    required this.engineType,
    this.fallback = const FallbackPolicy(),
    this.maxOutputTokens = 1024,
    required this.modelName,
    this.modelTier = ModelTier.low,
    this.plane = InferencePlane.dataPlane,
    required this.primaryProvider,
    this.ragCollection,
    this.rateLimit = const RateLimitPolicy(),
    this.reasoningEffort = ReasoningEffort.medium,
    this.systemInstructions,
    this.temperature = 0.2,
    this.topK = 4,
    this.useVertexAi = false,
    required this.widgetId,
  });

  final bool allowVisitorByok;
  final String bindingId;
  final CachePolicy cache;
  final List<DecisionQuestionSpec> decisionQuestions;
  final InferenceEngineType engineType;
  final FallbackPolicy fallback;
  final int maxOutputTokens;
  final String modelName;
  final ModelTier modelTier;
  final InferencePlane plane;
  final String primaryProvider;
  final String? ragCollection;
  final RateLimitPolicy rateLimit;
  final ReasoningEffort reasoningEffort;
  final String? systemInstructions;
  final double temperature;
  final int topK;
  final bool useVertexAi;
  final String widgetId;

  factory InferenceBinding.fromJson(Map<String, dynamic> json) {
    return InferenceBinding(
      allowVisitorByok: json['allow_visitor_byok'] as bool? ?? false,
      bindingId: json['binding_id'] as String,
      cache: json['cache'] == null ? const CachePolicy() : CachePolicy.fromJson(Map<String, dynamic>.from(json['cache'] as Map<dynamic, dynamic>)),
      decisionQuestions: json['decision_questions'] == null ? const <DecisionQuestionSpec>[] : (json['decision_questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      engineType: InferenceEngineType.fromJson(json['engine_type'] as String),
      fallback: json['fallback'] == null ? const FallbackPolicy() : FallbackPolicy.fromJson(Map<String, dynamic>.from(json['fallback'] as Map<dynamic, dynamic>)),
      maxOutputTokens: (json['max_output_tokens'] as num?)?.toInt() ?? 1024,
      modelName: json['model_name'] as String,
      modelTier: json['model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['model_tier'] as String),
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      primaryProvider: json['primary_provider'] as String,
      ragCollection: json['rag_collection'] as String?,
      rateLimit: json['rate_limit'] == null ? const RateLimitPolicy() : RateLimitPolicy.fromJson(Map<String, dynamic>.from(json['rate_limit'] as Map<dynamic, dynamic>)),
      reasoningEffort: json['reasoning_effort'] == null ? ReasoningEffort.medium : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      systemInstructions: json['system_instructions'] as String?,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.2,
      topK: (json['top_k'] as num?)?.toInt() ?? 4,
      useVertexAi: json['use_vertex_ai'] as bool? ?? false,
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'allow_visitor_byok': allowVisitorByok,
      'binding_id': bindingId,
      'cache': cache.toJson(),
      'decision_questions': decisionQuestions.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      'engine_type': engineType.toJson(),
      'fallback': fallback.toJson(),
      'max_output_tokens': maxOutputTokens,
      'model_name': modelName,
      'model_tier': modelTier.toJson(),
      'plane': plane.toJson(),
      'primary_provider': primaryProvider,
      if (ragCollection case final v?) 'rag_collection': v,
      'rate_limit': rateLimit.toJson(),
      'reasoning_effort': reasoningEffort.toJson(),
      if (systemInstructions case final v?) 'system_instructions': v,
      'temperature': temperature,
      'top_k': topK,
      'use_vertex_ai': useVertexAi,
      'widget_id': widgetId,
    };
  }

  InferenceBinding copyWith({
    bool? allowVisitorByok,
    String? bindingId,
    CachePolicy? cache,
    List<DecisionQuestionSpec>? decisionQuestions,
    InferenceEngineType? engineType,
    FallbackPolicy? fallback,
    int? maxOutputTokens,
    String? modelName,
    ModelTier? modelTier,
    InferencePlane? plane,
    String? primaryProvider,
    Object? ragCollection = _unset,
    RateLimitPolicy? rateLimit,
    ReasoningEffort? reasoningEffort,
    Object? systemInstructions = _unset,
    double? temperature,
    int? topK,
    bool? useVertexAi,
    String? widgetId,
  }) {
    return InferenceBinding(
      allowVisitorByok: allowVisitorByok ?? this.allowVisitorByok,
      bindingId: bindingId ?? this.bindingId,
      cache: cache ?? this.cache,
      decisionQuestions: decisionQuestions ?? this.decisionQuestions,
      engineType: engineType ?? this.engineType,
      fallback: fallback ?? this.fallback,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      modelName: modelName ?? this.modelName,
      modelTier: modelTier ?? this.modelTier,
      plane: plane ?? this.plane,
      primaryProvider: primaryProvider ?? this.primaryProvider,
      ragCollection: identical(ragCollection, _unset) ? this.ragCollection : ragCollection as String?,
      rateLimit: rateLimit ?? this.rateLimit,
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
      systemInstructions: identical(systemInstructions, _unset) ? this.systemInstructions : systemInstructions as String?,
      temperature: temperature ?? this.temperature,
      topK: topK ?? this.topK,
      useVertexAi: useVertexAi ?? this.useVertexAi,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Paginated list of managed websites.
class ListSitesResponse {
  const ListSitesResponse({
    required this.sites,
    required this.total,
  });

  final List<SiteSummary> sites;
  final int total;

  factory ListSitesResponse.fromJson(Map<String, dynamic> json) {
    return ListSitesResponse(
      sites: (json['sites'] as List<dynamic>).map<SiteSummary>((dynamic e) => SiteSummary.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'sites': sites.map((SiteSummary e) => e.toJson()).toList(),
      'total': total,
    };
  }

  ListSitesResponse copyWith({
    List<SiteSummary>? sites,
    int? total,
  }) {
    return ListSitesResponse(
      sites: sites ?? this.sites,
      total: total ?? this.total,
    );
  }
}

/// Reference to an image or video uploaded directly to GCS via Signed URL.
class MediaAssetRef {
  const MediaAssetRef({
    this.altTextEn = '',
    this.altTextEs = '',
    required this.assetId,
    required this.cdnUrl,
    required this.gcsObjectPath,
    required this.mimeType,
    required this.sizeBytes,
  });

  final String altTextEn;
  final String altTextEs;
  final String assetId;
  final String cdnUrl;
  final String gcsObjectPath;
  final String mimeType;
  final int sizeBytes;

  factory MediaAssetRef.fromJson(Map<String, dynamic> json) {
    return MediaAssetRef(
      altTextEn: json['alt_text_en'] as String? ?? '',
      altTextEs: json['alt_text_es'] as String? ?? '',
      assetId: json['asset_id'] as String,
      cdnUrl: json['cdn_url'] as String,
      gcsObjectPath: json['gcs_object_path'] as String,
      mimeType: json['mime_type'] as String,
      sizeBytes: (json['size_bytes'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'alt_text_en': altTextEn,
      'alt_text_es': altTextEs,
      'asset_id': assetId,
      'cdn_url': cdnUrl,
      'gcs_object_path': gcsObjectPath,
      'mime_type': mimeType,
      'size_bytes': sizeBytes,
    };
  }

  MediaAssetRef copyWith({
    String? altTextEn,
    String? altTextEs,
    String? assetId,
    String? cdnUrl,
    String? gcsObjectPath,
    String? mimeType,
    int? sizeBytes,
  }) {
    return MediaAssetRef(
      altTextEn: altTextEn ?? this.altTextEn,
      altTextEs: altTextEs ?? this.altTextEs,
      assetId: assetId ?? this.assetId,
      cdnUrl: cdnUrl ?? this.cdnUrl,
      gcsObjectPath: gcsObjectPath ?? this.gcsObjectPath,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }
}

/// Rendered page section with localized titles and validated components.
class PageSectionSpec {
  const PageSectionSpec({
    this.components = const <ComponentSpec>[],
    this.layoutVariant = 'grid',
    required this.order,
    required this.sectionId,
    required this.titleI18n,
  });

  final List<ComponentSpec> components;
  final String layoutVariant;
  final int order;
  final String sectionId;
  final Map<String, String> titleI18n;

  factory PageSectionSpec.fromJson(Map<String, dynamic> json) {
    return PageSectionSpec(
      components: json['components'] == null ? const <ComponentSpec>[] : (json['components'] as List<dynamic>).map<ComponentSpec>((dynamic e) => ComponentSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      layoutVariant: json['layout_variant'] as String? ?? 'grid',
      order: (json['order'] as num).toInt(),
      sectionId: json['section_id'] as String,
      titleI18n: (json['title_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'components': components.map((ComponentSpec e) => e.toJson()).toList(),
      'layout_variant': layoutVariant,
      'order': order,
      'section_id': sectionId,
      'title_i18n': titleI18n,
    };
  }

  PageSectionSpec copyWith({
    List<ComponentSpec>? components,
    String? layoutVariant,
    int? order,
    String? sectionId,
    Map<String, String>? titleI18n,
  }) {
    return PageSectionSpec(
      components: components ?? this.components,
      layoutVariant: layoutVariant ?? this.layoutVariant,
      order: order ?? this.order,
      sectionId: sectionId ?? this.sectionId,
      titleI18n: titleI18n ?? this.titleI18n,
    );
  }
}

/// Routeable page within a published site.
class PageSpec {
  const PageSpec({
    required this.metaDescriptionI18n,
    required this.pageId,
    this.sections = const <PageSectionSpec>[],
    required this.slug,
    required this.titleI18n,
  });

  final Map<String, String> metaDescriptionI18n;
  final String pageId;
  final List<PageSectionSpec> sections;
  final String slug;
  final Map<String, String> titleI18n;

  factory PageSpec.fromJson(Map<String, dynamic> json) {
    return PageSpec(
      metaDescriptionI18n: (json['meta_description_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      pageId: json['page_id'] as String,
      sections: json['sections'] == null ? const <PageSectionSpec>[] : (json['sections'] as List<dynamic>).map<PageSectionSpec>((dynamic e) => PageSectionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      slug: json['slug'] as String,
      titleI18n: (json['title_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'meta_description_i18n': metaDescriptionI18n,
      'page_id': pageId,
      'sections': sections.map((PageSectionSpec e) => e.toJson()).toList(),
      'slug': slug,
      'title_i18n': titleI18n,
    };
  }

  PageSpec copyWith({
    Map<String, String>? metaDescriptionI18n,
    String? pageId,
    List<PageSectionSpec>? sections,
    String? slug,
    Map<String, String>? titleI18n,
  }) {
    return PageSpec(
      metaDescriptionI18n: metaDescriptionI18n ?? this.metaDescriptionI18n,
      pageId: pageId ?? this.pageId,
      sections: sections ?? this.sections,
      slug: slug ?? this.slug,
      titleI18n: titleI18n ?? this.titleI18n,
    );
  }
}

/// Input sent by Admin Flutter Web to generate a SiteBlueprint via /plan.
class PlanSiteRequest {
  const PlanSiteRequest({
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    required this.goalPrompt,
    this.plannerEffort = ReasoningEffort.high,
    this.plannerModel,
    this.plannerModelTier = ModelTier.low,
    this.plannerProvider,
    this.preferredDecisionProvider = DecisionProvider.geminiDecisions,
    this.preferredTheme = StyleTheme.bento,
    this.requestedSections = const <PlannedSectionType>[],
    required this.siteId,
    required this.siteTitle,
    this.sources = const <ContextSource>[],
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
  });

  final DeploymentTarget deploymentTarget;
  final String goalPrompt;
  final ReasoningEffort plannerEffort;
  final String? plannerModel;
  final ModelTier plannerModelTier;
  final GenerativeProvider? plannerProvider;
  final DecisionProvider preferredDecisionProvider;
  final StyleTheme preferredTheme;
  final List<PlannedSectionType> requestedSections;
  final String siteId;
  final String siteTitle;
  final List<ContextSource> sources;
  final String subdomain;
  final List<LocaleCode> supportedLocales;

  factory PlanSiteRequest.fromJson(Map<String, dynamic> json) {
    return PlanSiteRequest(
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      goalPrompt: json['goal_prompt'] as String,
      plannerEffort: json['planner_effort'] == null ? ReasoningEffort.high : ReasoningEffort.fromJson(json['planner_effort'] as String),
      plannerModel: json['planner_model'] as String?,
      plannerModelTier: json['planner_model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['planner_model_tier'] as String),
      plannerProvider: json['planner_provider'] == null ? null : GenerativeProvider.fromJson(json['planner_provider'] as String),
      preferredDecisionProvider: json['preferred_decision_provider'] == null ? DecisionProvider.geminiDecisions : DecisionProvider.fromJson(json['preferred_decision_provider'] as String),
      preferredTheme: json['preferred_theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['preferred_theme'] as String),
      requestedSections: json['requested_sections'] == null ? const <PlannedSectionType>[] : (json['requested_sections'] as List<dynamic>).map<PlannedSectionType>((dynamic e) => PlannedSectionType.fromJson(e as String)).toList(),
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'deployment_target': deploymentTarget.toJson(),
      'goal_prompt': goalPrompt,
      'planner_effort': plannerEffort.toJson(),
      if (plannerModel case final v?) 'planner_model': v,
      'planner_model_tier': plannerModelTier.toJson(),
      if (plannerProvider case final v?) 'planner_provider': v.toJson(),
      'preferred_decision_provider': preferredDecisionProvider.toJson(),
      'preferred_theme': preferredTheme.toJson(),
      'requested_sections': requestedSections.map((PlannedSectionType e) => e.toJson()).toList(),
      'site_id': siteId,
      'site_title': siteTitle,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
    };
  }

  PlanSiteRequest copyWith({
    DeploymentTarget? deploymentTarget,
    String? goalPrompt,
    ReasoningEffort? plannerEffort,
    Object? plannerModel = _unset,
    ModelTier? plannerModelTier,
    Object? plannerProvider = _unset,
    DecisionProvider? preferredDecisionProvider,
    StyleTheme? preferredTheme,
    List<PlannedSectionType>? requestedSections,
    String? siteId,
    String? siteTitle,
    List<ContextSource>? sources,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
  }) {
    return PlanSiteRequest(
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      goalPrompt: goalPrompt ?? this.goalPrompt,
      plannerEffort: plannerEffort ?? this.plannerEffort,
      plannerModel: identical(plannerModel, _unset) ? this.plannerModel : plannerModel as String?,
      plannerModelTier: plannerModelTier ?? this.plannerModelTier,
      plannerProvider: identical(plannerProvider, _unset) ? this.plannerProvider : plannerProvider as GenerativeProvider?,
      preferredDecisionProvider: preferredDecisionProvider ?? this.preferredDecisionProvider,
      preferredTheme: preferredTheme ?? this.preferredTheme,
      requestedSections: requestedSections ?? this.requestedSections,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      sources: sources ?? this.sources,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
    );
  }
}

/// Generated architectural blueprint awaiting Admin approval.
class PlanSiteResponse {
  const PlanSiteResponse({
    required this.blueprint,
    required this.latencyMs,
    required this.plannerProviderUsed,
  });

  final SiteBlueprint blueprint;
  final double latencyMs;
  final GenerativeProvider plannerProviderUsed;

  factory PlanSiteResponse.fromJson(Map<String, dynamic> json) {
    return PlanSiteResponse(
      blueprint: SiteBlueprint.fromJson(Map<String, dynamic>.from(json['blueprint'] as Map<dynamic, dynamic>)),
      latencyMs: (json['latency_ms'] as num).toDouble(),
      plannerProviderUsed: GenerativeProvider.fromJson(json['planner_provider_used'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint': blueprint.toJson(),
      'latency_ms': latencyMs,
      'planner_provider_used': plannerProviderUsed.toJson(),
    };
  }

  PlanSiteResponse copyWith({
    SiteBlueprint? blueprint,
    double? latencyMs,
    GenerativeProvider? plannerProviderUsed,
  }) {
    return PlanSiteResponse(
      blueprint: blueprint ?? this.blueprint,
      latencyMs: latencyMs ?? this.latencyMs,
      plannerProviderUsed: plannerProviderUsed ?? this.plannerProviderUsed,
    );
  }
}

/// Health and circuit-breaker telemetry for an AI provider.
class ProviderHealthStatus {
  const ProviderHealthStatus({
    required this.circuitOpen,
    required this.configured,
    this.consecutiveFailures = 0,
    required this.providerId,
    required this.systemTier,
  });

  final bool circuitOpen;
  final bool configured;
  final int consecutiveFailures;
  final String providerId;
  final String systemTier;

  factory ProviderHealthStatus.fromJson(Map<String, dynamic> json) {
    return ProviderHealthStatus(
      circuitOpen: json['circuit_open'] as bool,
      configured: json['configured'] as bool,
      consecutiveFailures: (json['consecutive_failures'] as num?)?.toInt() ?? 0,
      providerId: json['provider_id'] as String,
      systemTier: json['system_tier'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'circuit_open': circuitOpen,
      'configured': configured,
      'consecutive_failures': consecutiveFailures,
      'provider_id': providerId,
      'system_tier': systemTier,
    };
  }

  ProviderHealthStatus copyWith({
    bool? circuitOpen,
    bool? configured,
    int? consecutiveFailures,
    String? providerId,
    String? systemTier,
  }) {
    return ProviderHealthStatus(
      circuitOpen: circuitOpen ?? this.circuitOpen,
      configured: configured ?? this.configured,
      consecutiveFailures: consecutiveFailures ?? this.consecutiveFailures,
      providerId: providerId ?? this.providerId,
      systemTier: systemTier ?? this.systemTier,
    );
  }
}

/// Isolated usage counters per execution plane.
class QuotaPlaneSnapshot {
  const QuotaPlaneSnapshot({
    this.cacheHits = 0,
    required this.plane,
    this.rateLimitedRequests = 0,
    this.totalInputTokens = 0,
    this.totalOutputTokens = 0,
    this.totalRequests = 0,
  });

  final int cacheHits;
  final InferencePlane plane;
  final int rateLimitedRequests;
  final int totalInputTokens;
  final int totalOutputTokens;
  final int totalRequests;

  factory QuotaPlaneSnapshot.fromJson(Map<String, dynamic> json) {
    return QuotaPlaneSnapshot(
      cacheHits: (json['cache_hits'] as num?)?.toInt() ?? 0,
      plane: InferencePlane.fromJson(json['plane'] as String),
      rateLimitedRequests: (json['rate_limited_requests'] as num?)?.toInt() ?? 0,
      totalInputTokens: (json['total_input_tokens'] as num?)?.toInt() ?? 0,
      totalOutputTokens: (json['total_output_tokens'] as num?)?.toInt() ?? 0,
      totalRequests: (json['total_requests'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cache_hits': cacheHits,
      'plane': plane.toJson(),
      'rate_limited_requests': rateLimitedRequests,
      'total_input_tokens': totalInputTokens,
      'total_output_tokens': totalOutputTokens,
      'total_requests': totalRequests,
    };
  }

  QuotaPlaneSnapshot copyWith({
    int? cacheHits,
    InferencePlane? plane,
    int? rateLimitedRequests,
    int? totalInputTokens,
    int? totalOutputTokens,
    int? totalRequests,
  }) {
    return QuotaPlaneSnapshot(
      cacheHits: cacheHits ?? this.cacheHits,
      plane: plane ?? this.plane,
      rateLimitedRequests: rateLimitedRequests ?? this.rateLimitedRequests,
      totalInputTokens: totalInputTokens ?? this.totalInputTokens,
      totalOutputTokens: totalOutputTokens ?? this.totalOutputTokens,
      totalRequests: totalRequests ?? this.totalRequests,
    );
  }
}

/// Firestore Vector Search index configuration for site-scoped RAG.
class RagIndexConfig {
  const RagIndexConfig({
    required this.collectionName,
    this.dimensions = 768,
    this.distanceMeasure = RagDistanceMeasure.cosine,
    this.embeddingModel = 'gemini-embedding-001',
    required this.indexId,
    this.sourceIds = const <String>[],
    this.topKDefault = 4,
  });

  final String collectionName;
  final int dimensions;
  final RagDistanceMeasure distanceMeasure;
  final String embeddingModel;
  final String indexId;
  final List<String> sourceIds;
  final int topKDefault;

  factory RagIndexConfig.fromJson(Map<String, dynamic> json) {
    return RagIndexConfig(
      collectionName: json['collection_name'] as String,
      dimensions: (json['dimensions'] as num?)?.toInt() ?? 768,
      distanceMeasure: json['distance_measure'] == null ? RagDistanceMeasure.cosine : RagDistanceMeasure.fromJson(json['distance_measure'] as String),
      embeddingModel: json['embedding_model'] as String? ?? 'gemini-embedding-001',
      indexId: json['index_id'] as String,
      sourceIds: json['source_ids'] == null ? const <String>[] : (json['source_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      topKDefault: (json['top_k_default'] as num?)?.toInt() ?? 4,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'dimensions': dimensions,
      'distance_measure': distanceMeasure.toJson(),
      'embedding_model': embeddingModel,
      'index_id': indexId,
      'source_ids': sourceIds,
      'top_k_default': topKDefault,
    };
  }

  RagIndexConfig copyWith({
    String? collectionName,
    int? dimensions,
    RagDistanceMeasure? distanceMeasure,
    String? embeddingModel,
    String? indexId,
    List<String>? sourceIds,
    int? topKDefault,
  }) {
    return RagIndexConfig(
      collectionName: collectionName ?? this.collectionName,
      dimensions: dimensions ?? this.dimensions,
      distanceMeasure: distanceMeasure ?? this.distanceMeasure,
      embeddingModel: embeddingModel ?? this.embeddingModel,
      indexId: indexId ?? this.indexId,
      sourceIds: sourceIds ?? this.sourceIds,
      topKDefault: topKDefault ?? this.topKDefault,
    );
  }
}

/// Per-IP and daily quota limits enforced on the public Data Plane.
class RateLimitPolicy {
  const RateLimitPolicy({
    this.burstLimit = 10,
    this.requestsPerDay = 500,
    this.requestsPerMinute = 30,
  });

  final int burstLimit;
  final int requestsPerDay;
  final int requestsPerMinute;

  factory RateLimitPolicy.fromJson(Map<String, dynamic> json) {
    return RateLimitPolicy(
      burstLimit: (json['burst_limit'] as num?)?.toInt() ?? 10,
      requestsPerDay: (json['requests_per_day'] as num?)?.toInt() ?? 500,
      requestsPerMinute: (json['requests_per_minute'] as num?)?.toInt() ?? 30,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'burst_limit': burstLimit,
      'requests_per_day': requestsPerDay,
      'requests_per_minute': requestsPerMinute,
    };
  }

  RateLimitPolicy copyWith({
    int? burstLimit,
    int? requestsPerDay,
    int? requestsPerMinute,
  }) {
    return RateLimitPolicy(
      burstLimit: burstLimit ?? this.burstLimit,
      requestsPerDay: requestsPerDay ?? this.requestsPerDay,
      requestsPerMinute: requestsPerMinute ?? this.requestsPerMinute,
    );
  }
}

/// Isolated sandboxed iframe settings for arbitrary user-approved HTML blocks.
class SandboxIframeConfig {
  const SandboxIframeConfig({
    this.enabled = false,
    this.htmlContent = '',
    this.sandboxAttributes = const <String>['allow-scripts'],
  });

  final bool enabled;
  final String htmlContent;
  final List<String> sandboxAttributes;

  factory SandboxIframeConfig.fromJson(Map<String, dynamic> json) {
    return SandboxIframeConfig(
      enabled: json['enabled'] as bool? ?? false,
      htmlContent: json['html_content'] as String? ?? '',
      sandboxAttributes: json['sandbox_attributes'] == null ? const <String>['allow-scripts'] : (json['sandbox_attributes'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'enabled': enabled,
      'html_content': htmlContent,
      'sandbox_attributes': sandboxAttributes,
    };
  }

  SandboxIframeConfig copyWith({
    bool? enabled,
    String? htmlContent,
    List<String>? sandboxAttributes,
  }) {
    return SandboxIframeConfig(
      enabled: enabled ?? this.enabled,
      htmlContent: htmlContent ?? this.htmlContent,
      sandboxAttributes: sandboxAttributes ?? this.sandboxAttributes,
    );
  }
}

/// Masked metadata of an encrypted API key stored in the Control Plane vault.
class SecretStatusItem {
  const SecretStatusItem({
    this.configured = false,
    this.expired = false,
    this.expiresAt,
    this.fingerprintSha256 = '',
    required this.label,
    this.maskedValue = '',
    required this.secretKey,
    this.storageTarget = SecretStorageTarget.gcp,
    this.updatedAt,
  });

  final bool configured;
  final bool expired;
  final DateTime? expiresAt;
  final String fingerprintSha256;
  final String label;
  final String maskedValue;
  final SecretProviderKey secretKey;
  final SecretStorageTarget storageTarget;
  final DateTime? updatedAt;

  factory SecretStatusItem.fromJson(Map<String, dynamic> json) {
    return SecretStatusItem(
      configured: json['configured'] as bool? ?? false,
      expired: json['expired'] as bool? ?? false,
      expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at'] as String),
      fingerprintSha256: json['fingerprint_sha256'] as String? ?? '',
      label: json['label'] as String,
      maskedValue: json['masked_value'] as String? ?? '',
      secretKey: SecretProviderKey.fromJson(json['secret_key'] as String),
      storageTarget: json['storage_target'] == null ? SecretStorageTarget.gcp : SecretStorageTarget.fromJson(json['storage_target'] as String),
      updatedAt: json['updated_at'] == null ? null : DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'configured': configured,
      'expired': expired,
      if (expiresAt case final v?) 'expires_at': v.toUtc().toIso8601String(),
      'fingerprint_sha256': fingerprintSha256,
      'label': label,
      'masked_value': maskedValue,
      'secret_key': secretKey.toJson(),
      'storage_target': storageTarget.toJson(),
      if (updatedAt case final v?) 'updated_at': v.toUtc().toIso8601String(),
    };
  }

  SecretStatusItem copyWith({
    bool? configured,
    bool? expired,
    Object? expiresAt = _unset,
    String? fingerprintSha256,
    String? label,
    String? maskedValue,
    SecretProviderKey? secretKey,
    SecretStorageTarget? storageTarget,
    Object? updatedAt = _unset,
  }) {
    return SecretStatusItem(
      configured: configured ?? this.configured,
      expired: expired ?? this.expired,
      expiresAt: identical(expiresAt, _unset) ? this.expiresAt : expiresAt as DateTime?,
      fingerprintSha256: fingerprintSha256 ?? this.fingerprintSha256,
      label: label ?? this.label,
      maskedValue: maskedValue ?? this.maskedValue,
      secretKey: secretKey ?? this.secretKey,
      storageTarget: storageTarget ?? this.storageTarget,
      updatedAt: identical(updatedAt, _unset) ? this.updatedAt : updatedAt as DateTime?,
    );
  }
}

/// Logical section planned for the generated website.
class SectionBlueprint {
  const SectionBlueprint({
    this.enabled = true,
    this.layoutVariant = 'grid',
    required this.order,
    this.recommendedByAi = true,
    this.sandboxHtmlAllowed = false,
    required this.sectionId,
    this.sectionType = PlannedSectionType.catalogDb,
    required this.storageStrategy,
    required this.titleEn,
    required this.titleEs,
    this.widgets = const <WidgetBlueprint>[],
  });

  final bool enabled;
  final String layoutVariant;
  final int order;
  final bool recommendedByAi;
  final bool sandboxHtmlAllowed;
  final String sectionId;
  final PlannedSectionType sectionType;
  final StorageStrategy storageStrategy;
  final String titleEn;
  final String titleEs;
  final List<WidgetBlueprint> widgets;

  factory SectionBlueprint.fromJson(Map<String, dynamic> json) {
    return SectionBlueprint(
      enabled: json['enabled'] as bool? ?? true,
      layoutVariant: json['layout_variant'] as String? ?? 'grid',
      order: (json['order'] as num).toInt(),
      recommendedByAi: json['recommended_by_ai'] as bool? ?? true,
      sandboxHtmlAllowed: json['sandbox_html_allowed'] as bool? ?? false,
      sectionId: json['section_id'] as String,
      sectionType: json['section_type'] == null ? PlannedSectionType.catalogDb : PlannedSectionType.fromJson(json['section_type'] as String),
      storageStrategy: StorageStrategy.fromJson(json['storage_strategy'] as String),
      titleEn: json['title_en'] as String,
      titleEs: json['title_es'] as String,
      widgets: json['widgets'] == null ? const <WidgetBlueprint>[] : (json['widgets'] as List<dynamic>).map<WidgetBlueprint>((dynamic e) => WidgetBlueprint.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'enabled': enabled,
      'layout_variant': layoutVariant,
      'order': order,
      'recommended_by_ai': recommendedByAi,
      'sandbox_html_allowed': sandboxHtmlAllowed,
      'section_id': sectionId,
      'section_type': sectionType.toJson(),
      'storage_strategy': storageStrategy.toJson(),
      'title_en': titleEn,
      'title_es': titleEs,
      'widgets': widgets.map((WidgetBlueprint e) => e.toJson()).toList(),
    };
  }

  SectionBlueprint copyWith({
    bool? enabled,
    String? layoutVariant,
    int? order,
    bool? recommendedByAi,
    bool? sandboxHtmlAllowed,
    String? sectionId,
    PlannedSectionType? sectionType,
    StorageStrategy? storageStrategy,
    String? titleEn,
    String? titleEs,
    List<WidgetBlueprint>? widgets,
  }) {
    return SectionBlueprint(
      enabled: enabled ?? this.enabled,
      layoutVariant: layoutVariant ?? this.layoutVariant,
      order: order ?? this.order,
      recommendedByAi: recommendedByAi ?? this.recommendedByAi,
      sandboxHtmlAllowed: sandboxHtmlAllowed ?? this.sandboxHtmlAllowed,
      sectionId: sectionId ?? this.sectionId,
      sectionType: sectionType ?? this.sectionType,
      storageStrategy: storageStrategy ?? this.storageStrategy,
      titleEn: titleEn ?? this.titleEn,
      titleEs: titleEs ?? this.titleEs,
      widgets: widgets ?? this.widgets,
    );
  }
}

/// Metadata of a single image, video, or PDF awaiting direct GCS upload.
class SignedUrlFileItem {
  const SignedUrlFileItem({
    required this.contentType,
    required this.filename,
    required this.sizeBytes,
  });

  final String contentType;
  final String filename;
  final int sizeBytes;

  factory SignedUrlFileItem.fromJson(Map<String, dynamic> json) {
    return SignedUrlFileItem(
      contentType: json['content_type'] as String,
      filename: json['filename'] as String,
      sizeBytes: (json['size_bytes'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'content_type': contentType,
      'filename': filename,
      'size_bytes': sizeBytes,
    };
  }

  SignedUrlFileItem copyWith({
    String? contentType,
    String? filename,
    int? sizeBytes,
  }) {
    return SignedUrlFileItem(
      contentType: contentType ?? this.contentType,
      filename: filename ?? this.filename,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }
}

/// Batch request for temporary GCS PUT Signed URLs.
class SignedUrlRequest {
  const SignedUrlRequest({
    required this.files,
    required this.siteId,
  });

  final List<SignedUrlFileItem> files;
  final String siteId;

  factory SignedUrlRequest.fromJson(Map<String, dynamic> json) {
    return SignedUrlRequest(
      files: (json['files'] as List<dynamic>).map<SignedUrlFileItem>((dynamic e) => SignedUrlFileItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      siteId: json['site_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'files': files.map((SignedUrlFileItem e) => e.toJson()).toList(),
      'site_id': siteId,
    };
  }

  SignedUrlRequest copyWith({
    List<SignedUrlFileItem>? files,
    String? siteId,
  }) {
    return SignedUrlRequest(
      files: files ?? this.files,
      siteId: siteId ?? this.siteId,
    );
  }
}

/// Batch of direct-upload Signed URL targets.
class SignedUrlResponse {
  const SignedUrlResponse({
    required this.siteId,
    required this.targets,
  });

  final String siteId;
  final List<SignedUrlUploadTarget> targets;

  factory SignedUrlResponse.fromJson(Map<String, dynamic> json) {
    return SignedUrlResponse(
      siteId: json['site_id'] as String,
      targets: (json['targets'] as List<dynamic>).map<SignedUrlUploadTarget>((dynamic e) => SignedUrlUploadTarget.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'site_id': siteId,
      'targets': targets.map((SignedUrlUploadTarget e) => e.toJson()).toList(),
    };
  }

  SignedUrlResponse copyWith({
    String? siteId,
    List<SignedUrlUploadTarget>? targets,
  }) {
    return SignedUrlResponse(
      siteId: siteId ?? this.siteId,
      targets: targets ?? this.targets,
    );
  }
}

/// Generated Signed URL target returned to Flutter Web.
class SignedUrlUploadTarget {
  const SignedUrlUploadTarget({
    required this.assetId,
    this.expiresInSeconds = 900,
    required this.filename,
    required this.gcsObjectPath,
    required this.publicCdnUrl,
    required this.uploadUrl,
  });

  final String assetId;
  final int expiresInSeconds;
  final String filename;
  final String gcsObjectPath;
  final String publicCdnUrl;
  final String uploadUrl;

  factory SignedUrlUploadTarget.fromJson(Map<String, dynamic> json) {
    return SignedUrlUploadTarget(
      assetId: json['asset_id'] as String,
      expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 900,
      filename: json['filename'] as String,
      gcsObjectPath: json['gcs_object_path'] as String,
      publicCdnUrl: json['public_cdn_url'] as String,
      uploadUrl: json['upload_url'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'asset_id': assetId,
      'expires_in_seconds': expiresInSeconds,
      'filename': filename,
      'gcs_object_path': gcsObjectPath,
      'public_cdn_url': publicCdnUrl,
      'upload_url': uploadUrl,
    };
  }

  SignedUrlUploadTarget copyWith({
    String? assetId,
    int? expiresInSeconds,
    String? filename,
    String? gcsObjectPath,
    String? publicCdnUrl,
    String? uploadUrl,
  }) {
    return SignedUrlUploadTarget(
      assetId: assetId ?? this.assetId,
      expiresInSeconds: expiresInSeconds ?? this.expiresInSeconds,
      filename: filename ?? this.filename,
      gcsObjectPath: gcsObjectPath ?? this.gcsObjectPath,
      publicCdnUrl: publicCdnUrl ?? this.publicCdnUrl,
      uploadUrl: uploadUrl ?? this.uploadUrl,
    );
  }
}

/// Complete architecture proposal returned by /plan before building SiteSpec.
class SiteBlueprint {
  const SiteBlueprint({
    required this.blueprintId,
    this.collections = const <FirestoreCollectionSchema>[],
    required this.createdAt,
    this.defaultLocale = LocaleCode.es,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.estimatedMonthlyCostUsd = 0.0,
    this.inferenceBindings = const <InferenceBinding>[],
    required this.plannerRationale,
    this.ragIndexes = const <RagIndexConfig>[],
    this.recommendedTheme = StyleTheme.bento,
    this.sections = const <SectionBlueprint>[],
    required this.siteDescription,
    required this.siteId,
    required this.siteTitle,
    this.sources = const <ContextSource>[],
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    required this.updatedAt,
  });

  final String blueprintId;
  final List<FirestoreCollectionSchema> collections;
  final DateTime createdAt;
  final LocaleCode defaultLocale;
  final DeploymentTarget deploymentTarget;
  final double estimatedMonthlyCostUsd;
  final List<InferenceBinding> inferenceBindings;
  final String plannerRationale;
  final List<RagIndexConfig> ragIndexes;
  final StyleTheme recommendedTheme;
  final List<SectionBlueprint> sections;
  final String siteDescription;
  final String siteId;
  final String siteTitle;
  final List<ContextSource> sources;
  final String subdomain;
  final List<LocaleCode> supportedLocales;
  final DateTime updatedAt;

  factory SiteBlueprint.fromJson(Map<String, dynamic> json) {
    return SiteBlueprint(
      blueprintId: json['blueprint_id'] as String,
      collections: json['collections'] == null ? const <FirestoreCollectionSchema>[] : (json['collections'] as List<dynamic>).map<FirestoreCollectionSchema>((dynamic e) => FirestoreCollectionSchema.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      createdAt: DateTime.parse(json['created_at'] as String),
      defaultLocale: json['default_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['default_locale'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      estimatedMonthlyCostUsd: (json['estimated_monthly_cost_usd'] as num?)?.toDouble() ?? 0.0,
      inferenceBindings: json['inference_bindings'] == null ? const <InferenceBinding>[] : (json['inference_bindings'] as List<dynamic>).map<InferenceBinding>((dynamic e) => InferenceBinding.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      plannerRationale: json['planner_rationale'] as String,
      ragIndexes: json['rag_indexes'] == null ? const <RagIndexConfig>[] : (json['rag_indexes'] as List<dynamic>).map<RagIndexConfig>((dynamic e) => RagIndexConfig.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      recommendedTheme: json['recommended_theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['recommended_theme'] as String),
      sections: json['sections'] == null ? const <SectionBlueprint>[] : (json['sections'] as List<dynamic>).map<SectionBlueprint>((dynamic e) => SectionBlueprint.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      siteDescription: json['site_description'] as String,
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint_id': blueprintId,
      'collections': collections.map((FirestoreCollectionSchema e) => e.toJson()).toList(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'default_locale': defaultLocale.toJson(),
      'deployment_target': deploymentTarget.toJson(),
      'estimated_monthly_cost_usd': estimatedMonthlyCostUsd,
      'inference_bindings': inferenceBindings.map((InferenceBinding e) => e.toJson()).toList(),
      'planner_rationale': plannerRationale,
      'rag_indexes': ragIndexes.map((RagIndexConfig e) => e.toJson()).toList(),
      'recommended_theme': recommendedTheme.toJson(),
      'sections': sections.map((SectionBlueprint e) => e.toJson()).toList(),
      'site_description': siteDescription,
      'site_id': siteId,
      'site_title': siteTitle,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  SiteBlueprint copyWith({
    String? blueprintId,
    List<FirestoreCollectionSchema>? collections,
    DateTime? createdAt,
    LocaleCode? defaultLocale,
    DeploymentTarget? deploymentTarget,
    double? estimatedMonthlyCostUsd,
    List<InferenceBinding>? inferenceBindings,
    String? plannerRationale,
    List<RagIndexConfig>? ragIndexes,
    StyleTheme? recommendedTheme,
    List<SectionBlueprint>? sections,
    String? siteDescription,
    String? siteId,
    String? siteTitle,
    List<ContextSource>? sources,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
    DateTime? updatedAt,
  }) {
    return SiteBlueprint(
      blueprintId: blueprintId ?? this.blueprintId,
      collections: collections ?? this.collections,
      createdAt: createdAt ?? this.createdAt,
      defaultLocale: defaultLocale ?? this.defaultLocale,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      estimatedMonthlyCostUsd: estimatedMonthlyCostUsd ?? this.estimatedMonthlyCostUsd,
      inferenceBindings: inferenceBindings ?? this.inferenceBindings,
      plannerRationale: plannerRationale ?? this.plannerRationale,
      ragIndexes: ragIndexes ?? this.ragIndexes,
      recommendedTheme: recommendedTheme ?? this.recommendedTheme,
      sections: sections ?? this.sections,
      siteDescription: siteDescription ?? this.siteDescription,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      sources: sources ?? this.sources,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Published, immutable site specification consumed by Astro + React and ZIP exporter.
class SiteSpec {
  const SiteSpec({
    required this.blueprintId,
    this.collections = const <FirestoreCollectionSchema>[],
    this.customDomain,
    this.defaultLocale = LocaleCode.es,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.designTokens = const DesignTokens(),
    this.exportConfig = const ExportConfig(),
    this.i18nDictionary = const <String, Map<String, String>>{},
    this.inferenceBindings = const <InferenceBinding>[],
    this.mediaCatalogue = const <MediaAssetRef>[],
    this.pages = const <PageSpec>[],
    required this.publishedAt,
    this.ragIndexes = const <RagIndexConfig>[],
    required this.siteId,
    required this.specId,
    this.status = SiteStatus.published,
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    this.version = 1,
  });

  final String blueprintId;
  final List<FirestoreCollectionSchema> collections;
  final String? customDomain;
  final LocaleCode defaultLocale;
  final DeploymentTarget deploymentTarget;
  final DesignTokens designTokens;
  final ExportConfig exportConfig;
  final Map<String, Map<String, String>> i18nDictionary;
  final List<InferenceBinding> inferenceBindings;
  final List<MediaAssetRef> mediaCatalogue;
  final List<PageSpec> pages;
  final DateTime publishedAt;
  final List<RagIndexConfig> ragIndexes;
  final String siteId;
  final String specId;
  final SiteStatus status;
  final String subdomain;
  final List<LocaleCode> supportedLocales;
  final int version;

  factory SiteSpec.fromJson(Map<String, dynamic> json) {
    return SiteSpec(
      blueprintId: json['blueprint_id'] as String,
      collections: json['collections'] == null ? const <FirestoreCollectionSchema>[] : (json['collections'] as List<dynamic>).map<FirestoreCollectionSchema>((dynamic e) => FirestoreCollectionSchema.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      customDomain: json['custom_domain'] as String?,
      defaultLocale: json['default_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['default_locale'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      designTokens: json['design_tokens'] == null ? const DesignTokens() : DesignTokens.fromJson(Map<String, dynamic>.from(json['design_tokens'] as Map<dynamic, dynamic>)),
      exportConfig: json['export_config'] == null ? const ExportConfig() : ExportConfig.fromJson(Map<String, dynamic>.from(json['export_config'] as Map<dynamic, dynamic>)),
      i18nDictionary: json['i18n_dictionary'] == null ? const <String, Map<String, String>>{} : (json['i18n_dictionary'] as Map<dynamic, dynamic>).map<String, Map<String, String>>((dynamic k, dynamic v) => MapEntry<String, Map<String, String>>(k as String, (v as Map<dynamic, dynamic>).map<String, String>((dynamic ik, dynamic iv) => MapEntry<String, String>(ik as String, iv as String)))),
      inferenceBindings: json['inference_bindings'] == null ? const <InferenceBinding>[] : (json['inference_bindings'] as List<dynamic>).map<InferenceBinding>((dynamic e) => InferenceBinding.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      mediaCatalogue: json['media_catalogue'] == null ? const <MediaAssetRef>[] : (json['media_catalogue'] as List<dynamic>).map<MediaAssetRef>((dynamic e) => MediaAssetRef.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      pages: json['pages'] == null ? const <PageSpec>[] : (json['pages'] as List<dynamic>).map<PageSpec>((dynamic e) => PageSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      publishedAt: DateTime.parse(json['published_at'] as String),
      ragIndexes: json['rag_indexes'] == null ? const <RagIndexConfig>[] : (json['rag_indexes'] as List<dynamic>).map<RagIndexConfig>((dynamic e) => RagIndexConfig.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      siteId: json['site_id'] as String,
      specId: json['spec_id'] as String,
      status: json['status'] == null ? SiteStatus.published : SiteStatus.fromJson(json['status'] as String),
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint_id': blueprintId,
      'collections': collections.map((FirestoreCollectionSchema e) => e.toJson()).toList(),
      if (customDomain case final v?) 'custom_domain': v,
      'default_locale': defaultLocale.toJson(),
      'deployment_target': deploymentTarget.toJson(),
      'design_tokens': designTokens.toJson(),
      'export_config': exportConfig.toJson(),
      'i18n_dictionary': i18nDictionary,
      'inference_bindings': inferenceBindings.map((InferenceBinding e) => e.toJson()).toList(),
      'media_catalogue': mediaCatalogue.map((MediaAssetRef e) => e.toJson()).toList(),
      'pages': pages.map((PageSpec e) => e.toJson()).toList(),
      'published_at': publishedAt.toUtc().toIso8601String(),
      'rag_indexes': ragIndexes.map((RagIndexConfig e) => e.toJson()).toList(),
      'site_id': siteId,
      'spec_id': specId,
      'status': status.toJson(),
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      'version': version,
    };
  }

  SiteSpec copyWith({
    String? blueprintId,
    List<FirestoreCollectionSchema>? collections,
    Object? customDomain = _unset,
    LocaleCode? defaultLocale,
    DeploymentTarget? deploymentTarget,
    DesignTokens? designTokens,
    ExportConfig? exportConfig,
    Map<String, Map<String, String>>? i18nDictionary,
    List<InferenceBinding>? inferenceBindings,
    List<MediaAssetRef>? mediaCatalogue,
    List<PageSpec>? pages,
    DateTime? publishedAt,
    List<RagIndexConfig>? ragIndexes,
    String? siteId,
    String? specId,
    SiteStatus? status,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
    int? version,
  }) {
    return SiteSpec(
      blueprintId: blueprintId ?? this.blueprintId,
      collections: collections ?? this.collections,
      customDomain: identical(customDomain, _unset) ? this.customDomain : customDomain as String?,
      defaultLocale: defaultLocale ?? this.defaultLocale,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      designTokens: designTokens ?? this.designTokens,
      exportConfig: exportConfig ?? this.exportConfig,
      i18nDictionary: i18nDictionary ?? this.i18nDictionary,
      inferenceBindings: inferenceBindings ?? this.inferenceBindings,
      mediaCatalogue: mediaCatalogue ?? this.mediaCatalogue,
      pages: pages ?? this.pages,
      publishedAt: publishedAt ?? this.publishedAt,
      ragIndexes: ragIndexes ?? this.ragIndexes,
      siteId: siteId ?? this.siteId,
      specId: specId ?? this.specId,
      status: status ?? this.status,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      version: version ?? this.version,
    );
  }
}

/// Compact site descriptor for Admin listings and MCP status queries.
class SiteSummary {
  const SiteSummary({
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.estimatedMonthlyCostUsd = 0.0,
    this.lastSyncedAt,
    this.publishedVersion,
    required this.siteId,
    required this.siteTitle,
    required this.status,
    required this.subdomain,
    required this.theme,
  });

  final DeploymentTarget deploymentTarget;
  final double estimatedMonthlyCostUsd;
  final DateTime? lastSyncedAt;
  final int? publishedVersion;
  final String siteId;
  final String siteTitle;
  final SiteStatus status;
  final String subdomain;
  final StyleTheme theme;

  factory SiteSummary.fromJson(Map<String, dynamic> json) {
    return SiteSummary(
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      estimatedMonthlyCostUsd: (json['estimated_monthly_cost_usd'] as num?)?.toDouble() ?? 0.0,
      lastSyncedAt: json['last_synced_at'] == null ? null : DateTime.parse(json['last_synced_at'] as String),
      publishedVersion: (json['published_version'] as num?)?.toInt(),
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      status: SiteStatus.fromJson(json['status'] as String),
      subdomain: json['subdomain'] as String,
      theme: StyleTheme.fromJson(json['theme'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'deployment_target': deploymentTarget.toJson(),
      'estimated_monthly_cost_usd': estimatedMonthlyCostUsd,
      if (lastSyncedAt case final v?) 'last_synced_at': v.toUtc().toIso8601String(),
      if (publishedVersion case final v?) 'published_version': v,
      'site_id': siteId,
      'site_title': siteTitle,
      'status': status.toJson(),
      'subdomain': subdomain,
      'theme': theme.toJson(),
    };
  }

  SiteSummary copyWith({
    DeploymentTarget? deploymentTarget,
    double? estimatedMonthlyCostUsd,
    Object? lastSyncedAt = _unset,
    Object? publishedVersion = _unset,
    String? siteId,
    String? siteTitle,
    SiteStatus? status,
    String? subdomain,
    StyleTheme? theme,
  }) {
    return SiteSummary(
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      estimatedMonthlyCostUsd: estimatedMonthlyCostUsd ?? this.estimatedMonthlyCostUsd,
      lastSyncedAt: identical(lastSyncedAt, _unset) ? this.lastSyncedAt : lastSyncedAt as DateTime?,
      publishedVersion: identical(publishedVersion, _unset) ? this.publishedVersion : publishedVersion as int?,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      status: status ?? this.status,
      subdomain: subdomain ?? this.subdomain,
      theme: theme ?? this.theme,
    );
  }
}

/// Request to run ETag + SHA-256 delta detection on site sources.
class SyncSiteRequest {
  const SyncSiteRequest({
    this.force = false,
    this.sourceIds = const <String>[],
  });

  final bool force;
  final List<String> sourceIds;

  factory SyncSiteRequest.fromJson(Map<String, dynamic> json) {
    return SyncSiteRequest(
      force: json['force'] as bool? ?? false,
      sourceIds: json['source_ids'] == null ? const <String>[] : (json['source_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'force': force,
      'source_ids': sourceIds,
    };
  }

  SyncSiteRequest copyWith({
    bool? force,
    List<String>? sourceIds,
  }) {
    return SyncSiteRequest(
      force: force ?? this.force,
      sourceIds: sourceIds ?? this.sourceIds,
    );
  }
}

/// Result of conditional ETag / SHA-256 synchronization.
class SyncSiteResponse {
  const SyncSiteResponse({
    required this.checkedSources,
    required this.embeddingsRecomputed,
    required this.siteId,
    required this.skippedUnchanged,
    required this.syncedAt,
    required this.updatedSources,
  });

  final int checkedSources;
  final int embeddingsRecomputed;
  final String siteId;
  final int skippedUnchanged;
  final DateTime syncedAt;
  final int updatedSources;

  factory SyncSiteResponse.fromJson(Map<String, dynamic> json) {
    return SyncSiteResponse(
      checkedSources: (json['checked_sources'] as num).toInt(),
      embeddingsRecomputed: (json['embeddings_recomputed'] as num).toInt(),
      siteId: json['site_id'] as String,
      skippedUnchanged: (json['skipped_unchanged'] as num).toInt(),
      syncedAt: DateTime.parse(json['synced_at'] as String),
      updatedSources: (json['updated_sources'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'checked_sources': checkedSources,
      'embeddings_recomputed': embeddingsRecomputed,
      'site_id': siteId,
      'skipped_unchanged': skippedUnchanged,
      'synced_at': syncedAt.toUtc().toIso8601String(),
      'updated_sources': updatedSources,
    };
  }

  SyncSiteResponse copyWith({
    int? checkedSources,
    int? embeddingsRecomputed,
    String? siteId,
    int? skippedUnchanged,
    DateTime? syncedAt,
    int? updatedSources,
  }) {
    return SyncSiteResponse(
      checkedSources: checkedSources ?? this.checkedSources,
      embeddingsRecomputed: embeddingsRecomputed ?? this.embeddingsRecomputed,
      siteId: siteId ?? this.siteId,
      skippedUnchanged: skippedUnchanged ?? this.skippedUnchanged,
      syncedAt: syncedAt ?? this.syncedAt,
      updatedSources: updatedSources ?? this.updatedSources,
    );
  }
}

/// Write-only payload to encrypt and persist an API key with optional auto-expiration.
class UpsertSecretRequest {
  const UpsertSecretRequest({
    this.expiresAt,
    required this.secretKey,
    required this.secretValue,
    this.storageTarget = SecretStorageTarget.gcp,
  });

  final DateTime? expiresAt;
  final SecretProviderKey secretKey;
  final String secretValue;
  final SecretStorageTarget storageTarget;

  factory UpsertSecretRequest.fromJson(Map<String, dynamic> json) {
    return UpsertSecretRequest(
      expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at'] as String),
      secretKey: SecretProviderKey.fromJson(json['secret_key'] as String),
      secretValue: json['secret_value'] as String,
      storageTarget: json['storage_target'] == null ? SecretStorageTarget.gcp : SecretStorageTarget.fromJson(json['storage_target'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (expiresAt case final v?) 'expires_at': v.toUtc().toIso8601String(),
      'secret_key': secretKey.toJson(),
      'secret_value': secretValue,
      'storage_target': storageTarget.toJson(),
    };
  }

  UpsertSecretRequest copyWith({
    Object? expiresAt = _unset,
    SecretProviderKey? secretKey,
    String? secretValue,
    SecretStorageTarget? storageTarget,
  }) {
    return UpsertSecretRequest(
      expiresAt: identical(expiresAt, _unset) ? this.expiresAt : expiresAt as DateTime?,
      secretKey: secretKey ?? this.secretKey,
      secretValue: secretValue ?? this.secretValue,
      storageTarget: storageTarget ?? this.storageTarget,
    );
  }
}

class ValidationError {
  const ValidationError({
    this.ctx,
    this.input,
    required this.loc,
    required this.msg,
    required this.type,
  });

  final Map<String, dynamic>? ctx;
  final Object? input;
  final List<Object> loc;
  final String msg;
  final String type;

  factory ValidationError.fromJson(Map<String, dynamic> json) {
    return ValidationError(
      ctx: json['ctx'] == null ? null : Map<String, dynamic>.from(json['ctx'] as Map<dynamic, dynamic>),
      input: json['input'],
      loc: (json['loc'] as List<dynamic>).map<Object>((dynamic e) => e as Object).toList(),
      msg: json['msg'] as String,
      type: json['type'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (ctx case final v?) 'ctx': v,
      if (input case final v?) 'input': v,
      'loc': loc,
      'msg': msg,
      'type': type,
    };
  }

  ValidationError copyWith({
    Object? ctx = _unset,
    Object? input = _unset,
    List<Object>? loc,
    String? msg,
    String? type,
  }) {
    return ValidationError(
      ctx: identical(ctx, _unset) ? this.ctx : ctx as Map<String, dynamic>?,
      input: identical(input, _unset) ? this.input : input as Object?,
      loc: loc ?? this.loc,
      msg: msg ?? this.msg,
      type: type ?? this.type,
    );
  }
}

/// Unified runtime request from Astro React islands routed via Data Plane.
class VisitorAIActionRequest {
  const VisitorAIActionRequest({
    this.byokApiKey,
    this.decisionQuestions,
    this.filters = const <String, String>{},
    required this.inputText,
    this.locale = LocaleCode.es,
    required this.widgetId,
  });

  final String? byokApiKey;
  final List<DecisionQuestionSpec>? decisionQuestions;
  final Map<String, String> filters;
  final String inputText;
  final LocaleCode locale;
  final String widgetId;

  factory VisitorAIActionRequest.fromJson(Map<String, dynamic> json) {
    return VisitorAIActionRequest(
      byokApiKey: json['byok_api_key'] as String?,
      decisionQuestions: json['decision_questions'] == null ? null : (json['decision_questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      filters: json['filters'] == null ? const <String, String>{} : (json['filters'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      inputText: json['input_text'] as String,
      locale: json['locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['locale'] as String),
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (byokApiKey case final v?) 'byok_api_key': v,
      if (decisionQuestions case final v?) 'decision_questions': v.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      'filters': filters,
      'input_text': inputText,
      'locale': locale.toJson(),
      'widget_id': widgetId,
    };
  }

  VisitorAIActionRequest copyWith({
    Object? byokApiKey = _unset,
    Object? decisionQuestions = _unset,
    Map<String, String>? filters,
    String? inputText,
    LocaleCode? locale,
    String? widgetId,
  }) {
    return VisitorAIActionRequest(
      byokApiKey: identical(byokApiKey, _unset) ? this.byokApiKey : byokApiKey as String?,
      decisionQuestions: identical(decisionQuestions, _unset) ? this.decisionQuestions : decisionQuestions as List<DecisionQuestionSpec>?,
      filters: filters ?? this.filters,
      inputText: inputText ?? this.inputText,
      locale: locale ?? this.locale,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Unified runtime response returned to Astro React islands.
class VisitorAIActionResponse {
  const VisitorAIActionResponse({
    this.cached = false,
    this.decisionAnswers,
    required this.engineUsed,
    this.generatedText,
    this.inputTokens = 0,
    required this.latencyMs,
    required this.modelUsed,
    this.outputTokens = 0,
    required this.providerUsed,
    this.records,
    required this.siteId,
    required this.widgetId,
  });

  final bool cached;
  final Map<String, DecisionAnswerResult>? decisionAnswers;
  final InferenceEngineType engineUsed;
  final String? generatedText;
  final int inputTokens;
  final double latencyMs;
  final String modelUsed;
  final int outputTokens;
  final String providerUsed;
  final List<Map<String, dynamic>>? records;
  final String siteId;
  final String widgetId;

  factory VisitorAIActionResponse.fromJson(Map<String, dynamic> json) {
    return VisitorAIActionResponse(
      cached: json['cached'] as bool? ?? false,
      decisionAnswers: json['decision_answers'] == null ? null : (json['decision_answers'] as Map<dynamic, dynamic>).map<String, DecisionAnswerResult>((dynamic k, dynamic v) => MapEntry<String, DecisionAnswerResult>(k as String, DecisionAnswerResult.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>)))),
      engineUsed: InferenceEngineType.fromJson(json['engine_used'] as String),
      generatedText: json['generated_text'] as String?,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num).toDouble(),
      modelUsed: json['model_used'] as String,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      providerUsed: json['provider_used'] as String,
      records: json['records'] == null ? null : (json['records'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      siteId: json['site_id'] as String,
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cached': cached,
      if (decisionAnswers case final v?) 'decision_answers': v.map<String, dynamic>((String k, DecisionAnswerResult item) => MapEntry<String, dynamic>(k, item.toJson())),
      'engine_used': engineUsed.toJson(),
      if (generatedText case final v?) 'generated_text': v,
      'input_tokens': inputTokens,
      'latency_ms': latencyMs,
      'model_used': modelUsed,
      'output_tokens': outputTokens,
      'provider_used': providerUsed,
      if (records case final v?) 'records': v,
      'site_id': siteId,
      'widget_id': widgetId,
    };
  }

  VisitorAIActionResponse copyWith({
    bool? cached,
    Object? decisionAnswers = _unset,
    InferenceEngineType? engineUsed,
    Object? generatedText = _unset,
    int? inputTokens,
    double? latencyMs,
    String? modelUsed,
    int? outputTokens,
    String? providerUsed,
    Object? records = _unset,
    String? siteId,
    String? widgetId,
  }) {
    return VisitorAIActionResponse(
      cached: cached ?? this.cached,
      decisionAnswers: identical(decisionAnswers, _unset) ? this.decisionAnswers : decisionAnswers as Map<String, DecisionAnswerResult>?,
      engineUsed: engineUsed ?? this.engineUsed,
      generatedText: identical(generatedText, _unset) ? this.generatedText : generatedText as String?,
      inputTokens: inputTokens ?? this.inputTokens,
      latencyMs: latencyMs ?? this.latencyMs,
      modelUsed: modelUsed ?? this.modelUsed,
      outputTokens: outputTokens ?? this.outputTokens,
      providerUsed: providerUsed ?? this.providerUsed,
      records: identical(records, _unset) ? this.records : records as List<Map<String, dynamic>>?,
      siteId: siteId ?? this.siteId,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Interactive or static widget planned within a section.
class WidgetBlueprint {
  const WidgetBlueprint({
    required this.bindingId,
    this.collectionName,
    required this.engineType,
    this.ragIndexId,
    required this.rationale,
    required this.storageStrategy,
    required this.titleEn,
    required this.titleEs,
    required this.widgetId,
    required this.widgetType,
  });

  final String bindingId;
  final String? collectionName;
  final InferenceEngineType engineType;
  final String? ragIndexId;
  final String rationale;
  final StorageStrategy storageStrategy;
  final String titleEn;
  final String titleEs;
  final String widgetId;
  final String widgetType;

  factory WidgetBlueprint.fromJson(Map<String, dynamic> json) {
    return WidgetBlueprint(
      bindingId: json['binding_id'] as String,
      collectionName: json['collection_name'] as String?,
      engineType: InferenceEngineType.fromJson(json['engine_type'] as String),
      ragIndexId: json['rag_index_id'] as String?,
      rationale: json['rationale'] as String,
      storageStrategy: StorageStrategy.fromJson(json['storage_strategy'] as String),
      titleEn: json['title_en'] as String,
      titleEs: json['title_es'] as String,
      widgetId: json['widget_id'] as String,
      widgetType: json['widget_type'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'binding_id': bindingId,
      if (collectionName case final v?) 'collection_name': v,
      'engine_type': engineType.toJson(),
      if (ragIndexId case final v?) 'rag_index_id': v,
      'rationale': rationale,
      'storage_strategy': storageStrategy.toJson(),
      'title_en': titleEn,
      'title_es': titleEs,
      'widget_id': widgetId,
      'widget_type': widgetType,
    };
  }

  WidgetBlueprint copyWith({
    String? bindingId,
    Object? collectionName = _unset,
    InferenceEngineType? engineType,
    Object? ragIndexId = _unset,
    String? rationale,
    StorageStrategy? storageStrategy,
    String? titleEn,
    String? titleEs,
    String? widgetId,
    String? widgetType,
  }) {
    return WidgetBlueprint(
      bindingId: bindingId ?? this.bindingId,
      collectionName: identical(collectionName, _unset) ? this.collectionName : collectionName as String?,
      engineType: engineType ?? this.engineType,
      ragIndexId: identical(ragIndexId, _unset) ? this.ragIndexId : ragIndexId as String?,
      rationale: rationale ?? this.rationale,
      storageStrategy: storageStrategy ?? this.storageStrategy,
      titleEn: titleEn ?? this.titleEn,
      titleEs: titleEs ?? this.titleEs,
      widgetId: widgetId ?? this.widgetId,
      widgetType: widgetType ?? this.widgetType,
    );
  }
}
