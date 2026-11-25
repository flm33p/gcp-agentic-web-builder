// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated deterministically from backend/openapi.json (OpenAPI 3.1.0).
//
// Keep 1:1 parity with FastAPI / Pydantic v2 schemas via:
//   python backend/scripts/generate_dart_models.py
//   dart run tool/generate_openapi_models.dart

const Object _unset = Object();

/// Catalog item columns eligible for AI batch generation.
enum CatalogGeneratableField {
  title('title'),
  summary('summary'),
  description('description'),
  tags('tags'),
  url('url'),
  attributes('attributes');

  const CatalogGeneratableField(this.value);
  final String value;

  String toJson() => value;

  static CatalogGeneratableField fromJson(String raw) {
    for (final CatalogGeneratableField item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'CatalogGeneratableField', 'Unknown CatalogGeneratableField value: $raw');
  }
}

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

/// Outcome of an A/B System 1 comparison evaluation.
enum ComparisonWinner {
  a('a'),
  b('b'),
  tie('tie');

  const ComparisonWinner(this.value);
  final String value;

  String toJson() => value;

  static ComparisonWinner fromJson(String raw) {
    for (final ComparisonWinner item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'ComparisonWinner', 'Unknown ComparisonWinner value: $raw');
  }
}

/// Logical inference section owning an independent named connection.
enum ConnectionRole {
  creation('creation'),
  web('web'),
  decision('decision');

  const ConnectionRole(this.value);
  final String value;

  String toJson() => value;

  static ConnectionRole fromJson(String raw) {
    for (final ConnectionRole item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'ConnectionRole', 'Unknown ConnectionRole value: $raw');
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

/// Adaptive domain input field types rendered by the System 1 Evaluator.
enum EvaluatorInputFieldType {
  text('text'),
  textarea('textarea'),
  number('number'),
  select('select'),
  boolean('boolean');

  const EvaluatorInputFieldType(this.value);
  final String value;

  String toJson() => value;

  static EvaluatorInputFieldType fromJson(String raw) {
    for (final EvaluatorInputFieldType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'EvaluatorInputFieldType', 'Unknown EvaluatorInputFieldType value: $raw');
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

/// Modular on-demand Harness v3 skills injected per specialized Worker.
enum HarnessSkillId {
  modern-ui-web('modern-ui-web'),
  system1-rubric('system1-rubric'),
  latex-cv('latex-cv'),
  catalog-multimodal('catalog-multimodal');

  const HarnessSkillId(this.value);
  final String value;

  String toJson() => value;

  static HarnessSkillId fromJson(String raw) {
    for (final HarnessSkillId item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'HarnessSkillId', 'Unknown HarnessSkillId value: $raw');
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

/// Presentation and output modes for System 2 RAG Assistant widgets.
enum RagMode {
  markdownAssistant('markdown_assistant'),
  latexDocument('latex_document');

  const RagMode(this.value);
  final String value;

  String toJson() => value;

  static RagMode fromJson(String raw) {
    for (final RagMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'RagMode', 'Unknown RagMode value: $raw');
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

/// Single encrypted storage backend: Firestore AES-256-GCM with GCP Secret Manager master key.
enum SecretStorageTarget {
  firestoreAes256Gcm('firestore_aes256_gcm');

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
    return const <ReasoningEffort>[];
  }
  if (lower.isEmpty) {
    return const <ReasoningEffort>[];
  }
  if (lower.contains('argon') || lower.contains('carbon')) {
    return const <ReasoningEffort>[
      ReasoningEffort.low,
      ReasoningEffort.medium,
      ReasoningEffort.high,
    ];
  }
  if (lower.contains('hydrogen') ||
      ((providerLower.isEmpty ||
              providerLower == 'gemini_ai_studio' ||
              providerLower == 'vertex_ai') &&
          (lower.contains('gemini-2.5') ||
              lower.contains('gemini-3') ||
              lower.contains('gemini-4') ||
              lower.contains('flash-thinking') ||
              lower.contains('thinking')))) {
    return const <ReasoningEffort>[
      ReasoningEffort.minimal,
      ReasoningEffort.low,
      ReasoningEffort.medium,
      ReasoningEffort.high,
      ReasoningEffort.xhigh,
    ];
  }
  if (providerLower == 'ollama_local' || lower.contains(':')) {
    if (lower.contains('qwen3') ||
        lower.contains('deepseek-r1') ||
        lower.contains('qwq') ||
        lower.contains('gpt-oss') ||
        lower.contains('thinking')) {
      return const <ReasoningEffort>[
        ReasoningEffort.minimal,
        ReasoningEffort.low,
        ReasoningEffort.medium,
        ReasoningEffort.high,
      ];
    }
    return const <ReasoningEffort>[];
  }
  if (providerLower.isEmpty || providerLower == 'byok_openai_compatible') {
    if (lower.contains('o1') ||
        lower.contains('o3') ||
        lower.contains('o4') ||
        lower.contains('deepseek-r1') ||
        lower.contains('qwq')) {
      return const <ReasoningEffort>[
        ReasoningEffort.low,
        ReasoningEffort.medium,
        ReasoningEffort.high,
      ];
    }
    if (lower.contains('gpt-5') || lower.contains('gpt-6')) {
      return const <ReasoningEffort>[
        ReasoningEffort.minimal,
        ReasoningEffort.low,
        ReasoningEffort.medium,
        ReasoningEffort.high,
        ReasoningEffort.xhigh,
      ];
    }
  }
  return const <ReasoningEffort>[];
}

/// Validates that [reasoningEffort] is supported by [modelName] / [modelTier].
/// Mirrors `validate_model_and_effort` in `backend/app/schemas/inference.py`.
void validateModelAndEffort({
  String? modelName,
  required ModelTier modelTier,
  ReasoningEffort? reasoningEffort,
  String? provider,
}) {
  if (reasoningEffort == null) {
    return;
  }
  final String cleanModel = (modelName ?? '').trim();
  final String providerLower = (provider ?? '').trim().toLowerCase();
  final List<ReasoningEffort> allowed;
  final String target;
  final bool argonOrCarbon;
  if (cleanModel.isNotEmpty) {
    allowed = allowedEffortsForModel(
      modelName: cleanModel,
      modelTier: modelTier,
      provider: provider,
    );
    target = cleanModel;
    final String lower = cleanModel.toLowerCase();
    argonOrCarbon = lower.contains('argon') || lower.contains('carbon');
  } else {
    if (providerLower == 'gemini_decisions' ||
        providerLower == 'cloudflare_clef' ||
        providerLower == 'jev_api' ||
        providerLower == 'calibrated_fallback') {
      allowed = const <ReasoningEffort>[];
    } else if (modelTier == ModelTier.mid || modelTier == ModelTier.high) {
      allowed = const <ReasoningEffort>[
        ReasoningEffort.low,
        ReasoningEffort.medium,
        ReasoningEffort.high,
      ];
    } else {
      allowed = const <ReasoningEffort>[
        ReasoningEffort.minimal,
        ReasoningEffort.low,
        ReasoningEffort.medium,
        ReasoningEffort.high,
        ReasoningEffort.xhigh,
      ];
    }
    target = 'tier:${modelTier.value}';
    argonOrCarbon = modelTier == ModelTier.mid || modelTier == ModelTier.high;
  }
  if (!allowed.contains(reasoningEffort)) {
    if (argonOrCarbon) {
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

/// Pre-configured technical decisions and active 3-engine defaults managed in Configuration.
class AdminSettingsPayload {
  const AdminSettingsPayload({
    this.byokDefaultModel = '',
    this.byokOpenaiBaseUrl = '',
    this.dataPlaneRateLimitPerMin = 30,
    this.defaultCreationEffort,
    this.defaultCreationModel = '',
    this.defaultCreationProvider = GenerativeProvider.geminiAiStudio,
    this.defaultDecisionModel = '',
    this.defaultDecisionProvider = DecisionProvider.geminiDecisions,
    this.defaultRagEffort,
    this.defaultRagModel = '',
    this.defaultRagProvider = GenerativeProvider.geminiAiStudio,
    this.defaultSecretStorage = SecretStorageTarget.firestoreAes256Gcm,
    this.demoPanelIsolatedNetwork = true,
    this.enabledDecisionProviders = const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback],
    this.enabledGenerativeProviders = const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible],
    this.enabledThemes = const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist],
    this.jevApiUrl = '',
    this.ollamaBaseUrl = '',
    this.ollamaDefaultModel = '',
    this.useVertexAi = false,
  });

  final String byokDefaultModel;
  final String byokOpenaiBaseUrl;
  final int dataPlaneRateLimitPerMin;
  final ReasoningEffort? defaultCreationEffort;
  final String defaultCreationModel;
  final GenerativeProvider defaultCreationProvider;
  final String defaultDecisionModel;
  final DecisionProvider defaultDecisionProvider;
  final ReasoningEffort? defaultRagEffort;
  final String defaultRagModel;
  final GenerativeProvider defaultRagProvider;
  final SecretStorageTarget defaultSecretStorage;
  final bool demoPanelIsolatedNetwork;
  final List<DecisionProvider> enabledDecisionProviders;
  final List<GenerativeProvider> enabledGenerativeProviders;
  final List<StyleTheme> enabledThemes;
  final String jevApiUrl;
  final String ollamaBaseUrl;
  final String ollamaDefaultModel;
  final bool useVertexAi;

  factory AdminSettingsPayload.fromJson(Map<String, dynamic> json) {
    return AdminSettingsPayload(
      byokDefaultModel: json['byok_default_model'] as String? ?? '',
      byokOpenaiBaseUrl: json['byok_openai_base_url'] as String? ?? '',
      dataPlaneRateLimitPerMin: (json['data_plane_rate_limit_per_min'] as num?)?.toInt() ?? 30,
      defaultCreationEffort: json['default_creation_effort'] == null ? null : ReasoningEffort.fromJson(json['default_creation_effort'] as String),
      defaultCreationModel: json['default_creation_model'] as String? ?? '',
      defaultCreationProvider: json['default_creation_provider'] == null ? GenerativeProvider.geminiAiStudio : GenerativeProvider.fromJson(json['default_creation_provider'] as String),
      defaultDecisionModel: json['default_decision_model'] as String? ?? '',
      defaultDecisionProvider: json['default_decision_provider'] == null ? DecisionProvider.geminiDecisions : DecisionProvider.fromJson(json['default_decision_provider'] as String),
      defaultRagEffort: json['default_rag_effort'] == null ? null : ReasoningEffort.fromJson(json['default_rag_effort'] as String),
      defaultRagModel: json['default_rag_model'] as String? ?? '',
      defaultRagProvider: json['default_rag_provider'] == null ? GenerativeProvider.geminiAiStudio : GenerativeProvider.fromJson(json['default_rag_provider'] as String),
      defaultSecretStorage: json['default_secret_storage'] == null ? SecretStorageTarget.firestoreAes256Gcm : SecretStorageTarget.fromJson(json['default_secret_storage'] as String),
      demoPanelIsolatedNetwork: json['demo_panel_isolated_network'] as bool? ?? true,
      enabledDecisionProviders: json['enabled_decision_providers'] == null ? const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback] : (json['enabled_decision_providers'] as List<dynamic>).map<DecisionProvider>((dynamic e) => DecisionProvider.fromJson(e as String)).toList(),
      enabledGenerativeProviders: json['enabled_generative_providers'] == null ? const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible] : (json['enabled_generative_providers'] as List<dynamic>).map<GenerativeProvider>((dynamic e) => GenerativeProvider.fromJson(e as String)).toList(),
      enabledThemes: json['enabled_themes'] == null ? const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist] : (json['enabled_themes'] as List<dynamic>).map<StyleTheme>((dynamic e) => StyleTheme.fromJson(e as String)).toList(),
      jevApiUrl: json['jev_api_url'] as String? ?? '',
      ollamaBaseUrl: json['ollama_base_url'] as String? ?? '',
      ollamaDefaultModel: json['ollama_default_model'] as String? ?? '',
      useVertexAi: json['use_vertex_ai'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'byok_default_model': byokDefaultModel,
      'byok_openai_base_url': byokOpenaiBaseUrl,
      'data_plane_rate_limit_per_min': dataPlaneRateLimitPerMin,
      if (defaultCreationEffort case final v?) 'default_creation_effort': v.toJson(),
      'default_creation_model': defaultCreationModel,
      'default_creation_provider': defaultCreationProvider.toJson(),
      'default_decision_model': defaultDecisionModel,
      'default_decision_provider': defaultDecisionProvider.toJson(),
      if (defaultRagEffort case final v?) 'default_rag_effort': v.toJson(),
      'default_rag_model': defaultRagModel,
      'default_rag_provider': defaultRagProvider.toJson(),
      'default_secret_storage': defaultSecretStorage.toJson(),
      'demo_panel_isolated_network': demoPanelIsolatedNetwork,
      'enabled_decision_providers': enabledDecisionProviders.map((DecisionProvider e) => e.toJson()).toList(),
      'enabled_generative_providers': enabledGenerativeProviders.map((GenerativeProvider e) => e.toJson()).toList(),
      'enabled_themes': enabledThemes.map((StyleTheme e) => e.toJson()).toList(),
      'jev_api_url': jevApiUrl,
      'ollama_base_url': ollamaBaseUrl,
      'ollama_default_model': ollamaDefaultModel,
      'use_vertex_ai': useVertexAi,
    };
  }

  AdminSettingsPayload copyWith({
    String? byokDefaultModel,
    String? byokOpenaiBaseUrl,
    int? dataPlaneRateLimitPerMin,
    Object? defaultCreationEffort = _unset,
    String? defaultCreationModel,
    GenerativeProvider? defaultCreationProvider,
    String? defaultDecisionModel,
    DecisionProvider? defaultDecisionProvider,
    Object? defaultRagEffort = _unset,
    String? defaultRagModel,
    GenerativeProvider? defaultRagProvider,
    SecretStorageTarget? defaultSecretStorage,
    bool? demoPanelIsolatedNetwork,
    List<DecisionProvider>? enabledDecisionProviders,
    List<GenerativeProvider>? enabledGenerativeProviders,
    List<StyleTheme>? enabledThemes,
    String? jevApiUrl,
    String? ollamaBaseUrl,
    String? ollamaDefaultModel,
    bool? useVertexAi,
  }) {
    return AdminSettingsPayload(
      byokDefaultModel: byokDefaultModel ?? this.byokDefaultModel,
      byokOpenaiBaseUrl: byokOpenaiBaseUrl ?? this.byokOpenaiBaseUrl,
      dataPlaneRateLimitPerMin: dataPlaneRateLimitPerMin ?? this.dataPlaneRateLimitPerMin,
      defaultCreationEffort: identical(defaultCreationEffort, _unset) ? this.defaultCreationEffort : defaultCreationEffort as ReasoningEffort?,
      defaultCreationModel: defaultCreationModel ?? this.defaultCreationModel,
      defaultCreationProvider: defaultCreationProvider ?? this.defaultCreationProvider,
      defaultDecisionModel: defaultDecisionModel ?? this.defaultDecisionModel,
      defaultDecisionProvider: defaultDecisionProvider ?? this.defaultDecisionProvider,
      defaultRagEffort: identical(defaultRagEffort, _unset) ? this.defaultRagEffort : defaultRagEffort as ReasoningEffort?,
      defaultRagModel: defaultRagModel ?? this.defaultRagModel,
      defaultRagProvider: defaultRagProvider ?? this.defaultRagProvider,
      defaultSecretStorage: defaultSecretStorage ?? this.defaultSecretStorage,
      demoPanelIsolatedNetwork: demoPanelIsolatedNetwork ?? this.demoPanelIsolatedNetwork,
      enabledDecisionProviders: enabledDecisionProviders ?? this.enabledDecisionProviders,
      enabledGenerativeProviders: enabledGenerativeProviders ?? this.enabledGenerativeProviders,
      enabledThemes: enabledThemes ?? this.enabledThemes,
      jevApiUrl: jevApiUrl ?? this.jevApiUrl,
      ollamaBaseUrl: ollamaBaseUrl ?? this.ollamaBaseUrl,
      ollamaDefaultModel: ollamaDefaultModel ?? this.ollamaDefaultModel,
      useVertexAi: useVertexAi ?? this.useVertexAi,
    );
  }
}

/// Complete Control Plane configuration, named connections, secret statuses, styles, and readiness.
class AdminSettingsResponse {
  const AdminSettingsResponse({
    this.connections = const <InferenceConnectionItem>[],
    this.customStyles = const <CustomStyleTheme>[],
    this.purgedExpiredKeys = const <SecretProviderKey>[],
    this.readiness = const CapabilityReadiness(),
    required this.secrets,
    required this.settings,
    required this.updatedAt,
  });

  final List<InferenceConnectionItem> connections;
  final List<CustomStyleTheme> customStyles;
  final List<SecretProviderKey> purgedExpiredKeys;
  final CapabilityReadiness readiness;
  final List<SecretStatusItem> secrets;
  final AdminSettingsPayload settings;
  final DateTime updatedAt;

  factory AdminSettingsResponse.fromJson(Map<String, dynamic> json) {
    return AdminSettingsResponse(
      connections: json['connections'] == null ? const <InferenceConnectionItem>[] : (json['connections'] as List<dynamic>).map<InferenceConnectionItem>((dynamic e) => InferenceConnectionItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      customStyles: json['custom_styles'] == null ? const <CustomStyleTheme>[] : (json['custom_styles'] as List<dynamic>).map<CustomStyleTheme>((dynamic e) => CustomStyleTheme.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      purgedExpiredKeys: json['purged_expired_keys'] == null ? const <SecretProviderKey>[] : (json['purged_expired_keys'] as List<dynamic>).map<SecretProviderKey>((dynamic e) => SecretProviderKey.fromJson(e as String)).toList(),
      readiness: json['readiness'] == null ? const CapabilityReadiness() : CapabilityReadiness.fromJson(Map<String, dynamic>.from(json['readiness'] as Map<dynamic, dynamic>)),
      secrets: (json['secrets'] as List<dynamic>).map<SecretStatusItem>((dynamic e) => SecretStatusItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      settings: AdminSettingsPayload.fromJson(Map<String, dynamic>.from(json['settings'] as Map<dynamic, dynamic>)),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'connections': connections.map((InferenceConnectionItem e) => e.toJson()).toList(),
      'custom_styles': customStyles.map((CustomStyleTheme e) => e.toJson()).toList(),
      'purged_expired_keys': purgedExpiredKeys.map((SecretProviderKey e) => e.toJson()).toList(),
      'readiness': readiness.toJson(),
      'secrets': secrets.map((SecretStatusItem e) => e.toJson()).toList(),
      'settings': settings.toJson(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  AdminSettingsResponse copyWith({
    List<InferenceConnectionItem>? connections,
    List<CustomStyleTheme>? customStyles,
    List<SecretProviderKey>? purgedExpiredKeys,
    CapabilityReadiness? readiness,
    List<SecretStatusItem>? secrets,
    AdminSettingsPayload? settings,
    DateTime? updatedAt,
  }) {
    return AdminSettingsResponse(
      connections: connections ?? this.connections,
      customStyles: customStyles ?? this.customStyles,
      purgedExpiredKeys: purgedExpiredKeys ?? this.purgedExpiredKeys,
      readiness: readiness ?? this.readiness,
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
    this.repairAttempts = 0,
    required this.siteSpec,
    this.telegramNotified = false,
    this.validationWarnings = const <String>[],
  });

  final List<String> collectionsProvisioned;
  final List<String> ragIndexesConfigured;
  final int repairAttempts;
  final SiteSpec siteSpec;
  final bool telegramNotified;
  final List<String> validationWarnings;

  factory BuildSiteResponse.fromJson(Map<String, dynamic> json) {
    return BuildSiteResponse(
      collectionsProvisioned: (json['collections_provisioned'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      ragIndexesConfigured: (json['rag_indexes_configured'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      repairAttempts: (json['repair_attempts'] as num?)?.toInt() ?? 0,
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      telegramNotified: json['telegram_notified'] as bool? ?? false,
      validationWarnings: json['validation_warnings'] == null ? const <String>[] : (json['validation_warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collections_provisioned': collectionsProvisioned,
      'rag_indexes_configured': ragIndexesConfigured,
      'repair_attempts': repairAttempts,
      'site_spec': siteSpec.toJson(),
      'telegram_notified': telegramNotified,
      'validation_warnings': validationWarnings,
    };
  }

  BuildSiteResponse copyWith({
    List<String>? collectionsProvisioned,
    List<String>? ragIndexesConfigured,
    int? repairAttempts,
    SiteSpec? siteSpec,
    bool? telegramNotified,
    List<String>? validationWarnings,
  }) {
    return BuildSiteResponse(
      collectionsProvisioned: collectionsProvisioned ?? this.collectionsProvisioned,
      ragIndexesConfigured: ragIndexesConfigured ?? this.ragIndexesConfigured,
      repairAttempts: repairAttempts ?? this.repairAttempts,
      siteSpec: siteSpec ?? this.siteSpec,
      telegramNotified: telegramNotified ?? this.telegramNotified,
      validationWarnings: validationWarnings ?? this.validationWarnings,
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

/// Real-time readiness summary for Creation, Webs, Decision, GitHub, and Telegram.
class CapabilityReadiness {
  const CapabilityReadiness({
    this.creationConnectionsCount = 0,
    this.creationMissing = const <String>[],
    this.creationModel = '',
    this.creationProvider = GenerativeProvider.geminiAiStudio,
    this.creationReady = false,
    this.decisionConnectionsCount = 0,
    this.decisionMissing = const <String>[],
    this.decisionModel = '',
    this.decisionProvider = DecisionProvider.geminiDecisions,
    this.decisionReady = false,
    this.githubReady = false,
    this.publicBaseDomain,
    this.ragMissing = const <String>[],
    this.ragModel = '',
    this.ragProvider = GenerativeProvider.geminiAiStudio,
    this.ragReady = false,
    this.telegramReady = false,
    this.webConnectionsCount = 0,
    this.webEnginePublicUrl,
    this.webReady = false,
  });

  final int creationConnectionsCount;
  final List<String> creationMissing;
  final String creationModel;
  final GenerativeProvider creationProvider;
  final bool creationReady;
  final int decisionConnectionsCount;
  final List<String> decisionMissing;
  final String decisionModel;
  final DecisionProvider decisionProvider;
  final bool decisionReady;
  final bool githubReady;
  final String? publicBaseDomain;
  final List<String> ragMissing;
  final String ragModel;
  final GenerativeProvider ragProvider;
  final bool ragReady;
  final bool telegramReady;
  final int webConnectionsCount;
  final String? webEnginePublicUrl;
  final bool webReady;

  factory CapabilityReadiness.fromJson(Map<String, dynamic> json) {
    return CapabilityReadiness(
      creationConnectionsCount: (json['creation_connections_count'] as num?)?.toInt() ?? 0,
      creationMissing: json['creation_missing'] == null ? const <String>[] : (json['creation_missing'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      creationModel: json['creation_model'] as String? ?? '',
      creationProvider: json['creation_provider'] == null ? GenerativeProvider.geminiAiStudio : GenerativeProvider.fromJson(json['creation_provider'] as String),
      creationReady: json['creation_ready'] as bool? ?? false,
      decisionConnectionsCount: (json['decision_connections_count'] as num?)?.toInt() ?? 0,
      decisionMissing: json['decision_missing'] == null ? const <String>[] : (json['decision_missing'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      decisionModel: json['decision_model'] as String? ?? '',
      decisionProvider: json['decision_provider'] == null ? DecisionProvider.geminiDecisions : DecisionProvider.fromJson(json['decision_provider'] as String),
      decisionReady: json['decision_ready'] as bool? ?? false,
      githubReady: json['github_ready'] as bool? ?? false,
      publicBaseDomain: json['public_base_domain'] as String?,
      ragMissing: json['rag_missing'] == null ? const <String>[] : (json['rag_missing'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      ragModel: json['rag_model'] as String? ?? '',
      ragProvider: json['rag_provider'] == null ? GenerativeProvider.geminiAiStudio : GenerativeProvider.fromJson(json['rag_provider'] as String),
      ragReady: json['rag_ready'] as bool? ?? false,
      telegramReady: json['telegram_ready'] as bool? ?? false,
      webConnectionsCount: (json['web_connections_count'] as num?)?.toInt() ?? 0,
      webEnginePublicUrl: json['web_engine_public_url'] as String?,
      webReady: json['web_ready'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'creation_connections_count': creationConnectionsCount,
      'creation_missing': creationMissing,
      'creation_model': creationModel,
      'creation_provider': creationProvider.toJson(),
      'creation_ready': creationReady,
      'decision_connections_count': decisionConnectionsCount,
      'decision_missing': decisionMissing,
      'decision_model': decisionModel,
      'decision_provider': decisionProvider.toJson(),
      'decision_ready': decisionReady,
      'github_ready': githubReady,
      if (publicBaseDomain case final v?) 'public_base_domain': v,
      'rag_missing': ragMissing,
      'rag_model': ragModel,
      'rag_provider': ragProvider.toJson(),
      'rag_ready': ragReady,
      'telegram_ready': telegramReady,
      'web_connections_count': webConnectionsCount,
      if (webEnginePublicUrl case final v?) 'web_engine_public_url': v,
      'web_ready': webReady,
    };
  }

  CapabilityReadiness copyWith({
    int? creationConnectionsCount,
    List<String>? creationMissing,
    String? creationModel,
    GenerativeProvider? creationProvider,
    bool? creationReady,
    int? decisionConnectionsCount,
    List<String>? decisionMissing,
    String? decisionModel,
    DecisionProvider? decisionProvider,
    bool? decisionReady,
    bool? githubReady,
    Object? publicBaseDomain = _unset,
    List<String>? ragMissing,
    String? ragModel,
    GenerativeProvider? ragProvider,
    bool? ragReady,
    bool? telegramReady,
    int? webConnectionsCount,
    Object? webEnginePublicUrl = _unset,
    bool? webReady,
  }) {
    return CapabilityReadiness(
      creationConnectionsCount: creationConnectionsCount ?? this.creationConnectionsCount,
      creationMissing: creationMissing ?? this.creationMissing,
      creationModel: creationModel ?? this.creationModel,
      creationProvider: creationProvider ?? this.creationProvider,
      creationReady: creationReady ?? this.creationReady,
      decisionConnectionsCount: decisionConnectionsCount ?? this.decisionConnectionsCount,
      decisionMissing: decisionMissing ?? this.decisionMissing,
      decisionModel: decisionModel ?? this.decisionModel,
      decisionProvider: decisionProvider ?? this.decisionProvider,
      decisionReady: decisionReady ?? this.decisionReady,
      githubReady: githubReady ?? this.githubReady,
      publicBaseDomain: identical(publicBaseDomain, _unset) ? this.publicBaseDomain : publicBaseDomain as String?,
      ragMissing: ragMissing ?? this.ragMissing,
      ragModel: ragModel ?? this.ragModel,
      ragProvider: ragProvider ?? this.ragProvider,
      ragReady: ragReady ?? this.ragReady,
      telegramReady: telegramReady ?? this.telegramReady,
      webConnectionsCount: webConnectionsCount ?? this.webConnectionsCount,
      webEnginePublicUrl: identical(webEnginePublicUrl, _unset) ? this.webEnginePublicUrl : webEnginePublicUrl as String?,
      webReady: webReady ?? this.webReady,
    );
  }
}

/// Batch AI enrichment request targeting selected columns of catalog items.
class CatalogBatchGenerateRequest {
  const CatalogBatchGenerateRequest({
    this.allowedTags = const <String>[],
    this.collectionName,
    this.instructions = '',
    this.itemIds = const <String>[],
    this.locale = LocaleCode.es,
    this.onlyEmptyFields = true,
    required this.targetColumns,
  });

  final List<String> allowedTags;
  final String? collectionName;
  final String instructions;
  final List<String> itemIds;
  final LocaleCode locale;
  final bool onlyEmptyFields;
  final List<CatalogGeneratableField> targetColumns;

  factory CatalogBatchGenerateRequest.fromJson(Map<String, dynamic> json) {
    return CatalogBatchGenerateRequest(
      allowedTags: json['allowed_tags'] == null ? const <String>[] : (json['allowed_tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      collectionName: json['collection_name'] as String?,
      instructions: json['instructions'] as String? ?? '',
      itemIds: json['item_ids'] == null ? const <String>[] : (json['item_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      locale: json['locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['locale'] as String),
      onlyEmptyFields: json['only_empty_fields'] as bool? ?? true,
      targetColumns: (json['target_columns'] as List<dynamic>).map<CatalogGeneratableField>((dynamic e) => CatalogGeneratableField.fromJson(e as String)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'allowed_tags': allowedTags,
      if (collectionName case final v?) 'collection_name': v,
      'instructions': instructions,
      'item_ids': itemIds,
      'locale': locale.toJson(),
      'only_empty_fields': onlyEmptyFields,
      'target_columns': targetColumns.map((CatalogGeneratableField e) => e.toJson()).toList(),
    };
  }

  CatalogBatchGenerateRequest copyWith({
    List<String>? allowedTags,
    Object? collectionName = _unset,
    String? instructions,
    List<String>? itemIds,
    LocaleCode? locale,
    bool? onlyEmptyFields,
    List<CatalogGeneratableField>? targetColumns,
  }) {
    return CatalogBatchGenerateRequest(
      allowedTags: allowedTags ?? this.allowedTags,
      collectionName: identical(collectionName, _unset) ? this.collectionName : collectionName as String?,
      instructions: instructions ?? this.instructions,
      itemIds: itemIds ?? this.itemIds,
      locale: locale ?? this.locale,
      onlyEmptyFields: onlyEmptyFields ?? this.onlyEmptyFields,
      targetColumns: targetColumns ?? this.targetColumns,
    );
  }
}

/// Result of multimodal + System 1 batch catalog column enrichment.
class CatalogBatchGenerateResponse {
  const CatalogBatchGenerateResponse({
    required this.collectionName,
    required this.fieldsFilled,
    required this.itemsProcessed,
    required this.modelUsed,
    required this.providerUsed,
    required this.siteId,
    this.updatedItems = const <CatalogItem>[],
    this.usedDecisionModelForTags = false,
  });

  final String collectionName;
  final int fieldsFilled;
  final int itemsProcessed;
  final String modelUsed;
  final String providerUsed;
  final String siteId;
  final List<CatalogItem> updatedItems;
  final bool usedDecisionModelForTags;

  factory CatalogBatchGenerateResponse.fromJson(Map<String, dynamic> json) {
    return CatalogBatchGenerateResponse(
      collectionName: json['collection_name'] as String,
      fieldsFilled: (json['fields_filled'] as num).toInt(),
      itemsProcessed: (json['items_processed'] as num).toInt(),
      modelUsed: json['model_used'] as String,
      providerUsed: json['provider_used'] as String,
      siteId: json['site_id'] as String,
      updatedItems: json['updated_items'] == null ? const <CatalogItem>[] : (json['updated_items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      usedDecisionModelForTags: json['used_decision_model_for_tags'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'fields_filled': fieldsFilled,
      'items_processed': itemsProcessed,
      'model_used': modelUsed,
      'provider_used': providerUsed,
      'site_id': siteId,
      'updated_items': updatedItems.map((CatalogItem e) => e.toJson()).toList(),
      'used_decision_model_for_tags': usedDecisionModelForTags,
    };
  }

  CatalogBatchGenerateResponse copyWith({
    String? collectionName,
    int? fieldsFilled,
    int? itemsProcessed,
    String? modelUsed,
    String? providerUsed,
    String? siteId,
    List<CatalogItem>? updatedItems,
    bool? usedDecisionModelForTags,
  }) {
    return CatalogBatchGenerateResponse(
      collectionName: collectionName ?? this.collectionName,
      fieldsFilled: fieldsFilled ?? this.fieldsFilled,
      itemsProcessed: itemsProcessed ?? this.itemsProcessed,
      modelUsed: modelUsed ?? this.modelUsed,
      providerUsed: providerUsed ?? this.providerUsed,
      siteId: siteId ?? this.siteId,
      updatedItems: updatedItems ?? this.updatedItems,
      usedDecisionModelForTags: usedDecisionModelForTags ?? this.usedDecisionModelForTags,
    );
  }
}

/// Flexible catalog card item requiring at least one populated field.
class CatalogItem {
  const CatalogItem({
    this.attributes = const <String, dynamic>{},
    this.collectionName = 'catalog',
    this.description,
    required this.itemId,
    this.manuallyEdited = false,
    this.mediaAssetIds = const <String>[],
    this.summary,
    this.tags = const <String>[],
    this.title,
    this.updatedAt,
    this.url,
  });

  final Map<String, dynamic> attributes;
  final String collectionName;
  final String? description;
  final String itemId;
  final bool manuallyEdited;
  final List<String> mediaAssetIds;
  final String? summary;
  final List<String> tags;
  final String? title;
  final DateTime? updatedAt;
  final String? url;

  factory CatalogItem.fromJson(Map<String, dynamic> json) {
    return CatalogItem(
      attributes: json['attributes'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['attributes'] as Map<dynamic, dynamic>),
      collectionName: json['collection_name'] as String? ?? 'catalog',
      description: json['description'] as String?,
      itemId: json['item_id'] as String,
      manuallyEdited: json['manually_edited'] as bool? ?? false,
      mediaAssetIds: json['media_asset_ids'] == null ? const <String>[] : (json['media_asset_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      summary: json['summary'] as String?,
      tags: json['tags'] == null ? const <String>[] : (json['tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      title: json['title'] as String?,
      updatedAt: json['updated_at'] == null ? null : DateTime.parse(json['updated_at'] as String),
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attributes': attributes,
      'collection_name': collectionName,
      if (description case final v?) 'description': v,
      'item_id': itemId,
      'manually_edited': manuallyEdited,
      'media_asset_ids': mediaAssetIds,
      if (summary case final v?) 'summary': v,
      'tags': tags,
      if (title case final v?) 'title': v,
      if (updatedAt case final v?) 'updated_at': v.toUtc().toIso8601String(),
      if (url case final v?) 'url': v,
    };
  }

  CatalogItem copyWith({
    Map<String, dynamic>? attributes,
    String? collectionName,
    Object? description = _unset,
    String? itemId,
    bool? manuallyEdited,
    List<String>? mediaAssetIds,
    Object? summary = _unset,
    List<String>? tags,
    Object? title = _unset,
    Object? updatedAt = _unset,
    Object? url = _unset,
  }) {
    return CatalogItem(
      attributes: attributes ?? this.attributes,
      collectionName: collectionName ?? this.collectionName,
      description: identical(description, _unset) ? this.description : description as String?,
      itemId: itemId ?? this.itemId,
      manuallyEdited: manuallyEdited ?? this.manuallyEdited,
      mediaAssetIds: mediaAssetIds ?? this.mediaAssetIds,
      summary: identical(summary, _unset) ? this.summary : summary as String?,
      tags: tags ?? this.tags,
      title: identical(title, _unset) ? this.title : title as String?,
      updatedAt: identical(updatedAt, _unset) ? this.updatedAt : updatedAt as DateTime?,
      url: identical(url, _unset) ? this.url : url as String?,
    );
  }
}

/// Control Plane listing of individual catalog items for a site or plan.
class CatalogItemsListResponse {
  const CatalogItemsListResponse({
    required this.collectionName,
    this.items = const <CatalogItem>[],
    required this.siteId,
    required this.total,
  });

  final String collectionName;
  final List<CatalogItem> items;
  final String siteId;
  final int total;

  factory CatalogItemsListResponse.fromJson(Map<String, dynamic> json) {
    return CatalogItemsListResponse(
      collectionName: json['collection_name'] as String,
      items: json['items'] == null ? const <CatalogItem>[] : (json['items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      siteId: json['site_id'] as String,
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'items': items.map((CatalogItem e) => e.toJson()).toList(),
      'site_id': siteId,
      'total': total,
    };
  }

  CatalogItemsListResponse copyWith({
    String? collectionName,
    List<CatalogItem>? items,
    String? siteId,
    int? total,
  }) {
    return CatalogItemsListResponse(
      collectionName: collectionName ?? this.collectionName,
      items: items ?? this.items,
      siteId: siteId ?? this.siteId,
      total: total ?? this.total,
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
    this.catalogItems = const <CatalogItem>[],
    required this.collectionName,
    required this.items,
    required this.siteId,
    this.tokensConsumed = 0,
    required this.total,
  });

  final List<CatalogItem> catalogItems;
  final String collectionName;
  final List<Map<String, dynamic>> items;
  final String siteId;
  final int tokensConsumed;
  final int total;

  factory CollectionQueryResponse.fromJson(Map<String, dynamic> json) {
    return CollectionQueryResponse(
      catalogItems: json['catalog_items'] == null ? const <CatalogItem>[] : (json['catalog_items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      collectionName: json['collection_name'] as String,
      items: (json['items'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      siteId: json['site_id'] as String,
      tokensConsumed: (json['tokens_consumed'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'catalog_items': catalogItems.map((CatalogItem e) => e.toJson()).toList(),
      'collection_name': collectionName,
      'items': items,
      'site_id': siteId,
      'tokens_consumed': tokensConsumed,
      'total': total,
    };
  }

  CollectionQueryResponse copyWith({
    List<CatalogItem>? catalogItems,
    String? collectionName,
    List<Map<String, dynamic>>? items,
    String? siteId,
    int? tokensConsumed,
    int? total,
  }) {
    return CollectionQueryResponse(
      catalogItems: catalogItems ?? this.catalogItems,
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
    this.evaluatorInputSchema,
    this.latexPdfMode = false,
    this.props = const <String, dynamic>{},
    this.ragMode = RagMode.markdownAssistant,
    this.sandboxIframe,
    required this.widgetId,
  });

  final String bindingId;
  final String? collectionName;
  final String componentId;
  final String componentKind;
  final InferenceEngineType engineType;
  final EvaluatorInputSchema? evaluatorInputSchema;
  final bool latexPdfMode;
  final Map<String, dynamic> props;
  final RagMode ragMode;
  final SandboxIframeConfig? sandboxIframe;
  final String widgetId;

  factory ComponentSpec.fromJson(Map<String, dynamic> json) {
    return ComponentSpec(
      bindingId: json['binding_id'] as String,
      collectionName: json['collection_name'] as String?,
      componentId: json['component_id'] as String,
      componentKind: json['component_kind'] as String,
      engineType: InferenceEngineType.fromJson(json['engine_type'] as String),
      evaluatorInputSchema: json['evaluator_input_schema'] == null ? null : EvaluatorInputSchema.fromJson(Map<String, dynamic>.from(json['evaluator_input_schema'] as Map<dynamic, dynamic>)),
      latexPdfMode: json['latex_pdf_mode'] as bool? ?? false,
      props: json['props'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['props'] as Map<dynamic, dynamic>),
      ragMode: json['rag_mode'] == null ? RagMode.markdownAssistant : RagMode.fromJson(json['rag_mode'] as String),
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
      if (evaluatorInputSchema case final v?) 'evaluator_input_schema': v.toJson(),
      'latex_pdf_mode': latexPdfMode,
      'props': props,
      'rag_mode': ragMode.toJson(),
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
    Object? evaluatorInputSchema = _unset,
    bool? latexPdfMode,
    Map<String, dynamic>? props,
    RagMode? ragMode,
    Object? sandboxIframe = _unset,
    String? widgetId,
  }) {
    return ComponentSpec(
      bindingId: bindingId ?? this.bindingId,
      collectionName: identical(collectionName, _unset) ? this.collectionName : collectionName as String?,
      componentId: componentId ?? this.componentId,
      componentKind: componentKind ?? this.componentKind,
      engineType: engineType ?? this.engineType,
      evaluatorInputSchema: identical(evaluatorInputSchema, _unset) ? this.evaluatorInputSchema : evaluatorInputSchema as EvaluatorInputSchema?,
      latexPdfMode: latexPdfMode ?? this.latexPdfMode,
      props: props ?? this.props,
      ragMode: ragMode ?? this.ragMode,
      sandboxIframe: identical(sandboxIframe, _unset) ? this.sandboxIframe : sandboxIframe as SandboxIframeConfig?,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Global site source attached by Admin (GitHub repo, PDF, URL, media).
class ContextSource {
  const ContextSource({
    this.appliesToSections = const <String>[],
    this.contentSha256,
    this.etag,
    this.metadata = const <String, String>{},
    required this.sourceId,
    required this.sourceType,
    this.syncEnabled = true,
    this.title,
    required this.uriOrRef,
  });

  final List<String> appliesToSections;
  final String? contentSha256;
  final String? etag;
  final Map<String, String> metadata;
  final String sourceId;
  final SourceType sourceType;
  final bool syncEnabled;
  final String? title;
  final String uriOrRef;

  factory ContextSource.fromJson(Map<String, dynamic> json) {
    return ContextSource(
      appliesToSections: json['applies_to_sections'] == null ? const <String>[] : (json['applies_to_sections'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      contentSha256: json['content_sha256'] as String?,
      etag: json['etag'] as String?,
      metadata: json['metadata'] == null ? const <String, String>{} : (json['metadata'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      sourceId: json['source_id'] as String,
      sourceType: SourceType.fromJson(json['source_type'] as String),
      syncEnabled: json['sync_enabled'] as bool? ?? true,
      title: json['title'] as String?,
      uriOrRef: json['uri_or_ref'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'applies_to_sections': appliesToSections,
      if (contentSha256 case final v?) 'content_sha256': v,
      if (etag case final v?) 'etag': v,
      'metadata': metadata,
      'source_id': sourceId,
      'source_type': sourceType.toJson(),
      'sync_enabled': syncEnabled,
      if (title case final v?) 'title': v,
      'uri_or_ref': uriOrRef,
    };
  }

  ContextSource copyWith({
    List<String>? appliesToSections,
    Object? contentSha256 = _unset,
    Object? etag = _unset,
    Map<String, String>? metadata,
    String? sourceId,
    SourceType? sourceType,
    bool? syncEnabled,
    Object? title = _unset,
    String? uriOrRef,
  }) {
    return ContextSource(
      appliesToSections: appliesToSections ?? this.appliesToSections,
      contentSha256: identical(contentSha256, _unset) ? this.contentSha256 : contentSha256 as String?,
      etag: identical(etag, _unset) ? this.etag : etag as String?,
      metadata: metadata ?? this.metadata,
      sourceId: sourceId ?? this.sourceId,
      sourceType: sourceType ?? this.sourceType,
      syncEnabled: syncEnabled ?? this.syncEnabled,
      title: identical(title, _unset) ? this.title : title as String?,
      uriOrRef: uriOrRef ?? this.uriOrRef,
    );
  }
}

/// Manual creation payload for a named custom style theme validated for WCAG AA.
class CreateStyleRequest {
  const CreateStyleRequest({
    this.accentColor = '#10B981',
    this.activeBgColor = '#2563EB',
    this.activeTextColor = '#FFFFFF',
    this.backgroundColor = '#0B0F19',
    this.basePreset = StyleTheme.bento,
    this.borderRadiusPx = 12,
    this.description = '',
    this.fontBody = 'Inter',
    this.fontHeading = 'Inter',
    this.mutedTextColor = '#94A3B8',
    required this.name,
    this.primaryColor = '#2563EB',
    this.styleId,
    this.surfaceColor = '#111827',
    this.textColor = '#F8FAFC',
  });

  final String accentColor;
  final String activeBgColor;
  final String activeTextColor;
  final String backgroundColor;
  final StyleTheme basePreset;
  final int borderRadiusPx;
  final String description;
  final String fontBody;
  final String fontHeading;
  final String mutedTextColor;
  final String name;
  final String primaryColor;
  final String? styleId;
  final String surfaceColor;
  final String textColor;

  factory CreateStyleRequest.fromJson(Map<String, dynamic> json) {
    return CreateStyleRequest(
      accentColor: json['accent_color'] as String? ?? '#10B981',
      activeBgColor: json['active_bg_color'] as String? ?? '#2563EB',
      activeTextColor: json['active_text_color'] as String? ?? '#FFFFFF',
      backgroundColor: json['background_color'] as String? ?? '#0B0F19',
      basePreset: json['base_preset'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['base_preset'] as String),
      borderRadiusPx: (json['border_radius_px'] as num?)?.toInt() ?? 12,
      description: json['description'] as String? ?? '',
      fontBody: json['font_body'] as String? ?? 'Inter',
      fontHeading: json['font_heading'] as String? ?? 'Inter',
      mutedTextColor: json['muted_text_color'] as String? ?? '#94A3B8',
      name: json['name'] as String,
      primaryColor: json['primary_color'] as String? ?? '#2563EB',
      styleId: json['style_id'] as String?,
      surfaceColor: json['surface_color'] as String? ?? '#111827',
      textColor: json['text_color'] as String? ?? '#F8FAFC',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accent_color': accentColor,
      'active_bg_color': activeBgColor,
      'active_text_color': activeTextColor,
      'background_color': backgroundColor,
      'base_preset': basePreset.toJson(),
      'border_radius_px': borderRadiusPx,
      'description': description,
      'font_body': fontBody,
      'font_heading': fontHeading,
      'muted_text_color': mutedTextColor,
      'name': name,
      'primary_color': primaryColor,
      if (styleId case final v?) 'style_id': v,
      'surface_color': surfaceColor,
      'text_color': textColor,
    };
  }

  CreateStyleRequest copyWith({
    String? accentColor,
    String? activeBgColor,
    String? activeTextColor,
    String? backgroundColor,
    StyleTheme? basePreset,
    int? borderRadiusPx,
    String? description,
    String? fontBody,
    String? fontHeading,
    String? mutedTextColor,
    String? name,
    String? primaryColor,
    Object? styleId = _unset,
    String? surfaceColor,
    String? textColor,
  }) {
    return CreateStyleRequest(
      accentColor: accentColor ?? this.accentColor,
      activeBgColor: activeBgColor ?? this.activeBgColor,
      activeTextColor: activeTextColor ?? this.activeTextColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      basePreset: basePreset ?? this.basePreset,
      borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
      description: description ?? this.description,
      fontBody: fontBody ?? this.fontBody,
      fontHeading: fontHeading ?? this.fontHeading,
      mutedTextColor: mutedTextColor ?? this.mutedTextColor,
      name: name ?? this.name,
      primaryColor: primaryColor ?? this.primaryColor,
      styleId: identical(styleId, _unset) ? this.styleId : styleId as String?,
      surfaceColor: surfaceColor ?? this.surfaceColor,
      textColor: textColor ?? this.textColor,
    );
  }
}

/// Global reusable style theme preset or custom WCAG-validated design tokens.
class CustomStyleTheme {
  const CustomStyleTheme({
    this.accentColor = '#10B981',
    this.activeBgColor = '#2563EB',
    this.activeTextColor = '#FFFFFF',
    this.backgroundColor = '#0B0F19',
    this.basePreset = StyleTheme.bento,
    this.borderRadiusPx = 12,
    this.createdAt,
    this.description = '',
    this.fontBody = 'Inter',
    this.fontHeading = 'Inter',
    this.isBuiltin = false,
    this.mutedTextColor = '#94A3B8',
    required this.name,
    this.primaryColor = '#2563EB',
    required this.styleId,
    this.surfaceColor = '#111827',
    this.textColor = '#F8FAFC',
    this.updatedAt,
  });

  final String accentColor;
  final String activeBgColor;
  final String activeTextColor;
  final String backgroundColor;
  final StyleTheme basePreset;
  final int borderRadiusPx;
  final DateTime? createdAt;
  final String description;
  final String fontBody;
  final String fontHeading;
  final bool isBuiltin;
  final String mutedTextColor;
  final String name;
  final String primaryColor;
  final String styleId;
  final String surfaceColor;
  final String textColor;
  final DateTime? updatedAt;

  factory CustomStyleTheme.fromJson(Map<String, dynamic> json) {
    return CustomStyleTheme(
      accentColor: json['accent_color'] as String? ?? '#10B981',
      activeBgColor: json['active_bg_color'] as String? ?? '#2563EB',
      activeTextColor: json['active_text_color'] as String? ?? '#FFFFFF',
      backgroundColor: json['background_color'] as String? ?? '#0B0F19',
      basePreset: json['base_preset'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['base_preset'] as String),
      borderRadiusPx: (json['border_radius_px'] as num?)?.toInt() ?? 12,
      createdAt: json['created_at'] == null ? null : DateTime.parse(json['created_at'] as String),
      description: json['description'] as String? ?? '',
      fontBody: json['font_body'] as String? ?? 'Inter',
      fontHeading: json['font_heading'] as String? ?? 'Inter',
      isBuiltin: json['is_builtin'] as bool? ?? false,
      mutedTextColor: json['muted_text_color'] as String? ?? '#94A3B8',
      name: json['name'] as String,
      primaryColor: json['primary_color'] as String? ?? '#2563EB',
      styleId: json['style_id'] as String,
      surfaceColor: json['surface_color'] as String? ?? '#111827',
      textColor: json['text_color'] as String? ?? '#F8FAFC',
      updatedAt: json['updated_at'] == null ? null : DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accent_color': accentColor,
      'active_bg_color': activeBgColor,
      'active_text_color': activeTextColor,
      'background_color': backgroundColor,
      'base_preset': basePreset.toJson(),
      'border_radius_px': borderRadiusPx,
      if (createdAt case final v?) 'created_at': v.toUtc().toIso8601String(),
      'description': description,
      'font_body': fontBody,
      'font_heading': fontHeading,
      'is_builtin': isBuiltin,
      'muted_text_color': mutedTextColor,
      'name': name,
      'primary_color': primaryColor,
      'style_id': styleId,
      'surface_color': surfaceColor,
      'text_color': textColor,
      if (updatedAt case final v?) 'updated_at': v.toUtc().toIso8601String(),
    };
  }

  CustomStyleTheme copyWith({
    String? accentColor,
    String? activeBgColor,
    String? activeTextColor,
    String? backgroundColor,
    StyleTheme? basePreset,
    int? borderRadiusPx,
    Object? createdAt = _unset,
    String? description,
    String? fontBody,
    String? fontHeading,
    bool? isBuiltin,
    String? mutedTextColor,
    String? name,
    String? primaryColor,
    String? styleId,
    String? surfaceColor,
    String? textColor,
    Object? updatedAt = _unset,
  }) {
    return CustomStyleTheme(
      accentColor: accentColor ?? this.accentColor,
      activeBgColor: activeBgColor ?? this.activeBgColor,
      activeTextColor: activeTextColor ?? this.activeTextColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      basePreset: basePreset ?? this.basePreset,
      borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
      createdAt: identical(createdAt, _unset) ? this.createdAt : createdAt as DateTime?,
      description: description ?? this.description,
      fontBody: fontBody ?? this.fontBody,
      fontHeading: fontHeading ?? this.fontHeading,
      isBuiltin: isBuiltin ?? this.isBuiltin,
      mutedTextColor: mutedTextColor ?? this.mutedTextColor,
      name: name ?? this.name,
      primaryColor: primaryColor ?? this.primaryColor,
      styleId: styleId ?? this.styleId,
      surfaceColor: surfaceColor ?? this.surfaceColor,
      textColor: textColor ?? this.textColor,
      updatedAt: identical(updatedAt, _unset) ? this.updatedAt : updatedAt as DateTime?,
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
    this.connectionId,
    this.fallbackProviders = const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback],
    required this.inputText,
    this.modelName,
    this.plane = InferencePlane.dataPlane,
    this.provider,
    required this.questions,
    this.rateLimitPerMinOverride,
    this.siteId = 'global',
    this.useCache = true,
    this.widgetId = 'decision-widget',
  });

  final String? clientIp;
  final String? connectionId;
  final List<DecisionProvider> fallbackProviders;
  final String inputText;
  final String? modelName;
  final InferencePlane plane;
  final DecisionProvider? provider;
  final List<DecisionQuestionSpec> questions;
  final int? rateLimitPerMinOverride;
  final String siteId;
  final bool useCache;
  final String widgetId;

  factory DecisionEvaluationRequest.fromJson(Map<String, dynamic> json) {
    return DecisionEvaluationRequest(
      clientIp: json['client_ip'] as String?,
      connectionId: json['connection_id'] as String?,
      fallbackProviders: json['fallback_providers'] == null ? const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback] : (json['fallback_providers'] as List<dynamic>).map<DecisionProvider>((dynamic e) => DecisionProvider.fromJson(e as String)).toList(),
      inputText: json['input_text'] as String,
      modelName: json['model_name'] as String?,
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      provider: json['provider'] == null ? null : DecisionProvider.fromJson(json['provider'] as String),
      questions: (json['questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      rateLimitPerMinOverride: (json['rate_limit_per_min_override'] as num?)?.toInt(),
      siteId: json['site_id'] as String? ?? 'global',
      useCache: json['use_cache'] as bool? ?? true,
      widgetId: json['widget_id'] as String? ?? 'decision-widget',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (clientIp case final v?) 'client_ip': v,
      if (connectionId case final v?) 'connection_id': v,
      'fallback_providers': fallbackProviders.map((DecisionProvider e) => e.toJson()).toList(),
      'input_text': inputText,
      if (modelName case final v?) 'model_name': v,
      'plane': plane.toJson(),
      if (provider case final v?) 'provider': v.toJson(),
      'questions': questions.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      if (rateLimitPerMinOverride case final v?) 'rate_limit_per_min_override': v,
      'site_id': siteId,
      'use_cache': useCache,
      'widget_id': widgetId,
    };
  }

  DecisionEvaluationRequest copyWith({
    Object? clientIp = _unset,
    Object? connectionId = _unset,
    List<DecisionProvider>? fallbackProviders,
    String? inputText,
    Object? modelName = _unset,
    InferencePlane? plane,
    Object? provider = _unset,
    List<DecisionQuestionSpec>? questions,
    Object? rateLimitPerMinOverride = _unset,
    String? siteId,
    bool? useCache,
    String? widgetId,
  }) {
    return DecisionEvaluationRequest(
      clientIp: identical(clientIp, _unset) ? this.clientIp : clientIp as String?,
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
      fallbackProviders: fallbackProviders ?? this.fallbackProviders,
      inputText: inputText ?? this.inputText,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      plane: plane ?? this.plane,
      provider: identical(provider, _unset) ? this.provider : provider as DecisionProvider?,
      questions: questions ?? this.questions,
      rateLimitPerMinOverride: identical(rateLimitPerMinOverride, _unset) ? this.rateLimitPerMinOverride : rateLimitPerMinOverride as int?,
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
    this.titleEn,
    this.titleEs,
    required this.type,
  });

  final Map<String, String>? choiceCriteria;
  final String instructions;
  final String? noulFalseDescription;
  final String? noulTrueDescription;
  final String questionId;
  final List<String>? scoreCriteria;
  final String? titleEn;
  final String? titleEs;
  final DecisionQuestionType type;

  factory DecisionQuestionSpec.fromJson(Map<String, dynamic> json) {
    return DecisionQuestionSpec(
      choiceCriteria: json['choice_criteria'] == null ? null : (json['choice_criteria'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      instructions: json['instructions'] as String,
      noulFalseDescription: json['noul_false_description'] as String?,
      noulTrueDescription: json['noul_true_description'] as String?,
      questionId: json['question_id'] as String,
      scoreCriteria: json['score_criteria'] == null ? null : (json['score_criteria'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      titleEn: json['title_en'] as String?,
      titleEs: json['title_es'] as String?,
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
      if (titleEn case final v?) 'title_en': v,
      if (titleEs case final v?) 'title_es': v,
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
    Object? titleEn = _unset,
    Object? titleEs = _unset,
    DecisionQuestionType? type,
  }) {
    return DecisionQuestionSpec(
      choiceCriteria: identical(choiceCriteria, _unset) ? this.choiceCriteria : choiceCriteria as Map<String, String>?,
      instructions: instructions ?? this.instructions,
      noulFalseDescription: identical(noulFalseDescription, _unset) ? this.noulFalseDescription : noulFalseDescription as String?,
      noulTrueDescription: identical(noulTrueDescription, _unset) ? this.noulTrueDescription : noulTrueDescription as String?,
      questionId: questionId ?? this.questionId,
      scoreCriteria: identical(scoreCriteria, _unset) ? this.scoreCriteria : scoreCriteria as List<String>?,
      titleEn: identical(titleEn, _unset) ? this.titleEn : titleEn as String?,
      titleEs: identical(titleEs, _unset) ? this.titleEs : titleEs as String?,
      type: type ?? this.type,
    );
  }
}

/// Confirmation payload after deleting a persisted plan or published site.
class DeleteResourceResponse {
  const DeleteResourceResponse({
    this.deleted = true,
    this.message = 'Resource deleted successfully.',
    required this.resourceId,
    required this.resourceType,
  });

  final bool deleted;
  final String message;
  final String resourceId;
  final String resourceType;

  factory DeleteResourceResponse.fromJson(Map<String, dynamic> json) {
    return DeleteResourceResponse(
      deleted: json['deleted'] as bool? ?? true,
      message: json['message'] as String? ?? 'Resource deleted successfully.',
      resourceId: json['resource_id'] as String,
      resourceType: json['resource_type'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'deleted': deleted,
      'message': message,
      'resource_id': resourceId,
      'resource_type': resourceType,
    };
  }

  DeleteResourceResponse copyWith({
    bool? deleted,
    String? message,
    String? resourceId,
    String? resourceType,
  }) {
    return DeleteResourceResponse(
      deleted: deleted ?? this.deleted,
      message: message ?? this.message,
      resourceId: resourceId ?? this.resourceId,
      resourceType: resourceType ?? this.resourceType,
    );
  }
}

/// Styles Refero visual token configuration shared with Astro + Tailwind.
class DesignTokens {
  const DesignTokens({
    this.accentColor = '#10B981',
    this.activeBgColor = '#2563EB',
    this.activeTextColor = '#FFFFFF',
    this.backgroundColor = '#0B0F19',
    this.borderRadiusPx = 12,
    this.fontBody = 'Inter',
    this.fontHeading = 'Inter',
    this.mutedTextColor = '#94A3B8',
    this.primaryColor = '#2563EB',
    this.styleId,
    this.styleName,
    this.surfaceColor = '#111827',
    this.textColor = '#F8FAFC',
    this.theme = StyleTheme.bento,
  });

  final String accentColor;
  final String activeBgColor;
  final String activeTextColor;
  final String backgroundColor;
  final int borderRadiusPx;
  final String fontBody;
  final String fontHeading;
  final String mutedTextColor;
  final String primaryColor;
  final String? styleId;
  final String? styleName;
  final String surfaceColor;
  final String textColor;
  final StyleTheme theme;

  factory DesignTokens.fromJson(Map<String, dynamic> json) {
    return DesignTokens(
      accentColor: json['accent_color'] as String? ?? '#10B981',
      activeBgColor: json['active_bg_color'] as String? ?? '#2563EB',
      activeTextColor: json['active_text_color'] as String? ?? '#FFFFFF',
      backgroundColor: json['background_color'] as String? ?? '#0B0F19',
      borderRadiusPx: (json['border_radius_px'] as num?)?.toInt() ?? 12,
      fontBody: json['font_body'] as String? ?? 'Inter',
      fontHeading: json['font_heading'] as String? ?? 'Inter',
      mutedTextColor: json['muted_text_color'] as String? ?? '#94A3B8',
      primaryColor: json['primary_color'] as String? ?? '#2563EB',
      styleId: json['style_id'] as String?,
      styleName: json['style_name'] as String?,
      surfaceColor: json['surface_color'] as String? ?? '#111827',
      textColor: json['text_color'] as String? ?? '#F8FAFC',
      theme: json['theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['theme'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accent_color': accentColor,
      'active_bg_color': activeBgColor,
      'active_text_color': activeTextColor,
      'background_color': backgroundColor,
      'border_radius_px': borderRadiusPx,
      'font_body': fontBody,
      'font_heading': fontHeading,
      'muted_text_color': mutedTextColor,
      'primary_color': primaryColor,
      if (styleId case final v?) 'style_id': v,
      if (styleName case final v?) 'style_name': v,
      'surface_color': surfaceColor,
      'text_color': textColor,
      'theme': theme.toJson(),
    };
  }

  DesignTokens copyWith({
    String? accentColor,
    String? activeBgColor,
    String? activeTextColor,
    String? backgroundColor,
    int? borderRadiusPx,
    String? fontBody,
    String? fontHeading,
    String? mutedTextColor,
    String? primaryColor,
    Object? styleId = _unset,
    Object? styleName = _unset,
    String? surfaceColor,
    String? textColor,
    StyleTheme? theme,
  }) {
    return DesignTokens(
      accentColor: accentColor ?? this.accentColor,
      activeBgColor: activeBgColor ?? this.activeBgColor,
      activeTextColor: activeTextColor ?? this.activeTextColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
      fontBody: fontBody ?? this.fontBody,
      fontHeading: fontHeading ?? this.fontHeading,
      mutedTextColor: mutedTextColor ?? this.mutedTextColor,
      primaryColor: primaryColor ?? this.primaryColor,
      styleId: identical(styleId, _unset) ? this.styleId : styleId as String?,
      styleName: identical(styleName, _unset) ? this.styleName : styleName as String?,
      surfaceColor: surfaceColor ?? this.surfaceColor,
      textColor: textColor ?? this.textColor,
      theme: theme ?? this.theme,
    );
  }
}

/// Model metadata and supported ReasoningEffort levels discovered from an endpoint.
class DiscoveredModelInfo {
  const DiscoveredModelInfo({
    this.contextWindow,
    this.defaultEffort,
    required this.displayName,
    required this.modelId,
    this.parameterSize,
    this.supportedEfforts = const <ReasoningEffort>[],
    this.supportsDecision = false,
    this.supportsGenerative = true,
  });

  final int? contextWindow;
  final ReasoningEffort? defaultEffort;
  final String displayName;
  final String modelId;
  final String? parameterSize;
  final List<ReasoningEffort> supportedEfforts;
  final bool supportsDecision;
  final bool supportsGenerative;

  factory DiscoveredModelInfo.fromJson(Map<String, dynamic> json) {
    return DiscoveredModelInfo(
      contextWindow: (json['context_window'] as num?)?.toInt(),
      defaultEffort: json['default_effort'] == null ? null : ReasoningEffort.fromJson(json['default_effort'] as String),
      displayName: json['display_name'] as String,
      modelId: json['model_id'] as String,
      parameterSize: json['parameter_size'] as String?,
      supportedEfforts: json['supported_efforts'] == null ? const <ReasoningEffort>[] : (json['supported_efforts'] as List<dynamic>).map<ReasoningEffort>((dynamic e) => ReasoningEffort.fromJson(e as String)).toList(),
      supportsDecision: json['supports_decision'] as bool? ?? false,
      supportsGenerative: json['supports_generative'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (contextWindow case final v?) 'context_window': v,
      if (defaultEffort case final v?) 'default_effort': v.toJson(),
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
    Object? defaultEffort = _unset,
    String? displayName,
    String? modelId,
    Object? parameterSize = _unset,
    List<ReasoningEffort>? supportedEfforts,
    bool? supportsDecision,
    bool? supportsGenerative,
  }) {
    return DiscoveredModelInfo(
      contextWindow: identical(contextWindow, _unset) ? this.contextWindow : contextWindow as int?,
      defaultEffort: identical(defaultEffort, _unset) ? this.defaultEffort : defaultEffort as ReasoningEffort?,
      displayName: displayName ?? this.displayName,
      modelId: modelId ?? this.modelId,
      parameterSize: identical(parameterSize, _unset) ? this.parameterSize : parameterSize as String?,
      supportedEfforts: supportedEfforts ?? this.supportedEfforts,
      supportsDecision: supportsDecision ?? this.supportsDecision,
      supportsGenerative: supportsGenerative ?? this.supportsGenerative,
    );
  }
}

/// Optional overrides when duplicating a persisted SiteBlueprint.
class DuplicatePlanRequest {
  const DuplicatePlanRequest({
    this.newSiteId,
    this.newSiteTitle,
    this.newSubdomain,
  });

  final String? newSiteId;
  final String? newSiteTitle;
  final String? newSubdomain;

  factory DuplicatePlanRequest.fromJson(Map<String, dynamic> json) {
    return DuplicatePlanRequest(
      newSiteId: json['new_site_id'] as String?,
      newSiteTitle: json['new_site_title'] as String?,
      newSubdomain: json['new_subdomain'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (newSiteId case final v?) 'new_site_id': v,
      if (newSiteTitle case final v?) 'new_site_title': v,
      if (newSubdomain case final v?) 'new_subdomain': v,
    };
  }

  DuplicatePlanRequest copyWith({
    Object? newSiteId = _unset,
    Object? newSiteTitle = _unset,
    Object? newSubdomain = _unset,
  }) {
    return DuplicatePlanRequest(
      newSiteId: identical(newSiteId, _unset) ? this.newSiteId : newSiteId as String?,
      newSiteTitle: identical(newSiteTitle, _unset) ? this.newSiteTitle : newSiteTitle as String?,
      newSubdomain: identical(newSubdomain, _unset) ? this.newSubdomain : newSubdomain as String?,
    );
  }
}

/// Input payload for generating vector embeddings.
class EmbeddingRequest {
  const EmbeddingRequest({
    this.connectionId,
    this.modelName,
    this.plane = InferencePlane.controlPlane,
    this.provider,
    this.siteId = 'global',
    required this.texts,
    this.useVertexAi,
  });

  final String? connectionId;
  final String? modelName;
  final InferencePlane plane;
  final GenerativeProvider? provider;
  final String siteId;
  final List<String> texts;
  final bool? useVertexAi;

  factory EmbeddingRequest.fromJson(Map<String, dynamic> json) {
    return EmbeddingRequest(
      connectionId: json['connection_id'] as String?,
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
      if (connectionId case final v?) 'connection_id': v,
      if (modelName case final v?) 'model_name': v,
      'plane': plane.toJson(),
      if (provider case final v?) 'provider': v.toJson(),
      'site_id': siteId,
      'texts': texts,
      if (useVertexAi case final v?) 'use_vertex_ai': v,
    };
  }

  EmbeddingRequest copyWith({
    Object? connectionId = _unset,
    Object? modelName = _unset,
    InferencePlane? plane,
    Object? provider = _unset,
    String? siteId,
    List<String>? texts,
    Object? useVertexAi = _unset,
  }) {
    return EmbeddingRequest(
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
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
    this.cloudflareAccountId,
    this.connectionId,
    this.endpointUrl,
    this.modelName,
    required this.provider,
    this.reasoningEffort,
    this.testPrompt,
  });

  final String? apiKeyOverride;
  final String? cloudflareAccountId;
  final String? connectionId;
  final String? endpointUrl;
  final String? modelName;
  final String provider;
  final ReasoningEffort? reasoningEffort;
  final String? testPrompt;

  factory EndpointProbeRequest.fromJson(Map<String, dynamic> json) {
    return EndpointProbeRequest(
      apiKeyOverride: json['api_key_override'] as String?,
      cloudflareAccountId: json['cloudflare_account_id'] as String?,
      connectionId: json['connection_id'] as String?,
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
      if (cloudflareAccountId case final v?) 'cloudflare_account_id': v,
      if (connectionId case final v?) 'connection_id': v,
      if (endpointUrl case final v?) 'endpoint_url': v,
      if (modelName case final v?) 'model_name': v,
      'provider': provider,
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      if (testPrompt case final v?) 'test_prompt': v,
    };
  }

  EndpointProbeRequest copyWith({
    Object? apiKeyOverride = _unset,
    Object? cloudflareAccountId = _unset,
    Object? connectionId = _unset,
    Object? endpointUrl = _unset,
    Object? modelName = _unset,
    String? provider,
    Object? reasoningEffort = _unset,
    Object? testPrompt = _unset,
  }) {
    return EndpointProbeRequest(
      apiKeyOverride: identical(apiKeyOverride, _unset) ? this.apiKeyOverride : apiKeyOverride as String?,
      cloudflareAccountId: identical(cloudflareAccountId, _unset) ? this.cloudflareAccountId : cloudflareAccountId as String?,
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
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

/// Adaptive domain input field rendered by the System 1 Evaluator.
class EvaluatorInputField {
  const EvaluatorInputField({
    required this.fieldId,
    this.fieldType = EvaluatorInputFieldType.textarea,
    required this.labelEn,
    required this.labelEs,
    this.maxValue,
    this.minValue,
    this.options = const <String>[],
    this.placeholderEn = '',
    this.placeholderEs = '',
    this.required = true,
    this.unit,
  });

  final String fieldId;
  final EvaluatorInputFieldType fieldType;
  final String labelEn;
  final String labelEs;
  final double? maxValue;
  final double? minValue;
  final List<String> options;
  final String placeholderEn;
  final String placeholderEs;
  final bool required;
  final String? unit;

  factory EvaluatorInputField.fromJson(Map<String, dynamic> json) {
    return EvaluatorInputField(
      fieldId: json['field_id'] as String,
      fieldType: json['field_type'] == null ? EvaluatorInputFieldType.textarea : EvaluatorInputFieldType.fromJson(json['field_type'] as String),
      labelEn: json['label_en'] as String,
      labelEs: json['label_es'] as String,
      maxValue: (json['max_value'] as num?)?.toDouble(),
      minValue: (json['min_value'] as num?)?.toDouble(),
      options: json['options'] == null ? const <String>[] : (json['options'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      placeholderEn: json['placeholder_en'] as String? ?? '',
      placeholderEs: json['placeholder_es'] as String? ?? '',
      required: json['required'] as bool? ?? true,
      unit: json['unit'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'field_id': fieldId,
      'field_type': fieldType.toJson(),
      'label_en': labelEn,
      'label_es': labelEs,
      if (maxValue case final v?) 'max_value': v,
      if (minValue case final v?) 'min_value': v,
      'options': options,
      'placeholder_en': placeholderEn,
      'placeholder_es': placeholderEs,
      'required': required,
      if (unit case final v?) 'unit': v,
    };
  }

  EvaluatorInputField copyWith({
    String? fieldId,
    EvaluatorInputFieldType? fieldType,
    String? labelEn,
    String? labelEs,
    Object? maxValue = _unset,
    Object? minValue = _unset,
    List<String>? options,
    String? placeholderEn,
    String? placeholderEs,
    bool? required,
    Object? unit = _unset,
  }) {
    return EvaluatorInputField(
      fieldId: fieldId ?? this.fieldId,
      fieldType: fieldType ?? this.fieldType,
      labelEn: labelEn ?? this.labelEn,
      labelEs: labelEs ?? this.labelEs,
      maxValue: identical(maxValue, _unset) ? this.maxValue : maxValue as double?,
      minValue: identical(minValue, _unset) ? this.minValue : minValue as double?,
      options: options ?? this.options,
      placeholderEn: placeholderEn ?? this.placeholderEn,
      placeholderEs: placeholderEs ?? this.placeholderEs,
      required: required ?? this.required,
      unit: identical(unit, _unset) ? this.unit : unit as String?,
    );
  }
}

/// Domain-specific input schema and optional A/B comparison config for System 1.
class EvaluatorInputSchema {
  const EvaluatorInputSchema({
    this.comparisonLabelAEn = 'Option A',
    this.comparisonLabelAEs = 'Opción A',
    this.comparisonLabelBEn = 'Option B',
    this.comparisonLabelBEs = 'Opción B',
    this.exampleInputEn = '',
    this.exampleInputEs = '',
    this.fields = const <EvaluatorInputField>[],
    this.submitLabelEn = 'Evaluate',
    this.submitLabelEs = 'Evaluar',
    this.supportsComparison = false,
  });

  final String comparisonLabelAEn;
  final String comparisonLabelAEs;
  final String comparisonLabelBEn;
  final String comparisonLabelBEs;
  final String exampleInputEn;
  final String exampleInputEs;
  final List<EvaluatorInputField> fields;
  final String submitLabelEn;
  final String submitLabelEs;
  final bool supportsComparison;

  factory EvaluatorInputSchema.fromJson(Map<String, dynamic> json) {
    return EvaluatorInputSchema(
      comparisonLabelAEn: json['comparison_label_a_en'] as String? ?? 'Option A',
      comparisonLabelAEs: json['comparison_label_a_es'] as String? ?? 'Opción A',
      comparisonLabelBEn: json['comparison_label_b_en'] as String? ?? 'Option B',
      comparisonLabelBEs: json['comparison_label_b_es'] as String? ?? 'Opción B',
      exampleInputEn: json['example_input_en'] as String? ?? '',
      exampleInputEs: json['example_input_es'] as String? ?? '',
      fields: json['fields'] == null ? const <EvaluatorInputField>[] : (json['fields'] as List<dynamic>).map<EvaluatorInputField>((dynamic e) => EvaluatorInputField.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      submitLabelEn: json['submit_label_en'] as String? ?? 'Evaluate',
      submitLabelEs: json['submit_label_es'] as String? ?? 'Evaluar',
      supportsComparison: json['supports_comparison'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'comparison_label_a_en': comparisonLabelAEn,
      'comparison_label_a_es': comparisonLabelAEs,
      'comparison_label_b_en': comparisonLabelBEn,
      'comparison_label_b_es': comparisonLabelBEs,
      'example_input_en': exampleInputEn,
      'example_input_es': exampleInputEs,
      'fields': fields.map((EvaluatorInputField e) => e.toJson()).toList(),
      'submit_label_en': submitLabelEn,
      'submit_label_es': submitLabelEs,
      'supports_comparison': supportsComparison,
    };
  }

  EvaluatorInputSchema copyWith({
    String? comparisonLabelAEn,
    String? comparisonLabelAEs,
    String? comparisonLabelBEn,
    String? comparisonLabelBEs,
    String? exampleInputEn,
    String? exampleInputEs,
    List<EvaluatorInputField>? fields,
    String? submitLabelEn,
    String? submitLabelEs,
    bool? supportsComparison,
  }) {
    return EvaluatorInputSchema(
      comparisonLabelAEn: comparisonLabelAEn ?? this.comparisonLabelAEn,
      comparisonLabelAEs: comparisonLabelAEs ?? this.comparisonLabelAEs,
      comparisonLabelBEn: comparisonLabelBEn ?? this.comparisonLabelBEn,
      comparisonLabelBEs: comparisonLabelBEs ?? this.comparisonLabelBEs,
      exampleInputEn: exampleInputEn ?? this.exampleInputEn,
      exampleInputEs: exampleInputEs ?? this.exampleInputEs,
      fields: fields ?? this.fields,
      submitLabelEn: submitLabelEn ?? this.submitLabelEn,
      submitLabelEs: submitLabelEs ?? this.submitLabelEs,
      supportsComparison: supportsComparison ?? this.supportsComparison,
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

/// AI-assisted custom style theme generation request with WCAG AA guarantee.
class GenerateStyleRequest {
  const GenerateStyleRequest({
    this.basePreset = StyleTheme.bento,
    this.connectionId,
    required this.name,
    required this.prompt,
    this.saveImmediately = false,
  });

  final StyleTheme basePreset;
  final String? connectionId;
  final String name;
  final String prompt;
  final bool saveImmediately;

  factory GenerateStyleRequest.fromJson(Map<String, dynamic> json) {
    return GenerateStyleRequest(
      basePreset: json['base_preset'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['base_preset'] as String),
      connectionId: json['connection_id'] as String?,
      name: json['name'] as String,
      prompt: json['prompt'] as String,
      saveImmediately: json['save_immediately'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'base_preset': basePreset.toJson(),
      if (connectionId case final v?) 'connection_id': v,
      'name': name,
      'prompt': prompt,
      'save_immediately': saveImmediately,
    };
  }

  GenerateStyleRequest copyWith({
    StyleTheme? basePreset,
    Object? connectionId = _unset,
    String? name,
    String? prompt,
    bool? saveImmediately,
  }) {
    return GenerateStyleRequest(
      basePreset: basePreset ?? this.basePreset,
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
      name: name ?? this.name,
      prompt: prompt ?? this.prompt,
      saveImmediately: saveImmediately ?? this.saveImmediately,
    );
  }
}

/// AI-generated custom style theme with computed WCAG AA contrast ratios.
class GenerateStyleResponse {
  const GenerateStyleResponse({
    this.contrastRatios = const <String, dynamic>{},
    this.repairAttempted = false,
    this.saved = false,
    required this.style,
    this.wcagAaPassed = true,
  });

  final Map<String, dynamic> contrastRatios;
  final bool repairAttempted;
  final bool saved;
  final CustomStyleTheme style;
  final bool wcagAaPassed;

  factory GenerateStyleResponse.fromJson(Map<String, dynamic> json) {
    return GenerateStyleResponse(
      contrastRatios: json['contrast_ratios'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['contrast_ratios'] as Map<dynamic, dynamic>),
      repairAttempted: json['repair_attempted'] as bool? ?? false,
      saved: json['saved'] as bool? ?? false,
      style: CustomStyleTheme.fromJson(Map<String, dynamic>.from(json['style'] as Map<dynamic, dynamic>)),
      wcagAaPassed: json['wcag_aa_passed'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'contrast_ratios': contrastRatios,
      'repair_attempted': repairAttempted,
      'saved': saved,
      'style': style.toJson(),
      'wcag_aa_passed': wcagAaPassed,
    };
  }

  GenerateStyleResponse copyWith({
    Map<String, dynamic>? contrastRatios,
    bool? repairAttempted,
    bool? saved,
    CustomStyleTheme? style,
    bool? wcagAaPassed,
  }) {
    return GenerateStyleResponse(
      contrastRatios: contrastRatios ?? this.contrastRatios,
      repairAttempted: repairAttempted ?? this.repairAttempted,
      saved: saved ?? this.saved,
      style: style ?? this.style,
      wcagAaPassed: wcagAaPassed ?? this.wcagAaPassed,
    );
  }
}

/// Input payload for System 2 generative synthesis (Gemini / Vertex / Ollama / BYOK).
class GenerativeSynthesisRequest {
  const GenerativeSynthesisRequest({
    this.byokApiKey,
    this.clientIp,
    this.connectionId,
    this.fallbackProviders = const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal],
    this.maxOutputTokens = 1024,
    this.mediaParts = const <MediaInputPart>[],
    this.modelName,
    this.modelTier = ModelTier.low,
    this.plane = InferencePlane.dataPlane,
    required this.prompt,
    this.provider,
    this.ragContext = const <String>[],
    this.rateLimitPerMinOverride,
    this.reasoningEffort,
    this.responseLocale = LocaleCode.es,
    this.responseMimeType,
    this.siteId = 'global',
    this.systemInstruction,
    this.temperature = 0.2,
    this.useCache = true,
    this.useVertexAi,
    this.widgetId = 'generative-widget',
  });

  final String? byokApiKey;
  final String? clientIp;
  final String? connectionId;
  final List<GenerativeProvider> fallbackProviders;
  final int maxOutputTokens;
  final List<MediaInputPart> mediaParts;
  final String? modelName;
  final ModelTier modelTier;
  final InferencePlane plane;
  final String prompt;
  final GenerativeProvider? provider;
  final List<String> ragContext;
  final int? rateLimitPerMinOverride;
  final ReasoningEffort? reasoningEffort;
  final LocaleCode responseLocale;
  final String? responseMimeType;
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
      connectionId: json['connection_id'] as String?,
      fallbackProviders: json['fallback_providers'] == null ? const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal] : (json['fallback_providers'] as List<dynamic>).map<GenerativeProvider>((dynamic e) => GenerativeProvider.fromJson(e as String)).toList(),
      maxOutputTokens: (json['max_output_tokens'] as num?)?.toInt() ?? 1024,
      mediaParts: json['media_parts'] == null ? const <MediaInputPart>[] : (json['media_parts'] as List<dynamic>).map<MediaInputPart>((dynamic e) => MediaInputPart.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      modelName: json['model_name'] as String?,
      modelTier: json['model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['model_tier'] as String),
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      prompt: json['prompt'] as String,
      provider: json['provider'] == null ? null : GenerativeProvider.fromJson(json['provider'] as String),
      ragContext: json['rag_context'] == null ? const <String>[] : (json['rag_context'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      rateLimitPerMinOverride: (json['rate_limit_per_min_override'] as num?)?.toInt(),
      reasoningEffort: json['reasoning_effort'] == null ? null : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      responseLocale: json['response_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['response_locale'] as String),
      responseMimeType: json['response_mime_type'] as String?,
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
      if (connectionId case final v?) 'connection_id': v,
      'fallback_providers': fallbackProviders.map((GenerativeProvider e) => e.toJson()).toList(),
      'max_output_tokens': maxOutputTokens,
      'media_parts': mediaParts.map((MediaInputPart e) => e.toJson()).toList(),
      if (modelName case final v?) 'model_name': v,
      'model_tier': modelTier.toJson(),
      'plane': plane.toJson(),
      'prompt': prompt,
      if (provider case final v?) 'provider': v.toJson(),
      'rag_context': ragContext,
      if (rateLimitPerMinOverride case final v?) 'rate_limit_per_min_override': v,
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      'response_locale': responseLocale.toJson(),
      if (responseMimeType case final v?) 'response_mime_type': v,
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
    Object? connectionId = _unset,
    List<GenerativeProvider>? fallbackProviders,
    int? maxOutputTokens,
    List<MediaInputPart>? mediaParts,
    Object? modelName = _unset,
    ModelTier? modelTier,
    InferencePlane? plane,
    String? prompt,
    Object? provider = _unset,
    List<String>? ragContext,
    Object? rateLimitPerMinOverride = _unset,
    Object? reasoningEffort = _unset,
    LocaleCode? responseLocale,
    Object? responseMimeType = _unset,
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
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
      fallbackProviders: fallbackProviders ?? this.fallbackProviders,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      mediaParts: mediaParts ?? this.mediaParts,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      modelTier: modelTier ?? this.modelTier,
      plane: plane ?? this.plane,
      prompt: prompt ?? this.prompt,
      provider: identical(provider, _unset) ? this.provider : provider as GenerativeProvider?,
      ragContext: ragContext ?? this.ragContext,
      rateLimitPerMinOverride: identical(rateLimitPerMinOverride, _unset) ? this.rateLimitPerMinOverride : rateLimitPerMinOverride as int?,
      reasoningEffort: identical(reasoningEffort, _unset) ? this.reasoningEffort : reasoningEffort as ReasoningEffort?,
      responseLocale: responseLocale ?? this.responseLocale,
      responseMimeType: identical(responseMimeType, _unset) ? this.responseMimeType : responseMimeType as String?,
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

/// Metadata descriptor for a modular Harness v3 skill.
class HarnessSkillDescriptor {
  const HarnessSkillDescriptor({
    required this.description,
    required this.skillId,
    required this.title,
    required this.version,
  });

  final String description;
  final HarnessSkillId skillId;
  final String title;
  final String version;

  factory HarnessSkillDescriptor.fromJson(Map<String, dynamic> json) {
    return HarnessSkillDescriptor(
      description: json['description'] as String,
      skillId: HarnessSkillId.fromJson(json['skill_id'] as String),
      title: json['title'] as String,
      version: json['version'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'description': description,
      'skill_id': skillId.toJson(),
      'title': title,
      'version': version,
    };
  }

  HarnessSkillDescriptor copyWith({
    String? description,
    HarnessSkillId? skillId,
    String? title,
    String? version,
  }) {
    return HarnessSkillDescriptor(
      description: description ?? this.description,
      skillId: skillId ?? this.skillId,
      title: title ?? this.title,
      version: version ?? this.version,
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
    required this.bindingId,
    this.cache = const CachePolicy(),
    this.connectionId,
    this.connectionName,
    this.decisionQuestions = const <DecisionQuestionSpec>[],
    required this.engineType,
    this.evaluatorInputSchema,
    this.fallback = const FallbackPolicy(),
    this.latexPdfMode = false,
    this.maxOutputTokens = 1024,
    required this.modelName,
    this.modelTier = ModelTier.low,
    this.plane = InferencePlane.dataPlane,
    required this.primaryProvider,
    this.ragCollection,
    this.ragMode = RagMode.markdownAssistant,
    this.rateLimit = const RateLimitPolicy(),
    this.reasoningEffort,
    this.systemInstructions,
    this.temperature = 0.2,
    this.topK = 4,
    this.useVertexAi = false,
    required this.widgetId,
  });

  final String bindingId;
  final CachePolicy cache;
  final String? connectionId;
  final String? connectionName;
  final List<DecisionQuestionSpec> decisionQuestions;
  final InferenceEngineType engineType;
  final EvaluatorInputSchema? evaluatorInputSchema;
  final FallbackPolicy fallback;
  final bool latexPdfMode;
  final int maxOutputTokens;
  final String modelName;
  final ModelTier modelTier;
  final InferencePlane plane;
  final String primaryProvider;
  final String? ragCollection;
  final RagMode ragMode;
  final RateLimitPolicy rateLimit;
  final ReasoningEffort? reasoningEffort;
  final String? systemInstructions;
  final double temperature;
  final int topK;
  final bool useVertexAi;
  final String widgetId;

  factory InferenceBinding.fromJson(Map<String, dynamic> json) {
    return InferenceBinding(
      bindingId: json['binding_id'] as String,
      cache: json['cache'] == null ? const CachePolicy() : CachePolicy.fromJson(Map<String, dynamic>.from(json['cache'] as Map<dynamic, dynamic>)),
      connectionId: json['connection_id'] as String?,
      connectionName: json['connection_name'] as String?,
      decisionQuestions: json['decision_questions'] == null ? const <DecisionQuestionSpec>[] : (json['decision_questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      engineType: InferenceEngineType.fromJson(json['engine_type'] as String),
      evaluatorInputSchema: json['evaluator_input_schema'] == null ? null : EvaluatorInputSchema.fromJson(Map<String, dynamic>.from(json['evaluator_input_schema'] as Map<dynamic, dynamic>)),
      fallback: json['fallback'] == null ? const FallbackPolicy() : FallbackPolicy.fromJson(Map<String, dynamic>.from(json['fallback'] as Map<dynamic, dynamic>)),
      latexPdfMode: json['latex_pdf_mode'] as bool? ?? false,
      maxOutputTokens: (json['max_output_tokens'] as num?)?.toInt() ?? 1024,
      modelName: json['model_name'] as String,
      modelTier: json['model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['model_tier'] as String),
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      primaryProvider: json['primary_provider'] as String,
      ragCollection: json['rag_collection'] as String?,
      ragMode: json['rag_mode'] == null ? RagMode.markdownAssistant : RagMode.fromJson(json['rag_mode'] as String),
      rateLimit: json['rate_limit'] == null ? const RateLimitPolicy() : RateLimitPolicy.fromJson(Map<String, dynamic>.from(json['rate_limit'] as Map<dynamic, dynamic>)),
      reasoningEffort: json['reasoning_effort'] == null ? null : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      systemInstructions: json['system_instructions'] as String?,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.2,
      topK: (json['top_k'] as num?)?.toInt() ?? 4,
      useVertexAi: json['use_vertex_ai'] as bool? ?? false,
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'binding_id': bindingId,
      'cache': cache.toJson(),
      if (connectionId case final v?) 'connection_id': v,
      if (connectionName case final v?) 'connection_name': v,
      'decision_questions': decisionQuestions.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      'engine_type': engineType.toJson(),
      if (evaluatorInputSchema case final v?) 'evaluator_input_schema': v.toJson(),
      'fallback': fallback.toJson(),
      'latex_pdf_mode': latexPdfMode,
      'max_output_tokens': maxOutputTokens,
      'model_name': modelName,
      'model_tier': modelTier.toJson(),
      'plane': plane.toJson(),
      'primary_provider': primaryProvider,
      if (ragCollection case final v?) 'rag_collection': v,
      'rag_mode': ragMode.toJson(),
      'rate_limit': rateLimit.toJson(),
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      if (systemInstructions case final v?) 'system_instructions': v,
      'temperature': temperature,
      'top_k': topK,
      'use_vertex_ai': useVertexAi,
      'widget_id': widgetId,
    };
  }

  InferenceBinding copyWith({
    String? bindingId,
    CachePolicy? cache,
    Object? connectionId = _unset,
    Object? connectionName = _unset,
    List<DecisionQuestionSpec>? decisionQuestions,
    InferenceEngineType? engineType,
    Object? evaluatorInputSchema = _unset,
    FallbackPolicy? fallback,
    bool? latexPdfMode,
    int? maxOutputTokens,
    String? modelName,
    ModelTier? modelTier,
    InferencePlane? plane,
    String? primaryProvider,
    Object? ragCollection = _unset,
    RagMode? ragMode,
    RateLimitPolicy? rateLimit,
    Object? reasoningEffort = _unset,
    Object? systemInstructions = _unset,
    double? temperature,
    int? topK,
    bool? useVertexAi,
    String? widgetId,
  }) {
    return InferenceBinding(
      bindingId: bindingId ?? this.bindingId,
      cache: cache ?? this.cache,
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
      connectionName: identical(connectionName, _unset) ? this.connectionName : connectionName as String?,
      decisionQuestions: decisionQuestions ?? this.decisionQuestions,
      engineType: engineType ?? this.engineType,
      evaluatorInputSchema: identical(evaluatorInputSchema, _unset) ? this.evaluatorInputSchema : evaluatorInputSchema as EvaluatorInputSchema?,
      fallback: fallback ?? this.fallback,
      latexPdfMode: latexPdfMode ?? this.latexPdfMode,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      modelName: modelName ?? this.modelName,
      modelTier: modelTier ?? this.modelTier,
      plane: plane ?? this.plane,
      primaryProvider: primaryProvider ?? this.primaryProvider,
      ragCollection: identical(ragCollection, _unset) ? this.ragCollection : ragCollection as String?,
      ragMode: ragMode ?? this.ragMode,
      rateLimit: rateLimit ?? this.rateLimit,
      reasoningEffort: identical(reasoningEffort, _unset) ? this.reasoningEffort : reasoningEffort as ReasoningEffort?,
      systemInstructions: identical(systemInstructions, _unset) ? this.systemInstructions : systemInstructions as String?,
      temperature: temperature ?? this.temperature,
      topK: topK ?? this.topK,
      useVertexAi: useVertexAi ?? this.useVertexAi,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Named independent connection encrypted at rest inside Firestore AES-256-GCM.
class InferenceConnectionItem {
  const InferenceConnectionItem({
    this.configured = false,
    required this.connectionId,
    this.endpointUrl,
    this.expiresAt,
    this.gcpProjectId,
    this.gcpRegion,
    this.hasApiKey = false,
    this.hasCloudflareAccountId = false,
    this.missingRequirements = const <String>[],
    required this.modelName,
    required this.name,
    required this.provider,
    this.reasoningEffort,
    required this.role,
    this.supportedEfforts = const <ReasoningEffort>[],
    required this.updatedAt,
  });

  final bool configured;
  final String connectionId;
  final String? endpointUrl;
  final DateTime? expiresAt;
  final String? gcpProjectId;
  final String? gcpRegion;
  final bool hasApiKey;
  final bool hasCloudflareAccountId;
  final List<String> missingRequirements;
  final String modelName;
  final String name;
  final String provider;
  final ReasoningEffort? reasoningEffort;
  final ConnectionRole role;
  final List<ReasoningEffort> supportedEfforts;
  final DateTime updatedAt;

  factory InferenceConnectionItem.fromJson(Map<String, dynamic> json) {
    return InferenceConnectionItem(
      configured: json['configured'] as bool? ?? false,
      connectionId: json['connection_id'] as String,
      endpointUrl: json['endpoint_url'] as String?,
      expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at'] as String),
      gcpProjectId: json['gcp_project_id'] as String?,
      gcpRegion: json['gcp_region'] as String?,
      hasApiKey: json['has_api_key'] as bool? ?? false,
      hasCloudflareAccountId: json['has_cloudflare_account_id'] as bool? ?? false,
      missingRequirements: json['missing_requirements'] == null ? const <String>[] : (json['missing_requirements'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      modelName: json['model_name'] as String,
      name: json['name'] as String,
      provider: json['provider'] as String,
      reasoningEffort: json['reasoning_effort'] == null ? null : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      role: ConnectionRole.fromJson(json['role'] as String),
      supportedEfforts: json['supported_efforts'] == null ? const <ReasoningEffort>[] : (json['supported_efforts'] as List<dynamic>).map<ReasoningEffort>((dynamic e) => ReasoningEffort.fromJson(e as String)).toList(),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'configured': configured,
      'connection_id': connectionId,
      if (endpointUrl case final v?) 'endpoint_url': v,
      if (expiresAt case final v?) 'expires_at': v.toUtc().toIso8601String(),
      if (gcpProjectId case final v?) 'gcp_project_id': v,
      if (gcpRegion case final v?) 'gcp_region': v,
      'has_api_key': hasApiKey,
      'has_cloudflare_account_id': hasCloudflareAccountId,
      'missing_requirements': missingRequirements,
      'model_name': modelName,
      'name': name,
      'provider': provider,
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      'role': role.toJson(),
      'supported_efforts': supportedEfforts.map((ReasoningEffort e) => e.toJson()).toList(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  InferenceConnectionItem copyWith({
    bool? configured,
    String? connectionId,
    Object? endpointUrl = _unset,
    Object? expiresAt = _unset,
    Object? gcpProjectId = _unset,
    Object? gcpRegion = _unset,
    bool? hasApiKey,
    bool? hasCloudflareAccountId,
    List<String>? missingRequirements,
    String? modelName,
    String? name,
    String? provider,
    Object? reasoningEffort = _unset,
    ConnectionRole? role,
    List<ReasoningEffort>? supportedEfforts,
    DateTime? updatedAt,
  }) {
    return InferenceConnectionItem(
      configured: configured ?? this.configured,
      connectionId: connectionId ?? this.connectionId,
      endpointUrl: identical(endpointUrl, _unset) ? this.endpointUrl : endpointUrl as String?,
      expiresAt: identical(expiresAt, _unset) ? this.expiresAt : expiresAt as DateTime?,
      gcpProjectId: identical(gcpProjectId, _unset) ? this.gcpProjectId : gcpProjectId as String?,
      gcpRegion: identical(gcpRegion, _unset) ? this.gcpRegion : gcpRegion as String?,
      hasApiKey: hasApiKey ?? this.hasApiKey,
      hasCloudflareAccountId: hasCloudflareAccountId ?? this.hasCloudflareAccountId,
      missingRequirements: missingRequirements ?? this.missingRequirements,
      modelName: modelName ?? this.modelName,
      name: name ?? this.name,
      provider: provider ?? this.provider,
      reasoningEffort: identical(reasoningEffort, _unset) ? this.reasoningEffort : reasoningEffort as ReasoningEffort?,
      role: role ?? this.role,
      supportedEfforts: supportedEfforts ?? this.supportedEfforts,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Persisted SiteBlueprint catalog stored in Firestore.
class ListPlansResponse {
  const ListPlansResponse({
    required this.plans,
    required this.total,
  });

  final List<PlanSummary> plans;
  final int total;

  factory ListPlansResponse.fromJson(Map<String, dynamic> json) {
    return ListPlansResponse(
      plans: (json['plans'] as List<dynamic>).map<PlanSummary>((dynamic e) => PlanSummary.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'plans': plans.map((PlanSummary e) => e.toJson()).toList(),
      'total': total,
    };
  }

  ListPlansResponse copyWith({
    List<PlanSummary>? plans,
    int? total,
  }) {
    return ListPlansResponse(
      plans: plans ?? this.plans,
      total: total ?? this.total,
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

/// Global catalog of built-in and custom WCAG-validated styles.
class ListStylesResponse {
  const ListStylesResponse({
    this.styles = const <CustomStyleTheme>[],
    required this.total,
  });

  final List<CustomStyleTheme> styles;
  final int total;

  factory ListStylesResponse.fromJson(Map<String, dynamic> json) {
    return ListStylesResponse(
      styles: json['styles'] == null ? const <CustomStyleTheme>[] : (json['styles'] as List<dynamic>).map<CustomStyleTheme>((dynamic e) => CustomStyleTheme.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'styles': styles.map((CustomStyleTheme e) => e.toJson()).toList(),
      'total': total,
    };
  }

  ListStylesResponse copyWith({
    List<CustomStyleTheme>? styles,
    int? total,
  }) {
    return ListStylesResponse(
      styles: styles ?? this.styles,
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

/// Multimodal media input attachment passed to capable Creation/Vision LLMs.
class MediaInputPart {
  const MediaInputPart({
    this.dataBase64,
    this.fileUri,
    this.label,
    required this.mimeType,
  });

  final String? dataBase64;
  final String? fileUri;
  final String? label;
  final String mimeType;

  factory MediaInputPart.fromJson(Map<String, dynamic> json) {
    return MediaInputPart(
      dataBase64: json['data_base64'] as String?,
      fileUri: json['file_uri'] as String?,
      label: json['label'] as String?,
      mimeType: json['mime_type'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (dataBase64 case final v?) 'data_base64': v,
      if (fileUri case final v?) 'file_uri': v,
      if (label case final v?) 'label': v,
      'mime_type': mimeType,
    };
  }

  MediaInputPart copyWith({
    Object? dataBase64 = _unset,
    Object? fileUri = _unset,
    Object? label = _unset,
    String? mimeType,
  }) {
    return MediaInputPart(
      dataBase64: identical(dataBase64, _unset) ? this.dataBase64 : dataBase64 as String?,
      fileUri: identical(fileUri, _unset) ? this.fileUri : fileUri as String?,
      label: identical(label, _unset) ? this.label : label as String?,
      mimeType: mimeType ?? this.mimeType,
    );
  }
}

/// Rendered page section with localized titles, optional hybrid HTML templates, and slots.
class PageSectionSpec {
  const PageSectionSpec({
    this.components = const <ComponentSpec>[],
    this.htmlTemplateEn,
    this.htmlTemplateEs,
    this.layoutVariant = 'grid',
    required this.order,
    required this.sectionId,
    this.slotIds = const <String>[],
    required this.titleI18n,
  });

  final List<ComponentSpec> components;
  final String? htmlTemplateEn;
  final String? htmlTemplateEs;
  final String layoutVariant;
  final int order;
  final String sectionId;
  final List<String> slotIds;
  final Map<String, String> titleI18n;

  factory PageSectionSpec.fromJson(Map<String, dynamic> json) {
    return PageSectionSpec(
      components: json['components'] == null ? const <ComponentSpec>[] : (json['components'] as List<dynamic>).map<ComponentSpec>((dynamic e) => ComponentSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      htmlTemplateEn: json['html_template_en'] as String?,
      htmlTemplateEs: json['html_template_es'] as String?,
      layoutVariant: json['layout_variant'] as String? ?? 'grid',
      order: (json['order'] as num).toInt(),
      sectionId: json['section_id'] as String,
      slotIds: json['slot_ids'] == null ? const <String>[] : (json['slot_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      titleI18n: (json['title_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'components': components.map((ComponentSpec e) => e.toJson()).toList(),
      if (htmlTemplateEn case final v?) 'html_template_en': v,
      if (htmlTemplateEs case final v?) 'html_template_es': v,
      'layout_variant': layoutVariant,
      'order': order,
      'section_id': sectionId,
      'slot_ids': slotIds,
      'title_i18n': titleI18n,
    };
  }

  PageSectionSpec copyWith({
    List<ComponentSpec>? components,
    Object? htmlTemplateEn = _unset,
    Object? htmlTemplateEs = _unset,
    String? layoutVariant,
    int? order,
    String? sectionId,
    List<String>? slotIds,
    Map<String, String>? titleI18n,
  }) {
    return PageSectionSpec(
      components: components ?? this.components,
      htmlTemplateEn: identical(htmlTemplateEn, _unset) ? this.htmlTemplateEn : htmlTemplateEn as String?,
      htmlTemplateEs: identical(htmlTemplateEs, _unset) ? this.htmlTemplateEs : htmlTemplateEs as String?,
      layoutVariant: layoutVariant ?? this.layoutVariant,
      order: order ?? this.order,
      sectionId: sectionId ?? this.sectionId,
      slotIds: slotIds ?? this.slotIds,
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
    this.creationConnectionId,
    this.decisionConnectionId,
    this.decisionModel,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    required this.goalPrompt,
    this.guardrailConnectionId,
    this.plannerEffort,
    this.plannerModel,
    this.plannerModelTier = ModelTier.low,
    this.plannerProvider,
    this.preferredDecisionProvider,
    this.preferredTheme = StyleTheme.bento,
    this.ragEffort,
    this.ragModel,
    this.ragProvider,
    this.requestedSections = const <PlannedSectionType>[],
    this.showThemeSelector = true,
    required this.siteId,
    required this.siteTitle,
    this.sources = const <ContextSource>[],
    this.styleId,
    this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    this.visitorRateLimitPerMin,
    this.webConnectionId,
  });

  final String? creationConnectionId;
  final String? decisionConnectionId;
  final String? decisionModel;
  final DeploymentTarget deploymentTarget;
  final String goalPrompt;
  final String? guardrailConnectionId;
  final ReasoningEffort? plannerEffort;
  final String? plannerModel;
  final ModelTier plannerModelTier;
  final GenerativeProvider? plannerProvider;
  final DecisionProvider? preferredDecisionProvider;
  final StyleTheme preferredTheme;
  final ReasoningEffort? ragEffort;
  final String? ragModel;
  final GenerativeProvider? ragProvider;
  final List<PlannedSectionType> requestedSections;
  final bool showThemeSelector;
  final String siteId;
  final String siteTitle;
  final List<ContextSource> sources;
  final String? styleId;
  final String? subdomain;
  final List<LocaleCode> supportedLocales;
  final int? visitorRateLimitPerMin;
  final String? webConnectionId;

  factory PlanSiteRequest.fromJson(Map<String, dynamic> json) {
    return PlanSiteRequest(
      creationConnectionId: json['creation_connection_id'] as String?,
      decisionConnectionId: json['decision_connection_id'] as String?,
      decisionModel: json['decision_model'] as String?,
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      goalPrompt: json['goal_prompt'] as String,
      guardrailConnectionId: json['guardrail_connection_id'] as String?,
      plannerEffort: json['planner_effort'] == null ? null : ReasoningEffort.fromJson(json['planner_effort'] as String),
      plannerModel: json['planner_model'] as String?,
      plannerModelTier: json['planner_model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['planner_model_tier'] as String),
      plannerProvider: json['planner_provider'] == null ? null : GenerativeProvider.fromJson(json['planner_provider'] as String),
      preferredDecisionProvider: json['preferred_decision_provider'] == null ? null : DecisionProvider.fromJson(json['preferred_decision_provider'] as String),
      preferredTheme: json['preferred_theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['preferred_theme'] as String),
      ragEffort: json['rag_effort'] == null ? null : ReasoningEffort.fromJson(json['rag_effort'] as String),
      ragModel: json['rag_model'] as String?,
      ragProvider: json['rag_provider'] == null ? null : GenerativeProvider.fromJson(json['rag_provider'] as String),
      requestedSections: json['requested_sections'] == null ? const <PlannedSectionType>[] : (json['requested_sections'] as List<dynamic>).map<PlannedSectionType>((dynamic e) => PlannedSectionType.fromJson(e as String)).toList(),
      showThemeSelector: json['show_theme_selector'] as bool? ?? true,
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      styleId: json['style_id'] as String?,
      subdomain: json['subdomain'] as String?,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      visitorRateLimitPerMin: (json['visitor_rate_limit_per_min'] as num?)?.toInt(),
      webConnectionId: json['web_connection_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (creationConnectionId case final v?) 'creation_connection_id': v,
      if (decisionConnectionId case final v?) 'decision_connection_id': v,
      if (decisionModel case final v?) 'decision_model': v,
      'deployment_target': deploymentTarget.toJson(),
      'goal_prompt': goalPrompt,
      if (guardrailConnectionId case final v?) 'guardrail_connection_id': v,
      if (plannerEffort case final v?) 'planner_effort': v.toJson(),
      if (plannerModel case final v?) 'planner_model': v,
      'planner_model_tier': plannerModelTier.toJson(),
      if (plannerProvider case final v?) 'planner_provider': v.toJson(),
      if (preferredDecisionProvider case final v?) 'preferred_decision_provider': v.toJson(),
      'preferred_theme': preferredTheme.toJson(),
      if (ragEffort case final v?) 'rag_effort': v.toJson(),
      if (ragModel case final v?) 'rag_model': v,
      if (ragProvider case final v?) 'rag_provider': v.toJson(),
      'requested_sections': requestedSections.map((PlannedSectionType e) => e.toJson()).toList(),
      'show_theme_selector': showThemeSelector,
      'site_id': siteId,
      'site_title': siteTitle,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      if (styleId case final v?) 'style_id': v,
      if (subdomain case final v?) 'subdomain': v,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      if (visitorRateLimitPerMin case final v?) 'visitor_rate_limit_per_min': v,
      if (webConnectionId case final v?) 'web_connection_id': v,
    };
  }

  PlanSiteRequest copyWith({
    Object? creationConnectionId = _unset,
    Object? decisionConnectionId = _unset,
    Object? decisionModel = _unset,
    DeploymentTarget? deploymentTarget,
    String? goalPrompt,
    Object? guardrailConnectionId = _unset,
    Object? plannerEffort = _unset,
    Object? plannerModel = _unset,
    ModelTier? plannerModelTier,
    Object? plannerProvider = _unset,
    Object? preferredDecisionProvider = _unset,
    StyleTheme? preferredTheme,
    Object? ragEffort = _unset,
    Object? ragModel = _unset,
    Object? ragProvider = _unset,
    List<PlannedSectionType>? requestedSections,
    bool? showThemeSelector,
    String? siteId,
    String? siteTitle,
    List<ContextSource>? sources,
    Object? styleId = _unset,
    Object? subdomain = _unset,
    List<LocaleCode>? supportedLocales,
    Object? visitorRateLimitPerMin = _unset,
    Object? webConnectionId = _unset,
  }) {
    return PlanSiteRequest(
      creationConnectionId: identical(creationConnectionId, _unset) ? this.creationConnectionId : creationConnectionId as String?,
      decisionConnectionId: identical(decisionConnectionId, _unset) ? this.decisionConnectionId : decisionConnectionId as String?,
      decisionModel: identical(decisionModel, _unset) ? this.decisionModel : decisionModel as String?,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      goalPrompt: goalPrompt ?? this.goalPrompt,
      guardrailConnectionId: identical(guardrailConnectionId, _unset) ? this.guardrailConnectionId : guardrailConnectionId as String?,
      plannerEffort: identical(plannerEffort, _unset) ? this.plannerEffort : plannerEffort as ReasoningEffort?,
      plannerModel: identical(plannerModel, _unset) ? this.plannerModel : plannerModel as String?,
      plannerModelTier: plannerModelTier ?? this.plannerModelTier,
      plannerProvider: identical(plannerProvider, _unset) ? this.plannerProvider : plannerProvider as GenerativeProvider?,
      preferredDecisionProvider: identical(preferredDecisionProvider, _unset) ? this.preferredDecisionProvider : preferredDecisionProvider as DecisionProvider?,
      preferredTheme: preferredTheme ?? this.preferredTheme,
      ragEffort: identical(ragEffort, _unset) ? this.ragEffort : ragEffort as ReasoningEffort?,
      ragModel: identical(ragModel, _unset) ? this.ragModel : ragModel as String?,
      ragProvider: identical(ragProvider, _unset) ? this.ragProvider : ragProvider as GenerativeProvider?,
      requestedSections: requestedSections ?? this.requestedSections,
      showThemeSelector: showThemeSelector ?? this.showThemeSelector,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      sources: sources ?? this.sources,
      styleId: identical(styleId, _unset) ? this.styleId : styleId as String?,
      subdomain: identical(subdomain, _unset) ? this.subdomain : subdomain as String?,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      visitorRateLimitPerMin: identical(visitorRateLimitPerMin, _unset) ? this.visitorRateLimitPerMin : visitorRateLimitPerMin as int?,
      webConnectionId: identical(webConnectionId, _unset) ? this.webConnectionId : webConnectionId as String?,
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

/// Compact persisted SiteBlueprint descriptor for Revisar Planes listing.
class PlanSummary {
  const PlanSummary({
    required this.blueprintId,
    required this.createdAt,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.hasPublishedSite = false,
    required this.recommendedTheme,
    this.sectionsCount = 0,
    required this.siteId,
    required this.siteTitle,
    this.sourcesCount = 0,
    required this.subdomain,
    required this.updatedAt,
  });

  final String blueprintId;
  final DateTime createdAt;
  final DeploymentTarget deploymentTarget;
  final bool hasPublishedSite;
  final StyleTheme recommendedTheme;
  final int sectionsCount;
  final String siteId;
  final String siteTitle;
  final int sourcesCount;
  final String subdomain;
  final DateTime updatedAt;

  factory PlanSummary.fromJson(Map<String, dynamic> json) {
    return PlanSummary(
      blueprintId: json['blueprint_id'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      hasPublishedSite: json['has_published_site'] as bool? ?? false,
      recommendedTheme: StyleTheme.fromJson(json['recommended_theme'] as String),
      sectionsCount: (json['sections_count'] as num?)?.toInt() ?? 0,
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      sourcesCount: (json['sources_count'] as num?)?.toInt() ?? 0,
      subdomain: json['subdomain'] as String,
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint_id': blueprintId,
      'created_at': createdAt.toUtc().toIso8601String(),
      'deployment_target': deploymentTarget.toJson(),
      'has_published_site': hasPublishedSite,
      'recommended_theme': recommendedTheme.toJson(),
      'sections_count': sectionsCount,
      'site_id': siteId,
      'site_title': siteTitle,
      'sources_count': sourcesCount,
      'subdomain': subdomain,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  PlanSummary copyWith({
    String? blueprintId,
    DateTime? createdAt,
    DeploymentTarget? deploymentTarget,
    bool? hasPublishedSite,
    StyleTheme? recommendedTheme,
    int? sectionsCount,
    String? siteId,
    String? siteTitle,
    int? sourcesCount,
    String? subdomain,
    DateTime? updatedAt,
  }) {
    return PlanSummary(
      blueprintId: blueprintId ?? this.blueprintId,
      createdAt: createdAt ?? this.createdAt,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      hasPublishedSite: hasPublishedSite ?? this.hasPublishedSite,
      recommendedTheme: recommendedTheme ?? this.recommendedTheme,
      sectionsCount: sectionsCount ?? this.sectionsCount,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      sourcesCount: sourcesCount ?? this.sourcesCount,
      subdomain: subdomain ?? this.subdomain,
      updatedAt: updatedAt ?? this.updatedAt,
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

/// Public tenant resolution payload for Astro web_engine (root or subdomain).
class ResolveSiteResponse {
  const ResolveSiteResponse({
    this.found = false,
    this.isRootPortfolio = false,
    this.maintenanceMode = false,
    this.reason = 'ok',
    this.siteId,
    this.siteSpec,
    this.siteTitle,
    this.subdomain,
  });

  final bool found;
  final bool isRootPortfolio;
  final bool maintenanceMode;
  final String reason;
  final String? siteId;
  final SiteSpec? siteSpec;
  final String? siteTitle;
  final String? subdomain;

  factory ResolveSiteResponse.fromJson(Map<String, dynamic> json) {
    return ResolveSiteResponse(
      found: json['found'] as bool? ?? false,
      isRootPortfolio: json['is_root_portfolio'] as bool? ?? false,
      maintenanceMode: json['maintenance_mode'] as bool? ?? false,
      reason: json['reason'] as String? ?? 'ok',
      siteId: json['site_id'] as String?,
      siteSpec: json['site_spec'] == null ? null : SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      siteTitle: json['site_title'] as String?,
      subdomain: json['subdomain'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'found': found,
      'is_root_portfolio': isRootPortfolio,
      'maintenance_mode': maintenanceMode,
      'reason': reason,
      if (siteId case final v?) 'site_id': v,
      if (siteSpec case final v?) 'site_spec': v.toJson(),
      if (siteTitle case final v?) 'site_title': v,
      if (subdomain case final v?) 'subdomain': v,
    };
  }

  ResolveSiteResponse copyWith({
    bool? found,
    bool? isRootPortfolio,
    bool? maintenanceMode,
    String? reason,
    Object? siteId = _unset,
    Object? siteSpec = _unset,
    Object? siteTitle = _unset,
    Object? subdomain = _unset,
  }) {
    return ResolveSiteResponse(
      found: found ?? this.found,
      isRootPortfolio: isRootPortfolio ?? this.isRootPortfolio,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      reason: reason ?? this.reason,
      siteId: identical(siteId, _unset) ? this.siteId : siteId as String?,
      siteSpec: identical(siteSpec, _unset) ? this.siteSpec : siteSpec as SiteSpec?,
      siteTitle: identical(siteTitle, _unset) ? this.siteTitle : siteTitle as String?,
      subdomain: identical(subdomain, _unset) ? this.subdomain : subdomain as String?,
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

/// Metadata of an encrypted credential stored in the Control Plane vault (never plaintext/masked).
class SecretStatusItem {
  const SecretStatusItem({
    this.configured = false,
    this.expired = false,
    this.expiresAt,
    this.fingerprintSha256 = '',
    required this.label,
    required this.secretKey,
    this.storageTarget = SecretStorageTarget.firestoreAes256Gcm,
    this.updatedAt,
  });

  final bool configured;
  final bool expired;
  final DateTime? expiresAt;
  final String fingerprintSha256;
  final String label;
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
      secretKey: SecretProviderKey.fromJson(json['secret_key'] as String),
      storageTarget: json['storage_target'] == null ? SecretStorageTarget.firestoreAes256Gcm : SecretStorageTarget.fromJson(json['storage_target'] as String),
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
    this.purposeInstructions = '',
    this.recommendedByAi = true,
    this.referenceSources = const <ContextSource>[],
    required this.sectionId,
    this.sectionType = PlannedSectionType.catalogDb,
    this.slotIds = const <String>[],
    required this.storageStrategy,
    required this.titleEn,
    required this.titleEs,
    this.widgets = const <WidgetBlueprint>[],
  });

  final bool enabled;
  final String layoutVariant;
  final int order;
  final String purposeInstructions;
  final bool recommendedByAi;
  final List<ContextSource> referenceSources;
  final String sectionId;
  final PlannedSectionType sectionType;
  final List<String> slotIds;
  final StorageStrategy storageStrategy;
  final String titleEn;
  final String titleEs;
  final List<WidgetBlueprint> widgets;

  factory SectionBlueprint.fromJson(Map<String, dynamic> json) {
    return SectionBlueprint(
      enabled: json['enabled'] as bool? ?? true,
      layoutVariant: json['layout_variant'] as String? ?? 'grid',
      order: (json['order'] as num).toInt(),
      purposeInstructions: json['purpose_instructions'] as String? ?? '',
      recommendedByAi: json['recommended_by_ai'] as bool? ?? true,
      referenceSources: json['reference_sources'] == null ? const <ContextSource>[] : (json['reference_sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      sectionId: json['section_id'] as String,
      sectionType: json['section_type'] == null ? PlannedSectionType.catalogDb : PlannedSectionType.fromJson(json['section_type'] as String),
      slotIds: json['slot_ids'] == null ? const <String>[] : (json['slot_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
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
      'purpose_instructions': purposeInstructions,
      'recommended_by_ai': recommendedByAi,
      'reference_sources': referenceSources.map((ContextSource e) => e.toJson()).toList(),
      'section_id': sectionId,
      'section_type': sectionType.toJson(),
      'slot_ids': slotIds,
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
    String? purposeInstructions,
    bool? recommendedByAi,
    List<ContextSource>? referenceSources,
    String? sectionId,
    PlannedSectionType? sectionType,
    List<String>? slotIds,
    StorageStrategy? storageStrategy,
    String? titleEn,
    String? titleEs,
    List<WidgetBlueprint>? widgets,
  }) {
    return SectionBlueprint(
      enabled: enabled ?? this.enabled,
      layoutVariant: layoutVariant ?? this.layoutVariant,
      order: order ?? this.order,
      purposeInstructions: purposeInstructions ?? this.purposeInstructions,
      recommendedByAi: recommendedByAi ?? this.recommendedByAi,
      referenceSources: referenceSources ?? this.referenceSources,
      sectionId: sectionId ?? this.sectionId,
      sectionType: sectionType ?? this.sectionType,
      slotIds: slotIds ?? this.slotIds,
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
    this.catalogItems = const <CatalogItem>[],
    this.collections = const <FirestoreCollectionSchema>[],
    required this.createdAt,
    this.creationConnectionId,
    this.creationConnectionName,
    this.decisionConnectionId,
    this.decisionConnectionName,
    this.defaultLocale = LocaleCode.es,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.estimatedMonthlyCostUsd = 0.0,
    this.guardrailConnectionId,
    this.guardrailConnectionName,
    this.inferenceBindings = const <InferenceBinding>[],
    required this.plannerRationale,
    this.ragIndexes = const <RagIndexConfig>[],
    this.recommendedTheme = StyleTheme.bento,
    this.sections = const <SectionBlueprint>[],
    this.showThemeSelector = true,
    required this.siteDescription,
    required this.siteId,
    required this.siteTitle,
    this.sources = const <ContextSource>[],
    this.styleId,
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    required this.updatedAt,
    this.visitorRateLimitPerMin = 30,
    this.webConnectionId,
    this.webConnectionName,
  });

  final String blueprintId;
  final List<CatalogItem> catalogItems;
  final List<FirestoreCollectionSchema> collections;
  final DateTime createdAt;
  final String? creationConnectionId;
  final String? creationConnectionName;
  final String? decisionConnectionId;
  final String? decisionConnectionName;
  final LocaleCode defaultLocale;
  final DeploymentTarget deploymentTarget;
  final double estimatedMonthlyCostUsd;
  final String? guardrailConnectionId;
  final String? guardrailConnectionName;
  final List<InferenceBinding> inferenceBindings;
  final String plannerRationale;
  final List<RagIndexConfig> ragIndexes;
  final StyleTheme recommendedTheme;
  final List<SectionBlueprint> sections;
  final bool showThemeSelector;
  final String siteDescription;
  final String siteId;
  final String siteTitle;
  final List<ContextSource> sources;
  final String? styleId;
  final String subdomain;
  final List<LocaleCode> supportedLocales;
  final DateTime updatedAt;
  final int visitorRateLimitPerMin;
  final String? webConnectionId;
  final String? webConnectionName;

  factory SiteBlueprint.fromJson(Map<String, dynamic> json) {
    return SiteBlueprint(
      blueprintId: json['blueprint_id'] as String,
      catalogItems: json['catalog_items'] == null ? const <CatalogItem>[] : (json['catalog_items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      collections: json['collections'] == null ? const <FirestoreCollectionSchema>[] : (json['collections'] as List<dynamic>).map<FirestoreCollectionSchema>((dynamic e) => FirestoreCollectionSchema.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      createdAt: DateTime.parse(json['created_at'] as String),
      creationConnectionId: json['creation_connection_id'] as String?,
      creationConnectionName: json['creation_connection_name'] as String?,
      decisionConnectionId: json['decision_connection_id'] as String?,
      decisionConnectionName: json['decision_connection_name'] as String?,
      defaultLocale: json['default_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['default_locale'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      estimatedMonthlyCostUsd: (json['estimated_monthly_cost_usd'] as num?)?.toDouble() ?? 0.0,
      guardrailConnectionId: json['guardrail_connection_id'] as String?,
      guardrailConnectionName: json['guardrail_connection_name'] as String?,
      inferenceBindings: json['inference_bindings'] == null ? const <InferenceBinding>[] : (json['inference_bindings'] as List<dynamic>).map<InferenceBinding>((dynamic e) => InferenceBinding.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      plannerRationale: json['planner_rationale'] as String,
      ragIndexes: json['rag_indexes'] == null ? const <RagIndexConfig>[] : (json['rag_indexes'] as List<dynamic>).map<RagIndexConfig>((dynamic e) => RagIndexConfig.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      recommendedTheme: json['recommended_theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['recommended_theme'] as String),
      sections: json['sections'] == null ? const <SectionBlueprint>[] : (json['sections'] as List<dynamic>).map<SectionBlueprint>((dynamic e) => SectionBlueprint.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      showThemeSelector: json['show_theme_selector'] as bool? ?? true,
      siteDescription: json['site_description'] as String,
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      styleId: json['style_id'] as String?,
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      visitorRateLimitPerMin: (json['visitor_rate_limit_per_min'] as num?)?.toInt() ?? 30,
      webConnectionId: json['web_connection_id'] as String?,
      webConnectionName: json['web_connection_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint_id': blueprintId,
      'catalog_items': catalogItems.map((CatalogItem e) => e.toJson()).toList(),
      'collections': collections.map((FirestoreCollectionSchema e) => e.toJson()).toList(),
      'created_at': createdAt.toUtc().toIso8601String(),
      if (creationConnectionId case final v?) 'creation_connection_id': v,
      if (creationConnectionName case final v?) 'creation_connection_name': v,
      if (decisionConnectionId case final v?) 'decision_connection_id': v,
      if (decisionConnectionName case final v?) 'decision_connection_name': v,
      'default_locale': defaultLocale.toJson(),
      'deployment_target': deploymentTarget.toJson(),
      'estimated_monthly_cost_usd': estimatedMonthlyCostUsd,
      if (guardrailConnectionId case final v?) 'guardrail_connection_id': v,
      if (guardrailConnectionName case final v?) 'guardrail_connection_name': v,
      'inference_bindings': inferenceBindings.map((InferenceBinding e) => e.toJson()).toList(),
      'planner_rationale': plannerRationale,
      'rag_indexes': ragIndexes.map((RagIndexConfig e) => e.toJson()).toList(),
      'recommended_theme': recommendedTheme.toJson(),
      'sections': sections.map((SectionBlueprint e) => e.toJson()).toList(),
      'show_theme_selector': showThemeSelector,
      'site_description': siteDescription,
      'site_id': siteId,
      'site_title': siteTitle,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      if (styleId case final v?) 'style_id': v,
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'visitor_rate_limit_per_min': visitorRateLimitPerMin,
      if (webConnectionId case final v?) 'web_connection_id': v,
      if (webConnectionName case final v?) 'web_connection_name': v,
    };
  }

  SiteBlueprint copyWith({
    String? blueprintId,
    List<CatalogItem>? catalogItems,
    List<FirestoreCollectionSchema>? collections,
    DateTime? createdAt,
    Object? creationConnectionId = _unset,
    Object? creationConnectionName = _unset,
    Object? decisionConnectionId = _unset,
    Object? decisionConnectionName = _unset,
    LocaleCode? defaultLocale,
    DeploymentTarget? deploymentTarget,
    double? estimatedMonthlyCostUsd,
    Object? guardrailConnectionId = _unset,
    Object? guardrailConnectionName = _unset,
    List<InferenceBinding>? inferenceBindings,
    String? plannerRationale,
    List<RagIndexConfig>? ragIndexes,
    StyleTheme? recommendedTheme,
    List<SectionBlueprint>? sections,
    bool? showThemeSelector,
    String? siteDescription,
    String? siteId,
    String? siteTitle,
    List<ContextSource>? sources,
    Object? styleId = _unset,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
    DateTime? updatedAt,
    int? visitorRateLimitPerMin,
    Object? webConnectionId = _unset,
    Object? webConnectionName = _unset,
  }) {
    return SiteBlueprint(
      blueprintId: blueprintId ?? this.blueprintId,
      catalogItems: catalogItems ?? this.catalogItems,
      collections: collections ?? this.collections,
      createdAt: createdAt ?? this.createdAt,
      creationConnectionId: identical(creationConnectionId, _unset) ? this.creationConnectionId : creationConnectionId as String?,
      creationConnectionName: identical(creationConnectionName, _unset) ? this.creationConnectionName : creationConnectionName as String?,
      decisionConnectionId: identical(decisionConnectionId, _unset) ? this.decisionConnectionId : decisionConnectionId as String?,
      decisionConnectionName: identical(decisionConnectionName, _unset) ? this.decisionConnectionName : decisionConnectionName as String?,
      defaultLocale: defaultLocale ?? this.defaultLocale,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      estimatedMonthlyCostUsd: estimatedMonthlyCostUsd ?? this.estimatedMonthlyCostUsd,
      guardrailConnectionId: identical(guardrailConnectionId, _unset) ? this.guardrailConnectionId : guardrailConnectionId as String?,
      guardrailConnectionName: identical(guardrailConnectionName, _unset) ? this.guardrailConnectionName : guardrailConnectionName as String?,
      inferenceBindings: inferenceBindings ?? this.inferenceBindings,
      plannerRationale: plannerRationale ?? this.plannerRationale,
      ragIndexes: ragIndexes ?? this.ragIndexes,
      recommendedTheme: recommendedTheme ?? this.recommendedTheme,
      sections: sections ?? this.sections,
      showThemeSelector: showThemeSelector ?? this.showThemeSelector,
      siteDescription: siteDescription ?? this.siteDescription,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      sources: sources ?? this.sources,
      styleId: identical(styleId, _unset) ? this.styleId : styleId as String?,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      updatedAt: updatedAt ?? this.updatedAt,
      visitorRateLimitPerMin: visitorRateLimitPerMin ?? this.visitorRateLimitPerMin,
      webConnectionId: identical(webConnectionId, _unset) ? this.webConnectionId : webConnectionId as String?,
      webConnectionName: identical(webConnectionName, _unset) ? this.webConnectionName : webConnectionName as String?,
    );
  }
}

/// Unified global context sources for a planned or published site.
class SiteSourcesResponse {
  const SiteSourcesResponse({
    required this.siteId,
    this.sources = const <ContextSource>[],
    required this.total,
  });

  final String siteId;
  final List<ContextSource> sources;
  final int total;

  factory SiteSourcesResponse.fromJson(Map<String, dynamic> json) {
    return SiteSourcesResponse(
      siteId: json['site_id'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'site_id': siteId,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      'total': total,
    };
  }

  SiteSourcesResponse copyWith({
    String? siteId,
    List<ContextSource>? sources,
    int? total,
  }) {
    return SiteSourcesResponse(
      siteId: siteId ?? this.siteId,
      sources: sources ?? this.sources,
      total: total ?? this.total,
    );
  }
}

/// Published, immutable site specification consumed by Astro + React and ZIP exporter.
class SiteSpec {
  const SiteSpec({
    this.availableStyles = const <CustomStyleTheme>[],
    required this.blueprintId,
    this.collections = const <FirestoreCollectionSchema>[],
    this.creationConnectionId,
    this.creationConnectionName,
    this.customDomain,
    this.decisionConnectionId,
    this.decisionConnectionName,
    this.defaultLocale = LocaleCode.es,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.designTokens = const DesignTokens(),
    this.exportConfig = const ExportConfig(),
    this.guardrailConnectionId,
    this.guardrailConnectionName,
    this.i18nDictionary = const <String, Map<String, String>>{},
    this.inferenceBindings = const <InferenceBinding>[],
    this.isRootPortfolio = false,
    this.liveUrls = const <String>[],
    this.maintenanceMode = false,
    this.mediaCatalogue = const <MediaAssetRef>[],
    this.pages = const <PageSpec>[],
    required this.publishedAt,
    this.ragIndexes = const <RagIndexConfig>[],
    this.showThemeSelector = true,
    required this.siteId,
    this.sources = const <ContextSource>[],
    required this.specId,
    this.status = SiteStatus.published,
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    this.version = 1,
    this.visitorRateLimitPerMin = 30,
    this.webConnectionId,
    this.webConnectionName,
  });

  final List<CustomStyleTheme> availableStyles;
  final String blueprintId;
  final List<FirestoreCollectionSchema> collections;
  final String? creationConnectionId;
  final String? creationConnectionName;
  final String? customDomain;
  final String? decisionConnectionId;
  final String? decisionConnectionName;
  final LocaleCode defaultLocale;
  final DeploymentTarget deploymentTarget;
  final DesignTokens designTokens;
  final ExportConfig exportConfig;
  final String? guardrailConnectionId;
  final String? guardrailConnectionName;
  final Map<String, Map<String, String>> i18nDictionary;
  final List<InferenceBinding> inferenceBindings;
  final bool isRootPortfolio;
  final List<String> liveUrls;
  final bool maintenanceMode;
  final List<MediaAssetRef> mediaCatalogue;
  final List<PageSpec> pages;
  final DateTime publishedAt;
  final List<RagIndexConfig> ragIndexes;
  final bool showThemeSelector;
  final String siteId;
  final List<ContextSource> sources;
  final String specId;
  final SiteStatus status;
  final String subdomain;
  final List<LocaleCode> supportedLocales;
  final int version;
  final int visitorRateLimitPerMin;
  final String? webConnectionId;
  final String? webConnectionName;

  factory SiteSpec.fromJson(Map<String, dynamic> json) {
    return SiteSpec(
      availableStyles: json['available_styles'] == null ? const <CustomStyleTheme>[] : (json['available_styles'] as List<dynamic>).map<CustomStyleTheme>((dynamic e) => CustomStyleTheme.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      blueprintId: json['blueprint_id'] as String,
      collections: json['collections'] == null ? const <FirestoreCollectionSchema>[] : (json['collections'] as List<dynamic>).map<FirestoreCollectionSchema>((dynamic e) => FirestoreCollectionSchema.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      creationConnectionId: json['creation_connection_id'] as String?,
      creationConnectionName: json['creation_connection_name'] as String?,
      customDomain: json['custom_domain'] as String?,
      decisionConnectionId: json['decision_connection_id'] as String?,
      decisionConnectionName: json['decision_connection_name'] as String?,
      defaultLocale: json['default_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['default_locale'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      designTokens: json['design_tokens'] == null ? const DesignTokens() : DesignTokens.fromJson(Map<String, dynamic>.from(json['design_tokens'] as Map<dynamic, dynamic>)),
      exportConfig: json['export_config'] == null ? const ExportConfig() : ExportConfig.fromJson(Map<String, dynamic>.from(json['export_config'] as Map<dynamic, dynamic>)),
      guardrailConnectionId: json['guardrail_connection_id'] as String?,
      guardrailConnectionName: json['guardrail_connection_name'] as String?,
      i18nDictionary: json['i18n_dictionary'] == null ? const <String, Map<String, String>>{} : (json['i18n_dictionary'] as Map<dynamic, dynamic>).map<String, Map<String, String>>((dynamic k, dynamic v) => MapEntry<String, Map<String, String>>(k as String, (v as Map<dynamic, dynamic>).map<String, String>((dynamic ik, dynamic iv) => MapEntry<String, String>(ik as String, iv as String)))),
      inferenceBindings: json['inference_bindings'] == null ? const <InferenceBinding>[] : (json['inference_bindings'] as List<dynamic>).map<InferenceBinding>((dynamic e) => InferenceBinding.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      isRootPortfolio: json['is_root_portfolio'] as bool? ?? false,
      liveUrls: json['live_urls'] == null ? const <String>[] : (json['live_urls'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      maintenanceMode: json['maintenance_mode'] as bool? ?? false,
      mediaCatalogue: json['media_catalogue'] == null ? const <MediaAssetRef>[] : (json['media_catalogue'] as List<dynamic>).map<MediaAssetRef>((dynamic e) => MediaAssetRef.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      pages: json['pages'] == null ? const <PageSpec>[] : (json['pages'] as List<dynamic>).map<PageSpec>((dynamic e) => PageSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      publishedAt: DateTime.parse(json['published_at'] as String),
      ragIndexes: json['rag_indexes'] == null ? const <RagIndexConfig>[] : (json['rag_indexes'] as List<dynamic>).map<RagIndexConfig>((dynamic e) => RagIndexConfig.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      showThemeSelector: json['show_theme_selector'] as bool? ?? true,
      siteId: json['site_id'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      specId: json['spec_id'] as String,
      status: json['status'] == null ? SiteStatus.published : SiteStatus.fromJson(json['status'] as String),
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      visitorRateLimitPerMin: (json['visitor_rate_limit_per_min'] as num?)?.toInt() ?? 30,
      webConnectionId: json['web_connection_id'] as String?,
      webConnectionName: json['web_connection_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'available_styles': availableStyles.map((CustomStyleTheme e) => e.toJson()).toList(),
      'blueprint_id': blueprintId,
      'collections': collections.map((FirestoreCollectionSchema e) => e.toJson()).toList(),
      if (creationConnectionId case final v?) 'creation_connection_id': v,
      if (creationConnectionName case final v?) 'creation_connection_name': v,
      if (customDomain case final v?) 'custom_domain': v,
      if (decisionConnectionId case final v?) 'decision_connection_id': v,
      if (decisionConnectionName case final v?) 'decision_connection_name': v,
      'default_locale': defaultLocale.toJson(),
      'deployment_target': deploymentTarget.toJson(),
      'design_tokens': designTokens.toJson(),
      'export_config': exportConfig.toJson(),
      if (guardrailConnectionId case final v?) 'guardrail_connection_id': v,
      if (guardrailConnectionName case final v?) 'guardrail_connection_name': v,
      'i18n_dictionary': i18nDictionary,
      'inference_bindings': inferenceBindings.map((InferenceBinding e) => e.toJson()).toList(),
      'is_root_portfolio': isRootPortfolio,
      'live_urls': liveUrls,
      'maintenance_mode': maintenanceMode,
      'media_catalogue': mediaCatalogue.map((MediaAssetRef e) => e.toJson()).toList(),
      'pages': pages.map((PageSpec e) => e.toJson()).toList(),
      'published_at': publishedAt.toUtc().toIso8601String(),
      'rag_indexes': ragIndexes.map((RagIndexConfig e) => e.toJson()).toList(),
      'show_theme_selector': showThemeSelector,
      'site_id': siteId,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      'spec_id': specId,
      'status': status.toJson(),
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      'version': version,
      'visitor_rate_limit_per_min': visitorRateLimitPerMin,
      if (webConnectionId case final v?) 'web_connection_id': v,
      if (webConnectionName case final v?) 'web_connection_name': v,
    };
  }

  SiteSpec copyWith({
    List<CustomStyleTheme>? availableStyles,
    String? blueprintId,
    List<FirestoreCollectionSchema>? collections,
    Object? creationConnectionId = _unset,
    Object? creationConnectionName = _unset,
    Object? customDomain = _unset,
    Object? decisionConnectionId = _unset,
    Object? decisionConnectionName = _unset,
    LocaleCode? defaultLocale,
    DeploymentTarget? deploymentTarget,
    DesignTokens? designTokens,
    ExportConfig? exportConfig,
    Object? guardrailConnectionId = _unset,
    Object? guardrailConnectionName = _unset,
    Map<String, Map<String, String>>? i18nDictionary,
    List<InferenceBinding>? inferenceBindings,
    bool? isRootPortfolio,
    List<String>? liveUrls,
    bool? maintenanceMode,
    List<MediaAssetRef>? mediaCatalogue,
    List<PageSpec>? pages,
    DateTime? publishedAt,
    List<RagIndexConfig>? ragIndexes,
    bool? showThemeSelector,
    String? siteId,
    List<ContextSource>? sources,
    String? specId,
    SiteStatus? status,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
    int? version,
    int? visitorRateLimitPerMin,
    Object? webConnectionId = _unset,
    Object? webConnectionName = _unset,
  }) {
    return SiteSpec(
      availableStyles: availableStyles ?? this.availableStyles,
      blueprintId: blueprintId ?? this.blueprintId,
      collections: collections ?? this.collections,
      creationConnectionId: identical(creationConnectionId, _unset) ? this.creationConnectionId : creationConnectionId as String?,
      creationConnectionName: identical(creationConnectionName, _unset) ? this.creationConnectionName : creationConnectionName as String?,
      customDomain: identical(customDomain, _unset) ? this.customDomain : customDomain as String?,
      decisionConnectionId: identical(decisionConnectionId, _unset) ? this.decisionConnectionId : decisionConnectionId as String?,
      decisionConnectionName: identical(decisionConnectionName, _unset) ? this.decisionConnectionName : decisionConnectionName as String?,
      defaultLocale: defaultLocale ?? this.defaultLocale,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      designTokens: designTokens ?? this.designTokens,
      exportConfig: exportConfig ?? this.exportConfig,
      guardrailConnectionId: identical(guardrailConnectionId, _unset) ? this.guardrailConnectionId : guardrailConnectionId as String?,
      guardrailConnectionName: identical(guardrailConnectionName, _unset) ? this.guardrailConnectionName : guardrailConnectionName as String?,
      i18nDictionary: i18nDictionary ?? this.i18nDictionary,
      inferenceBindings: inferenceBindings ?? this.inferenceBindings,
      isRootPortfolio: isRootPortfolio ?? this.isRootPortfolio,
      liveUrls: liveUrls ?? this.liveUrls,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      mediaCatalogue: mediaCatalogue ?? this.mediaCatalogue,
      pages: pages ?? this.pages,
      publishedAt: publishedAt ?? this.publishedAt,
      ragIndexes: ragIndexes ?? this.ragIndexes,
      showThemeSelector: showThemeSelector ?? this.showThemeSelector,
      siteId: siteId ?? this.siteId,
      sources: sources ?? this.sources,
      specId: specId ?? this.specId,
      status: status ?? this.status,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      version: version ?? this.version,
      visitorRateLimitPerMin: visitorRateLimitPerMin ?? this.visitorRateLimitPerMin,
      webConnectionId: identical(webConnectionId, _unset) ? this.webConnectionId : webConnectionId as String?,
      webConnectionName: identical(webConnectionName, _unset) ? this.webConnectionName : webConnectionName as String?,
    );
  }
}

/// Result after updating site maintenance or root portfolio assignment.
class SiteStateUpdateResponse {
  const SiteStateUpdateResponse({
    this.cloudflareRepublished = false,
    this.previousRootSiteId,
    required this.siteSpec,
    required this.summary,
  });

  final bool cloudflareRepublished;
  final String? previousRootSiteId;
  final SiteSpec siteSpec;
  final SiteSummary summary;

  factory SiteStateUpdateResponse.fromJson(Map<String, dynamic> json) {
    return SiteStateUpdateResponse(
      cloudflareRepublished: json['cloudflare_republished'] as bool? ?? false,
      previousRootSiteId: json['previous_root_site_id'] as String?,
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      summary: SiteSummary.fromJson(Map<String, dynamic>.from(json['summary'] as Map<dynamic, dynamic>)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cloudflare_republished': cloudflareRepublished,
      if (previousRootSiteId case final v?) 'previous_root_site_id': v,
      'site_spec': siteSpec.toJson(),
      'summary': summary.toJson(),
    };
  }

  SiteStateUpdateResponse copyWith({
    bool? cloudflareRepublished,
    Object? previousRootSiteId = _unset,
    SiteSpec? siteSpec,
    SiteSummary? summary,
  }) {
    return SiteStateUpdateResponse(
      cloudflareRepublished: cloudflareRepublished ?? this.cloudflareRepublished,
      previousRootSiteId: identical(previousRootSiteId, _unset) ? this.previousRootSiteId : previousRootSiteId as String?,
      siteSpec: siteSpec ?? this.siteSpec,
      summary: summary ?? this.summary,
    );
  }
}

/// Compact site descriptor for Admin listings and MCP status queries.
class SiteSummary {
  const SiteSummary({
    this.blueprintId,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.estimatedMonthlyCostUsd = 0.0,
    this.isRootPortfolio = false,
    this.lastSyncedAt,
    this.liveUrls = const <String>[],
    this.maintenanceMode = false,
    this.publishedVersion,
    required this.siteId,
    required this.siteTitle,
    required this.status,
    required this.subdomain,
    required this.theme,
  });

  final String? blueprintId;
  final DeploymentTarget deploymentTarget;
  final double estimatedMonthlyCostUsd;
  final bool isRootPortfolio;
  final DateTime? lastSyncedAt;
  final List<String> liveUrls;
  final bool maintenanceMode;
  final int? publishedVersion;
  final String siteId;
  final String siteTitle;
  final SiteStatus status;
  final String subdomain;
  final StyleTheme theme;

  factory SiteSummary.fromJson(Map<String, dynamic> json) {
    return SiteSummary(
      blueprintId: json['blueprint_id'] as String?,
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      estimatedMonthlyCostUsd: (json['estimated_monthly_cost_usd'] as num?)?.toDouble() ?? 0.0,
      isRootPortfolio: json['is_root_portfolio'] as bool? ?? false,
      lastSyncedAt: json['last_synced_at'] == null ? null : DateTime.parse(json['last_synced_at'] as String),
      liveUrls: json['live_urls'] == null ? const <String>[] : (json['live_urls'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      maintenanceMode: json['maintenance_mode'] as bool? ?? false,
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
      if (blueprintId case final v?) 'blueprint_id': v,
      'deployment_target': deploymentTarget.toJson(),
      'estimated_monthly_cost_usd': estimatedMonthlyCostUsd,
      'is_root_portfolio': isRootPortfolio,
      if (lastSyncedAt case final v?) 'last_synced_at': v.toUtc().toIso8601String(),
      'live_urls': liveUrls,
      'maintenance_mode': maintenanceMode,
      if (publishedVersion case final v?) 'published_version': v,
      'site_id': siteId,
      'site_title': siteTitle,
      'status': status.toJson(),
      'subdomain': subdomain,
      'theme': theme.toJson(),
    };
  }

  SiteSummary copyWith({
    Object? blueprintId = _unset,
    DeploymentTarget? deploymentTarget,
    double? estimatedMonthlyCostUsd,
    bool? isRootPortfolio,
    Object? lastSyncedAt = _unset,
    List<String>? liveUrls,
    bool? maintenanceMode,
    Object? publishedVersion = _unset,
    String? siteId,
    String? siteTitle,
    SiteStatus? status,
    String? subdomain,
    StyleTheme? theme,
  }) {
    return SiteSummary(
      blueprintId: identical(blueprintId, _unset) ? this.blueprintId : blueprintId as String?,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      estimatedMonthlyCostUsd: estimatedMonthlyCostUsd ?? this.estimatedMonthlyCostUsd,
      isRootPortfolio: isRootPortfolio ?? this.isRootPortfolio,
      lastSyncedAt: identical(lastSyncedAt, _unset) ? this.lastSyncedAt : lastSyncedAt as DateTime?,
      liveUrls: liveUrls ?? this.liveUrls,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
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
    this.catalogItemsPreservedManual = 0,
    this.catalogItemsUpdated = 0,
    required this.checkedSources,
    required this.embeddingsRecomputed,
    this.newSpecVersion,
    required this.siteId,
    required this.skippedUnchanged,
    this.specRefreshed = false,
    required this.syncedAt,
    required this.updatedSources,
  });

  final int catalogItemsPreservedManual;
  final int catalogItemsUpdated;
  final int checkedSources;
  final int embeddingsRecomputed;
  final int? newSpecVersion;
  final String siteId;
  final int skippedUnchanged;
  final bool specRefreshed;
  final DateTime syncedAt;
  final int updatedSources;

  factory SyncSiteResponse.fromJson(Map<String, dynamic> json) {
    return SyncSiteResponse(
      catalogItemsPreservedManual: (json['catalog_items_preserved_manual'] as num?)?.toInt() ?? 0,
      catalogItemsUpdated: (json['catalog_items_updated'] as num?)?.toInt() ?? 0,
      checkedSources: (json['checked_sources'] as num).toInt(),
      embeddingsRecomputed: (json['embeddings_recomputed'] as num).toInt(),
      newSpecVersion: (json['new_spec_version'] as num?)?.toInt(),
      siteId: json['site_id'] as String,
      skippedUnchanged: (json['skipped_unchanged'] as num).toInt(),
      specRefreshed: json['spec_refreshed'] as bool? ?? false,
      syncedAt: DateTime.parse(json['synced_at'] as String),
      updatedSources: (json['updated_sources'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'catalog_items_preserved_manual': catalogItemsPreservedManual,
      'catalog_items_updated': catalogItemsUpdated,
      'checked_sources': checkedSources,
      'embeddings_recomputed': embeddingsRecomputed,
      if (newSpecVersion case final v?) 'new_spec_version': v,
      'site_id': siteId,
      'skipped_unchanged': skippedUnchanged,
      'spec_refreshed': specRefreshed,
      'synced_at': syncedAt.toUtc().toIso8601String(),
      'updated_sources': updatedSources,
    };
  }

  SyncSiteResponse copyWith({
    int? catalogItemsPreservedManual,
    int? catalogItemsUpdated,
    int? checkedSources,
    int? embeddingsRecomputed,
    Object? newSpecVersion = _unset,
    String? siteId,
    int? skippedUnchanged,
    bool? specRefreshed,
    DateTime? syncedAt,
    int? updatedSources,
  }) {
    return SyncSiteResponse(
      catalogItemsPreservedManual: catalogItemsPreservedManual ?? this.catalogItemsPreservedManual,
      catalogItemsUpdated: catalogItemsUpdated ?? this.catalogItemsUpdated,
      checkedSources: checkedSources ?? this.checkedSources,
      embeddingsRecomputed: embeddingsRecomputed ?? this.embeddingsRecomputed,
      newSpecVersion: identical(newSpecVersion, _unset) ? this.newSpecVersion : newSpecVersion as int?,
      siteId: siteId ?? this.siteId,
      skippedUnchanged: skippedUnchanged ?? this.skippedUnchanged,
      specRefreshed: specRefreshed ?? this.specRefreshed,
      syncedAt: syncedAt ?? this.syncedAt,
      updatedSources: updatedSources ?? this.updatedSources,
    );
  }
}

/// Replace or reorder the unified global context sources of a site.
class UpdateSiteSourcesRequest {
  const UpdateSiteSourcesRequest({
    this.sources = const <ContextSource>[],
  });

  final List<ContextSource> sources;

  factory UpdateSiteSourcesRequest.fromJson(Map<String, dynamic> json) {
    return UpdateSiteSourcesRequest(
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
    };
  }

  UpdateSiteSourcesRequest copyWith({
    List<ContextSource>? sources,
  }) {
    return UpdateSiteSourcesRequest(
      sources: sources ?? this.sources,
    );
  }
}

/// Toggle maintenance mode, root portfolio flag, or theme selector visibility.
class UpdateSiteStateRequest {
  const UpdateSiteStateRequest({
    this.isRootPortfolio,
    this.maintenanceMode,
    this.showThemeSelector,
  });

  final bool? isRootPortfolio;
  final bool? maintenanceMode;
  final bool? showThemeSelector;

  factory UpdateSiteStateRequest.fromJson(Map<String, dynamic> json) {
    return UpdateSiteStateRequest(
      isRootPortfolio: json['is_root_portfolio'] as bool?,
      maintenanceMode: json['maintenance_mode'] as bool?,
      showThemeSelector: json['show_theme_selector'] as bool?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (isRootPortfolio case final v?) 'is_root_portfolio': v,
      if (maintenanceMode case final v?) 'maintenance_mode': v,
      if (showThemeSelector case final v?) 'show_theme_selector': v,
    };
  }

  UpdateSiteStateRequest copyWith({
    Object? isRootPortfolio = _unset,
    Object? maintenanceMode = _unset,
    Object? showThemeSelector = _unset,
  }) {
    return UpdateSiteStateRequest(
      isRootPortfolio: identical(isRootPortfolio, _unset) ? this.isRootPortfolio : isRootPortfolio as bool?,
      maintenanceMode: identical(maintenanceMode, _unset) ? this.maintenanceMode : maintenanceMode as bool?,
      showThemeSelector: identical(showThemeSelector, _unset) ? this.showThemeSelector : showThemeSelector as bool?,
    );
  }
}

/// Create or update an individual catalog item (requires >= 1 populated field).
class UpsertCatalogItemRequest {
  const UpsertCatalogItemRequest({
    this.attributes = const <String, dynamic>{},
    this.collectionName = 'catalog',
    this.description,
    this.manuallyEdited = true,
    this.mediaAssetIds = const <String>[],
    this.summary,
    this.tags = const <String>[],
    this.title,
    this.url,
  });

  final Map<String, dynamic> attributes;
  final String collectionName;
  final String? description;
  final bool manuallyEdited;
  final List<String> mediaAssetIds;
  final String? summary;
  final List<String> tags;
  final String? title;
  final String? url;

  factory UpsertCatalogItemRequest.fromJson(Map<String, dynamic> json) {
    return UpsertCatalogItemRequest(
      attributes: json['attributes'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['attributes'] as Map<dynamic, dynamic>),
      collectionName: json['collection_name'] as String? ?? 'catalog',
      description: json['description'] as String?,
      manuallyEdited: json['manually_edited'] as bool? ?? true,
      mediaAssetIds: json['media_asset_ids'] == null ? const <String>[] : (json['media_asset_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      summary: json['summary'] as String?,
      tags: json['tags'] == null ? const <String>[] : (json['tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      title: json['title'] as String?,
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attributes': attributes,
      'collection_name': collectionName,
      if (description case final v?) 'description': v,
      'manually_edited': manuallyEdited,
      'media_asset_ids': mediaAssetIds,
      if (summary case final v?) 'summary': v,
      'tags': tags,
      if (title case final v?) 'title': v,
      if (url case final v?) 'url': v,
    };
  }

  UpsertCatalogItemRequest copyWith({
    Map<String, dynamic>? attributes,
    String? collectionName,
    Object? description = _unset,
    bool? manuallyEdited,
    List<String>? mediaAssetIds,
    Object? summary = _unset,
    List<String>? tags,
    Object? title = _unset,
    Object? url = _unset,
  }) {
    return UpsertCatalogItemRequest(
      attributes: attributes ?? this.attributes,
      collectionName: collectionName ?? this.collectionName,
      description: identical(description, _unset) ? this.description : description as String?,
      manuallyEdited: manuallyEdited ?? this.manuallyEdited,
      mediaAssetIds: mediaAssetIds ?? this.mediaAssetIds,
      summary: identical(summary, _unset) ? this.summary : summary as String?,
      tags: tags ?? this.tags,
      title: identical(title, _unset) ? this.title : title as String?,
      url: identical(url, _unset) ? this.url : url as String?,
    );
  }
}

/// Create or update an independent named connection for Creation, Webs, or Decisions.
class UpsertConnectionRequest {
  const UpsertConnectionRequest({
    this.apiKey,
    this.cloudflareAccountId,
    this.endpointUrl,
    this.expiresAt,
    this.gcpProjectId,
    this.gcpRegion,
    this.modelName = '',
    required this.name,
    required this.provider,
    this.reasoningEffort,
    required this.role,
  });

  final String? apiKey;
  final String? cloudflareAccountId;
  final String? endpointUrl;
  final DateTime? expiresAt;
  final String? gcpProjectId;
  final String? gcpRegion;
  final String modelName;
  final String name;
  final String provider;
  final ReasoningEffort? reasoningEffort;
  final ConnectionRole role;

  factory UpsertConnectionRequest.fromJson(Map<String, dynamic> json) {
    return UpsertConnectionRequest(
      apiKey: json['api_key'] as String?,
      cloudflareAccountId: json['cloudflare_account_id'] as String?,
      endpointUrl: json['endpoint_url'] as String?,
      expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at'] as String),
      gcpProjectId: json['gcp_project_id'] as String?,
      gcpRegion: json['gcp_region'] as String?,
      modelName: json['model_name'] as String? ?? '',
      name: json['name'] as String,
      provider: json['provider'] as String,
      reasoningEffort: json['reasoning_effort'] == null ? null : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      role: ConnectionRole.fromJson(json['role'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (apiKey case final v?) 'api_key': v,
      if (cloudflareAccountId case final v?) 'cloudflare_account_id': v,
      if (endpointUrl case final v?) 'endpoint_url': v,
      if (expiresAt case final v?) 'expires_at': v.toUtc().toIso8601String(),
      if (gcpProjectId case final v?) 'gcp_project_id': v,
      if (gcpRegion case final v?) 'gcp_region': v,
      'model_name': modelName,
      'name': name,
      'provider': provider,
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      'role': role.toJson(),
    };
  }

  UpsertConnectionRequest copyWith({
    Object? apiKey = _unset,
    Object? cloudflareAccountId = _unset,
    Object? endpointUrl = _unset,
    Object? expiresAt = _unset,
    Object? gcpProjectId = _unset,
    Object? gcpRegion = _unset,
    String? modelName,
    String? name,
    String? provider,
    Object? reasoningEffort = _unset,
    ConnectionRole? role,
  }) {
    return UpsertConnectionRequest(
      apiKey: identical(apiKey, _unset) ? this.apiKey : apiKey as String?,
      cloudflareAccountId: identical(cloudflareAccountId, _unset) ? this.cloudflareAccountId : cloudflareAccountId as String?,
      endpointUrl: identical(endpointUrl, _unset) ? this.endpointUrl : endpointUrl as String?,
      expiresAt: identical(expiresAt, _unset) ? this.expiresAt : expiresAt as DateTime?,
      gcpProjectId: identical(gcpProjectId, _unset) ? this.gcpProjectId : gcpProjectId as String?,
      gcpRegion: identical(gcpRegion, _unset) ? this.gcpRegion : gcpRegion as String?,
      modelName: modelName ?? this.modelName,
      name: name ?? this.name,
      provider: provider ?? this.provider,
      reasoningEffort: identical(reasoningEffort, _unset) ? this.reasoningEffort : reasoningEffort as ReasoningEffort?,
      role: role ?? this.role,
    );
  }
}

/// Write-only payload to encrypt and persist an API key with optional auto-expiration.
class UpsertSecretRequest {
  const UpsertSecretRequest({
    this.expiresAt,
    required this.secretKey,
    required this.secretValue,
    this.storageTarget = SecretStorageTarget.firestoreAes256Gcm,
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
      storageTarget: json['storage_target'] == null ? SecretStorageTarget.firestoreAes256Gcm : SecretStorageTarget.fromJson(json['storage_target'] as String),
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

/// Unified write-only payload for Telegram Bot Token and Chat ID.
class UpsertTelegramRequest {
  const UpsertTelegramRequest({
    this.botToken,
    this.chatId,
    this.expiresAt,
  });

  final String? botToken;
  final String? chatId;
  final DateTime? expiresAt;

  factory UpsertTelegramRequest.fromJson(Map<String, dynamic> json) {
    return UpsertTelegramRequest(
      botToken: json['bot_token'] as String?,
      chatId: json['chat_id'] as String?,
      expiresAt: json['expires_at'] == null ? null : DateTime.parse(json['expires_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (botToken case final v?) 'bot_token': v,
      if (chatId case final v?) 'chat_id': v,
      if (expiresAt case final v?) 'expires_at': v.toUtc().toIso8601String(),
    };
  }

  UpsertTelegramRequest copyWith({
    Object? botToken = _unset,
    Object? chatId = _unset,
    Object? expiresAt = _unset,
  }) {
    return UpsertTelegramRequest(
      botToken: identical(botToken, _unset) ? this.botToken : botToken as String?,
      chatId: identical(chatId, _unset) ? this.chatId : chatId as String?,
      expiresAt: identical(expiresAt, _unset) ? this.expiresAt : expiresAt as DateTime?,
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
      input: identical(input, _unset) ? this.input : input,
      loc: loc ?? this.loc,
      msg: msg ?? this.msg,
      type: type ?? this.type,
    );
  }
}

/// Unified runtime request from Astro React islands routed via Data Plane.
class VisitorAIActionRequest {
  const VisitorAIActionRequest({
    this.comparisonInputText,
    this.comparisonStructuredInputs = const <String, dynamic>{},
    this.decisionQuestions,
    this.filters = const <String, String>{},
    required this.inputText,
    this.locale = LocaleCode.es,
    this.structuredInputs = const <String, dynamic>{},
    required this.widgetId,
  });

  final String? comparisonInputText;
  final Map<String, dynamic> comparisonStructuredInputs;
  final List<DecisionQuestionSpec>? decisionQuestions;
  final Map<String, String> filters;
  final String inputText;
  final LocaleCode locale;
  final Map<String, dynamic> structuredInputs;
  final String widgetId;

  factory VisitorAIActionRequest.fromJson(Map<String, dynamic> json) {
    return VisitorAIActionRequest(
      comparisonInputText: json['comparison_input_text'] as String?,
      comparisonStructuredInputs: json['comparison_structured_inputs'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['comparison_structured_inputs'] as Map<dynamic, dynamic>),
      decisionQuestions: json['decision_questions'] == null ? null : (json['decision_questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      filters: json['filters'] == null ? const <String, String>{} : (json['filters'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      inputText: json['input_text'] as String,
      locale: json['locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['locale'] as String),
      structuredInputs: json['structured_inputs'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['structured_inputs'] as Map<dynamic, dynamic>),
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (comparisonInputText case final v?) 'comparison_input_text': v,
      'comparison_structured_inputs': comparisonStructuredInputs,
      if (decisionQuestions case final v?) 'decision_questions': v.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      'filters': filters,
      'input_text': inputText,
      'locale': locale.toJson(),
      'structured_inputs': structuredInputs,
      'widget_id': widgetId,
    };
  }

  VisitorAIActionRequest copyWith({
    Object? comparisonInputText = _unset,
    Map<String, dynamic>? comparisonStructuredInputs,
    Object? decisionQuestions = _unset,
    Map<String, String>? filters,
    String? inputText,
    LocaleCode? locale,
    Map<String, dynamic>? structuredInputs,
    String? widgetId,
  }) {
    return VisitorAIActionRequest(
      comparisonInputText: identical(comparisonInputText, _unset) ? this.comparisonInputText : comparisonInputText as String?,
      comparisonStructuredInputs: comparisonStructuredInputs ?? this.comparisonStructuredInputs,
      decisionQuestions: identical(decisionQuestions, _unset) ? this.decisionQuestions : decisionQuestions as List<DecisionQuestionSpec>?,
      filters: filters ?? this.filters,
      inputText: inputText ?? this.inputText,
      locale: locale ?? this.locale,
      structuredInputs: structuredInputs ?? this.structuredInputs,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Unified runtime response returned to Astro React islands.
class VisitorAIActionResponse {
  const VisitorAIActionResponse({
    this.cached = false,
    this.comparisonDecisionAnswers,
    this.comparisonWinner,
    this.decisionAnswers,
    required this.engineUsed,
    this.generatedText,
    this.inputTokens = 0,
    required this.latencyMs,
    this.latexSource,
    required this.modelUsed,
    this.outputTokens = 0,
    required this.providerUsed,
    this.ragMode,
    this.records,
    required this.siteId,
    required this.widgetId,
  });

  final bool cached;
  final Map<String, DecisionAnswerResult>? comparisonDecisionAnswers;
  final ComparisonWinner? comparisonWinner;
  final Map<String, DecisionAnswerResult>? decisionAnswers;
  final InferenceEngineType engineUsed;
  final String? generatedText;
  final int inputTokens;
  final double latencyMs;
  final String? latexSource;
  final String modelUsed;
  final int outputTokens;
  final String providerUsed;
  final RagMode? ragMode;
  final List<Map<String, dynamic>>? records;
  final String siteId;
  final String widgetId;

  factory VisitorAIActionResponse.fromJson(Map<String, dynamic> json) {
    return VisitorAIActionResponse(
      cached: json['cached'] as bool? ?? false,
      comparisonDecisionAnswers: json['comparison_decision_answers'] == null ? null : (json['comparison_decision_answers'] as Map<dynamic, dynamic>).map<String, DecisionAnswerResult>((dynamic k, dynamic v) => MapEntry<String, DecisionAnswerResult>(k as String, DecisionAnswerResult.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>)))),
      comparisonWinner: json['comparison_winner'] == null ? null : ComparisonWinner.fromJson(json['comparison_winner'] as String),
      decisionAnswers: json['decision_answers'] == null ? null : (json['decision_answers'] as Map<dynamic, dynamic>).map<String, DecisionAnswerResult>((dynamic k, dynamic v) => MapEntry<String, DecisionAnswerResult>(k as String, DecisionAnswerResult.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>)))),
      engineUsed: InferenceEngineType.fromJson(json['engine_used'] as String),
      generatedText: json['generated_text'] as String?,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num).toDouble(),
      latexSource: json['latex_source'] as String?,
      modelUsed: json['model_used'] as String,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      providerUsed: json['provider_used'] as String,
      ragMode: json['rag_mode'] == null ? null : RagMode.fromJson(json['rag_mode'] as String),
      records: json['records'] == null ? null : (json['records'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      siteId: json['site_id'] as String,
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cached': cached,
      if (comparisonDecisionAnswers case final v?) 'comparison_decision_answers': v.map<String, dynamic>((String k, DecisionAnswerResult item) => MapEntry<String, dynamic>(k, item.toJson())),
      if (comparisonWinner case final v?) 'comparison_winner': v.toJson(),
      if (decisionAnswers case final v?) 'decision_answers': v.map<String, dynamic>((String k, DecisionAnswerResult item) => MapEntry<String, dynamic>(k, item.toJson())),
      'engine_used': engineUsed.toJson(),
      if (generatedText case final v?) 'generated_text': v,
      'input_tokens': inputTokens,
      'latency_ms': latencyMs,
      if (latexSource case final v?) 'latex_source': v,
      'model_used': modelUsed,
      'output_tokens': outputTokens,
      'provider_used': providerUsed,
      if (ragMode case final v?) 'rag_mode': v.toJson(),
      if (records case final v?) 'records': v,
      'site_id': siteId,
      'widget_id': widgetId,
    };
  }

  VisitorAIActionResponse copyWith({
    bool? cached,
    Object? comparisonDecisionAnswers = _unset,
    Object? comparisonWinner = _unset,
    Object? decisionAnswers = _unset,
    InferenceEngineType? engineUsed,
    Object? generatedText = _unset,
    int? inputTokens,
    double? latencyMs,
    Object? latexSource = _unset,
    String? modelUsed,
    int? outputTokens,
    String? providerUsed,
    Object? ragMode = _unset,
    Object? records = _unset,
    String? siteId,
    String? widgetId,
  }) {
    return VisitorAIActionResponse(
      cached: cached ?? this.cached,
      comparisonDecisionAnswers: identical(comparisonDecisionAnswers, _unset) ? this.comparisonDecisionAnswers : comparisonDecisionAnswers as Map<String, DecisionAnswerResult>?,
      comparisonWinner: identical(comparisonWinner, _unset) ? this.comparisonWinner : comparisonWinner as ComparisonWinner?,
      decisionAnswers: identical(decisionAnswers, _unset) ? this.decisionAnswers : decisionAnswers as Map<String, DecisionAnswerResult>?,
      engineUsed: engineUsed ?? this.engineUsed,
      generatedText: identical(generatedText, _unset) ? this.generatedText : generatedText as String?,
      inputTokens: inputTokens ?? this.inputTokens,
      latencyMs: latencyMs ?? this.latencyMs,
      latexSource: identical(latexSource, _unset) ? this.latexSource : latexSource as String?,
      modelUsed: modelUsed ?? this.modelUsed,
      outputTokens: outputTokens ?? this.outputTokens,
      providerUsed: providerUsed ?? this.providerUsed,
      ragMode: identical(ragMode, _unset) ? this.ragMode : ragMode as RagMode?,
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
    this.evaluatorInputSchema,
    this.latexPdfMode = false,
    this.purposeInstructions = '',
    this.ragIndexId,
    this.ragMode = RagMode.markdownAssistant,
    required this.rationale,
    this.referenceSources = const <ContextSource>[],
    required this.storageStrategy,
    required this.titleEn,
    required this.titleEs,
    required this.widgetId,
    required this.widgetType,
  });

  final String bindingId;
  final String? collectionName;
  final InferenceEngineType engineType;
  final EvaluatorInputSchema? evaluatorInputSchema;
  final bool latexPdfMode;
  final String purposeInstructions;
  final String? ragIndexId;
  final RagMode ragMode;
  final String rationale;
  final List<ContextSource> referenceSources;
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
      evaluatorInputSchema: json['evaluator_input_schema'] == null ? null : EvaluatorInputSchema.fromJson(Map<String, dynamic>.from(json['evaluator_input_schema'] as Map<dynamic, dynamic>)),
      latexPdfMode: json['latex_pdf_mode'] as bool? ?? false,
      purposeInstructions: json['purpose_instructions'] as String? ?? '',
      ragIndexId: json['rag_index_id'] as String?,
      ragMode: json['rag_mode'] == null ? RagMode.markdownAssistant : RagMode.fromJson(json['rag_mode'] as String),
      rationale: json['rationale'] as String,
      referenceSources: json['reference_sources'] == null ? const <ContextSource>[] : (json['reference_sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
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
      if (evaluatorInputSchema case final v?) 'evaluator_input_schema': v.toJson(),
      'latex_pdf_mode': latexPdfMode,
      'purpose_instructions': purposeInstructions,
      if (ragIndexId case final v?) 'rag_index_id': v,
      'rag_mode': ragMode.toJson(),
      'rationale': rationale,
      'reference_sources': referenceSources.map((ContextSource e) => e.toJson()).toList(),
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
    Object? evaluatorInputSchema = _unset,
    bool? latexPdfMode,
    String? purposeInstructions,
    Object? ragIndexId = _unset,
    RagMode? ragMode,
    String? rationale,
    List<ContextSource>? referenceSources,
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
      evaluatorInputSchema: identical(evaluatorInputSchema, _unset) ? this.evaluatorInputSchema : evaluatorInputSchema as EvaluatorInputSchema?,
      latexPdfMode: latexPdfMode ?? this.latexPdfMode,
      purposeInstructions: purposeInstructions ?? this.purposeInstructions,
      ragIndexId: identical(ragIndexId, _unset) ? this.ragIndexId : ragIndexId as String?,
      ragMode: ragMode ?? this.ragMode,
      rationale: rationale ?? this.rationale,
      referenceSources: referenceSources ?? this.referenceSources,
      storageStrategy: storageStrategy ?? this.storageStrategy,
      titleEn: titleEn ?? this.titleEn,
      titleEs: titleEs ?? this.titleEs,
      widgetId: widgetId ?? this.widgetId,
      widgetType: widgetType ?? this.widgetType,
    );
  }
}
