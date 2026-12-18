// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated deterministically from backend/openapi.json (OpenAPI 3.1.0).
//
// Keep 1:1 parity with FastAPI / Pydantic v2 schemas via:
//   python backend/scripts/generate_dart_models.py
//   dart run tool/generate_openapi_models.dart

const Object _unset = Object();

/// Catalog item columns eligible for column-selective batch AI generation.
enum CatalogGeneratableField {
  title('title'),
  category('category'),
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

/// Item authoring mode inside a unified Catalog section.
enum CatalogMode {
  manual('manual'),
  aiAuto('ai_auto');

  const CatalogMode(this.value);
  final String value;

  String toJson() => value;

  static CatalogMode fromJson(String raw) {
    for (final CatalogMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'CatalogMode', 'Unknown CatalogMode value: $raw');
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

/// Color scheme polarity for generated theme tokens.
enum ColorSchemeMode {
  light('light'),
  dark('dark');

  const ColorSchemeMode(this.value);
  final String value;

  String toJson() => value;

  static ColorSchemeMode fromJson(String raw) {
    for (final ColorSchemeMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'ColorSchemeMode', 'Unknown ColorSchemeMode value: $raw');
  }
}

/// Outcome of a parallel Option A vs Option B System 1 comparison.
enum ComparisonWinner {
  a('A'),
  b('B'),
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

/// Semantic presentation role for each System 1 decision criterion.
enum DecisionCriterionRole {
  component('component'),
  alert('alert'),
  verdict('verdict');

  const DecisionCriterionRole(this.value);
  final String value;

  String toJson() => value;

  static DecisionCriterionRole fromJson(String raw) {
    for (final DecisionCriterionRole item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'DecisionCriterionRole', 'Unknown DecisionCriterionRole value: $raw');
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

/// Desktop multi-section arrangement mode for public websites.
enum DesktopLayoutMode {
  verticalGrids('vertical_grids'),
  horizontalSplit('horizontal_split'),
  horizontalTabs('horizontal_tabs');

  const DesktopLayoutMode(this.value);
  final String value;

  String toJson() => value;

  static DesktopLayoutMode fromJson(String raw) {
    for (final DesktopLayoutMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'DesktopLayoutMode', 'Unknown DesktopLayoutMode value: $raw');
  }
}

/// Review lifecycle status for MCP / agentic site edit proposals.
enum EditProposalStatus {
  pending('pending'),
  approved('approved'),
  rejected('rejected');

  const EditProposalStatus(this.value);
  final String value;

  String toJson() => value;

  static EditProposalStatus fromJson(String raw) {
    for (final EditProposalStatus item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'EditProposalStatus', 'Unknown EditProposalStatus value: $raw');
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

/// Behavior when the optional System 1 task-scope classifier fails or errors.
enum GuardrailFailurePolicy {
  failOpen('fail_open'),
  failClosed('fail_closed');

  const GuardrailFailurePolicy(this.value);
  final String value;

  String toJson() => value;

  static GuardrailFailurePolicy fromJson(String raw) {
    for (final GuardrailFailurePolicy item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'GuardrailFailurePolicy', 'Unknown GuardrailFailurePolicy value: $raw');
  }
}

/// Typed SSE trace events emitted during multi-step LLM harness execution.
enum HarnessEventKind {
  runStarted('run_started'),
  stepStarted('step_started'),
  thinking('thinking'),
  toolCall('tool_call'),
  toolResult('tool_result'),
  checkpointSaved('checkpoint_saved'),
  repairAttempt('repair_attempt'),
  heartbeat('heartbeat'),
  handoff('handoff'),
  warning('warning'),
  error('error'),
  runCompleted('run_completed');

  const HarnessEventKind(this.value);
  final String value;

  String toJson() => value;

  static HarnessEventKind fromJson(String raw) {
    for (final HarnessEventKind item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'HarnessEventKind', 'Unknown HarnessEventKind value: $raw');
  }
}

/// Execution mode for the unified agentic harness when a site already exists.
enum HarnessRunMode {
  auto('auto'),
  iterate('iterate'),
  regenerate('regenerate');

  const HarnessRunMode(this.value);
  final String value;

  String toJson() => value;

  static HarnessRunMode fromJson(String raw) {
    for (final HarnessRunMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'HarnessRunMode', 'Unknown HarnessRunMode value: $raw');
  }
}

/// Execution lifecycle state for an agentic generation run.
enum HarnessRunStatus {
  running('running'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled'),
  interrupted('interrupted');

  const HarnessRunStatus(this.value);
  final String value;

  String toJson() => value;

  static HarnessRunStatus fromJson(String raw) {
    for (final HarnessRunStatus item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'HarnessRunStatus', 'Unknown HarnessRunStatus value: $raw');
  }
}

/// Modular on-demand Harness v3 skills injected into specialized Workers.
enum HarnessSkillId {
  modernUiWeb('modern-ui-web'),
  system1Rubric('system1-rubric'),
  latexCv('latex-cv'),
  catalogMultimodal('catalog-multimodal');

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

/// Vertical spacing and section density preset for public websites.
enum LayoutDensityMode {
  compact('compact'),
  balanced('balanced'),
  editorial('editorial');

  const LayoutDensityMode(this.value);
  final String value;

  String toJson() => value;

  static LayoutDensityMode fromJson(String raw) {
    for (final LayoutDensityMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'LayoutDensityMode', 'Unknown LayoutDensityMode value: $raw');
  }
}

/// Maximum desktop container width preset for public websites.
enum LayoutWidthMode {
  standard('standard'),
  wide('wide'),
  ultrawide('ultrawide');

  const LayoutWidthMode(this.value);
  final String value;

  String toJson() => value;

  static LayoutWidthMode fromJson(String raw) {
    for (final LayoutWidthMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'LayoutWidthMode', 'Unknown LayoutWidthMode value: $raw');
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

/// Rendered page block kinds for hybrid free-form HTML + special React slots.
enum PageBlockKind {
  freeHtml('free_html'),
  specialSlot('special_slot'),
  sandboxIframe('sandbox_iframe');

  const PageBlockKind(this.value);
  final String value;

  String toJson() => value;

  static PageBlockKind fromJson(String raw) {
    for (final PageBlockKind item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'PageBlockKind', 'Unknown PageBlockKind value: $raw');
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

/// Presentation mode for RAG widgets (rich Markdown assistant vs LaTeX WASM PDF).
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

/// Repeatable special section types in the unified v3 studio editor.
enum SpecialSectionKind {
  catalog('catalog'),
  evaluator('evaluator'),
  rag('rag'),
  syncSources('sync_sources');

  const SpecialSectionKind(this.value);
  final String value;

  String toJson() => value;

  static SpecialSectionKind fromJson(String raw) {
    for (final SpecialSectionKind item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SpecialSectionKind', 'Unknown SpecialSectionKind value: $raw');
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

/// Curated visual design token presets for Astro + React output.
enum StyleTheme {
  minimal('minimal'),
  terminal('terminal'),
  bento('bento'),
  brutalist('brutalist'),
  obsidian('obsidian'),
  editorial('editorial'),
  swiss('swiss'),
  nordic('nordic'),
  showcase('showcase');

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

/// Automatic surgical patch schedule for Sync Sources sections.
enum SyncInterval {
  manual('manual'),
  v6h('6h'),
  v12h('12h'),
  v24h('24h'),
  v7d('7d');

  const SyncInterval(this.value);
  final String value;

  String toJson() => value;

  static SyncInterval fromJson(String raw) {
    for (final SyncInterval item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'SyncInterval', 'Unknown SyncInterval value: $raw');
  }
}

/// Unified event types tracked across Cloud Logging and Monitor.
enum TelemetryEventType {
  pageview('pageview'),
  download('download'),
  aiAction('ai_action'),
  guardrailBlocked('guardrail_blocked'),
  rateLimited('rate_limited'),
  providerError('provider_error');

  const TelemetryEventType(this.value);
  final String value;

  String toJson() => value;

  static TelemetryEventType fromJson(String raw) {
    for (final TelemetryEventType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'TelemetryEventType', 'Unknown TelemetryEventType value: $raw');
  }
}

/// Client-side visitor beacon event types accepted by /sites/{id}/events.
enum VisitorEventType {
  pageview('pageview'),
  download('download');

  const VisitorEventType(this.value);
  final String value;

  String toJson() => value;

  static VisitorEventType fromJson(String raw) {
    for (final VisitorEventType item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'VisitorEventType', 'Unknown VisitorEventType value: $raw');
  }
}

/// How curated React Bits visual effects are applied during site generation.
enum VisualEffectsMode {
  off('off'),
  auto('auto'),
  custom('custom');

  const VisualEffectsMode(this.value);
  final String value;

  String toJson() => value;

  static VisualEffectsMode fromJson(String raw) {
    for (final VisualEffectsMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'VisualEffectsMode', 'Unknown VisualEffectsMode value: $raw');
  }
}

/// Retrieval mode for shared live web context submodules.
enum WebSourceMode {
  urlFetch('url_fetch'),
  webSearch('web_search');

  const WebSourceMode(this.value);
  final String value;

  String toJson() => value;

  static WebSourceMode fromJson(String raw) {
    for (final WebSourceMode item in values) {
      if (item.value == raw) {
        return item;
      }
    }
    throw ArgumentError.value(raw, 'WebSourceMode', 'Unknown WebSourceMode value: $raw');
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
    if (lower.contains('qwen3') || lower.contains('thinking')) {
      return const <ReasoningEffort>[
        ReasoningEffort.minimal,
        ReasoningEffort.low,
        ReasoningEffort.medium,
        ReasoningEffort.high,
      ];
    }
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
    this.controlPlaneStreamInactivityTimeoutSeconds = 180.0,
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
    this.enabledThemes = const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist, StyleTheme.obsidian, StyleTheme.editorial, StyleTheme.swiss, StyleTheme.nordic, StyleTheme.showcase],
    this.gcpLogsExplorerUrl = '',
    this.grafanaDashboardUrl = '',
    this.harnessMaxDurationSeconds = 1200,
    this.harnessMaxOutputTokens = 16384,
    this.harnessMaxRepairAttempts = 2,
    this.harnessMaxTotalTokens = 180000,
    this.harnessStreamSliceMaxSeconds = 480,
    this.jevApiUrl = '',
    this.legalContactEmail = '',
    this.legalOwnerName = '',
    this.notifyTelegramOnAiAction = false,
    this.notifyTelegramOnDownload = true,
    this.notifyTelegramOnGuardrail = true,
    this.ollamaBaseUrl = '',
    this.ollamaDefaultModel = '',
    this.requestTimeoutSeconds = 50.0,
    this.telegramAlertCooldownSeconds = 120,
    this.useVertexAi = false,
  });

  final String byokDefaultModel;
  final String byokOpenaiBaseUrl;
  final double controlPlaneStreamInactivityTimeoutSeconds;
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
  final String gcpLogsExplorerUrl;
  final String grafanaDashboardUrl;
  final int harnessMaxDurationSeconds;
  final int? harnessMaxOutputTokens;
  final int harnessMaxRepairAttempts;
  final int harnessMaxTotalTokens;
  final int harnessStreamSliceMaxSeconds;
  final String jevApiUrl;
  final String legalContactEmail;
  final String legalOwnerName;
  final bool notifyTelegramOnAiAction;
  final bool notifyTelegramOnDownload;
  final bool notifyTelegramOnGuardrail;
  final String ollamaBaseUrl;
  final String ollamaDefaultModel;
  final double requestTimeoutSeconds;
  final int telegramAlertCooldownSeconds;
  final bool useVertexAi;

  factory AdminSettingsPayload.fromJson(Map<String, dynamic> json) {
    return AdminSettingsPayload(
      byokDefaultModel: json['byok_default_model'] as String? ?? '',
      byokOpenaiBaseUrl: json['byok_openai_base_url'] as String? ?? '',
      controlPlaneStreamInactivityTimeoutSeconds: (json['control_plane_stream_inactivity_timeout_seconds'] as num?)?.toDouble() ?? 180.0,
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
      enabledThemes: json['enabled_themes'] == null ? const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist, StyleTheme.obsidian, StyleTheme.editorial, StyleTheme.swiss, StyleTheme.nordic, StyleTheme.showcase] : (json['enabled_themes'] as List<dynamic>).map<StyleTheme>((dynamic e) => StyleTheme.fromJson(e as String)).toList(),
      gcpLogsExplorerUrl: json['gcp_logs_explorer_url'] as String? ?? '',
      grafanaDashboardUrl: json['grafana_dashboard_url'] as String? ?? '',
      harnessMaxDurationSeconds: (json['harness_max_duration_seconds'] as num?)?.toInt() ?? 1200,
      harnessMaxOutputTokens: (json['harness_max_output_tokens'] as num?)?.toInt(),
      harnessMaxRepairAttempts: (json['harness_max_repair_attempts'] as num?)?.toInt() ?? 2,
      harnessMaxTotalTokens: (json['harness_max_total_tokens'] as num?)?.toInt() ?? 180000,
      harnessStreamSliceMaxSeconds: (json['harness_stream_slice_max_seconds'] as num?)?.toInt() ?? 480,
      jevApiUrl: json['jev_api_url'] as String? ?? '',
      legalContactEmail: json['legal_contact_email'] as String? ?? '',
      legalOwnerName: json['legal_owner_name'] as String? ?? '',
      notifyTelegramOnAiAction: json['notify_telegram_on_ai_action'] as bool? ?? false,
      notifyTelegramOnDownload: json['notify_telegram_on_download'] as bool? ?? true,
      notifyTelegramOnGuardrail: json['notify_telegram_on_guardrail'] as bool? ?? true,
      ollamaBaseUrl: json['ollama_base_url'] as String? ?? '',
      ollamaDefaultModel: json['ollama_default_model'] as String? ?? '',
      requestTimeoutSeconds: (json['request_timeout_seconds'] as num?)?.toDouble() ?? 50.0,
      telegramAlertCooldownSeconds: (json['telegram_alert_cooldown_seconds'] as num?)?.toInt() ?? 120,
      useVertexAi: json['use_vertex_ai'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'byok_default_model': byokDefaultModel,
      'byok_openai_base_url': byokOpenaiBaseUrl,
      'control_plane_stream_inactivity_timeout_seconds': controlPlaneStreamInactivityTimeoutSeconds,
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
      'gcp_logs_explorer_url': gcpLogsExplorerUrl,
      'grafana_dashboard_url': grafanaDashboardUrl,
      'harness_max_duration_seconds': harnessMaxDurationSeconds,
      if (harnessMaxOutputTokens case final v?) 'harness_max_output_tokens': v,
      'harness_max_repair_attempts': harnessMaxRepairAttempts,
      'harness_max_total_tokens': harnessMaxTotalTokens,
      'harness_stream_slice_max_seconds': harnessStreamSliceMaxSeconds,
      'jev_api_url': jevApiUrl,
      'legal_contact_email': legalContactEmail,
      'legal_owner_name': legalOwnerName,
      'notify_telegram_on_ai_action': notifyTelegramOnAiAction,
      'notify_telegram_on_download': notifyTelegramOnDownload,
      'notify_telegram_on_guardrail': notifyTelegramOnGuardrail,
      'ollama_base_url': ollamaBaseUrl,
      'ollama_default_model': ollamaDefaultModel,
      'request_timeout_seconds': requestTimeoutSeconds,
      'telegram_alert_cooldown_seconds': telegramAlertCooldownSeconds,
      'use_vertex_ai': useVertexAi,
    };
  }

  AdminSettingsPayload copyWith({
    String? byokDefaultModel,
    String? byokOpenaiBaseUrl,
    double? controlPlaneStreamInactivityTimeoutSeconds,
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
    String? gcpLogsExplorerUrl,
    String? grafanaDashboardUrl,
    int? harnessMaxDurationSeconds,
    Object? harnessMaxOutputTokens = _unset,
    int? harnessMaxRepairAttempts,
    int? harnessMaxTotalTokens,
    int? harnessStreamSliceMaxSeconds,
    String? jevApiUrl,
    String? legalContactEmail,
    String? legalOwnerName,
    bool? notifyTelegramOnAiAction,
    bool? notifyTelegramOnDownload,
    bool? notifyTelegramOnGuardrail,
    String? ollamaBaseUrl,
    String? ollamaDefaultModel,
    double? requestTimeoutSeconds,
    int? telegramAlertCooldownSeconds,
    bool? useVertexAi,
  }) {
    return AdminSettingsPayload(
      byokDefaultModel: byokDefaultModel ?? this.byokDefaultModel,
      byokOpenaiBaseUrl: byokOpenaiBaseUrl ?? this.byokOpenaiBaseUrl,
      controlPlaneStreamInactivityTimeoutSeconds: controlPlaneStreamInactivityTimeoutSeconds ?? this.controlPlaneStreamInactivityTimeoutSeconds,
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
      gcpLogsExplorerUrl: gcpLogsExplorerUrl ?? this.gcpLogsExplorerUrl,
      grafanaDashboardUrl: grafanaDashboardUrl ?? this.grafanaDashboardUrl,
      harnessMaxDurationSeconds: harnessMaxDurationSeconds ?? this.harnessMaxDurationSeconds,
      harnessMaxOutputTokens: identical(harnessMaxOutputTokens, _unset) ? this.harnessMaxOutputTokens : harnessMaxOutputTokens as int?,
      harnessMaxRepairAttempts: harnessMaxRepairAttempts ?? this.harnessMaxRepairAttempts,
      harnessMaxTotalTokens: harnessMaxTotalTokens ?? this.harnessMaxTotalTokens,
      harnessStreamSliceMaxSeconds: harnessStreamSliceMaxSeconds ?? this.harnessStreamSliceMaxSeconds,
      jevApiUrl: jevApiUrl ?? this.jevApiUrl,
      legalContactEmail: legalContactEmail ?? this.legalContactEmail,
      legalOwnerName: legalOwnerName ?? this.legalOwnerName,
      notifyTelegramOnAiAction: notifyTelegramOnAiAction ?? this.notifyTelegramOnAiAction,
      notifyTelegramOnDownload: notifyTelegramOnDownload ?? this.notifyTelegramOnDownload,
      notifyTelegramOnGuardrail: notifyTelegramOnGuardrail ?? this.notifyTelegramOnGuardrail,
      ollamaBaseUrl: ollamaBaseUrl ?? this.ollamaBaseUrl,
      ollamaDefaultModel: ollamaDefaultModel ?? this.ollamaDefaultModel,
      requestTimeoutSeconds: requestTimeoutSeconds ?? this.requestTimeoutSeconds,
      telegramAlertCooldownSeconds: telegramAlertCooldownSeconds ?? this.telegramAlertCooldownSeconds,
      useVertexAi: useVertexAi ?? this.useVertexAi,
    );
  }
}

/// Complete Control Plane configuration, named connections, secret statuses, and readiness.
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

/// Apply non-generative updates directly to a published site at 0 tokens.
class ApplyConfigNoAiRequest {
  const ApplyConfigNoAiRequest({
    required this.blueprint,
    this.customDomain,
  });

  final SiteBlueprint blueprint;
  final String? customDomain;

  factory ApplyConfigNoAiRequest.fromJson(Map<String, dynamic> json) {
    return ApplyConfigNoAiRequest(
      blueprint: SiteBlueprint.fromJson(Map<String, dynamic>.from(json['blueprint'] as Map<dynamic, dynamic>)),
      customDomain: json['custom_domain'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint': blueprint.toJson(),
      if (customDomain case final v?) 'custom_domain': v,
    };
  }

  ApplyConfigNoAiRequest copyWith({
    SiteBlueprint? blueprint,
    Object? customDomain = _unset,
  }) {
    return ApplyConfigNoAiRequest(
      blueprint: blueprint ?? this.blueprint,
      customDomain: identical(customDomain, _unset) ? this.customDomain : customDomain as String?,
    );
  }
}

/// Result after updating a published SiteSpec at 0 tokens without AI regeneration.
class ApplyConfigNoAiResponse {
  const ApplyConfigNoAiResponse({
    required this.blueprint,
    this.collectionsUpdated = const <String>[],
    required this.siteSpec,
    required this.version,
  });

  final SiteBlueprint blueprint;
  final List<String> collectionsUpdated;
  final SiteSpec siteSpec;
  final int version;

  factory ApplyConfigNoAiResponse.fromJson(Map<String, dynamic> json) {
    return ApplyConfigNoAiResponse(
      blueprint: SiteBlueprint.fromJson(Map<String, dynamic>.from(json['blueprint'] as Map<dynamic, dynamic>)),
      collectionsUpdated: json['collections_updated'] == null ? const <String>[] : (json['collections_updated'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      version: (json['version'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint': blueprint.toJson(),
      'collections_updated': collectionsUpdated,
      'site_spec': siteSpec.toJson(),
      'version': version,
    };
  }

  ApplyConfigNoAiResponse copyWith({
    SiteBlueprint? blueprint,
    List<String>? collectionsUpdated,
    SiteSpec? siteSpec,
    int? version,
  }) {
    return ApplyConfigNoAiResponse(
      blueprint: blueprint ?? this.blueprint,
      collectionsUpdated: collectionsUpdated ?? this.collectionsUpdated,
      siteSpec: siteSpec ?? this.siteSpec,
      version: version ?? this.version,
    );
  }
}

/// Result after manually approving and publishing a staged edit proposal.
class ApproveSiteEditProposalResponse {
  const ApproveSiteEditProposalResponse({
    this.catalogDeletesApplied = 0,
    this.catalogUpsertsApplied = 0,
    required this.proposal,
    required this.siteSpec,
    this.warnings = const <String>[],
  });

  final int catalogDeletesApplied;
  final int catalogUpsertsApplied;
  final SiteEditProposal proposal;
  final SiteSpec siteSpec;
  final List<String> warnings;

  factory ApproveSiteEditProposalResponse.fromJson(Map<String, dynamic> json) {
    return ApproveSiteEditProposalResponse(
      catalogDeletesApplied: (json['catalog_deletes_applied'] as num?)?.toInt() ?? 0,
      catalogUpsertsApplied: (json['catalog_upserts_applied'] as num?)?.toInt() ?? 0,
      proposal: SiteEditProposal.fromJson(Map<String, dynamic>.from(json['proposal'] as Map<dynamic, dynamic>)),
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      warnings: json['warnings'] == null ? const <String>[] : (json['warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'catalog_deletes_applied': catalogDeletesApplied,
      'catalog_upserts_applied': catalogUpsertsApplied,
      'proposal': proposal.toJson(),
      'site_spec': siteSpec.toJson(),
      'warnings': warnings,
    };
  }

  ApproveSiteEditProposalResponse copyWith({
    int? catalogDeletesApplied,
    int? catalogUpsertsApplied,
    SiteEditProposal? proposal,
    SiteSpec? siteSpec,
    List<String>? warnings,
  }) {
    return ApproveSiteEditProposalResponse(
      catalogDeletesApplied: catalogDeletesApplied ?? this.catalogDeletesApplied,
      catalogUpsertsApplied: catalogUpsertsApplied ?? this.catalogUpsertsApplied,
      proposal: proposal ?? this.proposal,
      siteSpec: siteSpec ?? this.siteSpec,
      warnings: warnings ?? this.warnings,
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

/// Confirmation payload after requesting cancellation of an active harness run.
class CancelRunResponse {
  const CancelRunResponse({
    this.message = 'Cancellation requested.',
    required this.runId,
    required this.status,
  });

  final String message;
  final String runId;
  final HarnessRunStatus status;

  factory CancelRunResponse.fromJson(Map<String, dynamic> json) {
    return CancelRunResponse(
      message: json['message'] as String? ?? 'Cancellation requested.',
      runId: json['run_id'] as String,
      status: HarnessRunStatus.fromJson(json['status'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'message': message,
      'run_id': runId,
      'status': status.toJson(),
    };
  }

  CancelRunResponse copyWith({
    String? message,
    String? runId,
    HarnessRunStatus? status,
  }) {
    return CancelRunResponse(
      message: message ?? this.message,
      runId: runId ?? this.runId,
      status: status ?? this.status,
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

/// Single before/after column diff proposed by batch AI catalog enrichment.
class CatalogBatchFieldDiff {
  const CatalogBatchFieldDiff({
    this.afterValue = '',
    this.beforeValue = '',
    required this.field,
    this.isNewItem = false,
    required this.itemId,
    required this.itemLabel,
  });

  final String afterValue;
  final String beforeValue;
  final CatalogGeneratableField field;
  final bool isNewItem;
  final String itemId;
  final String itemLabel;

  factory CatalogBatchFieldDiff.fromJson(Map<String, dynamic> json) {
    return CatalogBatchFieldDiff(
      afterValue: json['after_value'] as String? ?? '',
      beforeValue: json['before_value'] as String? ?? '',
      field: CatalogGeneratableField.fromJson(json['field'] as String),
      isNewItem: json['is_new_item'] as bool? ?? false,
      itemId: json['item_id'] as String,
      itemLabel: json['item_label'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'after_value': afterValue,
      'before_value': beforeValue,
      'field': field.toJson(),
      'is_new_item': isNewItem,
      'item_id': itemId,
      'item_label': itemLabel,
    };
  }

  CatalogBatchFieldDiff copyWith({
    String? afterValue,
    String? beforeValue,
    CatalogGeneratableField? field,
    bool? isNewItem,
    String? itemId,
    String? itemLabel,
  }) {
    return CatalogBatchFieldDiff(
      afterValue: afterValue ?? this.afterValue,
      beforeValue: beforeValue ?? this.beforeValue,
      field: field ?? this.field,
      isNewItem: isNewItem ?? this.isNewItem,
      itemId: itemId ?? this.itemId,
      itemLabel: itemLabel ?? this.itemLabel,
    );
  }
}

/// Batch AI enrichment request targeting selected columns of catalog items.
class CatalogBatchGenerateRequest {
  const CatalogBatchGenerateRequest({
    this.allowNewItems = false,
    this.allowedCategories = const <String>[],
    this.allowedTags = const <String>[],
    this.collectionName,
    this.dryRun = false,
    this.instructions = '',
    this.itemIds = const <String>[],
    this.locale = LocaleCode.es,
    this.newItemsCount = 3,
    this.onlyEmptyFields = true,
    required this.targetColumns,
  });

  final bool allowNewItems;
  final List<String> allowedCategories;
  final List<String> allowedTags;
  final String? collectionName;
  final bool dryRun;
  final String instructions;
  final List<String> itemIds;
  final LocaleCode locale;
  final int newItemsCount;
  final bool onlyEmptyFields;
  final List<CatalogGeneratableField> targetColumns;

  factory CatalogBatchGenerateRequest.fromJson(Map<String, dynamic> json) {
    return CatalogBatchGenerateRequest(
      allowNewItems: json['allow_new_items'] as bool? ?? false,
      allowedCategories: json['allowed_categories'] == null ? const <String>[] : (json['allowed_categories'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      allowedTags: json['allowed_tags'] == null ? const <String>[] : (json['allowed_tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      collectionName: json['collection_name'] as String?,
      dryRun: json['dry_run'] as bool? ?? false,
      instructions: json['instructions'] as String? ?? '',
      itemIds: json['item_ids'] == null ? const <String>[] : (json['item_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      locale: json['locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['locale'] as String),
      newItemsCount: (json['new_items_count'] as num?)?.toInt() ?? 3,
      onlyEmptyFields: json['only_empty_fields'] as bool? ?? true,
      targetColumns: (json['target_columns'] as List<dynamic>).map<CatalogGeneratableField>((dynamic e) => CatalogGeneratableField.fromJson(e as String)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'allow_new_items': allowNewItems,
      'allowed_categories': allowedCategories,
      'allowed_tags': allowedTags,
      if (collectionName case final v?) 'collection_name': v,
      'dry_run': dryRun,
      'instructions': instructions,
      'item_ids': itemIds,
      'locale': locale.toJson(),
      'new_items_count': newItemsCount,
      'only_empty_fields': onlyEmptyFields,
      'target_columns': targetColumns.map((CatalogGeneratableField e) => e.toJson()).toList(),
    };
  }

  CatalogBatchGenerateRequest copyWith({
    bool? allowNewItems,
    List<String>? allowedCategories,
    List<String>? allowedTags,
    Object? collectionName = _unset,
    bool? dryRun,
    String? instructions,
    List<String>? itemIds,
    LocaleCode? locale,
    int? newItemsCount,
    bool? onlyEmptyFields,
    List<CatalogGeneratableField>? targetColumns,
  }) {
    return CatalogBatchGenerateRequest(
      allowNewItems: allowNewItems ?? this.allowNewItems,
      allowedCategories: allowedCategories ?? this.allowedCategories,
      allowedTags: allowedTags ?? this.allowedTags,
      collectionName: identical(collectionName, _unset) ? this.collectionName : collectionName as String?,
      dryRun: dryRun ?? this.dryRun,
      instructions: instructions ?? this.instructions,
      itemIds: itemIds ?? this.itemIds,
      locale: locale ?? this.locale,
      newItemsCount: newItemsCount ?? this.newItemsCount,
      onlyEmptyFields: onlyEmptyFields ?? this.onlyEmptyFields,
      targetColumns: targetColumns ?? this.targetColumns,
    );
  }
}

/// Result of multimodal + System 1 batch catalog column enrichment.
class CatalogBatchGenerateResponse {
  const CatalogBatchGenerateResponse({
    this.changes = const <CatalogBatchFieldDiff>[],
    required this.collectionName,
    this.createdItems = const <CatalogItem>[],
    this.dryRun = false,
    required this.fieldsFilled,
    this.itemsCreated = 0,
    required this.itemsProcessed,
    required this.modelUsed,
    required this.providerUsed,
    required this.siteId,
    this.updatedItems = const <CatalogItem>[],
    this.usedDecisionModelForCategory = false,
    this.usedDecisionModelForTags = false,
  });

  final List<CatalogBatchFieldDiff> changes;
  final String collectionName;
  final List<CatalogItem> createdItems;
  final bool dryRun;
  final int fieldsFilled;
  final int itemsCreated;
  final int itemsProcessed;
  final String modelUsed;
  final String providerUsed;
  final String siteId;
  final List<CatalogItem> updatedItems;
  final bool usedDecisionModelForCategory;
  final bool usedDecisionModelForTags;

  factory CatalogBatchGenerateResponse.fromJson(Map<String, dynamic> json) {
    return CatalogBatchGenerateResponse(
      changes: json['changes'] == null ? const <CatalogBatchFieldDiff>[] : (json['changes'] as List<dynamic>).map<CatalogBatchFieldDiff>((dynamic e) => CatalogBatchFieldDiff.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      collectionName: json['collection_name'] as String,
      createdItems: json['created_items'] == null ? const <CatalogItem>[] : (json['created_items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      dryRun: json['dry_run'] as bool? ?? false,
      fieldsFilled: (json['fields_filled'] as num).toInt(),
      itemsCreated: (json['items_created'] as num?)?.toInt() ?? 0,
      itemsProcessed: (json['items_processed'] as num).toInt(),
      modelUsed: json['model_used'] as String,
      providerUsed: json['provider_used'] as String,
      siteId: json['site_id'] as String,
      updatedItems: json['updated_items'] == null ? const <CatalogItem>[] : (json['updated_items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      usedDecisionModelForCategory: json['used_decision_model_for_category'] as bool? ?? false,
      usedDecisionModelForTags: json['used_decision_model_for_tags'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'changes': changes.map((CatalogBatchFieldDiff e) => e.toJson()).toList(),
      'collection_name': collectionName,
      'created_items': createdItems.map((CatalogItem e) => e.toJson()).toList(),
      'dry_run': dryRun,
      'fields_filled': fieldsFilled,
      'items_created': itemsCreated,
      'items_processed': itemsProcessed,
      'model_used': modelUsed,
      'provider_used': providerUsed,
      'site_id': siteId,
      'updated_items': updatedItems.map((CatalogItem e) => e.toJson()).toList(),
      'used_decision_model_for_category': usedDecisionModelForCategory,
      'used_decision_model_for_tags': usedDecisionModelForTags,
    };
  }

  CatalogBatchGenerateResponse copyWith({
    List<CatalogBatchFieldDiff>? changes,
    String? collectionName,
    List<CatalogItem>? createdItems,
    bool? dryRun,
    int? fieldsFilled,
    int? itemsCreated,
    int? itemsProcessed,
    String? modelUsed,
    String? providerUsed,
    String? siteId,
    List<CatalogItem>? updatedItems,
    bool? usedDecisionModelForCategory,
    bool? usedDecisionModelForTags,
  }) {
    return CatalogBatchGenerateResponse(
      changes: changes ?? this.changes,
      collectionName: collectionName ?? this.collectionName,
      createdItems: createdItems ?? this.createdItems,
      dryRun: dryRun ?? this.dryRun,
      fieldsFilled: fieldsFilled ?? this.fieldsFilled,
      itemsCreated: itemsCreated ?? this.itemsCreated,
      itemsProcessed: itemsProcessed ?? this.itemsProcessed,
      modelUsed: modelUsed ?? this.modelUsed,
      providerUsed: providerUsed ?? this.providerUsed,
      siteId: siteId ?? this.siteId,
      updatedItems: updatedItems ?? this.updatedItems,
      usedDecisionModelForCategory: usedDecisionModelForCategory ?? this.usedDecisionModelForCategory,
      usedDecisionModelForTags: usedDecisionModelForTags ?? this.usedDecisionModelForTags,
    );
  }
}

/// Reference to a catalog item queued for deletion upon manual approval.
class CatalogDeleteRef {
  const CatalogDeleteRef({
    this.collectionName = 'catalog',
    required this.itemId,
  });

  final String collectionName;
  final String itemId;

  factory CatalogDeleteRef.fromJson(Map<String, dynamic> json) {
    return CatalogDeleteRef(
      collectionName: json['collection_name'] as String? ?? 'catalog',
      itemId: json['item_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'item_id': itemId,
    };
  }

  CatalogDeleteRef copyWith({
    String? collectionName,
    String? itemId,
  }) {
    return CatalogDeleteRef(
      collectionName: collectionName ?? this.collectionName,
      itemId: itemId ?? this.itemId,
    );
  }
}

/// Flexible catalog card item requiring at least one populated field.
class CatalogItem {
  const CatalogItem({
    this.attributes = const <String, dynamic>{},
    this.category,
    this.collectionName = 'catalog',
    this.description,
    required this.itemId,
    this.manuallyEdited = false,
    this.mediaAssetIds = const <String>[],
    this.summary,
    this.tags = const <String>[],
    this.title,
    this.translations = const <String, dynamic>{},
    this.updatedAt,
    this.url,
  });

  final Map<String, dynamic> attributes;
  final String? category;
  final String collectionName;
  final String? description;
  final String itemId;
  final bool manuallyEdited;
  final List<String> mediaAssetIds;
  final String? summary;
  final List<String> tags;
  final String? title;
  final Map<String, dynamic> translations;
  final DateTime? updatedAt;
  final String? url;

  factory CatalogItem.fromJson(Map<String, dynamic> json) {
    return CatalogItem(
      attributes: json['attributes'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['attributes'] as Map<dynamic, dynamic>),
      category: json['category'] as String?,
      collectionName: json['collection_name'] as String? ?? 'catalog',
      description: json['description'] as String?,
      itemId: json['item_id'] as String,
      manuallyEdited: json['manually_edited'] as bool? ?? false,
      mediaAssetIds: json['media_asset_ids'] == null ? const <String>[] : (json['media_asset_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      summary: json['summary'] as String?,
      tags: json['tags'] == null ? const <String>[] : (json['tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      title: json['title'] as String?,
      translations: json['translations'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['translations'] as Map<dynamic, dynamic>),
      updatedAt: json['updated_at'] == null ? null : DateTime.parse(json['updated_at'] as String),
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attributes': attributes,
      if (category case final v?) 'category': v,
      'collection_name': collectionName,
      if (description case final v?) 'description': v,
      'item_id': itemId,
      'manually_edited': manuallyEdited,
      'media_asset_ids': mediaAssetIds,
      if (summary case final v?) 'summary': v,
      'tags': tags,
      if (title case final v?) 'title': v,
      'translations': translations,
      if (updatedAt case final v?) 'updated_at': v.toUtc().toIso8601String(),
      if (url case final v?) 'url': v,
    };
  }

  CatalogItem copyWith({
    Map<String, dynamic>? attributes,
    Object? category = _unset,
    String? collectionName,
    Object? description = _unset,
    String? itemId,
    bool? manuallyEdited,
    List<String>? mediaAssetIds,
    Object? summary = _unset,
    List<String>? tags,
    Object? title = _unset,
    Map<String, dynamic>? translations,
    Object? updatedAt = _unset,
    Object? url = _unset,
  }) {
    return CatalogItem(
      attributes: attributes ?? this.attributes,
      category: identical(category, _unset) ? this.category : category as String?,
      collectionName: collectionName ?? this.collectionName,
      description: identical(description, _unset) ? this.description : description as String?,
      itemId: itemId ?? this.itemId,
      manuallyEdited: manuallyEdited ?? this.manuallyEdited,
      mediaAssetIds: mediaAssetIds ?? this.mediaAssetIds,
      summary: identical(summary, _unset) ? this.summary : summary as String?,
      tags: tags ?? this.tags,
      title: identical(title, _unset) ? this.title : title as String?,
      translations: translations ?? this.translations,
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

/// Single catalog item authored 1-by-1 in manual mode (image/video + metadata).
class CatalogManualItem {
  const CatalogManualItem({
    this.description = '',
    required this.itemId,
    this.linkUrl,
    this.mediaRef,
    this.tags = const <String>[],
    required this.title,
  });

  final String description;
  final String itemId;
  final String? linkUrl;
  final ContextSource? mediaRef;
  final List<String> tags;
  final String title;

  factory CatalogManualItem.fromJson(Map<String, dynamic> json) {
    return CatalogManualItem(
      description: json['description'] as String? ?? '',
      itemId: json['item_id'] as String,
      linkUrl: json['link_url'] as String?,
      mediaRef: json['media_ref'] == null ? null : ContextSource.fromJson(Map<String, dynamic>.from(json['media_ref'] as Map<dynamic, dynamic>)),
      tags: json['tags'] == null ? const <String>[] : (json['tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      title: json['title'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'description': description,
      'item_id': itemId,
      if (linkUrl case final v?) 'link_url': v,
      if (mediaRef case final v?) 'media_ref': v.toJson(),
      'tags': tags,
      'title': title,
    };
  }

  CatalogManualItem copyWith({
    String? description,
    String? itemId,
    Object? linkUrl = _unset,
    Object? mediaRef = _unset,
    List<String>? tags,
    String? title,
  }) {
    return CatalogManualItem(
      description: description ?? this.description,
      itemId: itemId ?? this.itemId,
      linkUrl: identical(linkUrl, _unset) ? this.linkUrl : linkUrl as String?,
      mediaRef: identical(mediaRef, _unset) ? this.mediaRef : mediaRef as ContextSource?,
      tags: tags ?? this.tags,
      title: title ?? this.title,
    );
  }
}

/// Unified hybrid catalog configuration (1-by-1 manual items or AI-populated batch).
class CatalogSectionConfig {
  const CatalogSectionConfig({
    this.collectionName = '',
    this.detailModalMode = 'auto',
    this.manualItems = const <CatalogManualItem>[],
    this.mediaSources = const <ContextSource>[],
    this.mode = CatalogMode.manual,
    this.translatableFields = const <CatalogGeneratableField>[CatalogGeneratableField.category, CatalogGeneratableField.summary, CatalogGeneratableField.description],
  });

  final String collectionName;
  final String detailModalMode;
  final List<CatalogManualItem> manualItems;
  final List<ContextSource> mediaSources;
  final CatalogMode mode;
  final List<CatalogGeneratableField> translatableFields;

  factory CatalogSectionConfig.fromJson(Map<String, dynamic> json) {
    return CatalogSectionConfig(
      collectionName: json['collection_name'] as String? ?? '',
      detailModalMode: json['detail_modal_mode'] as String? ?? 'auto',
      manualItems: json['manual_items'] == null ? const <CatalogManualItem>[] : (json['manual_items'] as List<dynamic>).map<CatalogManualItem>((dynamic e) => CatalogManualItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      mediaSources: json['media_sources'] == null ? const <ContextSource>[] : (json['media_sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      mode: json['mode'] == null ? CatalogMode.manual : CatalogMode.fromJson(json['mode'] as String),
      translatableFields: json['translatable_fields'] == null ? const <CatalogGeneratableField>[CatalogGeneratableField.category, CatalogGeneratableField.summary, CatalogGeneratableField.description] : (json['translatable_fields'] as List<dynamic>).map<CatalogGeneratableField>((dynamic e) => CatalogGeneratableField.fromJson(e as String)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'collection_name': collectionName,
      'detail_modal_mode': detailModalMode,
      'manual_items': manualItems.map((CatalogManualItem e) => e.toJson()).toList(),
      'media_sources': mediaSources.map((ContextSource e) => e.toJson()).toList(),
      'mode': mode.toJson(),
      'translatable_fields': translatableFields.map((CatalogGeneratableField e) => e.toJson()).toList(),
    };
  }

  CatalogSectionConfig copyWith({
    String? collectionName,
    String? detailModalMode,
    List<CatalogManualItem>? manualItems,
    List<ContextSource>? mediaSources,
    CatalogMode? mode,
    List<CatalogGeneratableField>? translatableFields,
  }) {
    return CatalogSectionConfig(
      collectionName: collectionName ?? this.collectionName,
      detailModalMode: detailModalMode ?? this.detailModalMode,
      manualItems: manualItems ?? this.manualItems,
      mediaSources: mediaSources ?? this.mediaSources,
      mode: mode ?? this.mode,
      translatableFields: translatableFields ?? this.translatableFields,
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

/// Request to compile an Evaluator rubric into editable criteria and input schema.
class CompileEvaluatorRubricRequest {
  const CompileEvaluatorRubricRequest({
    this.creationConnectionId,
    this.decisionsPrompt = '',
    this.enableUrlFetch = false,
    this.enableWebSearch = false,
    this.instructions = '',
    this.referenceSources = const <ContextSource>[],
    this.rubricMarkdown = '',
    this.sectionTitle = '',
    this.supportsComparison = false,
  });

  final String? creationConnectionId;
  final String decisionsPrompt;
  final bool enableUrlFetch;
  final bool enableWebSearch;
  final String instructions;
  final List<ContextSource> referenceSources;
  final String rubricMarkdown;
  final String sectionTitle;
  final bool supportsComparison;

  factory CompileEvaluatorRubricRequest.fromJson(Map<String, dynamic> json) {
    return CompileEvaluatorRubricRequest(
      creationConnectionId: json['creation_connection_id'] as String?,
      decisionsPrompt: json['decisions_prompt'] as String? ?? '',
      enableUrlFetch: json['enable_url_fetch'] as bool? ?? false,
      enableWebSearch: json['enable_web_search'] as bool? ?? false,
      instructions: json['instructions'] as String? ?? '',
      referenceSources: json['reference_sources'] == null ? const <ContextSource>[] : (json['reference_sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      rubricMarkdown: json['rubric_markdown'] as String? ?? '',
      sectionTitle: json['section_title'] as String? ?? '',
      supportsComparison: json['supports_comparison'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (creationConnectionId case final v?) 'creation_connection_id': v,
      'decisions_prompt': decisionsPrompt,
      'enable_url_fetch': enableUrlFetch,
      'enable_web_search': enableWebSearch,
      'instructions': instructions,
      'reference_sources': referenceSources.map((ContextSource e) => e.toJson()).toList(),
      'rubric_markdown': rubricMarkdown,
      'section_title': sectionTitle,
      'supports_comparison': supportsComparison,
    };
  }

  CompileEvaluatorRubricRequest copyWith({
    Object? creationConnectionId = _unset,
    String? decisionsPrompt,
    bool? enableUrlFetch,
    bool? enableWebSearch,
    String? instructions,
    List<ContextSource>? referenceSources,
    String? rubricMarkdown,
    String? sectionTitle,
    bool? supportsComparison,
  }) {
    return CompileEvaluatorRubricRequest(
      creationConnectionId: identical(creationConnectionId, _unset) ? this.creationConnectionId : creationConnectionId as String?,
      decisionsPrompt: decisionsPrompt ?? this.decisionsPrompt,
      enableUrlFetch: enableUrlFetch ?? this.enableUrlFetch,
      enableWebSearch: enableWebSearch ?? this.enableWebSearch,
      instructions: instructions ?? this.instructions,
      referenceSources: referenceSources ?? this.referenceSources,
      rubricMarkdown: rubricMarkdown ?? this.rubricMarkdown,
      sectionTitle: sectionTitle ?? this.sectionTitle,
      supportsComparison: supportsComparison ?? this.supportsComparison,
    );
  }
}

/// Compiled weighted criteria and adaptive input schema for Admin preview/editing.
class CompileEvaluatorRubricResponse {
  const CompileEvaluatorRubricResponse({
    this.criteria = const <EvaluatorCriterionSpec>[],
    required this.evaluatorInputSchema,
    this.summaryEn = '',
    this.summaryEs = '',
  });

  final List<EvaluatorCriterionSpec> criteria;
  final EvaluatorInputSchema evaluatorInputSchema;
  final String summaryEn;
  final String summaryEs;

  factory CompileEvaluatorRubricResponse.fromJson(Map<String, dynamic> json) {
    return CompileEvaluatorRubricResponse(
      criteria: json['criteria'] == null ? const <EvaluatorCriterionSpec>[] : (json['criteria'] as List<dynamic>).map<EvaluatorCriterionSpec>((dynamic e) => EvaluatorCriterionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      evaluatorInputSchema: EvaluatorInputSchema.fromJson(Map<String, dynamic>.from(json['evaluator_input_schema'] as Map<dynamic, dynamic>)),
      summaryEn: json['summary_en'] as String? ?? '',
      summaryEs: json['summary_es'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'criteria': criteria.map((EvaluatorCriterionSpec e) => e.toJson()).toList(),
      'evaluator_input_schema': evaluatorInputSchema.toJson(),
      'summary_en': summaryEn,
      'summary_es': summaryEs,
    };
  }

  CompileEvaluatorRubricResponse copyWith({
    List<EvaluatorCriterionSpec>? criteria,
    EvaluatorInputSchema? evaluatorInputSchema,
    String? summaryEn,
    String? summaryEs,
  }) {
    return CompileEvaluatorRubricResponse(
      criteria: criteria ?? this.criteria,
      evaluatorInputSchema: evaluatorInputSchema ?? this.evaluatorInputSchema,
      summaryEn: summaryEn ?? this.summaryEn,
      summaryEs: summaryEs ?? this.summaryEs,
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

/// Heterogeneous source attached by Admin (GitHub repo, PDF, URL, media).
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
    this.customCssVars = const <String, String>{},
    this.customDesignMd,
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
  final Map<String, String> customCssVars;
  final String? customDesignMd;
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
      customCssVars: json['custom_css_vars'] == null ? const <String, String>{} : (json['custom_css_vars'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      customDesignMd: json['custom_design_md'] as String?,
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
      'custom_css_vars': customCssVars,
      if (customDesignMd case final v?) 'custom_design_md': v,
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
    Map<String, String>? customCssVars,
    Object? customDesignMd = _unset,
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
      customCssVars: customCssVars ?? this.customCssVars,
      customDesignMd: identical(customDesignMd, _unset) ? this.customDesignMd : customDesignMd as String?,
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

/// Named reusable visual style theme stored globally and validated against WCAG AA.
class CustomStyleTheme {
  const CustomStyleTheme({
    this.accentColor = '#10B981',
    this.activeBgColor = '#2563EB',
    this.activeTextColor = '#FFFFFF',
    this.backgroundColor = '#0B0F19',
    this.basePreset = StyleTheme.bento,
    this.borderRadiusPx = 12,
    this.colorScheme = ColorSchemeMode.dark,
    this.createdAt,
    this.customCssVars = const <String, String>{},
    this.customDesignMd,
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
  final ColorSchemeMode colorScheme;
  final DateTime? createdAt;
  final Map<String, String> customCssVars;
  final String? customDesignMd;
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
      colorScheme: json['color_scheme'] == null ? ColorSchemeMode.dark : ColorSchemeMode.fromJson(json['color_scheme'] as String),
      createdAt: json['created_at'] == null ? null : DateTime.parse(json['created_at'] as String),
      customCssVars: json['custom_css_vars'] == null ? const <String, String>{} : (json['custom_css_vars'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      customDesignMd: json['custom_design_md'] as String?,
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
      'color_scheme': colorScheme.toJson(),
      if (createdAt case final v?) 'created_at': v.toUtc().toIso8601String(),
      'custom_css_vars': customCssVars,
      if (customDesignMd case final v?) 'custom_design_md': v,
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
    ColorSchemeMode? colorScheme,
    Object? createdAt = _unset,
    Map<String, String>? customCssVars,
    Object? customDesignMd = _unset,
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
      colorScheme: colorScheme ?? this.colorScheme,
      createdAt: identical(createdAt, _unset) ? this.createdAt : createdAt as DateTime?,
      customCssVars: customCssVars ?? this.customCssVars,
      customDesignMd: identical(customDesignMd, _unset) ? this.customDesignMd : customDesignMd as String?,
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
    this.multimodalRefs = const <MultimodalAttachment>[],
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
  final List<MultimodalAttachment> multimodalRefs;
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
      multimodalRefs: json['multimodal_refs'] == null ? const <MultimodalAttachment>[] : (json['multimodal_refs'] as List<dynamic>).map<MultimodalAttachment>((dynamic e) => MultimodalAttachment.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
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
      'multimodal_refs': multimodalRefs.map((MultimodalAttachment e) => e.toJson()).toList(),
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
    List<MultimodalAttachment>? multimodalRefs,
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
      multimodalRefs: multimodalRefs ?? this.multimodalRefs,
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
    this.globalScore,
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
  final GlobalDecisionScore? globalScore;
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
      globalScore: json['global_score'] == null ? null : GlobalDecisionScore.fromJson(Map<String, dynamic>.from(json['global_score'] as Map<dynamic, dynamic>)),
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
      if (globalScore case final v?) 'global_score': v.toJson(),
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
    Object? globalScore = _unset,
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
      globalScore: identical(globalScore, _unset) ? this.globalScore : globalScore as GlobalDecisionScore?,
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
    this.criterionRole = DecisionCriterionRole.component,
    required this.instructions,
    this.label,
    this.noulFalseDescription,
    this.noulTrueDescription,
    required this.questionId,
    this.scoreCriteria,
    this.titleEn,
    this.titleEs,
    required this.type,
    this.weight = 1.0,
  });

  final Map<String, String>? choiceCriteria;
  final DecisionCriterionRole criterionRole;
  final String instructions;
  final String? label;
  final String? noulFalseDescription;
  final String? noulTrueDescription;
  final String questionId;
  final List<String>? scoreCriteria;
  final String? titleEn;
  final String? titleEs;
  final DecisionQuestionType type;
  final double weight;

  factory DecisionQuestionSpec.fromJson(Map<String, dynamic> json) {
    return DecisionQuestionSpec(
      choiceCriteria: json['choice_criteria'] == null ? null : (json['choice_criteria'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      criterionRole: json['criterion_role'] == null ? DecisionCriterionRole.component : DecisionCriterionRole.fromJson(json['criterion_role'] as String),
      instructions: json['instructions'] as String,
      label: json['label'] as String?,
      noulFalseDescription: json['noul_false_description'] as String?,
      noulTrueDescription: json['noul_true_description'] as String?,
      questionId: json['question_id'] as String,
      scoreCriteria: json['score_criteria'] == null ? null : (json['score_criteria'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      titleEn: json['title_en'] as String?,
      titleEs: json['title_es'] as String?,
      type: DecisionQuestionType.fromJson(json['type'] as String),
      weight: (json['weight'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (choiceCriteria case final v?) 'choice_criteria': v,
      'criterion_role': criterionRole.toJson(),
      'instructions': instructions,
      if (label case final v?) 'label': v,
      if (noulFalseDescription case final v?) 'noul_false_description': v,
      if (noulTrueDescription case final v?) 'noul_true_description': v,
      'question_id': questionId,
      if (scoreCriteria case final v?) 'score_criteria': v,
      if (titleEn case final v?) 'title_en': v,
      if (titleEs case final v?) 'title_es': v,
      'type': type.toJson(),
      'weight': weight,
    };
  }

  DecisionQuestionSpec copyWith({
    Object? choiceCriteria = _unset,
    DecisionCriterionRole? criterionRole,
    String? instructions,
    Object? label = _unset,
    Object? noulFalseDescription = _unset,
    Object? noulTrueDescription = _unset,
    String? questionId,
    Object? scoreCriteria = _unset,
    Object? titleEn = _unset,
    Object? titleEs = _unset,
    DecisionQuestionType? type,
    double? weight,
  }) {
    return DecisionQuestionSpec(
      choiceCriteria: identical(choiceCriteria, _unset) ? this.choiceCriteria : choiceCriteria as Map<String, String>?,
      criterionRole: criterionRole ?? this.criterionRole,
      instructions: instructions ?? this.instructions,
      label: identical(label, _unset) ? this.label : label as String?,
      noulFalseDescription: identical(noulFalseDescription, _unset) ? this.noulFalseDescription : noulFalseDescription as String?,
      noulTrueDescription: identical(noulTrueDescription, _unset) ? this.noulTrueDescription : noulTrueDescription as String?,
      questionId: questionId ?? this.questionId,
      scoreCriteria: identical(scoreCriteria, _unset) ? this.scoreCriteria : scoreCriteria as List<String>?,
      titleEn: identical(titleEn, _unset) ? this.titleEn : titleEn as String?,
      titleEs: identical(titleEs, _unset) ? this.titleEs : titleEs as String?,
      type: type ?? this.type,
      weight: weight ?? this.weight,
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

/// Visual design token configuration shared across Control Plane, Astro, and ZIP exports.
class DesignTokens {
  const DesignTokens({
    this.accentColor = '#10B981',
    this.activeBgColor = '#2563EB',
    this.activeTextColor = '#FFFFFF',
    this.autoSystemTheme = true,
    this.backgroundColor = '#0B0F19',
    this.borderColor = 'rgba(148, 163, 184, 0.22)',
    this.borderRadiusPx = 12,
    this.colorScheme = ColorSchemeMode.dark,
    this.customCssVars = const <String, String>{},
    this.customDesignMd,
    this.darkStyleId,
    this.desktopLayout = DesktopLayoutMode.verticalGrids,
    this.fontBody = 'Inter',
    this.fontHeading = 'Inter',
    this.layoutDensity = LayoutDensityMode.balanced,
    this.layoutWidth = LayoutWidthMode.wide,
    this.lightStyleId,
    this.mutedColor = '#94A3B8',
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
  final bool autoSystemTheme;
  final String backgroundColor;
  final String borderColor;
  final int borderRadiusPx;
  final ColorSchemeMode colorScheme;
  final Map<String, String> customCssVars;
  final String? customDesignMd;
  final String? darkStyleId;
  final DesktopLayoutMode desktopLayout;
  final String fontBody;
  final String fontHeading;
  final LayoutDensityMode layoutDensity;
  final LayoutWidthMode layoutWidth;
  final String? lightStyleId;
  final String mutedColor;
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
      autoSystemTheme: json['auto_system_theme'] as bool? ?? true,
      backgroundColor: json['background_color'] as String? ?? '#0B0F19',
      borderColor: json['border_color'] as String? ?? 'rgba(148, 163, 184, 0.22)',
      borderRadiusPx: (json['border_radius_px'] as num?)?.toInt() ?? 12,
      colorScheme: json['color_scheme'] == null ? ColorSchemeMode.dark : ColorSchemeMode.fromJson(json['color_scheme'] as String),
      customCssVars: json['custom_css_vars'] == null ? const <String, String>{} : (json['custom_css_vars'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      customDesignMd: json['custom_design_md'] as String?,
      darkStyleId: json['dark_style_id'] as String?,
      desktopLayout: json['desktop_layout'] == null ? DesktopLayoutMode.verticalGrids : DesktopLayoutMode.fromJson(json['desktop_layout'] as String),
      fontBody: json['font_body'] as String? ?? 'Inter',
      fontHeading: json['font_heading'] as String? ?? 'Inter',
      layoutDensity: json['layout_density'] == null ? LayoutDensityMode.balanced : LayoutDensityMode.fromJson(json['layout_density'] as String),
      layoutWidth: json['layout_width'] == null ? LayoutWidthMode.wide : LayoutWidthMode.fromJson(json['layout_width'] as String),
      lightStyleId: json['light_style_id'] as String?,
      mutedColor: json['muted_color'] as String? ?? '#94A3B8',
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
      'auto_system_theme': autoSystemTheme,
      'background_color': backgroundColor,
      'border_color': borderColor,
      'border_radius_px': borderRadiusPx,
      'color_scheme': colorScheme.toJson(),
      'custom_css_vars': customCssVars,
      if (customDesignMd case final v?) 'custom_design_md': v,
      if (darkStyleId case final v?) 'dark_style_id': v,
      'desktop_layout': desktopLayout.toJson(),
      'font_body': fontBody,
      'font_heading': fontHeading,
      'layout_density': layoutDensity.toJson(),
      'layout_width': layoutWidth.toJson(),
      if (lightStyleId case final v?) 'light_style_id': v,
      'muted_color': mutedColor,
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
    bool? autoSystemTheme,
    String? backgroundColor,
    String? borderColor,
    int? borderRadiusPx,
    ColorSchemeMode? colorScheme,
    Map<String, String>? customCssVars,
    Object? customDesignMd = _unset,
    Object? darkStyleId = _unset,
    DesktopLayoutMode? desktopLayout,
    String? fontBody,
    String? fontHeading,
    LayoutDensityMode? layoutDensity,
    LayoutWidthMode? layoutWidth,
    Object? lightStyleId = _unset,
    String? mutedColor,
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
      autoSystemTheme: autoSystemTheme ?? this.autoSystemTheme,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      borderColor: borderColor ?? this.borderColor,
      borderRadiusPx: borderRadiusPx ?? this.borderRadiusPx,
      colorScheme: colorScheme ?? this.colorScheme,
      customCssVars: customCssVars ?? this.customCssVars,
      customDesignMd: identical(customDesignMd, _unset) ? this.customDesignMd : customDesignMd as String?,
      darkStyleId: identical(darkStyleId, _unset) ? this.darkStyleId : darkStyleId as String?,
      desktopLayout: desktopLayout ?? this.desktopLayout,
      fontBody: fontBody ?? this.fontBody,
      fontHeading: fontHeading ?? this.fontHeading,
      layoutDensity: layoutDensity ?? this.layoutDensity,
      layoutWidth: layoutWidth ?? this.layoutWidth,
      lightStyleId: identical(lightStyleId, _unset) ? this.lightStyleId : lightStyleId as String?,
      mutedColor: mutedColor ?? this.mutedColor,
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

/// Summary returned by the single Cloud Scheduler periodic sync dispatcher.
class DispatchSyncResponse {
  const DispatchSyncResponse({
    this.checkedSites = 0,
    this.details = const <Map<String, dynamic>>[],
    required this.dispatchedAt,
    this.dueSections = 0,
    this.failedSections = 0,
    this.patchedSections = 0,
    this.skippedRateLimited = 0,
    this.skippedUnchanged = 0,
  });

  final int checkedSites;
  final List<Map<String, dynamic>> details;
  final DateTime dispatchedAt;
  final int dueSections;
  final int failedSections;
  final int patchedSections;
  final int skippedRateLimited;
  final int skippedUnchanged;

  factory DispatchSyncResponse.fromJson(Map<String, dynamic> json) {
    return DispatchSyncResponse(
      checkedSites: (json['checked_sites'] as num?)?.toInt() ?? 0,
      details: json['details'] == null ? const <Map<String, dynamic>>[] : (json['details'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      dispatchedAt: DateTime.parse(json['dispatched_at'] as String),
      dueSections: (json['due_sections'] as num?)?.toInt() ?? 0,
      failedSections: (json['failed_sections'] as num?)?.toInt() ?? 0,
      patchedSections: (json['patched_sections'] as num?)?.toInt() ?? 0,
      skippedRateLimited: (json['skipped_rate_limited'] as num?)?.toInt() ?? 0,
      skippedUnchanged: (json['skipped_unchanged'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'checked_sites': checkedSites,
      'details': details,
      'dispatched_at': dispatchedAt.toUtc().toIso8601String(),
      'due_sections': dueSections,
      'failed_sections': failedSections,
      'patched_sections': patchedSections,
      'skipped_rate_limited': skippedRateLimited,
      'skipped_unchanged': skippedUnchanged,
    };
  }

  DispatchSyncResponse copyWith({
    int? checkedSites,
    List<Map<String, dynamic>>? details,
    DateTime? dispatchedAt,
    int? dueSections,
    int? failedSections,
    int? patchedSections,
    int? skippedRateLimited,
    int? skippedUnchanged,
  }) {
    return DispatchSyncResponse(
      checkedSites: checkedSites ?? this.checkedSites,
      details: details ?? this.details,
      dispatchedAt: dispatchedAt ?? this.dispatchedAt,
      dueSections: dueSections ?? this.dueSections,
      failedSections: failedSections ?? this.failedSections,
      patchedSections: patchedSections ?? this.patchedSections,
      skippedRateLimited: skippedRateLimited ?? this.skippedRateLimited,
      skippedUnchanged: skippedUnchanged ?? this.skippedUnchanged,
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
    this.clientIp = 'global',
    this.connectionId,
    this.connectionIds = const <String>[],
    this.modelName,
    this.plane = InferencePlane.controlPlane,
    this.provider,
    this.siteId = 'global',
    required this.texts,
    this.useVertexAi,
  });

  final String clientIp;
  final String? connectionId;
  final List<String> connectionIds;
  final String? modelName;
  final InferencePlane plane;
  final GenerativeProvider? provider;
  final String siteId;
  final List<String> texts;
  final bool? useVertexAi;

  factory EmbeddingRequest.fromJson(Map<String, dynamic> json) {
    return EmbeddingRequest(
      clientIp: json['client_ip'] as String? ?? 'global',
      connectionId: json['connection_id'] as String?,
      connectionIds: json['connection_ids'] == null ? const <String>[] : (json['connection_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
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
      'client_ip': clientIp,
      if (connectionId case final v?) 'connection_id': v,
      'connection_ids': connectionIds,
      if (modelName case final v?) 'model_name': v,
      'plane': plane.toJson(),
      if (provider case final v?) 'provider': v.toJson(),
      'site_id': siteId,
      'texts': texts,
      if (useVertexAi case final v?) 'use_vertex_ai': v,
    };
  }

  EmbeddingRequest copyWith({
    String? clientIp,
    Object? connectionId = _unset,
    List<String>? connectionIds,
    Object? modelName = _unset,
    InferencePlane? plane,
    Object? provider = _unset,
    String? siteId,
    List<String>? texts,
    Object? useVertexAi = _unset,
  }) {
    return EmbeddingRequest(
      clientIp: clientIp ?? this.clientIp,
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
      connectionIds: connectionIds ?? this.connectionIds,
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

/// Weighted decision criterion compiled for a System 1 Evaluator section.
class EvaluatorCriterionSpec {
  const EvaluatorCriterionSpec({
    required this.question,
    this.weight = 1.0,
  });

  final DecisionQuestionSpec question;
  final double weight;

  factory EvaluatorCriterionSpec.fromJson(Map<String, dynamic> json) {
    return EvaluatorCriterionSpec(
      question: DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(json['question'] as Map<dynamic, dynamic>)),
      weight: (json['weight'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'question': question.toJson(),
      'weight': weight,
    };
  }

  EvaluatorCriterionSpec copyWith({
    DecisionQuestionSpec? question,
    double? weight,
  }) {
    return EvaluatorCriterionSpec(
      question: question ?? this.question,
      weight: weight ?? this.weight,
    );
  }
}

/// Single domain-tailored input field rendered inside the System 1 Evaluator.
class EvaluatorInputField {
  const EvaluatorInputField({
    required this.fieldId,
    this.fieldType = EvaluatorInputFieldType.text,
    required this.labelEn,
    required this.labelEs,
    this.maxValue,
    this.minValue,
    this.options = const <String>[],
    this.optionsEn = const <String>[],
    this.optionsEs = const <String>[],
    this.placeholderEn = '',
    this.placeholderEs = '',
    this.required = false,
    this.unit,
  });

  final String fieldId;
  final EvaluatorInputFieldType fieldType;
  final String labelEn;
  final String labelEs;
  final double? maxValue;
  final double? minValue;
  final List<String> options;
  final List<String> optionsEn;
  final List<String> optionsEs;
  final String placeholderEn;
  final String placeholderEs;
  final bool required;
  final String? unit;

  factory EvaluatorInputField.fromJson(Map<String, dynamic> json) {
    return EvaluatorInputField(
      fieldId: json['field_id'] as String,
      fieldType: json['field_type'] == null ? EvaluatorInputFieldType.text : EvaluatorInputFieldType.fromJson(json['field_type'] as String),
      labelEn: json['label_en'] as String,
      labelEs: json['label_es'] as String,
      maxValue: (json['max_value'] as num?)?.toDouble(),
      minValue: (json['min_value'] as num?)?.toDouble(),
      options: json['options'] == null ? const <String>[] : (json['options'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      optionsEn: json['options_en'] == null ? const <String>[] : (json['options_en'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      optionsEs: json['options_es'] == null ? const <String>[] : (json['options_es'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      placeholderEn: json['placeholder_en'] as String? ?? '',
      placeholderEs: json['placeholder_es'] as String? ?? '',
      required: json['required'] as bool? ?? false,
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
      'options_en': optionsEn,
      'options_es': optionsEs,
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
    List<String>? optionsEn,
    List<String>? optionsEs,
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
      optionsEn: optionsEn ?? this.optionsEn,
      optionsEs: optionsEs ?? this.optionsEs,
      placeholderEn: placeholderEn ?? this.placeholderEn,
      placeholderEs: placeholderEs ?? this.placeholderEs,
      required: required ?? this.required,
      unit: identical(unit, _unset) ? this.unit : unit as String?,
    );
  }
}

/// Adaptive form & optional A/B comparison schema for System 1 Evaluator widgets.
class EvaluatorInputSchema {
  const EvaluatorInputSchema({
    this.comparisonLabelAEn = 'Option A',
    this.comparisonLabelAEs = 'Opción A',
    this.comparisonLabelBEn = 'Option B',
    this.comparisonLabelBEs = 'Opción B',
    this.exampleComparisonEn,
    this.exampleComparisonEs,
    this.exampleInputEn,
    this.exampleInputEs,
    this.fields = const <EvaluatorInputField>[],
    this.submitLabelEn = 'Evaluate',
    this.submitLabelEs = 'Evaluar',
    this.supportsComparison = false,
  });

  final String comparisonLabelAEn;
  final String comparisonLabelAEs;
  final String comparisonLabelBEn;
  final String comparisonLabelBEs;
  final String? exampleComparisonEn;
  final String? exampleComparisonEs;
  final String? exampleInputEn;
  final String? exampleInputEs;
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
      exampleComparisonEn: json['example_comparison_en'] as String?,
      exampleComparisonEs: json['example_comparison_es'] as String?,
      exampleInputEn: json['example_input_en'] as String?,
      exampleInputEs: json['example_input_es'] as String?,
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
      if (exampleComparisonEn case final v?) 'example_comparison_en': v,
      if (exampleComparisonEs case final v?) 'example_comparison_es': v,
      if (exampleInputEn case final v?) 'example_input_en': v,
      if (exampleInputEs case final v?) 'example_input_es': v,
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
    Object? exampleComparisonEn = _unset,
    Object? exampleComparisonEs = _unset,
    Object? exampleInputEn = _unset,
    Object? exampleInputEs = _unset,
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
      exampleComparisonEn: identical(exampleComparisonEn, _unset) ? this.exampleComparisonEn : exampleComparisonEn as String?,
      exampleComparisonEs: identical(exampleComparisonEs, _unset) ? this.exampleComparisonEs : exampleComparisonEs as String?,
      exampleInputEn: identical(exampleInputEn, _unset) ? this.exampleInputEn : exampleInputEn as String?,
      exampleInputEs: identical(exampleInputEs, _unset) ? this.exampleInputEs : exampleInputEs as String?,
      fields: fields ?? this.fields,
      submitLabelEn: submitLabelEn ?? this.submitLabelEn,
      submitLabelEs: submitLabelEs ?? this.submitLabelEs,
      supportsComparison: supportsComparison ?? this.supportsComparison,
    );
  }
}

/// System 1 Decision Evaluator configuration with stored context and global score.
class EvaluatorSectionConfig {
  const EvaluatorSectionConfig({
    this.criteria = const <EvaluatorCriterionSpec>[],
    this.decisionsPrompt = '',
    this.evaluatorInputSchema,
    this.passImagesAtRuntime = false,
    this.rubricMarkdown = '',
    this.sampleInputEn = '',
    this.sampleInputEs = '',
    this.storedReferenceSummary = '',
    this.supportsComparison = false,
    this.webContextConfig = const WebContextSubmodulesConfig(),
  });

  final List<EvaluatorCriterionSpec> criteria;
  final String decisionsPrompt;
  final EvaluatorInputSchema? evaluatorInputSchema;
  final bool passImagesAtRuntime;
  final String rubricMarkdown;
  final String sampleInputEn;
  final String sampleInputEs;
  final String storedReferenceSummary;
  final bool supportsComparison;
  final WebContextSubmodulesConfig webContextConfig;

  factory EvaluatorSectionConfig.fromJson(Map<String, dynamic> json) {
    return EvaluatorSectionConfig(
      criteria: json['criteria'] == null ? const <EvaluatorCriterionSpec>[] : (json['criteria'] as List<dynamic>).map<EvaluatorCriterionSpec>((dynamic e) => EvaluatorCriterionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      decisionsPrompt: json['decisions_prompt'] as String? ?? '',
      evaluatorInputSchema: json['evaluator_input_schema'] == null ? null : EvaluatorInputSchema.fromJson(Map<String, dynamic>.from(json['evaluator_input_schema'] as Map<dynamic, dynamic>)),
      passImagesAtRuntime: json['pass_images_at_runtime'] as bool? ?? false,
      rubricMarkdown: json['rubric_markdown'] as String? ?? '',
      sampleInputEn: json['sample_input_en'] as String? ?? '',
      sampleInputEs: json['sample_input_es'] as String? ?? '',
      storedReferenceSummary: json['stored_reference_summary'] as String? ?? '',
      supportsComparison: json['supports_comparison'] as bool? ?? false,
      webContextConfig: json['web_context_config'] == null ? const WebContextSubmodulesConfig() : WebContextSubmodulesConfig.fromJson(Map<String, dynamic>.from(json['web_context_config'] as Map<dynamic, dynamic>)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'criteria': criteria.map((EvaluatorCriterionSpec e) => e.toJson()).toList(),
      'decisions_prompt': decisionsPrompt,
      if (evaluatorInputSchema case final v?) 'evaluator_input_schema': v.toJson(),
      'pass_images_at_runtime': passImagesAtRuntime,
      'rubric_markdown': rubricMarkdown,
      'sample_input_en': sampleInputEn,
      'sample_input_es': sampleInputEs,
      'stored_reference_summary': storedReferenceSummary,
      'supports_comparison': supportsComparison,
      'web_context_config': webContextConfig.toJson(),
    };
  }

  EvaluatorSectionConfig copyWith({
    List<EvaluatorCriterionSpec>? criteria,
    String? decisionsPrompt,
    Object? evaluatorInputSchema = _unset,
    bool? passImagesAtRuntime,
    String? rubricMarkdown,
    String? sampleInputEn,
    String? sampleInputEs,
    String? storedReferenceSummary,
    bool? supportsComparison,
    WebContextSubmodulesConfig? webContextConfig,
  }) {
    return EvaluatorSectionConfig(
      criteria: criteria ?? this.criteria,
      decisionsPrompt: decisionsPrompt ?? this.decisionsPrompt,
      evaluatorInputSchema: identical(evaluatorInputSchema, _unset) ? this.evaluatorInputSchema : evaluatorInputSchema as EvaluatorInputSchema?,
      passImagesAtRuntime: passImagesAtRuntime ?? this.passImagesAtRuntime,
      rubricMarkdown: rubricMarkdown ?? this.rubricMarkdown,
      sampleInputEn: sampleInputEn ?? this.sampleInputEn,
      sampleInputEs: sampleInputEs ?? this.sampleInputEs,
      storedReferenceSummary: storedReferenceSummary ?? this.storedReferenceSummary,
      supportsComparison: supportsComparison ?? this.supportsComparison,
      webContextConfig: webContextConfig ?? this.webContextConfig,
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

/// Optional manual footer configuration edited at 0 tokens from Admin Studio.
class FooterConfig {
  const FooterConfig({
    this.brandI18n = const <String, String>{},
    this.copyrightI18n = const <String, String>{},
    this.customLinks = const <FooterLinkSpec>[],
    this.showPoweredBy = true,
    this.showSections = true,
    this.taglineI18n = const <String, String>{},
  });

  final Map<String, String> brandI18n;
  final Map<String, String> copyrightI18n;
  final List<FooterLinkSpec> customLinks;
  final bool showPoweredBy;
  final bool showSections;
  final Map<String, String> taglineI18n;

  factory FooterConfig.fromJson(Map<String, dynamic> json) {
    return FooterConfig(
      brandI18n: json['brand_i18n'] == null ? const <String, String>{} : (json['brand_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      copyrightI18n: json['copyright_i18n'] == null ? const <String, String>{} : (json['copyright_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      customLinks: json['custom_links'] == null ? const <FooterLinkSpec>[] : (json['custom_links'] as List<dynamic>).map<FooterLinkSpec>((dynamic e) => FooterLinkSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      showPoweredBy: json['show_powered_by'] as bool? ?? true,
      showSections: json['show_sections'] as bool? ?? true,
      taglineI18n: json['tagline_i18n'] == null ? const <String, String>{} : (json['tagline_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'brand_i18n': brandI18n,
      'copyright_i18n': copyrightI18n,
      'custom_links': customLinks.map((FooterLinkSpec e) => e.toJson()).toList(),
      'show_powered_by': showPoweredBy,
      'show_sections': showSections,
      'tagline_i18n': taglineI18n,
    };
  }

  FooterConfig copyWith({
    Map<String, String>? brandI18n,
    Map<String, String>? copyrightI18n,
    List<FooterLinkSpec>? customLinks,
    bool? showPoweredBy,
    bool? showSections,
    Map<String, String>? taglineI18n,
  }) {
    return FooterConfig(
      brandI18n: brandI18n ?? this.brandI18n,
      copyrightI18n: copyrightI18n ?? this.copyrightI18n,
      customLinks: customLinks ?? this.customLinks,
      showPoweredBy: showPoweredBy ?? this.showPoweredBy,
      showSections: showSections ?? this.showSections,
      taglineI18n: taglineI18n ?? this.taglineI18n,
    );
  }
}

/// Single custom link rendered in the public site footer.
class FooterLinkSpec {
  const FooterLinkSpec({
    this.labelEn = '',
    this.labelEs = '',
    required this.url,
  });

  final String labelEn;
  final String labelEs;
  final String url;

  factory FooterLinkSpec.fromJson(Map<String, dynamic> json) {
    return FooterLinkSpec(
      labelEn: json['label_en'] as String? ?? '',
      labelEs: json['label_es'] as String? ?? '',
      url: json['url'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'label_en': labelEn,
      'label_es': labelEs,
      'url': url,
    };
  }

  FooterLinkSpec copyWith({
    String? labelEn,
    String? labelEs,
    String? url,
  }) {
    return FooterLinkSpec(
      labelEn: labelEn ?? this.labelEn,
      labelEs: labelEs ?? this.labelEs,
      url: url ?? this.url,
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
    this.connectionIds = const <String>[],
    this.fallbackProviders = const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal],
    this.maxOutputTokens = 1024,
    this.modelName,
    this.modelTier = ModelTier.low,
    this.multimodalRefs = const <MultimodalAttachment>[],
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
  final List<String> connectionIds;
  final List<GenerativeProvider> fallbackProviders;
  final int maxOutputTokens;
  final String? modelName;
  final ModelTier modelTier;
  final List<MultimodalAttachment> multimodalRefs;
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
      connectionIds: json['connection_ids'] == null ? const <String>[] : (json['connection_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      fallbackProviders: json['fallback_providers'] == null ? const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal] : (json['fallback_providers'] as List<dynamic>).map<GenerativeProvider>((dynamic e) => GenerativeProvider.fromJson(e as String)).toList(),
      maxOutputTokens: (json['max_output_tokens'] as num?)?.toInt() ?? 1024,
      modelName: json['model_name'] as String?,
      modelTier: json['model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['model_tier'] as String),
      multimodalRefs: json['multimodal_refs'] == null ? const <MultimodalAttachment>[] : (json['multimodal_refs'] as List<dynamic>).map<MultimodalAttachment>((dynamic e) => MultimodalAttachment.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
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
      'connection_ids': connectionIds,
      'fallback_providers': fallbackProviders.map((GenerativeProvider e) => e.toJson()).toList(),
      'max_output_tokens': maxOutputTokens,
      if (modelName case final v?) 'model_name': v,
      'model_tier': modelTier.toJson(),
      'multimodal_refs': multimodalRefs.map((MultimodalAttachment e) => e.toJson()).toList(),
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
    List<String>? connectionIds,
    List<GenerativeProvider>? fallbackProviders,
    int? maxOutputTokens,
    Object? modelName = _unset,
    ModelTier? modelTier,
    List<MultimodalAttachment>? multimodalRefs,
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
      connectionIds: connectionIds ?? this.connectionIds,
      fallbackProviders: fallbackProviders ?? this.fallbackProviders,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      modelTier: modelTier ?? this.modelTier,
      multimodalRefs: multimodalRefs ?? this.multimodalRefs,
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
    this.finishReason,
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
  final String? finishReason;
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
      finishReason: json['finish_reason'] as String?,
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
      if (finishReason case final v?) 'finish_reason': v,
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
    Object? finishReason = _unset,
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
      finishReason: identical(finishReason, _unset) ? this.finishReason : finishReason as String?,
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

/// Weighted global evaluation score computed across all Decision criteria.
class GlobalDecisionScore {
  const GlobalDecisionScore({
    required this.criteriaCount,
    required this.percentage,
    required this.semaphore,
    required this.totalWeight,
    required this.weightedScore,
  });

  final int criteriaCount;
  final int percentage;
  final SemaphoreLevel semaphore;
  final double totalWeight;
  final double weightedScore;

  factory GlobalDecisionScore.fromJson(Map<String, dynamic> json) {
    return GlobalDecisionScore(
      criteriaCount: (json['criteria_count'] as num).toInt(),
      percentage: (json['percentage'] as num).toInt(),
      semaphore: SemaphoreLevel.fromJson(json['semaphore'] as String),
      totalWeight: (json['total_weight'] as num).toDouble(),
      weightedScore: (json['weighted_score'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'criteria_count': criteriaCount,
      'percentage': percentage,
      'semaphore': semaphore.toJson(),
      'total_weight': totalWeight,
      'weighted_score': weightedScore,
    };
  }

  GlobalDecisionScore copyWith({
    int? criteriaCount,
    int? percentage,
    SemaphoreLevel? semaphore,
    double? totalWeight,
    double? weightedScore,
  }) {
    return GlobalDecisionScore(
      criteriaCount: criteriaCount ?? this.criteriaCount,
      percentage: percentage ?? this.percentage,
      semaphore: semaphore ?? this.semaphore,
      totalWeight: totalWeight ?? this.totalWeight,
      weightedScore: weightedScore ?? this.weightedScore,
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

/// Hard execution limits preventing runaway multi-call loops or timeouts.
class HarnessBudgetLimits {
  const HarnessBudgetLimits({
    this.maxDurationSeconds = 600,
    this.maxOutputTokensPerCall,
    this.maxRepairAttempts = 2,
    this.maxSteps = 12,
    this.maxTotalTokens = 120000,
    this.streamSliceMaxSeconds = 480,
  });

  final int maxDurationSeconds;
  final int? maxOutputTokensPerCall;
  final int maxRepairAttempts;
  final int maxSteps;
  final int maxTotalTokens;
  final int streamSliceMaxSeconds;

  factory HarnessBudgetLimits.fromJson(Map<String, dynamic> json) {
    return HarnessBudgetLimits(
      maxDurationSeconds: (json['max_duration_seconds'] as num?)?.toInt() ?? 600,
      maxOutputTokensPerCall: (json['max_output_tokens_per_call'] as num?)?.toInt(),
      maxRepairAttempts: (json['max_repair_attempts'] as num?)?.toInt() ?? 2,
      maxSteps: (json['max_steps'] as num?)?.toInt() ?? 12,
      maxTotalTokens: (json['max_total_tokens'] as num?)?.toInt() ?? 120000,
      streamSliceMaxSeconds: (json['stream_slice_max_seconds'] as num?)?.toInt() ?? 480,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'max_duration_seconds': maxDurationSeconds,
      if (maxOutputTokensPerCall case final v?) 'max_output_tokens_per_call': v,
      'max_repair_attempts': maxRepairAttempts,
      'max_steps': maxSteps,
      'max_total_tokens': maxTotalTokens,
      'stream_slice_max_seconds': streamSliceMaxSeconds,
    };
  }

  HarnessBudgetLimits copyWith({
    int? maxDurationSeconds,
    Object? maxOutputTokensPerCall = _unset,
    int? maxRepairAttempts,
    int? maxSteps,
    int? maxTotalTokens,
    int? streamSliceMaxSeconds,
  }) {
    return HarnessBudgetLimits(
      maxDurationSeconds: maxDurationSeconds ?? this.maxDurationSeconds,
      maxOutputTokensPerCall: identical(maxOutputTokensPerCall, _unset) ? this.maxOutputTokensPerCall : maxOutputTokensPerCall as int?,
      maxRepairAttempts: maxRepairAttempts ?? this.maxRepairAttempts,
      maxSteps: maxSteps ?? this.maxSteps,
      maxTotalTokens: maxTotalTokens ?? this.maxTotalTokens,
      streamSliceMaxSeconds: streamSliceMaxSeconds ?? this.streamSliceMaxSeconds,
    );
  }
}

/// Launch or resume a multi-step SSE agentic harness execution for a SiteBlueprint.
class HarnessExecuteRequest {
  const HarnessExecuteRequest({
    required this.blueprint,
    this.customDomain,
    this.ephemeralReferenceImages = const <MultimodalAttachment>[],
    this.iterationInstructions = '',
    this.iterationMode = HarnessRunMode.auto,
    this.resumeFromRunId,
    this.resumeFromStep,
  });

  final SiteBlueprint blueprint;
  final String? customDomain;
  final List<MultimodalAttachment> ephemeralReferenceImages;
  final String iterationInstructions;
  final HarnessRunMode iterationMode;
  final String? resumeFromRunId;
  final int? resumeFromStep;

  factory HarnessExecuteRequest.fromJson(Map<String, dynamic> json) {
    return HarnessExecuteRequest(
      blueprint: SiteBlueprint.fromJson(Map<String, dynamic>.from(json['blueprint'] as Map<dynamic, dynamic>)),
      customDomain: json['custom_domain'] as String?,
      ephemeralReferenceImages: json['ephemeral_reference_images'] == null ? const <MultimodalAttachment>[] : (json['ephemeral_reference_images'] as List<dynamic>).map<MultimodalAttachment>((dynamic e) => MultimodalAttachment.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      iterationInstructions: json['iteration_instructions'] as String? ?? '',
      iterationMode: json['iteration_mode'] == null ? HarnessRunMode.auto : HarnessRunMode.fromJson(json['iteration_mode'] as String),
      resumeFromRunId: json['resume_from_run_id'] as String?,
      resumeFromStep: (json['resume_from_step'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint': blueprint.toJson(),
      if (customDomain case final v?) 'custom_domain': v,
      'ephemeral_reference_images': ephemeralReferenceImages.map((MultimodalAttachment e) => e.toJson()).toList(),
      'iteration_instructions': iterationInstructions,
      'iteration_mode': iterationMode.toJson(),
      if (resumeFromRunId case final v?) 'resume_from_run_id': v,
      if (resumeFromStep case final v?) 'resume_from_step': v,
    };
  }

  HarnessExecuteRequest copyWith({
    SiteBlueprint? blueprint,
    Object? customDomain = _unset,
    List<MultimodalAttachment>? ephemeralReferenceImages,
    String? iterationInstructions,
    HarnessRunMode? iterationMode,
    Object? resumeFromRunId = _unset,
    Object? resumeFromStep = _unset,
  }) {
    return HarnessExecuteRequest(
      blueprint: blueprint ?? this.blueprint,
      customDomain: identical(customDomain, _unset) ? this.customDomain : customDomain as String?,
      ephemeralReferenceImages: ephemeralReferenceImages ?? this.ephemeralReferenceImages,
      iterationInstructions: iterationInstructions ?? this.iterationInstructions,
      iterationMode: iterationMode ?? this.iterationMode,
      resumeFromRunId: identical(resumeFromRunId, _unset) ? this.resumeFromRunId : resumeFromRunId as String?,
      resumeFromStep: identical(resumeFromStep, _unset) ? this.resumeFromStep : resumeFromStep as int?,
    );
  }
}

/// Persisted checkpointed execution record for resuming or auditing harness runs.
class HarnessRunRecord {
  const HarnessRunRecord({
    required this.blueprintId,
    this.checkpointState = const <String, dynamic>{},
    this.currentStep = 0,
    this.errorMessage,
    this.events = const <HarnessTraceEvent>[],
    this.finishedAt,
    this.lastCompletedStep = -1,
    this.resumableFromStep,
    required this.runId,
    required this.siteId,
    required this.startedAt,
    this.status = HarnessRunStatus.running,
    this.totalInputTokens = 0,
    this.totalOutputTokens = 0,
    this.totalStepsEstimate = 7,
    required this.updatedAt,
  });

  final String blueprintId;
  final Map<String, dynamic> checkpointState;
  final int currentStep;
  final String? errorMessage;
  final List<HarnessTraceEvent> events;
  final DateTime? finishedAt;
  final int lastCompletedStep;
  final int? resumableFromStep;
  final String runId;
  final String siteId;
  final DateTime startedAt;
  final HarnessRunStatus status;
  final int totalInputTokens;
  final int totalOutputTokens;
  final int totalStepsEstimate;
  final DateTime updatedAt;

  factory HarnessRunRecord.fromJson(Map<String, dynamic> json) {
    return HarnessRunRecord(
      blueprintId: json['blueprint_id'] as String,
      checkpointState: json['checkpoint_state'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['checkpoint_state'] as Map<dynamic, dynamic>),
      currentStep: (json['current_step'] as num?)?.toInt() ?? 0,
      errorMessage: json['error_message'] as String?,
      events: json['events'] == null ? const <HarnessTraceEvent>[] : (json['events'] as List<dynamic>).map<HarnessTraceEvent>((dynamic e) => HarnessTraceEvent.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      finishedAt: json['finished_at'] == null ? null : DateTime.parse(json['finished_at'] as String),
      lastCompletedStep: (json['last_completed_step'] as num?)?.toInt() ?? -1,
      resumableFromStep: (json['resumable_from_step'] as num?)?.toInt(),
      runId: json['run_id'] as String,
      siteId: json['site_id'] as String,
      startedAt: DateTime.parse(json['started_at'] as String),
      status: json['status'] == null ? HarnessRunStatus.running : HarnessRunStatus.fromJson(json['status'] as String),
      totalInputTokens: (json['total_input_tokens'] as num?)?.toInt() ?? 0,
      totalOutputTokens: (json['total_output_tokens'] as num?)?.toInt() ?? 0,
      totalStepsEstimate: (json['total_steps_estimate'] as num?)?.toInt() ?? 7,
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint_id': blueprintId,
      'checkpoint_state': checkpointState,
      'current_step': currentStep,
      if (errorMessage case final v?) 'error_message': v,
      'events': events.map((HarnessTraceEvent e) => e.toJson()).toList(),
      if (finishedAt case final v?) 'finished_at': v.toUtc().toIso8601String(),
      'last_completed_step': lastCompletedStep,
      if (resumableFromStep case final v?) 'resumable_from_step': v,
      'run_id': runId,
      'site_id': siteId,
      'started_at': startedAt.toUtc().toIso8601String(),
      'status': status.toJson(),
      'total_input_tokens': totalInputTokens,
      'total_output_tokens': totalOutputTokens,
      'total_steps_estimate': totalStepsEstimate,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  HarnessRunRecord copyWith({
    String? blueprintId,
    Map<String, dynamic>? checkpointState,
    int? currentStep,
    Object? errorMessage = _unset,
    List<HarnessTraceEvent>? events,
    Object? finishedAt = _unset,
    int? lastCompletedStep,
    Object? resumableFromStep = _unset,
    String? runId,
    String? siteId,
    DateTime? startedAt,
    HarnessRunStatus? status,
    int? totalInputTokens,
    int? totalOutputTokens,
    int? totalStepsEstimate,
    DateTime? updatedAt,
  }) {
    return HarnessRunRecord(
      blueprintId: blueprintId ?? this.blueprintId,
      checkpointState: checkpointState ?? this.checkpointState,
      currentStep: currentStep ?? this.currentStep,
      errorMessage: identical(errorMessage, _unset) ? this.errorMessage : errorMessage as String?,
      events: events ?? this.events,
      finishedAt: identical(finishedAt, _unset) ? this.finishedAt : finishedAt as DateTime?,
      lastCompletedStep: lastCompletedStep ?? this.lastCompletedStep,
      resumableFromStep: identical(resumableFromStep, _unset) ? this.resumableFromStep : resumableFromStep as int?,
      runId: runId ?? this.runId,
      siteId: siteId ?? this.siteId,
      startedAt: startedAt ?? this.startedAt,
      status: status ?? this.status,
      totalInputTokens: totalInputTokens ?? this.totalInputTokens,
      totalOutputTokens: totalOutputTokens ?? this.totalOutputTokens,
      totalStepsEstimate: totalStepsEstimate ?? this.totalStepsEstimate,
      updatedAt: updatedAt ?? this.updatedAt,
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

/// Single real-time SSE trace event emitted by the Control Plane agentic harness.
class HarnessTraceEvent {
  const HarnessTraceEvent({
    this.details = const <String, dynamic>{},
    required this.eventId,
    this.inputTokens = 0,
    required this.kind,
    this.latencyMs = 0.0,
    this.message = '',
    this.modelName,
    this.outputTokens = 0,
    this.provider,
    required this.runId,
    required this.seq,
    this.stepIndex = 0,
    this.stepName = '',
    required this.timestamp,
  });

  final Map<String, dynamic> details;
  final String eventId;
  final int inputTokens;
  final HarnessEventKind kind;
  final double latencyMs;
  final String message;
  final String? modelName;
  final int outputTokens;
  final String? provider;
  final String runId;
  final int seq;
  final int stepIndex;
  final String stepName;
  final DateTime timestamp;

  factory HarnessTraceEvent.fromJson(Map<String, dynamic> json) {
    return HarnessTraceEvent(
      details: json['details'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['details'] as Map<dynamic, dynamic>),
      eventId: json['event_id'] as String,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      kind: HarnessEventKind.fromJson(json['kind'] as String),
      latencyMs: (json['latency_ms'] as num?)?.toDouble() ?? 0.0,
      message: json['message'] as String? ?? '',
      modelName: json['model_name'] as String?,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      provider: json['provider'] as String?,
      runId: json['run_id'] as String,
      seq: (json['seq'] as num).toInt(),
      stepIndex: (json['step_index'] as num?)?.toInt() ?? 0,
      stepName: json['step_name'] as String? ?? '',
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'details': details,
      'event_id': eventId,
      'input_tokens': inputTokens,
      'kind': kind.toJson(),
      'latency_ms': latencyMs,
      'message': message,
      if (modelName case final v?) 'model_name': v,
      'output_tokens': outputTokens,
      if (provider case final v?) 'provider': v,
      'run_id': runId,
      'seq': seq,
      'step_index': stepIndex,
      'step_name': stepName,
      'timestamp': timestamp.toUtc().toIso8601String(),
    };
  }

  HarnessTraceEvent copyWith({
    Map<String, dynamic>? details,
    String? eventId,
    int? inputTokens,
    HarnessEventKind? kind,
    double? latencyMs,
    String? message,
    Object? modelName = _unset,
    int? outputTokens,
    Object? provider = _unset,
    String? runId,
    int? seq,
    int? stepIndex,
    String? stepName,
    DateTime? timestamp,
  }) {
    return HarnessTraceEvent(
      details: details ?? this.details,
      eventId: eventId ?? this.eventId,
      inputTokens: inputTokens ?? this.inputTokens,
      kind: kind ?? this.kind,
      latencyMs: latencyMs ?? this.latencyMs,
      message: message ?? this.message,
      modelName: identical(modelName, _unset) ? this.modelName : modelName as String?,
      outputTokens: outputTokens ?? this.outputTokens,
      provider: identical(provider, _unset) ? this.provider : provider as String?,
      runId: runId ?? this.runId,
      seq: seq ?? this.seq,
      stepIndex: stepIndex ?? this.stepIndex,
      stepName: stepName ?? this.stepName,
      timestamp: timestamp ?? this.timestamp,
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
    this.connectionIds = const <String>[],
    this.connectionName,
    this.connectionNames = const <String>[],
    this.decisionQuestions = const <DecisionQuestionSpec>[],
    required this.engineType,
    this.evaluatorInputSchema,
    this.fallback = const FallbackPolicy(),
    this.guardrailConnectionId,
    this.guardrailFailurePolicy = GuardrailFailurePolicy.failOpen,
    this.guardrailSystem1Enabled = true,
    this.includeSyncSources = false,
    this.latexPdfMode = false,
    this.latexTemplate = '',
    this.maxOutputTokens = 8192,
    required this.modelName,
    this.modelTier = ModelTier.low,
    this.passImagesAtRuntime = false,
    this.plane = InferencePlane.dataPlane,
    required this.primaryProvider,
    this.ragCollection,
    this.ragMode = RagMode.markdownAssistant,
    this.rateLimit = const RateLimitPolicy(),
    this.reasoningEffort,
    this.referenceContextText,
    this.referenceImages = const <MultimodalAttachment>[],
    this.sectionId,
    this.systemInstructions,
    this.taskGuardrailInstructions,
    this.temperature = 0.2,
    this.topK = 4,
    this.useVertexAi = false,
    this.webContextConfig = const WebContextSubmodulesConfig(),
    required this.widgetId,
  });

  final String bindingId;
  final CachePolicy cache;
  final String? connectionId;
  final List<String> connectionIds;
  final String? connectionName;
  final List<String> connectionNames;
  final List<DecisionQuestionSpec> decisionQuestions;
  final InferenceEngineType engineType;
  final EvaluatorInputSchema? evaluatorInputSchema;
  final FallbackPolicy fallback;
  final String? guardrailConnectionId;
  final GuardrailFailurePolicy guardrailFailurePolicy;
  final bool guardrailSystem1Enabled;
  final bool includeSyncSources;
  final bool latexPdfMode;
  final String latexTemplate;
  final int maxOutputTokens;
  final String modelName;
  final ModelTier modelTier;
  final bool passImagesAtRuntime;
  final InferencePlane plane;
  final String primaryProvider;
  final String? ragCollection;
  final RagMode ragMode;
  final RateLimitPolicy rateLimit;
  final ReasoningEffort? reasoningEffort;
  final String? referenceContextText;
  final List<MultimodalAttachment> referenceImages;
  final String? sectionId;
  final String? systemInstructions;
  final String? taskGuardrailInstructions;
  final double temperature;
  final int topK;
  final bool useVertexAi;
  final WebContextSubmodulesConfig webContextConfig;
  final String widgetId;

  factory InferenceBinding.fromJson(Map<String, dynamic> json) {
    return InferenceBinding(
      bindingId: json['binding_id'] as String,
      cache: json['cache'] == null ? const CachePolicy() : CachePolicy.fromJson(Map<String, dynamic>.from(json['cache'] as Map<dynamic, dynamic>)),
      connectionId: json['connection_id'] as String?,
      connectionIds: json['connection_ids'] == null ? const <String>[] : (json['connection_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      connectionName: json['connection_name'] as String?,
      connectionNames: json['connection_names'] == null ? const <String>[] : (json['connection_names'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      decisionQuestions: json['decision_questions'] == null ? const <DecisionQuestionSpec>[] : (json['decision_questions'] as List<dynamic>).map<DecisionQuestionSpec>((dynamic e) => DecisionQuestionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      engineType: InferenceEngineType.fromJson(json['engine_type'] as String),
      evaluatorInputSchema: json['evaluator_input_schema'] == null ? null : EvaluatorInputSchema.fromJson(Map<String, dynamic>.from(json['evaluator_input_schema'] as Map<dynamic, dynamic>)),
      fallback: json['fallback'] == null ? const FallbackPolicy() : FallbackPolicy.fromJson(Map<String, dynamic>.from(json['fallback'] as Map<dynamic, dynamic>)),
      guardrailConnectionId: json['guardrail_connection_id'] as String?,
      guardrailFailurePolicy: json['guardrail_failure_policy'] == null ? GuardrailFailurePolicy.failOpen : GuardrailFailurePolicy.fromJson(json['guardrail_failure_policy'] as String),
      guardrailSystem1Enabled: json['guardrail_system1_enabled'] as bool? ?? true,
      includeSyncSources: json['include_sync_sources'] as bool? ?? false,
      latexPdfMode: json['latex_pdf_mode'] as bool? ?? false,
      latexTemplate: json['latex_template'] as String? ?? '',
      maxOutputTokens: (json['max_output_tokens'] as num?)?.toInt() ?? 8192,
      modelName: json['model_name'] as String,
      modelTier: json['model_tier'] == null ? ModelTier.low : ModelTier.fromJson(json['model_tier'] as String),
      passImagesAtRuntime: json['pass_images_at_runtime'] as bool? ?? false,
      plane: json['plane'] == null ? InferencePlane.dataPlane : InferencePlane.fromJson(json['plane'] as String),
      primaryProvider: json['primary_provider'] as String,
      ragCollection: json['rag_collection'] as String?,
      ragMode: json['rag_mode'] == null ? RagMode.markdownAssistant : RagMode.fromJson(json['rag_mode'] as String),
      rateLimit: json['rate_limit'] == null ? const RateLimitPolicy() : RateLimitPolicy.fromJson(Map<String, dynamic>.from(json['rate_limit'] as Map<dynamic, dynamic>)),
      reasoningEffort: json['reasoning_effort'] == null ? null : ReasoningEffort.fromJson(json['reasoning_effort'] as String),
      referenceContextText: json['reference_context_text'] as String?,
      referenceImages: json['reference_images'] == null ? const <MultimodalAttachment>[] : (json['reference_images'] as List<dynamic>).map<MultimodalAttachment>((dynamic e) => MultimodalAttachment.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      sectionId: json['section_id'] as String?,
      systemInstructions: json['system_instructions'] as String?,
      taskGuardrailInstructions: json['task_guardrail_instructions'] as String?,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.2,
      topK: (json['top_k'] as num?)?.toInt() ?? 4,
      useVertexAi: json['use_vertex_ai'] as bool? ?? false,
      webContextConfig: json['web_context_config'] == null ? const WebContextSubmodulesConfig() : WebContextSubmodulesConfig.fromJson(Map<String, dynamic>.from(json['web_context_config'] as Map<dynamic, dynamic>)),
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'binding_id': bindingId,
      'cache': cache.toJson(),
      if (connectionId case final v?) 'connection_id': v,
      'connection_ids': connectionIds,
      if (connectionName case final v?) 'connection_name': v,
      'connection_names': connectionNames,
      'decision_questions': decisionQuestions.map((DecisionQuestionSpec e) => e.toJson()).toList(),
      'engine_type': engineType.toJson(),
      if (evaluatorInputSchema case final v?) 'evaluator_input_schema': v.toJson(),
      'fallback': fallback.toJson(),
      if (guardrailConnectionId case final v?) 'guardrail_connection_id': v,
      'guardrail_failure_policy': guardrailFailurePolicy.toJson(),
      'guardrail_system1_enabled': guardrailSystem1Enabled,
      'include_sync_sources': includeSyncSources,
      'latex_pdf_mode': latexPdfMode,
      'latex_template': latexTemplate,
      'max_output_tokens': maxOutputTokens,
      'model_name': modelName,
      'model_tier': modelTier.toJson(),
      'pass_images_at_runtime': passImagesAtRuntime,
      'plane': plane.toJson(),
      'primary_provider': primaryProvider,
      if (ragCollection case final v?) 'rag_collection': v,
      'rag_mode': ragMode.toJson(),
      'rate_limit': rateLimit.toJson(),
      if (reasoningEffort case final v?) 'reasoning_effort': v.toJson(),
      if (referenceContextText case final v?) 'reference_context_text': v,
      'reference_images': referenceImages.map((MultimodalAttachment e) => e.toJson()).toList(),
      if (sectionId case final v?) 'section_id': v,
      if (systemInstructions case final v?) 'system_instructions': v,
      if (taskGuardrailInstructions case final v?) 'task_guardrail_instructions': v,
      'temperature': temperature,
      'top_k': topK,
      'use_vertex_ai': useVertexAi,
      'web_context_config': webContextConfig.toJson(),
      'widget_id': widgetId,
    };
  }

  InferenceBinding copyWith({
    String? bindingId,
    CachePolicy? cache,
    Object? connectionId = _unset,
    List<String>? connectionIds,
    Object? connectionName = _unset,
    List<String>? connectionNames,
    List<DecisionQuestionSpec>? decisionQuestions,
    InferenceEngineType? engineType,
    Object? evaluatorInputSchema = _unset,
    FallbackPolicy? fallback,
    Object? guardrailConnectionId = _unset,
    GuardrailFailurePolicy? guardrailFailurePolicy,
    bool? guardrailSystem1Enabled,
    bool? includeSyncSources,
    bool? latexPdfMode,
    String? latexTemplate,
    int? maxOutputTokens,
    String? modelName,
    ModelTier? modelTier,
    bool? passImagesAtRuntime,
    InferencePlane? plane,
    String? primaryProvider,
    Object? ragCollection = _unset,
    RagMode? ragMode,
    RateLimitPolicy? rateLimit,
    Object? reasoningEffort = _unset,
    Object? referenceContextText = _unset,
    List<MultimodalAttachment>? referenceImages,
    Object? sectionId = _unset,
    Object? systemInstructions = _unset,
    Object? taskGuardrailInstructions = _unset,
    double? temperature,
    int? topK,
    bool? useVertexAi,
    WebContextSubmodulesConfig? webContextConfig,
    String? widgetId,
  }) {
    return InferenceBinding(
      bindingId: bindingId ?? this.bindingId,
      cache: cache ?? this.cache,
      connectionId: identical(connectionId, _unset) ? this.connectionId : connectionId as String?,
      connectionIds: connectionIds ?? this.connectionIds,
      connectionName: identical(connectionName, _unset) ? this.connectionName : connectionName as String?,
      connectionNames: connectionNames ?? this.connectionNames,
      decisionQuestions: decisionQuestions ?? this.decisionQuestions,
      engineType: engineType ?? this.engineType,
      evaluatorInputSchema: identical(evaluatorInputSchema, _unset) ? this.evaluatorInputSchema : evaluatorInputSchema as EvaluatorInputSchema?,
      fallback: fallback ?? this.fallback,
      guardrailConnectionId: identical(guardrailConnectionId, _unset) ? this.guardrailConnectionId : guardrailConnectionId as String?,
      guardrailFailurePolicy: guardrailFailurePolicy ?? this.guardrailFailurePolicy,
      guardrailSystem1Enabled: guardrailSystem1Enabled ?? this.guardrailSystem1Enabled,
      includeSyncSources: includeSyncSources ?? this.includeSyncSources,
      latexPdfMode: latexPdfMode ?? this.latexPdfMode,
      latexTemplate: latexTemplate ?? this.latexTemplate,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      modelName: modelName ?? this.modelName,
      modelTier: modelTier ?? this.modelTier,
      passImagesAtRuntime: passImagesAtRuntime ?? this.passImagesAtRuntime,
      plane: plane ?? this.plane,
      primaryProvider: primaryProvider ?? this.primaryProvider,
      ragCollection: identical(ragCollection, _unset) ? this.ragCollection : ragCollection as String?,
      ragMode: ragMode ?? this.ragMode,
      rateLimit: rateLimit ?? this.rateLimit,
      reasoningEffort: identical(reasoningEffort, _unset) ? this.reasoningEffort : reasoningEffort as ReasoningEffort?,
      referenceContextText: identical(referenceContextText, _unset) ? this.referenceContextText : referenceContextText as String?,
      referenceImages: referenceImages ?? this.referenceImages,
      sectionId: identical(sectionId, _unset) ? this.sectionId : sectionId as String?,
      systemInstructions: identical(systemInstructions, _unset) ? this.systemInstructions : systemInstructions as String?,
      taskGuardrailInstructions: identical(taskGuardrailInstructions, _unset) ? this.taskGuardrailInstructions : taskGuardrailInstructions as String?,
      temperature: temperature ?? this.temperature,
      topK: topK ?? this.topK,
      useVertexAi: useVertexAi ?? this.useVertexAi,
      webContextConfig: webContextConfig ?? this.webContextConfig,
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

/// Surgical AI iteration request patching only targeted or relevant page blocks.
class IterateSitePatchRequest {
  const IterateSitePatchRequest({
    this.changeSummary,
    this.creationConnectionId,
    this.enabledVisualEffects,
    required this.instructions,
    this.referenceImages = const <MultimodalAttachment>[],
    this.targetBlockIds = const <String>[],
    this.visualEffectsMode,
  });

  final String? changeSummary;
  final String? creationConnectionId;
  final List<String>? enabledVisualEffects;
  final String instructions;
  final List<MultimodalAttachment> referenceImages;
  final List<String> targetBlockIds;
  final VisualEffectsMode? visualEffectsMode;

  factory IterateSitePatchRequest.fromJson(Map<String, dynamic> json) {
    return IterateSitePatchRequest(
      changeSummary: json['change_summary'] as String?,
      creationConnectionId: json['creation_connection_id'] as String?,
      enabledVisualEffects: json['enabled_visual_effects'] == null ? null : (json['enabled_visual_effects'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      instructions: json['instructions'] as String,
      referenceImages: json['reference_images'] == null ? const <MultimodalAttachment>[] : (json['reference_images'] as List<dynamic>).map<MultimodalAttachment>((dynamic e) => MultimodalAttachment.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      targetBlockIds: json['target_block_ids'] == null ? const <String>[] : (json['target_block_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      visualEffectsMode: json['visual_effects_mode'] == null ? null : VisualEffectsMode.fromJson(json['visual_effects_mode'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (changeSummary case final v?) 'change_summary': v,
      if (creationConnectionId case final v?) 'creation_connection_id': v,
      if (enabledVisualEffects case final v?) 'enabled_visual_effects': v,
      'instructions': instructions,
      'reference_images': referenceImages.map((MultimodalAttachment e) => e.toJson()).toList(),
      'target_block_ids': targetBlockIds,
      if (visualEffectsMode case final v?) 'visual_effects_mode': v.toJson(),
    };
  }

  IterateSitePatchRequest copyWith({
    Object? changeSummary = _unset,
    Object? creationConnectionId = _unset,
    Object? enabledVisualEffects = _unset,
    String? instructions,
    List<MultimodalAttachment>? referenceImages,
    List<String>? targetBlockIds,
    Object? visualEffectsMode = _unset,
  }) {
    return IterateSitePatchRequest(
      changeSummary: identical(changeSummary, _unset) ? this.changeSummary : changeSummary as String?,
      creationConnectionId: identical(creationConnectionId, _unset) ? this.creationConnectionId : creationConnectionId as String?,
      enabledVisualEffects: identical(enabledVisualEffects, _unset) ? this.enabledVisualEffects : enabledVisualEffects as List<String>?,
      instructions: instructions ?? this.instructions,
      referenceImages: referenceImages ?? this.referenceImages,
      targetBlockIds: targetBlockIds ?? this.targetBlockIds,
      visualEffectsMode: identical(visualEffectsMode, _unset) ? this.visualEffectsMode : visualEffectsMode as VisualEffectsMode?,
    );
  }
}

/// Result of surgical AI iteration preserving untouched blocks and special slots.
class IterateSitePatchResponse {
  const IterateSitePatchResponse({
    this.deletedBlockIds = const <String>[],
    this.inputTokens = 0,
    this.insertedBlockIds = const <String>[],
    this.modifiedBlockIds = const <String>[],
    this.outputTokens = 0,
    required this.previousVersion,
    this.reordered = false,
    required this.siteSpec,
    this.translatedVia = 'none',
    this.warnings = const <String>[],
  });

  final List<String> deletedBlockIds;
  final int inputTokens;
  final List<String> insertedBlockIds;
  final List<String> modifiedBlockIds;
  final int outputTokens;
  final int previousVersion;
  final bool reordered;
  final SiteSpec siteSpec;
  final String translatedVia;
  final List<String> warnings;

  factory IterateSitePatchResponse.fromJson(Map<String, dynamic> json) {
    return IterateSitePatchResponse(
      deletedBlockIds: json['deleted_block_ids'] == null ? const <String>[] : (json['deleted_block_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      insertedBlockIds: json['inserted_block_ids'] == null ? const <String>[] : (json['inserted_block_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      modifiedBlockIds: json['modified_block_ids'] == null ? const <String>[] : (json['modified_block_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      previousVersion: (json['previous_version'] as num).toInt(),
      reordered: json['reordered'] as bool? ?? false,
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      translatedVia: json['translated_via'] as String? ?? 'none',
      warnings: json['warnings'] == null ? const <String>[] : (json['warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'deleted_block_ids': deletedBlockIds,
      'input_tokens': inputTokens,
      'inserted_block_ids': insertedBlockIds,
      'modified_block_ids': modifiedBlockIds,
      'output_tokens': outputTokens,
      'previous_version': previousVersion,
      'reordered': reordered,
      'site_spec': siteSpec.toJson(),
      'translated_via': translatedVia,
      'warnings': warnings,
    };
  }

  IterateSitePatchResponse copyWith({
    List<String>? deletedBlockIds,
    int? inputTokens,
    List<String>? insertedBlockIds,
    List<String>? modifiedBlockIds,
    int? outputTokens,
    int? previousVersion,
    bool? reordered,
    SiteSpec? siteSpec,
    String? translatedVia,
    List<String>? warnings,
  }) {
    return IterateSitePatchResponse(
      deletedBlockIds: deletedBlockIds ?? this.deletedBlockIds,
      inputTokens: inputTokens ?? this.inputTokens,
      insertedBlockIds: insertedBlockIds ?? this.insertedBlockIds,
      modifiedBlockIds: modifiedBlockIds ?? this.modifiedBlockIds,
      outputTokens: outputTokens ?? this.outputTokens,
      previousVersion: previousVersion ?? this.previousVersion,
      reordered: reordered ?? this.reordered,
      siteSpec: siteSpec ?? this.siteSpec,
      translatedVia: translatedVia ?? this.translatedVia,
      warnings: warnings ?? this.warnings,
    );
  }
}

/// List of registered passkeys for the Control Plane.
class ListPasskeysResponse {
  const ListPasskeysResponse({
    this.passkeys = const <PasskeyItem>[],
    this.rpId = '',
  });

  final List<PasskeyItem> passkeys;
  final String rpId;

  factory ListPasskeysResponse.fromJson(Map<String, dynamic> json) {
    return ListPasskeysResponse(
      passkeys: json['passkeys'] == null ? const <PasskeyItem>[] : (json['passkeys'] as List<dynamic>).map<PasskeyItem>((dynamic e) => PasskeyItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      rpId: json['rp_id'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'passkeys': passkeys.map((PasskeyItem e) => e.toJson()).toList(),
      'rp_id': rpId,
    };
  }

  ListPasskeysResponse copyWith({
    List<PasskeyItem>? passkeys,
    String? rpId,
  }) {
    return ListPasskeysResponse(
      passkeys: passkeys ?? this.passkeys,
      rpId: rpId ?? this.rpId,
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

/// Persisted agentic harness run history.
class ListRunsResponse {
  const ListRunsResponse({
    this.runs = const <HarnessRunRecord>[],
    required this.total,
  });

  final List<HarnessRunRecord> runs;
  final int total;

  factory ListRunsResponse.fromJson(Map<String, dynamic> json) {
    return ListRunsResponse(
      runs: json['runs'] == null ? const <HarnessRunRecord>[] : (json['runs'] as List<dynamic>).map<HarnessRunRecord>((dynamic e) => HarnessRunRecord.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'runs': runs.map((HarnessRunRecord e) => e.toJson()).toList(),
      'total': total,
    };
  }

  ListRunsResponse copyWith({
    List<HarnessRunRecord>? runs,
    int? total,
  }) {
    return ListRunsResponse(
      runs: runs ?? this.runs,
      total: total ?? this.total,
    );
  }
}

/// Listing of MCP / agentic site edit proposals.
class ListSiteEditProposalsResponse {
  const ListSiteEditProposalsResponse({
    required this.pendingCount,
    this.proposals = const <SiteEditProposal>[],
    required this.total,
  });

  final int pendingCount;
  final List<SiteEditProposal> proposals;
  final int total;

  factory ListSiteEditProposalsResponse.fromJson(Map<String, dynamic> json) {
    return ListSiteEditProposalsResponse(
      pendingCount: (json['pending_count'] as num).toInt(),
      proposals: json['proposals'] == null ? const <SiteEditProposal>[] : (json['proposals'] as List<dynamic>).map<SiteEditProposal>((dynamic e) => SiteEditProposal.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'pending_count': pendingCount,
      'proposals': proposals.map((SiteEditProposal e) => e.toJson()).toList(),
      'total': total,
    };
  }

  ListSiteEditProposalsResponse copyWith({
    int? pendingCount,
    List<SiteEditProposal>? proposals,
    int? total,
  }) {
    return ListSiteEditProposalsResponse(
      pendingCount: pendingCount ?? this.pendingCount,
      proposals: proposals ?? this.proposals,
      total: total ?? this.total,
    );
  }
}

/// Version snapshot catalog for a published website.
class ListSiteVersionsResponse {
  const ListSiteVersionsResponse({
    this.activeVersion,
    required this.siteId,
    this.versions = const <SiteVersionSummary>[],
  });

  final int? activeVersion;
  final String siteId;
  final List<SiteVersionSummary> versions;

  factory ListSiteVersionsResponse.fromJson(Map<String, dynamic> json) {
    return ListSiteVersionsResponse(
      activeVersion: (json['active_version'] as num?)?.toInt(),
      siteId: json['site_id'] as String,
      versions: json['versions'] == null ? const <SiteVersionSummary>[] : (json['versions'] as List<dynamic>).map<SiteVersionSummary>((dynamic e) => SiteVersionSummary.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (activeVersion case final v?) 'active_version': v,
      'site_id': siteId,
      'versions': versions.map((SiteVersionSummary e) => e.toJson()).toList(),
    };
  }

  ListSiteVersionsResponse copyWith({
    Object? activeVersion = _unset,
    String? siteId,
    List<SiteVersionSummary>? versions,
  }) {
    return ListSiteVersionsResponse(
      activeVersion: identical(activeVersion, _unset) ? this.activeVersion : activeVersion as int?,
      siteId: siteId ?? this.siteId,
      versions: versions ?? this.versions,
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

/// Result of removing a media asset from a site catalogue.
class MediaDeleteResponse {
  const MediaDeleteResponse({
    required this.assetId,
    this.deleted = true,
    required this.siteId,
  });

  final String assetId;
  final bool deleted;
  final String siteId;

  factory MediaDeleteResponse.fromJson(Map<String, dynamic> json) {
    return MediaDeleteResponse(
      assetId: json['asset_id'] as String,
      deleted: json['deleted'] as bool? ?? true,
      siteId: json['site_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'asset_id': assetId,
      'deleted': deleted,
      'site_id': siteId,
    };
  }

  MediaDeleteResponse copyWith({
    String? assetId,
    bool? deleted,
    String? siteId,
  }) {
    return MediaDeleteResponse(
      assetId: assetId ?? this.assetId,
      deleted: deleted ?? this.deleted,
      siteId: siteId ?? this.siteId,
    );
  }
}

/// Metadata of a replacement file overwriting an existing media asset in place.
class MediaReplaceSignedUrlRequest {
  const MediaReplaceSignedUrlRequest({
    required this.contentType,
    required this.filename,
    required this.sizeBytes,
  });

  final String contentType;
  final String filename;
  final int sizeBytes;

  factory MediaReplaceSignedUrlRequest.fromJson(Map<String, dynamic> json) {
    return MediaReplaceSignedUrlRequest(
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

  MediaReplaceSignedUrlRequest copyWith({
    String? contentType,
    String? filename,
    int? sizeBytes,
  }) {
    return MediaReplaceSignedUrlRequest(
      contentType: contentType ?? this.contentType,
      filename: filename ?? this.filename,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }
}

/// Signed PUT URL that overwrites the existing GCS object behind a media asset.
class MediaReplaceSignedUrlResponse {
  const MediaReplaceSignedUrlResponse({
    required this.asset,
    this.expiresInSeconds = 900,
    required this.siteId,
    required this.uploadUrl,
  });

  final MediaAssetRef asset;
  final int expiresInSeconds;
  final String siteId;
  final String uploadUrl;

  factory MediaReplaceSignedUrlResponse.fromJson(Map<String, dynamic> json) {
    return MediaReplaceSignedUrlResponse(
      asset: MediaAssetRef.fromJson(Map<String, dynamic>.from(json['asset'] as Map<dynamic, dynamic>)),
      expiresInSeconds: (json['expires_in_seconds'] as num?)?.toInt() ?? 900,
      siteId: json['site_id'] as String,
      uploadUrl: json['upload_url'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'asset': asset.toJson(),
      'expires_in_seconds': expiresInSeconds,
      'site_id': siteId,
      'upload_url': uploadUrl,
    };
  }

  MediaReplaceSignedUrlResponse copyWith({
    MediaAssetRef? asset,
    int? expiresInSeconds,
    String? siteId,
    String? uploadUrl,
  }) {
    return MediaReplaceSignedUrlResponse(
      asset: asset ?? this.asset,
      expiresInSeconds: expiresInSeconds ?? this.expiresInSeconds,
      siteId: siteId ?? this.siteId,
      uploadUrl: uploadUrl ?? this.uploadUrl,
    );
  }
}

/// Acknowledgement payload returned after translating a Pub/Sub ops/budget alert.
class MonitoringAlertAckResponse {
  const MonitoringAlertAckResponse({
    this.accepted = true,
    required this.alertKind,
    required this.deliveredToTelegram,
    required this.summary,
  });

  final bool accepted;
  final String alertKind;
  final bool deliveredToTelegram;
  final String summary;

  factory MonitoringAlertAckResponse.fromJson(Map<String, dynamic> json) {
    return MonitoringAlertAckResponse(
      accepted: json['accepted'] as bool? ?? true,
      alertKind: json['alert_kind'] as String,
      deliveredToTelegram: json['delivered_to_telegram'] as bool,
      summary: json['summary'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accepted': accepted,
      'alert_kind': alertKind,
      'delivered_to_telegram': deliveredToTelegram,
      'summary': summary,
    };
  }

  MonitoringAlertAckResponse copyWith({
    bool? accepted,
    String? alertKind,
    bool? deliveredToTelegram,
    String? summary,
  }) {
    return MonitoringAlertAckResponse(
      accepted: accepted ?? this.accepted,
      alertKind: alertKind ?? this.alertKind,
      deliveredToTelegram: deliveredToTelegram ?? this.deliveredToTelegram,
      summary: summary ?? this.summary,
    );
  }
}

/// Image reference attached to Control Plane prompts or optional Data Plane runtime.
class MultimodalAttachment {
  const MultimodalAttachment({
    this.altText = '',
    this.cdnUrl,
    this.gcsObjectPath,
    this.inlineBase64,
    required this.mimeType,
    required this.sourceId,
  });

  final String altText;
  final String? cdnUrl;
  final String? gcsObjectPath;
  final String? inlineBase64;
  final String mimeType;
  final String sourceId;

  factory MultimodalAttachment.fromJson(Map<String, dynamic> json) {
    return MultimodalAttachment(
      altText: json['alt_text'] as String? ?? '',
      cdnUrl: json['cdn_url'] as String?,
      gcsObjectPath: json['gcs_object_path'] as String?,
      inlineBase64: json['inline_base64'] as String?,
      mimeType: json['mime_type'] as String,
      sourceId: json['source_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'alt_text': altText,
      if (cdnUrl case final v?) 'cdn_url': v,
      if (gcsObjectPath case final v?) 'gcs_object_path': v,
      if (inlineBase64 case final v?) 'inline_base64': v,
      'mime_type': mimeType,
      'source_id': sourceId,
    };
  }

  MultimodalAttachment copyWith({
    String? altText,
    Object? cdnUrl = _unset,
    Object? gcsObjectPath = _unset,
    Object? inlineBase64 = _unset,
    String? mimeType,
    String? sourceId,
  }) {
    return MultimodalAttachment(
      altText: altText ?? this.altText,
      cdnUrl: identical(cdnUrl, _unset) ? this.cdnUrl : cdnUrl as String?,
      gcsObjectPath: identical(gcsObjectPath, _unset) ? this.gcsObjectPath : gcsObjectPath as String?,
      inlineBase64: identical(inlineBase64, _unset) ? this.inlineBase64 : inlineBase64 as String?,
      mimeType: mimeType ?? this.mimeType,
      sourceId: sourceId ?? this.sourceId,
    );
  }
}

/// Hybrid rendered block: sanitized free HTML/CSS, special React slot, or CSP sandbox iframe.
class PageBlockSpec {
  const PageBlockSpec({
    required this.blockId,
    this.component,
    this.htmlI18n = const <String, String>{},
    required this.kind,
    required this.order,
    this.sandboxIframe,
    this.scopedCss = '',
    this.slotSectionId,
    this.sourceSectionId,
  });

  final String blockId;
  final ComponentSpec? component;
  final Map<String, String> htmlI18n;
  final PageBlockKind kind;
  final int order;
  final SandboxIframeConfig? sandboxIframe;
  final String scopedCss;
  final String? slotSectionId;
  final String? sourceSectionId;

  factory PageBlockSpec.fromJson(Map<String, dynamic> json) {
    return PageBlockSpec(
      blockId: json['block_id'] as String,
      component: json['component'] == null ? null : ComponentSpec.fromJson(Map<String, dynamic>.from(json['component'] as Map<dynamic, dynamic>)),
      htmlI18n: json['html_i18n'] == null ? const <String, String>{} : (json['html_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      kind: PageBlockKind.fromJson(json['kind'] as String),
      order: (json['order'] as num).toInt(),
      sandboxIframe: json['sandbox_iframe'] == null ? null : SandboxIframeConfig.fromJson(Map<String, dynamic>.from(json['sandbox_iframe'] as Map<dynamic, dynamic>)),
      scopedCss: json['scoped_css'] as String? ?? '',
      slotSectionId: json['slot_section_id'] as String?,
      sourceSectionId: json['source_section_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'block_id': blockId,
      if (component case final v?) 'component': v.toJson(),
      'html_i18n': htmlI18n,
      'kind': kind.toJson(),
      'order': order,
      if (sandboxIframe case final v?) 'sandbox_iframe': v.toJson(),
      'scoped_css': scopedCss,
      if (slotSectionId case final v?) 'slot_section_id': v,
      if (sourceSectionId case final v?) 'source_section_id': v,
    };
  }

  PageBlockSpec copyWith({
    String? blockId,
    Object? component = _unset,
    Map<String, String>? htmlI18n,
    PageBlockKind? kind,
    int? order,
    Object? sandboxIframe = _unset,
    String? scopedCss,
    Object? slotSectionId = _unset,
    Object? sourceSectionId = _unset,
  }) {
    return PageBlockSpec(
      blockId: blockId ?? this.blockId,
      component: identical(component, _unset) ? this.component : component as ComponentSpec?,
      htmlI18n: htmlI18n ?? this.htmlI18n,
      kind: kind ?? this.kind,
      order: order ?? this.order,
      sandboxIframe: identical(sandboxIframe, _unset) ? this.sandboxIframe : sandboxIframe as SandboxIframeConfig?,
      scopedCss: scopedCss ?? this.scopedCss,
      slotSectionId: identical(slotSectionId, _unset) ? this.slotSectionId : slotSectionId as String?,
      sourceSectionId: identical(sourceSectionId, _unset) ? this.sourceSectionId : sourceSectionId as String?,
    );
  }
}

/// Rendered page section with localized titles and validated components.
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
    this.blocks = const <PageBlockSpec>[],
    required this.metaDescriptionI18n,
    required this.pageId,
    this.sections = const <PageSectionSpec>[],
    required this.slug,
    required this.titleI18n,
  });

  final List<PageBlockSpec> blocks;
  final Map<String, String> metaDescriptionI18n;
  final String pageId;
  final List<PageSectionSpec> sections;
  final String slug;
  final Map<String, String> titleI18n;

  factory PageSpec.fromJson(Map<String, dynamic> json) {
    return PageSpec(
      blocks: json['blocks'] == null ? const <PageBlockSpec>[] : (json['blocks'] as List<dynamic>).map<PageBlockSpec>((dynamic e) => PageBlockSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      metaDescriptionI18n: (json['meta_description_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      pageId: json['page_id'] as String,
      sections: json['sections'] == null ? const <PageSectionSpec>[] : (json['sections'] as List<dynamic>).map<PageSectionSpec>((dynamic e) => PageSectionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      slug: json['slug'] as String,
      titleI18n: (json['title_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blocks': blocks.map((PageBlockSpec e) => e.toJson()).toList(),
      'meta_description_i18n': metaDescriptionI18n,
      'page_id': pageId,
      'sections': sections.map((PageSectionSpec e) => e.toJson()).toList(),
      'slug': slug,
      'title_i18n': titleI18n,
    };
  }

  PageSpec copyWith({
    List<PageBlockSpec>? blocks,
    Map<String, String>? metaDescriptionI18n,
    String? pageId,
    List<PageSectionSpec>? sections,
    String? slug,
    Map<String, String>? titleI18n,
  }) {
    return PageSpec(
      blocks: blocks ?? this.blocks,
      metaDescriptionI18n: metaDescriptionI18n ?? this.metaDescriptionI18n,
      pageId: pageId ?? this.pageId,
      sections: sections ?? this.sections,
      slug: slug ?? this.slug,
      titleI18n: titleI18n ?? this.titleI18n,
    );
  }
}

/// Input payload to parse a DESIGN.md or CSS tokens snippet into DesignTokens.
class ParseDesignMdRequest {
  const ParseDesignMdRequest({
    this.baseTheme = StyleTheme.bento,
    required this.rawMarkdown,
  });

  final StyleTheme baseTheme;
  final String rawMarkdown;

  factory ParseDesignMdRequest.fromJson(Map<String, dynamic> json) {
    return ParseDesignMdRequest(
      baseTheme: json['base_theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['base_theme'] as String),
      rawMarkdown: json['raw_markdown'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'base_theme': baseTheme.toJson(),
      'raw_markdown': rawMarkdown,
    };
  }

  ParseDesignMdRequest copyWith({
    StyleTheme? baseTheme,
    String? rawMarkdown,
  }) {
    return ParseDesignMdRequest(
      baseTheme: baseTheme ?? this.baseTheme,
      rawMarkdown: rawMarkdown ?? this.rawMarkdown,
    );
  }
}

/// Extracted preview tokens and CSS custom properties from DESIGN.md.
class ParseDesignMdResponse {
  const ParseDesignMdResponse({
    required this.designTokens,
    this.extractedVarsCount = 0,
    this.warnings = const <String>[],
  });

  final DesignTokens designTokens;
  final int extractedVarsCount;
  final List<String> warnings;

  factory ParseDesignMdResponse.fromJson(Map<String, dynamic> json) {
    return ParseDesignMdResponse(
      designTokens: DesignTokens.fromJson(Map<String, dynamic>.from(json['design_tokens'] as Map<dynamic, dynamic>)),
      extractedVarsCount: (json['extracted_vars_count'] as num?)?.toInt() ?? 0,
      warnings: json['warnings'] == null ? const <String>[] : (json['warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'design_tokens': designTokens.toJson(),
      'extracted_vars_count': extractedVarsCount,
      'warnings': warnings,
    };
  }

  ParseDesignMdResponse copyWith({
    DesignTokens? designTokens,
    int? extractedVarsCount,
    List<String>? warnings,
  }) {
    return ParseDesignMdResponse(
      designTokens: designTokens ?? this.designTokens,
      extractedVarsCount: extractedVarsCount ?? this.extractedVarsCount,
      warnings: warnings ?? this.warnings,
    );
  }
}

/// Registered WebAuthn passkey metadata stored in Firestore.
class PasskeyItem {
  const PasskeyItem({
    required this.alg,
    required this.createdAt,
    required this.email,
    required this.label,
    this.lastUsedAt,
    required this.passkeyId,
  });

  final int alg;
  final DateTime createdAt;
  final String email;
  final String label;
  final DateTime? lastUsedAt;
  final String passkeyId;

  factory PasskeyItem.fromJson(Map<String, dynamic> json) {
    return PasskeyItem(
      alg: (json['alg'] as num).toInt(),
      createdAt: DateTime.parse(json['created_at'] as String),
      email: json['email'] as String,
      label: json['label'] as String,
      lastUsedAt: json['last_used_at'] == null ? null : DateTime.parse(json['last_used_at'] as String),
      passkeyId: json['passkey_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'alg': alg,
      'created_at': createdAt.toUtc().toIso8601String(),
      'email': email,
      'label': label,
      if (lastUsedAt case final v?) 'last_used_at': v.toUtc().toIso8601String(),
      'passkey_id': passkeyId,
    };
  }

  PasskeyItem copyWith({
    int? alg,
    DateTime? createdAt,
    String? email,
    String? label,
    Object? lastUsedAt = _unset,
    String? passkeyId,
  }) {
    return PasskeyItem(
      alg: alg ?? this.alg,
      createdAt: createdAt ?? this.createdAt,
      email: email ?? this.email,
      label: label ?? this.label,
      lastUsedAt: identical(lastUsedAt, _unset) ? this.lastUsedAt : lastUsedAt as DateTime?,
      passkeyId: passkeyId ?? this.passkeyId,
    );
  }
}

/// Public Ed25519 JWK used by the admin proxy to verify Passkey session JWTs.
class PasskeyJwk {
  const PasskeyJwk({
    required this.alg,
    required this.crv,
    required this.kid,
    required this.kty,
    required this.use,
    required this.x,
  });

  final String alg;
  final String crv;
  final String kid;
  final String kty;
  final String use;
  final String x;

  factory PasskeyJwk.fromJson(Map<String, dynamic> json) {
    return PasskeyJwk(
      alg: json['alg'] as String,
      crv: json['crv'] as String,
      kid: json['kid'] as String,
      kty: json['kty'] as String,
      use: json['use'] as String,
      x: json['x'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'alg': alg,
      'crv': crv,
      'kid': kid,
      'kty': kty,
      'use': use,
      'x': x,
    };
  }

  PasskeyJwk copyWith({
    String? alg,
    String? crv,
    String? kid,
    String? kty,
    String? use,
    String? x,
  }) {
    return PasskeyJwk(
      alg: alg ?? this.alg,
      crv: crv ?? this.crv,
      kid: kid ?? this.kid,
      kty: kty ?? this.kty,
      use: use ?? this.use,
      x: x ?? this.x,
    );
  }
}

/// Discoverable WebAuthn navigator.credentials.get parameters.
class PasskeyLoginOptionsResponse {
  const PasskeyLoginOptionsResponse({
    required this.challenge,
    required this.challengeId,
    required this.rpId,
    this.timeoutMs = 60000,
  });

  final String challenge;
  final String challengeId;
  final String rpId;
  final int timeoutMs;

  factory PasskeyLoginOptionsResponse.fromJson(Map<String, dynamic> json) {
    return PasskeyLoginOptionsResponse(
      challenge: json['challenge'] as String,
      challengeId: json['challenge_id'] as String,
      rpId: json['rp_id'] as String,
      timeoutMs: (json['timeout_ms'] as num?)?.toInt() ?? 60000,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'challenge': challenge,
      'challenge_id': challengeId,
      'rp_id': rpId,
      'timeout_ms': timeoutMs,
    };
  }

  PasskeyLoginOptionsResponse copyWith({
    String? challenge,
    String? challengeId,
    String? rpId,
    int? timeoutMs,
  }) {
    return PasskeyLoginOptionsResponse(
      challenge: challenge ?? this.challenge,
      challengeId: challengeId ?? this.challengeId,
      rpId: rpId ?? this.rpId,
      timeoutMs: timeoutMs ?? this.timeoutMs,
    );
  }
}

/// Client WebAuthn assertion payload submitted for verification.
class PasskeyLoginVerifyRequest {
  const PasskeyLoginVerifyRequest({
    required this.authenticatorData,
    required this.challengeId,
    required this.clientDataJson,
    required this.id,
    required this.signature,
  });

  final String authenticatorData;
  final String challengeId;
  final String clientDataJson;
  final String id;
  final String signature;

  factory PasskeyLoginVerifyRequest.fromJson(Map<String, dynamic> json) {
    return PasskeyLoginVerifyRequest(
      authenticatorData: json['authenticator_data'] as String,
      challengeId: json['challenge_id'] as String,
      clientDataJson: json['client_data_json'] as String,
      id: json['id'] as String,
      signature: json['signature'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'authenticator_data': authenticatorData,
      'challenge_id': challengeId,
      'client_data_json': clientDataJson,
      'id': id,
      'signature': signature,
    };
  }

  PasskeyLoginVerifyRequest copyWith({
    String? authenticatorData,
    String? challengeId,
    String? clientDataJson,
    String? id,
    String? signature,
  }) {
    return PasskeyLoginVerifyRequest(
      authenticatorData: authenticatorData ?? this.authenticatorData,
      challengeId: challengeId ?? this.challengeId,
      clientDataJson: clientDataJson ?? this.clientDataJson,
      id: id ?? this.id,
      signature: signature ?? this.signature,
    );
  }
}

/// Signed Ed25519 session token issued after a valid WebAuthn assertion.
class PasskeyLoginVerifyResponse {
  const PasskeyLoginVerifyResponse({
    required this.email,
    required this.expiresIn,
    required this.passkeyId,
    required this.sessionToken,
  });

  final String email;
  final int expiresIn;
  final String passkeyId;
  final String sessionToken;

  factory PasskeyLoginVerifyResponse.fromJson(Map<String, dynamic> json) {
    return PasskeyLoginVerifyResponse(
      email: json['email'] as String,
      expiresIn: (json['expires_in'] as num).toInt(),
      passkeyId: json['passkey_id'] as String,
      sessionToken: json['session_token'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'email': email,
      'expires_in': expiresIn,
      'passkey_id': passkeyId,
      'session_token': sessionToken,
    };
  }

  PasskeyLoginVerifyResponse copyWith({
    String? email,
    int? expiresIn,
    String? passkeyId,
    String? sessionToken,
  }) {
    return PasskeyLoginVerifyResponse(
      email: email ?? this.email,
      expiresIn: expiresIn ?? this.expiresIn,
      passkeyId: passkeyId ?? this.passkeyId,
      sessionToken: sessionToken ?? this.sessionToken,
    );
  }
}

/// Request options to register a new discoverable WebAuthn passkey.
class PasskeyRegisterOptionsRequest {
  const PasskeyRegisterOptionsRequest({
    this.label = '',
  });

  final String label;

  factory PasskeyRegisterOptionsRequest.fromJson(Map<String, dynamic> json) {
    return PasskeyRegisterOptionsRequest(
      label: json['label'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'label': label,
    };
  }

  PasskeyRegisterOptionsRequest copyWith({
    String? label,
  }) {
    return PasskeyRegisterOptionsRequest(
      label: label ?? this.label,
    );
  }
}

/// WebAuthn navigator.credentials.create parameters.
class PasskeyRegisterOptionsResponse {
  const PasskeyRegisterOptionsResponse({
    required this.challenge,
    required this.challengeId,
    this.excludeCredentials = const <String>[],
    required this.rpId,
    required this.rpName,
    this.timeoutMs = 60000,
    required this.userId,
    required this.userName,
  });

  final String challenge;
  final String challengeId;
  final List<String> excludeCredentials;
  final String rpId;
  final String rpName;
  final int timeoutMs;
  final String userId;
  final String userName;

  factory PasskeyRegisterOptionsResponse.fromJson(Map<String, dynamic> json) {
    return PasskeyRegisterOptionsResponse(
      challenge: json['challenge'] as String,
      challengeId: json['challenge_id'] as String,
      excludeCredentials: json['exclude_credentials'] == null ? const <String>[] : (json['exclude_credentials'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      rpId: json['rp_id'] as String,
      rpName: json['rp_name'] as String,
      timeoutMs: (json['timeout_ms'] as num?)?.toInt() ?? 60000,
      userId: json['user_id'] as String,
      userName: json['user_name'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'challenge': challenge,
      'challenge_id': challengeId,
      'exclude_credentials': excludeCredentials,
      'rp_id': rpId,
      'rp_name': rpName,
      'timeout_ms': timeoutMs,
      'user_id': userId,
      'user_name': userName,
    };
  }

  PasskeyRegisterOptionsResponse copyWith({
    String? challenge,
    String? challengeId,
    List<String>? excludeCredentials,
    String? rpId,
    String? rpName,
    int? timeoutMs,
    String? userId,
    String? userName,
  }) {
    return PasskeyRegisterOptionsResponse(
      challenge: challenge ?? this.challenge,
      challengeId: challengeId ?? this.challengeId,
      excludeCredentials: excludeCredentials ?? this.excludeCredentials,
      rpId: rpId ?? this.rpId,
      rpName: rpName ?? this.rpName,
      timeoutMs: timeoutMs ?? this.timeoutMs,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
    );
  }
}

/// Client attestation response submitted to finalize passkey registration.
class PasskeyRegisterVerifyRequest {
  const PasskeyRegisterVerifyRequest({
    required this.attestationObject,
    required this.challengeId,
    required this.clientDataJson,
    this.id = '',
    this.label = '',
    this.transports = const <String>[],
  });

  final String attestationObject;
  final String challengeId;
  final String clientDataJson;
  final String id;
  final String label;
  final List<String> transports;

  factory PasskeyRegisterVerifyRequest.fromJson(Map<String, dynamic> json) {
    return PasskeyRegisterVerifyRequest(
      attestationObject: json['attestation_object'] as String,
      challengeId: json['challenge_id'] as String,
      clientDataJson: json['client_data_json'] as String,
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? '',
      transports: json['transports'] == null ? const <String>[] : (json['transports'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attestation_object': attestationObject,
      'challenge_id': challengeId,
      'client_data_json': clientDataJson,
      'id': id,
      'label': label,
      'transports': transports,
    };
  }

  PasskeyRegisterVerifyRequest copyWith({
    String? attestationObject,
    String? challengeId,
    String? clientDataJson,
    String? id,
    String? label,
    List<String>? transports,
  }) {
    return PasskeyRegisterVerifyRequest(
      attestationObject: attestationObject ?? this.attestationObject,
      challengeId: challengeId ?? this.challengeId,
      clientDataJson: clientDataJson ?? this.clientDataJson,
      id: id ?? this.id,
      label: label ?? this.label,
      transports: transports ?? this.transports,
    );
  }
}

/// Public-key and readiness status for zero-config WebAuthn Passkey authentication.
class PasskeyStatusResponse {
  const PasskeyStatusResponse({
    this.activeCredentialHashes = const <String>[],
    required this.enabled,
    required this.hasCredentials,
    this.jwks = const <PasskeyJwk>[],
    this.rpId = '',
  });

  final List<String> activeCredentialHashes;
  final bool enabled;
  final bool hasCredentials;
  final List<PasskeyJwk> jwks;
  final String rpId;

  factory PasskeyStatusResponse.fromJson(Map<String, dynamic> json) {
    return PasskeyStatusResponse(
      activeCredentialHashes: json['active_credential_hashes'] == null ? const <String>[] : (json['active_credential_hashes'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      enabled: json['enabled'] as bool,
      hasCredentials: json['has_credentials'] as bool,
      jwks: json['jwks'] == null ? const <PasskeyJwk>[] : (json['jwks'] as List<dynamic>).map<PasskeyJwk>((dynamic e) => PasskeyJwk.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      rpId: json['rp_id'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'active_credential_hashes': activeCredentialHashes,
      'enabled': enabled,
      'has_credentials': hasCredentials,
      'jwks': jwks.map((PasskeyJwk e) => e.toJson()).toList(),
      'rp_id': rpId,
    };
  }

  PasskeyStatusResponse copyWith({
    List<String>? activeCredentialHashes,
    bool? enabled,
    bool? hasCredentials,
    List<PasskeyJwk>? jwks,
    String? rpId,
  }) {
    return PasskeyStatusResponse(
      activeCredentialHashes: activeCredentialHashes ?? this.activeCredentialHashes,
      enabled: enabled ?? this.enabled,
      hasCredentials: hasCredentials ?? this.hasCredentials,
      jwks: jwks ?? this.jwks,
      rpId: rpId ?? this.rpId,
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
    this.webConnectionIds = const <String>[],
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
  final List<String> webConnectionIds;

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
      webConnectionIds: json['web_connection_ids'] == null ? const <String>[] : (json['web_connection_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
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
      'web_connection_ids': webConnectionIds,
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
    List<String>? webConnectionIds,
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
      webConnectionIds: webConnectionIds ?? this.webConnectionIds,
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
    this.lastRunError,
    this.lastRunId,
    this.lastRunStatus,
    required this.recommendedTheme,
    this.sectionsCount = 0,
    required this.siteId,
    this.siteIdLocked = false,
    required this.siteTitle,
    this.sourcesCount = 0,
    this.specialSectionsCount = 0,
    this.status = SiteStatus.draft,
    required this.subdomain,
    required this.updatedAt,
  });

  final String blueprintId;
  final DateTime createdAt;
  final DeploymentTarget deploymentTarget;
  final bool hasPublishedSite;
  final String? lastRunError;
  final String? lastRunId;
  final HarnessRunStatus? lastRunStatus;
  final StyleTheme recommendedTheme;
  final int sectionsCount;
  final String siteId;
  final bool siteIdLocked;
  final String siteTitle;
  final int sourcesCount;
  final int specialSectionsCount;
  final SiteStatus status;
  final String subdomain;
  final DateTime updatedAt;

  factory PlanSummary.fromJson(Map<String, dynamic> json) {
    return PlanSummary(
      blueprintId: json['blueprint_id'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      hasPublishedSite: json['has_published_site'] as bool? ?? false,
      lastRunError: json['last_run_error'] as String?,
      lastRunId: json['last_run_id'] as String?,
      lastRunStatus: json['last_run_status'] == null ? null : HarnessRunStatus.fromJson(json['last_run_status'] as String),
      recommendedTheme: StyleTheme.fromJson(json['recommended_theme'] as String),
      sectionsCount: (json['sections_count'] as num?)?.toInt() ?? 0,
      siteId: json['site_id'] as String,
      siteIdLocked: json['site_id_locked'] as bool? ?? false,
      siteTitle: json['site_title'] as String,
      sourcesCount: (json['sources_count'] as num?)?.toInt() ?? 0,
      specialSectionsCount: (json['special_sections_count'] as num?)?.toInt() ?? 0,
      status: json['status'] == null ? SiteStatus.draft : SiteStatus.fromJson(json['status'] as String),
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
      if (lastRunError case final v?) 'last_run_error': v,
      if (lastRunId case final v?) 'last_run_id': v,
      if (lastRunStatus case final v?) 'last_run_status': v.toJson(),
      'recommended_theme': recommendedTheme.toJson(),
      'sections_count': sectionsCount,
      'site_id': siteId,
      'site_id_locked': siteIdLocked,
      'site_title': siteTitle,
      'sources_count': sourcesCount,
      'special_sections_count': specialSectionsCount,
      'status': status.toJson(),
      'subdomain': subdomain,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  PlanSummary copyWith({
    String? blueprintId,
    DateTime? createdAt,
    DeploymentTarget? deploymentTarget,
    bool? hasPublishedSite,
    Object? lastRunError = _unset,
    Object? lastRunId = _unset,
    Object? lastRunStatus = _unset,
    StyleTheme? recommendedTheme,
    int? sectionsCount,
    String? siteId,
    bool? siteIdLocked,
    String? siteTitle,
    int? sourcesCount,
    int? specialSectionsCount,
    SiteStatus? status,
    String? subdomain,
    DateTime? updatedAt,
  }) {
    return PlanSummary(
      blueprintId: blueprintId ?? this.blueprintId,
      createdAt: createdAt ?? this.createdAt,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      hasPublishedSite: hasPublishedSite ?? this.hasPublishedSite,
      lastRunError: identical(lastRunError, _unset) ? this.lastRunError : lastRunError as String?,
      lastRunId: identical(lastRunId, _unset) ? this.lastRunId : lastRunId as String?,
      lastRunStatus: identical(lastRunStatus, _unset) ? this.lastRunStatus : lastRunStatus as HarnessRunStatus?,
      recommendedTheme: recommendedTheme ?? this.recommendedTheme,
      sectionsCount: sectionsCount ?? this.sectionsCount,
      siteId: siteId ?? this.siteId,
      siteIdLocked: siteIdLocked ?? this.siteIdLocked,
      siteTitle: siteTitle ?? this.siteTitle,
      sourcesCount: sourcesCount ?? this.sourcesCount,
      specialSectionsCount: specialSectionsCount ?? this.specialSectionsCount,
      status: status ?? this.status,
      subdomain: subdomain ?? this.subdomain,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Catalog item creation or update proposed via MCP (optional item_id updates existing).
class ProposedCatalogUpsert {
  const ProposedCatalogUpsert({
    this.attributes = const <String, dynamic>{},
    this.category,
    this.collectionName = 'catalog',
    this.description,
    this.itemId,
    this.manuallyEdited = true,
    this.mediaAssetIds = const <String>[],
    this.summary,
    this.tags = const <String>[],
    this.title,
    this.translations = const <String, dynamic>{},
    this.url,
  });

  final Map<String, dynamic> attributes;
  final String? category;
  final String collectionName;
  final String? description;
  final String? itemId;
  final bool manuallyEdited;
  final List<String> mediaAssetIds;
  final String? summary;
  final List<String> tags;
  final String? title;
  final Map<String, dynamic> translations;
  final String? url;

  factory ProposedCatalogUpsert.fromJson(Map<String, dynamic> json) {
    return ProposedCatalogUpsert(
      attributes: json['attributes'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['attributes'] as Map<dynamic, dynamic>),
      category: json['category'] as String?,
      collectionName: json['collection_name'] as String? ?? 'catalog',
      description: json['description'] as String?,
      itemId: json['item_id'] as String?,
      manuallyEdited: json['manually_edited'] as bool? ?? true,
      mediaAssetIds: json['media_asset_ids'] == null ? const <String>[] : (json['media_asset_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      summary: json['summary'] as String?,
      tags: json['tags'] == null ? const <String>[] : (json['tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      title: json['title'] as String?,
      translations: json['translations'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['translations'] as Map<dynamic, dynamic>),
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attributes': attributes,
      if (category case final v?) 'category': v,
      'collection_name': collectionName,
      if (description case final v?) 'description': v,
      if (itemId case final v?) 'item_id': v,
      'manually_edited': manuallyEdited,
      'media_asset_ids': mediaAssetIds,
      if (summary case final v?) 'summary': v,
      'tags': tags,
      if (title case final v?) 'title': v,
      'translations': translations,
      if (url case final v?) 'url': v,
    };
  }

  ProposedCatalogUpsert copyWith({
    Map<String, dynamic>? attributes,
    Object? category = _unset,
    String? collectionName,
    Object? description = _unset,
    Object? itemId = _unset,
    bool? manuallyEdited,
    List<String>? mediaAssetIds,
    Object? summary = _unset,
    List<String>? tags,
    Object? title = _unset,
    Map<String, dynamic>? translations,
    Object? url = _unset,
  }) {
    return ProposedCatalogUpsert(
      attributes: attributes ?? this.attributes,
      category: identical(category, _unset) ? this.category : category as String?,
      collectionName: collectionName ?? this.collectionName,
      description: identical(description, _unset) ? this.description : description as String?,
      itemId: identical(itemId, _unset) ? this.itemId : itemId as String?,
      manuallyEdited: manuallyEdited ?? this.manuallyEdited,
      mediaAssetIds: mediaAssetIds ?? this.mediaAssetIds,
      summary: identical(summary, _unset) ? this.summary : summary as String?,
      tags: tags ?? this.tags,
      title: identical(title, _unset) ? this.title : title as String?,
      translations: translations ?? this.translations,
      url: identical(url, _unset) ? this.url : url as String?,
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

/// Cloud Pub/Sub push HTTP request envelope.
class PubSubPushEnvelope {
  const PubSubPushEnvelope({
    required this.message,
    this.subscription,
  });

  final PubSubPushMessage message;
  final String? subscription;

  factory PubSubPushEnvelope.fromJson(Map<String, dynamic> json) {
    return PubSubPushEnvelope(
      message: PubSubPushMessage.fromJson(Map<String, dynamic>.from(json['message'] as Map<dynamic, dynamic>)),
      subscription: json['subscription'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'message': message.toJson(),
      if (subscription case final v?) 'subscription': v,
    };
  }

  PubSubPushEnvelope copyWith({
    PubSubPushMessage? message,
    Object? subscription = _unset,
  }) {
    return PubSubPushEnvelope(
      message: message ?? this.message,
      subscription: identical(subscription, _unset) ? this.subscription : subscription as String?,
    );
  }
}

/// Cloud Pub/Sub push message payload.
class PubSubPushMessage {
  const PubSubPushMessage({
    this.attributes = const <String, String>{},
    this.data = '',
    this.messageid,
    this.publishtime,
  });

  final Map<String, String> attributes;
  final String data;
  final String? messageid;
  final String? publishtime;

  factory PubSubPushMessage.fromJson(Map<String, dynamic> json) {
    return PubSubPushMessage(
      attributes: json['attributes'] == null ? const <String, String>{} : (json['attributes'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      data: json['data'] as String? ?? '',
      messageid: json['messageId'] as String?,
      publishtime: json['publishTime'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attributes': attributes,
      'data': data,
      if (messageid case final v?) 'messageId': v,
      if (publishtime case final v?) 'publishTime': v,
    };
  }

  PubSubPushMessage copyWith({
    Map<String, String>? attributes,
    String? data,
    Object? messageid = _unset,
    Object? publishtime = _unset,
  }) {
    return PubSubPushMessage(
      attributes: attributes ?? this.attributes,
      data: data ?? this.data,
      messageid: identical(messageid, _unset) ? this.messageid : messageid as String?,
      publishtime: identical(publishtime, _unset) ? this.publishtime : publishtime as String?,
    );
  }
}

/// Global legal owner & privacy transparency metadata served to public websites.
class PublicLegalConfig {
  const PublicLegalConfig({
    this.aiLoggingEnabled = true,
    this.contactEmail = '',
    this.ownerName = '',
    this.retentionDays = 30,
  });

  final bool aiLoggingEnabled;
  final String contactEmail;
  final String ownerName;
  final int retentionDays;

  factory PublicLegalConfig.fromJson(Map<String, dynamic> json) {
    return PublicLegalConfig(
      aiLoggingEnabled: json['ai_logging_enabled'] as bool? ?? true,
      contactEmail: json['contact_email'] as String? ?? '',
      ownerName: json['owner_name'] as String? ?? '',
      retentionDays: (json['retention_days'] as num?)?.toInt() ?? 30,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'ai_logging_enabled': aiLoggingEnabled,
      'contact_email': contactEmail,
      'owner_name': ownerName,
      'retention_days': retentionDays,
    };
  }

  PublicLegalConfig copyWith({
    bool? aiLoggingEnabled,
    String? contactEmail,
    String? ownerName,
    int? retentionDays,
  }) {
    return PublicLegalConfig(
      aiLoggingEnabled: aiLoggingEnabled ?? this.aiLoggingEnabled,
      contactEmail: contactEmail ?? this.contactEmail,
      ownerName: ownerName ?? this.ownerName,
      retentionDays: retentionDays ?? this.retentionDays,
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
    this.sectionId,
    this.sourceIds = const <String>[],
    this.topKDefault = 4,
  });

  final String collectionName;
  final int dimensions;
  final RagDistanceMeasure distanceMeasure;
  final String embeddingModel;
  final String indexId;
  final String? sectionId;
  final List<String> sourceIds;
  final int topKDefault;

  factory RagIndexConfig.fromJson(Map<String, dynamic> json) {
    return RagIndexConfig(
      collectionName: json['collection_name'] as String,
      dimensions: (json['dimensions'] as num?)?.toInt() ?? 768,
      distanceMeasure: json['distance_measure'] == null ? RagDistanceMeasure.cosine : RagDistanceMeasure.fromJson(json['distance_measure'] as String),
      embeddingModel: json['embedding_model'] as String? ?? 'gemini-embedding-001',
      indexId: json['index_id'] as String,
      sectionId: json['section_id'] as String?,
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
      if (sectionId case final v?) 'section_id': v,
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
    Object? sectionId = _unset,
    List<String>? sourceIds,
    int? topKDefault,
  }) {
    return RagIndexConfig(
      collectionName: collectionName ?? this.collectionName,
      dimensions: dimensions ?? this.dimensions,
      distanceMeasure: distanceMeasure ?? this.distanceMeasure,
      embeddingModel: embeddingModel ?? this.embeddingModel,
      indexId: indexId ?? this.indexId,
      sectionId: identical(sectionId, _unset) ? this.sectionId : sectionId as String?,
      sourceIds: sourceIds ?? this.sourceIds,
      topKDefault: topKDefault ?? this.topKDefault,
    );
  }
}

/// Isolated per-instance RAG assistant configuration with task-scoped guardrails.
class RagSectionConfig {
  const RagSectionConfig({
    this.guardrailConnectionId,
    this.guardrailConnectionName,
    this.guardrailFailurePolicy = GuardrailFailurePolicy.failOpen,
    this.guardrailSystem1Enabled = true,
    this.includeSyncSources = false,
    this.latexPdfMode = false,
    this.latexTemplate = '',
    this.passImagesAtRuntime = false,
    this.ragIndexId = '',
    this.ragMode = RagMode.markdownAssistant,
    this.taskGuardrailInstructions = '',
    this.webContextConfig = const WebContextSubmodulesConfig(),
  });

  final String? guardrailConnectionId;
  final String? guardrailConnectionName;
  final GuardrailFailurePolicy guardrailFailurePolicy;
  final bool guardrailSystem1Enabled;
  final bool includeSyncSources;
  final bool latexPdfMode;
  final String latexTemplate;
  final bool passImagesAtRuntime;
  final String ragIndexId;
  final RagMode ragMode;
  final String taskGuardrailInstructions;
  final WebContextSubmodulesConfig webContextConfig;

  factory RagSectionConfig.fromJson(Map<String, dynamic> json) {
    return RagSectionConfig(
      guardrailConnectionId: json['guardrail_connection_id'] as String?,
      guardrailConnectionName: json['guardrail_connection_name'] as String?,
      guardrailFailurePolicy: json['guardrail_failure_policy'] == null ? GuardrailFailurePolicy.failOpen : GuardrailFailurePolicy.fromJson(json['guardrail_failure_policy'] as String),
      guardrailSystem1Enabled: json['guardrail_system1_enabled'] as bool? ?? true,
      includeSyncSources: json['include_sync_sources'] as bool? ?? false,
      latexPdfMode: json['latex_pdf_mode'] as bool? ?? false,
      latexTemplate: json['latex_template'] as String? ?? '',
      passImagesAtRuntime: json['pass_images_at_runtime'] as bool? ?? false,
      ragIndexId: json['rag_index_id'] as String? ?? '',
      ragMode: json['rag_mode'] == null ? RagMode.markdownAssistant : RagMode.fromJson(json['rag_mode'] as String),
      taskGuardrailInstructions: json['task_guardrail_instructions'] as String? ?? '',
      webContextConfig: json['web_context_config'] == null ? const WebContextSubmodulesConfig() : WebContextSubmodulesConfig.fromJson(Map<String, dynamic>.from(json['web_context_config'] as Map<dynamic, dynamic>)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (guardrailConnectionId case final v?) 'guardrail_connection_id': v,
      if (guardrailConnectionName case final v?) 'guardrail_connection_name': v,
      'guardrail_failure_policy': guardrailFailurePolicy.toJson(),
      'guardrail_system1_enabled': guardrailSystem1Enabled,
      'include_sync_sources': includeSyncSources,
      'latex_pdf_mode': latexPdfMode,
      'latex_template': latexTemplate,
      'pass_images_at_runtime': passImagesAtRuntime,
      'rag_index_id': ragIndexId,
      'rag_mode': ragMode.toJson(),
      'task_guardrail_instructions': taskGuardrailInstructions,
      'web_context_config': webContextConfig.toJson(),
    };
  }

  RagSectionConfig copyWith({
    Object? guardrailConnectionId = _unset,
    Object? guardrailConnectionName = _unset,
    GuardrailFailurePolicy? guardrailFailurePolicy,
    bool? guardrailSystem1Enabled,
    bool? includeSyncSources,
    bool? latexPdfMode,
    String? latexTemplate,
    bool? passImagesAtRuntime,
    String? ragIndexId,
    RagMode? ragMode,
    String? taskGuardrailInstructions,
    WebContextSubmodulesConfig? webContextConfig,
  }) {
    return RagSectionConfig(
      guardrailConnectionId: identical(guardrailConnectionId, _unset) ? this.guardrailConnectionId : guardrailConnectionId as String?,
      guardrailConnectionName: identical(guardrailConnectionName, _unset) ? this.guardrailConnectionName : guardrailConnectionName as String?,
      guardrailFailurePolicy: guardrailFailurePolicy ?? this.guardrailFailurePolicy,
      guardrailSystem1Enabled: guardrailSystem1Enabled ?? this.guardrailSystem1Enabled,
      includeSyncSources: includeSyncSources ?? this.includeSyncSources,
      latexPdfMode: latexPdfMode ?? this.latexPdfMode,
      latexTemplate: latexTemplate ?? this.latexTemplate,
      passImagesAtRuntime: passImagesAtRuntime ?? this.passImagesAtRuntime,
      ragIndexId: ragIndexId ?? this.ragIndexId,
      ragMode: ragMode ?? this.ragMode,
      taskGuardrailInstructions: taskGuardrailInstructions ?? this.taskGuardrailInstructions,
      webContextConfig: webContextConfig ?? this.webContextConfig,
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

/// Optional rejection reason supplied by the administrator.
class RejectSiteEditProposalRequest {
  const RejectSiteEditProposalRequest({
    this.reason,
  });

  final String? reason;

  factory RejectSiteEditProposalRequest.fromJson(Map<String, dynamic> json) {
    return RejectSiteEditProposalRequest(
      reason: json['reason'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (reason case final v?) 'reason': v,
    };
  }

  RejectSiteEditProposalRequest copyWith({
    Object? reason = _unset,
  }) {
    return RejectSiteEditProposalRequest(
      reason: identical(reason, _unset) ? this.reason : reason as String?,
    );
  }
}

/// Result after rejecting an edit proposal without modifying the live site.
class RejectSiteEditProposalResponse {
  const RejectSiteEditProposalResponse({
    required this.proposal,
  });

  final SiteEditProposal proposal;

  factory RejectSiteEditProposalResponse.fromJson(Map<String, dynamic> json) {
    return RejectSiteEditProposalResponse(
      proposal: SiteEditProposal.fromJson(Map<String, dynamic>.from(json['proposal'] as Map<dynamic, dynamic>)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'proposal': proposal.toJson(),
    };
  }

  RejectSiteEditProposalResponse copyWith({
    SiteEditProposal? proposal,
  }) {
    return RejectSiteEditProposalResponse(
      proposal: proposal ?? this.proposal,
    );
  }
}

/// Public tenant resolution payload for Astro web_engine (root or subdomain).
class ResolveSiteResponse {
  const ResolveSiteResponse({
    this.found = false,
    this.isRootPortfolio = false,
    this.legal = const PublicLegalConfig(),
    this.maintenanceMode = false,
    this.reason = 'ok',
    this.siteId,
    this.siteSpec,
    this.siteTitle,
    this.subdomain,
  });

  final bool found;
  final bool isRootPortfolio;
  final PublicLegalConfig legal;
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
      legal: json['legal'] == null ? const PublicLegalConfig() : PublicLegalConfig.fromJson(Map<String, dynamic>.from(json['legal'] as Map<dynamic, dynamic>)),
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
      'legal': legal.toJson(),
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
    PublicLegalConfig? legal,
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
      legal: legal ?? this.legal,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      reason: reason ?? this.reason,
      siteId: identical(siteId, _unset) ? this.siteId : siteId as String?,
      siteSpec: identical(siteSpec, _unset) ? this.siteSpec : siteSpec as SiteSpec?,
      siteTitle: identical(siteTitle, _unset) ? this.siteTitle : siteTitle as String?,
      subdomain: identical(subdomain, _unset) ? this.subdomain : subdomain as String?,
    );
  }
}

/// Confirmation payload after restoring a historical SiteSpec snapshot.
class RestoreVersionResponse {
  const RestoreVersionResponse({
    required this.restoredFromVersion,
    required this.siteId,
    required this.siteSpec,
  });

  final int restoredFromVersion;
  final String siteId;
  final SiteSpec siteSpec;

  factory RestoreVersionResponse.fromJson(Map<String, dynamic> json) {
    return RestoreVersionResponse(
      restoredFromVersion: (json['restored_from_version'] as num).toInt(),
      siteId: json['site_id'] as String,
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'restored_from_version': restoredFromVersion,
      'site_id': siteId,
      'site_spec': siteSpec.toJson(),
    };
  }

  RestoreVersionResponse copyWith({
    int? restoredFromVersion,
    String? siteId,
    SiteSpec? siteSpec,
  }) {
    return RestoreVersionResponse(
      restoredFromVersion: restoredFromVersion ?? this.restoredFromVersion,
      siteId: siteId ?? this.siteId,
      siteSpec: siteSpec ?? this.siteSpec,
    );
  }
}

/// Verified public web source fetched or grounded during a visitor action.
class RetrievedWebSource {
  const RetrievedWebSource({
    this.cached = false,
    required this.mode,
    this.snippet = '',
    this.title = '',
    required this.url,
  });

  final bool cached;
  final WebSourceMode mode;
  final String snippet;
  final String title;
  final String url;

  factory RetrievedWebSource.fromJson(Map<String, dynamic> json) {
    return RetrievedWebSource(
      cached: json['cached'] as bool? ?? false,
      mode: WebSourceMode.fromJson(json['mode'] as String),
      snippet: json['snippet'] as String? ?? '',
      title: json['title'] as String? ?? '',
      url: json['url'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cached': cached,
      'mode': mode.toJson(),
      'snippet': snippet,
      'title': title,
      'url': url,
    };
  }

  RetrievedWebSource copyWith({
    bool? cached,
    WebSourceMode? mode,
    String? snippet,
    String? title,
    String? url,
  }) {
    return RetrievedWebSource(
      cached: cached ?? this.cached,
      mode: mode ?? this.mode,
      snippet: snippet ?? this.snippet,
      title: title ?? this.title,
      url: url ?? this.url,
    );
  }
}

/// Isolated sandboxed iframe settings for arbitrary user-approved HTML blocks.
class SandboxIframeConfig {
  const SandboxIframeConfig({
    this.enabled = false,
    this.frameless = false,
    this.heightPx = 320,
    this.htmlContent = '',
    this.sandboxAttributes = const <String>['allow-scripts'],
    this.titleEn,
    this.titleEs,
  });

  final bool enabled;
  final bool frameless;
  final int heightPx;
  final String htmlContent;
  final List<String> sandboxAttributes;
  final String? titleEn;
  final String? titleEs;

  factory SandboxIframeConfig.fromJson(Map<String, dynamic> json) {
    return SandboxIframeConfig(
      enabled: json['enabled'] as bool? ?? false,
      frameless: json['frameless'] as bool? ?? false,
      heightPx: (json['height_px'] as num?)?.toInt() ?? 320,
      htmlContent: json['html_content'] as String? ?? '',
      sandboxAttributes: json['sandbox_attributes'] == null ? const <String>['allow-scripts'] : (json['sandbox_attributes'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      titleEn: json['title_en'] as String?,
      titleEs: json['title_es'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'enabled': enabled,
      'frameless': frameless,
      'height_px': heightPx,
      'html_content': htmlContent,
      'sandbox_attributes': sandboxAttributes,
      if (titleEn case final v?) 'title_en': v,
      if (titleEs case final v?) 'title_es': v,
    };
  }

  SandboxIframeConfig copyWith({
    bool? enabled,
    bool? frameless,
    int? heightPx,
    String? htmlContent,
    List<String>? sandboxAttributes,
    Object? titleEn = _unset,
    Object? titleEs = _unset,
  }) {
    return SandboxIframeConfig(
      enabled: enabled ?? this.enabled,
      frameless: frameless ?? this.frameless,
      heightPx: heightPx ?? this.heightPx,
      htmlContent: htmlContent ?? this.htmlContent,
      sandboxAttributes: sandboxAttributes ?? this.sandboxAttributes,
      titleEn: identical(titleEn, _unset) ? this.titleEn : titleEn as String?,
      titleEs: identical(titleEs, _unset) ? this.titleEs : titleEs as String?,
    );
  }
}

/// Persist an editable v3 project blueprint draft without invoking any LLM.
class SaveDraftRequest {
  const SaveDraftRequest({
    required this.blueprint,
  });

  final SiteBlueprint blueprint;

  factory SaveDraftRequest.fromJson(Map<String, dynamic> json) {
    return SaveDraftRequest(
      blueprint: SiteBlueprint.fromJson(Map<String, dynamic>.from(json['blueprint'] as Map<dynamic, dynamic>)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blueprint': blueprint.toJson(),
    };
  }

  SaveDraftRequest copyWith({
    SiteBlueprint? blueprint,
  }) {
    return SaveDraftRequest(
      blueprint: blueprint ?? this.blueprint,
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
    this.blueprintId,
    required this.files,
    this.isDraft = false,
    required this.siteId,
  });

  final String? blueprintId;
  final List<SignedUrlFileItem> files;
  final bool isDraft;
  final String siteId;

  factory SignedUrlRequest.fromJson(Map<String, dynamic> json) {
    return SignedUrlRequest(
      blueprintId: json['blueprint_id'] as String?,
      files: (json['files'] as List<dynamic>).map<SignedUrlFileItem>((dynamic e) => SignedUrlFileItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      isDraft: json['is_draft'] as bool? ?? false,
      siteId: json['site_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (blueprintId case final v?) 'blueprint_id': v,
      'files': files.map((SignedUrlFileItem e) => e.toJson()).toList(),
      'is_draft': isDraft,
      'site_id': siteId,
    };
  }

  SignedUrlRequest copyWith({
    Object? blueprintId = _unset,
    List<SignedUrlFileItem>? files,
    bool? isDraft,
    String? siteId,
  }) {
    return SignedUrlRequest(
      blueprintId: identical(blueprintId, _unset) ? this.blueprintId : blueprintId as String?,
      files: files ?? this.files,
      isDraft: isDraft ?? this.isDraft,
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
    this.customDesignMd,
    this.decisionConnectionId,
    this.decisionConnectionName,
    this.defaultLocale = LocaleCode.es,
    this.deploymentTarget = DeploymentTarget.gcpPrimary,
    this.designTokens = const DesignTokens(),
    this.enabledVisualEffects = const <String>[],
    this.estimatedMonthlyCostUsd = 0.0,
    this.generalInstructions = '',
    this.generalReferenceSources = const <ContextSource>[],
    this.guardrailConnectionId,
    this.guardrailConnectionName,
    this.harnessLimits = const HarnessBudgetLimits(),
    this.inferenceBindings = const <InferenceBinding>[],
    this.iterationInstructions = '',
    this.lastRunError,
    this.lastRunId,
    this.lastRunStatus,
    this.plannerRationale = '',
    this.ragIndexes = const <RagIndexConfig>[],
    this.recommendedTheme = StyleTheme.bento,
    this.sections = const <SectionBlueprint>[],
    this.selectableStyleIds = const <String>[],
    this.showThemeSelector = true,
    this.siteDescription = '',
    required this.siteId,
    this.siteIdLocked = false,
    required this.siteTitle,
    this.sources = const <ContextSource>[],
    this.specialSections = const <SpecialSectionSpec>[],
    this.status = SiteStatus.draft,
    this.styleId,
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    required this.updatedAt,
    this.visitorRateLimitPerMin = 30,
    this.visualEffectsMode = VisualEffectsMode.auto,
    this.webConnectionId,
    this.webConnectionIds = const <String>[],
    this.webConnectionName,
    this.webConnectionNames = const <String>[],
  });

  final String blueprintId;
  final List<CatalogItem> catalogItems;
  final List<FirestoreCollectionSchema> collections;
  final DateTime createdAt;
  final String? creationConnectionId;
  final String? creationConnectionName;
  final String? customDesignMd;
  final String? decisionConnectionId;
  final String? decisionConnectionName;
  final LocaleCode defaultLocale;
  final DeploymentTarget deploymentTarget;
  final DesignTokens designTokens;
  final List<String> enabledVisualEffects;
  final double estimatedMonthlyCostUsd;
  final String generalInstructions;
  final List<ContextSource> generalReferenceSources;
  final String? guardrailConnectionId;
  final String? guardrailConnectionName;
  final HarnessBudgetLimits harnessLimits;
  final List<InferenceBinding> inferenceBindings;
  final String iterationInstructions;
  final String? lastRunError;
  final String? lastRunId;
  final HarnessRunStatus? lastRunStatus;
  final String plannerRationale;
  final List<RagIndexConfig> ragIndexes;
  final StyleTheme recommendedTheme;
  final List<SectionBlueprint> sections;
  final List<String> selectableStyleIds;
  final bool showThemeSelector;
  final String siteDescription;
  final String siteId;
  final bool siteIdLocked;
  final String siteTitle;
  final List<ContextSource> sources;
  final List<SpecialSectionSpec> specialSections;
  final SiteStatus status;
  final String? styleId;
  final String subdomain;
  final List<LocaleCode> supportedLocales;
  final DateTime updatedAt;
  final int visitorRateLimitPerMin;
  final VisualEffectsMode visualEffectsMode;
  final String? webConnectionId;
  final List<String> webConnectionIds;
  final String? webConnectionName;
  final List<String> webConnectionNames;

  factory SiteBlueprint.fromJson(Map<String, dynamic> json) {
    return SiteBlueprint(
      blueprintId: json['blueprint_id'] as String,
      catalogItems: json['catalog_items'] == null ? const <CatalogItem>[] : (json['catalog_items'] as List<dynamic>).map<CatalogItem>((dynamic e) => CatalogItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      collections: json['collections'] == null ? const <FirestoreCollectionSchema>[] : (json['collections'] as List<dynamic>).map<FirestoreCollectionSchema>((dynamic e) => FirestoreCollectionSchema.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      createdAt: DateTime.parse(json['created_at'] as String),
      creationConnectionId: json['creation_connection_id'] as String?,
      creationConnectionName: json['creation_connection_name'] as String?,
      customDesignMd: json['custom_design_md'] as String?,
      decisionConnectionId: json['decision_connection_id'] as String?,
      decisionConnectionName: json['decision_connection_name'] as String?,
      defaultLocale: json['default_locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['default_locale'] as String),
      deploymentTarget: json['deployment_target'] == null ? DeploymentTarget.gcpPrimary : DeploymentTarget.fromJson(json['deployment_target'] as String),
      designTokens: json['design_tokens'] == null ? const DesignTokens() : DesignTokens.fromJson(Map<String, dynamic>.from(json['design_tokens'] as Map<dynamic, dynamic>)),
      enabledVisualEffects: json['enabled_visual_effects'] == null ? const <String>[] : (json['enabled_visual_effects'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      estimatedMonthlyCostUsd: (json['estimated_monthly_cost_usd'] as num?)?.toDouble() ?? 0.0,
      generalInstructions: json['general_instructions'] as String? ?? '',
      generalReferenceSources: json['general_reference_sources'] == null ? const <ContextSource>[] : (json['general_reference_sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      guardrailConnectionId: json['guardrail_connection_id'] as String?,
      guardrailConnectionName: json['guardrail_connection_name'] as String?,
      harnessLimits: json['harness_limits'] == null ? const HarnessBudgetLimits() : HarnessBudgetLimits.fromJson(Map<String, dynamic>.from(json['harness_limits'] as Map<dynamic, dynamic>)),
      inferenceBindings: json['inference_bindings'] == null ? const <InferenceBinding>[] : (json['inference_bindings'] as List<dynamic>).map<InferenceBinding>((dynamic e) => InferenceBinding.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      iterationInstructions: json['iteration_instructions'] as String? ?? '',
      lastRunError: json['last_run_error'] as String?,
      lastRunId: json['last_run_id'] as String?,
      lastRunStatus: json['last_run_status'] == null ? null : HarnessRunStatus.fromJson(json['last_run_status'] as String),
      plannerRationale: json['planner_rationale'] as String? ?? '',
      ragIndexes: json['rag_indexes'] == null ? const <RagIndexConfig>[] : (json['rag_indexes'] as List<dynamic>).map<RagIndexConfig>((dynamic e) => RagIndexConfig.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      recommendedTheme: json['recommended_theme'] == null ? StyleTheme.bento : StyleTheme.fromJson(json['recommended_theme'] as String),
      sections: json['sections'] == null ? const <SectionBlueprint>[] : (json['sections'] as List<dynamic>).map<SectionBlueprint>((dynamic e) => SectionBlueprint.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      selectableStyleIds: json['selectable_style_ids'] == null ? const <String>[] : (json['selectable_style_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      showThemeSelector: json['show_theme_selector'] as bool? ?? true,
      siteDescription: json['site_description'] as String? ?? '',
      siteId: json['site_id'] as String,
      siteIdLocked: json['site_id_locked'] as bool? ?? false,
      siteTitle: json['site_title'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      specialSections: json['special_sections'] == null ? const <SpecialSectionSpec>[] : (json['special_sections'] as List<dynamic>).map<SpecialSectionSpec>((dynamic e) => SpecialSectionSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      status: json['status'] == null ? SiteStatus.draft : SiteStatus.fromJson(json['status'] as String),
      styleId: json['style_id'] as String?,
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      visitorRateLimitPerMin: (json['visitor_rate_limit_per_min'] as num?)?.toInt() ?? 30,
      visualEffectsMode: json['visual_effects_mode'] == null ? VisualEffectsMode.auto : VisualEffectsMode.fromJson(json['visual_effects_mode'] as String),
      webConnectionId: json['web_connection_id'] as String?,
      webConnectionIds: json['web_connection_ids'] == null ? const <String>[] : (json['web_connection_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      webConnectionName: json['web_connection_name'] as String?,
      webConnectionNames: json['web_connection_names'] == null ? const <String>[] : (json['web_connection_names'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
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
      if (customDesignMd case final v?) 'custom_design_md': v,
      if (decisionConnectionId case final v?) 'decision_connection_id': v,
      if (decisionConnectionName case final v?) 'decision_connection_name': v,
      'default_locale': defaultLocale.toJson(),
      'deployment_target': deploymentTarget.toJson(),
      'design_tokens': designTokens.toJson(),
      'enabled_visual_effects': enabledVisualEffects,
      'estimated_monthly_cost_usd': estimatedMonthlyCostUsd,
      'general_instructions': generalInstructions,
      'general_reference_sources': generalReferenceSources.map((ContextSource e) => e.toJson()).toList(),
      if (guardrailConnectionId case final v?) 'guardrail_connection_id': v,
      if (guardrailConnectionName case final v?) 'guardrail_connection_name': v,
      'harness_limits': harnessLimits.toJson(),
      'inference_bindings': inferenceBindings.map((InferenceBinding e) => e.toJson()).toList(),
      'iteration_instructions': iterationInstructions,
      if (lastRunError case final v?) 'last_run_error': v,
      if (lastRunId case final v?) 'last_run_id': v,
      if (lastRunStatus case final v?) 'last_run_status': v.toJson(),
      'planner_rationale': plannerRationale,
      'rag_indexes': ragIndexes.map((RagIndexConfig e) => e.toJson()).toList(),
      'recommended_theme': recommendedTheme.toJson(),
      'sections': sections.map((SectionBlueprint e) => e.toJson()).toList(),
      'selectable_style_ids': selectableStyleIds,
      'show_theme_selector': showThemeSelector,
      'site_description': siteDescription,
      'site_id': siteId,
      'site_id_locked': siteIdLocked,
      'site_title': siteTitle,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      'special_sections': specialSections.map((SpecialSectionSpec e) => e.toJson()).toList(),
      'status': status.toJson(),
      if (styleId case final v?) 'style_id': v,
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'visitor_rate_limit_per_min': visitorRateLimitPerMin,
      'visual_effects_mode': visualEffectsMode.toJson(),
      if (webConnectionId case final v?) 'web_connection_id': v,
      'web_connection_ids': webConnectionIds,
      if (webConnectionName case final v?) 'web_connection_name': v,
      'web_connection_names': webConnectionNames,
    };
  }

  SiteBlueprint copyWith({
    String? blueprintId,
    List<CatalogItem>? catalogItems,
    List<FirestoreCollectionSchema>? collections,
    DateTime? createdAt,
    Object? creationConnectionId = _unset,
    Object? creationConnectionName = _unset,
    Object? customDesignMd = _unset,
    Object? decisionConnectionId = _unset,
    Object? decisionConnectionName = _unset,
    LocaleCode? defaultLocale,
    DeploymentTarget? deploymentTarget,
    DesignTokens? designTokens,
    List<String>? enabledVisualEffects,
    double? estimatedMonthlyCostUsd,
    String? generalInstructions,
    List<ContextSource>? generalReferenceSources,
    Object? guardrailConnectionId = _unset,
    Object? guardrailConnectionName = _unset,
    HarnessBudgetLimits? harnessLimits,
    List<InferenceBinding>? inferenceBindings,
    String? iterationInstructions,
    Object? lastRunError = _unset,
    Object? lastRunId = _unset,
    Object? lastRunStatus = _unset,
    String? plannerRationale,
    List<RagIndexConfig>? ragIndexes,
    StyleTheme? recommendedTheme,
    List<SectionBlueprint>? sections,
    List<String>? selectableStyleIds,
    bool? showThemeSelector,
    String? siteDescription,
    String? siteId,
    bool? siteIdLocked,
    String? siteTitle,
    List<ContextSource>? sources,
    List<SpecialSectionSpec>? specialSections,
    SiteStatus? status,
    Object? styleId = _unset,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
    DateTime? updatedAt,
    int? visitorRateLimitPerMin,
    VisualEffectsMode? visualEffectsMode,
    Object? webConnectionId = _unset,
    List<String>? webConnectionIds,
    Object? webConnectionName = _unset,
    List<String>? webConnectionNames,
  }) {
    return SiteBlueprint(
      blueprintId: blueprintId ?? this.blueprintId,
      catalogItems: catalogItems ?? this.catalogItems,
      collections: collections ?? this.collections,
      createdAt: createdAt ?? this.createdAt,
      creationConnectionId: identical(creationConnectionId, _unset) ? this.creationConnectionId : creationConnectionId as String?,
      creationConnectionName: identical(creationConnectionName, _unset) ? this.creationConnectionName : creationConnectionName as String?,
      customDesignMd: identical(customDesignMd, _unset) ? this.customDesignMd : customDesignMd as String?,
      decisionConnectionId: identical(decisionConnectionId, _unset) ? this.decisionConnectionId : decisionConnectionId as String?,
      decisionConnectionName: identical(decisionConnectionName, _unset) ? this.decisionConnectionName : decisionConnectionName as String?,
      defaultLocale: defaultLocale ?? this.defaultLocale,
      deploymentTarget: deploymentTarget ?? this.deploymentTarget,
      designTokens: designTokens ?? this.designTokens,
      enabledVisualEffects: enabledVisualEffects ?? this.enabledVisualEffects,
      estimatedMonthlyCostUsd: estimatedMonthlyCostUsd ?? this.estimatedMonthlyCostUsd,
      generalInstructions: generalInstructions ?? this.generalInstructions,
      generalReferenceSources: generalReferenceSources ?? this.generalReferenceSources,
      guardrailConnectionId: identical(guardrailConnectionId, _unset) ? this.guardrailConnectionId : guardrailConnectionId as String?,
      guardrailConnectionName: identical(guardrailConnectionName, _unset) ? this.guardrailConnectionName : guardrailConnectionName as String?,
      harnessLimits: harnessLimits ?? this.harnessLimits,
      inferenceBindings: inferenceBindings ?? this.inferenceBindings,
      iterationInstructions: iterationInstructions ?? this.iterationInstructions,
      lastRunError: identical(lastRunError, _unset) ? this.lastRunError : lastRunError as String?,
      lastRunId: identical(lastRunId, _unset) ? this.lastRunId : lastRunId as String?,
      lastRunStatus: identical(lastRunStatus, _unset) ? this.lastRunStatus : lastRunStatus as HarnessRunStatus?,
      plannerRationale: plannerRationale ?? this.plannerRationale,
      ragIndexes: ragIndexes ?? this.ragIndexes,
      recommendedTheme: recommendedTheme ?? this.recommendedTheme,
      sections: sections ?? this.sections,
      selectableStyleIds: selectableStyleIds ?? this.selectableStyleIds,
      showThemeSelector: showThemeSelector ?? this.showThemeSelector,
      siteDescription: siteDescription ?? this.siteDescription,
      siteId: siteId ?? this.siteId,
      siteIdLocked: siteIdLocked ?? this.siteIdLocked,
      siteTitle: siteTitle ?? this.siteTitle,
      sources: sources ?? this.sources,
      specialSections: specialSections ?? this.specialSections,
      status: status ?? this.status,
      styleId: identical(styleId, _unset) ? this.styleId : styleId as String?,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      updatedAt: updatedAt ?? this.updatedAt,
      visitorRateLimitPerMin: visitorRateLimitPerMin ?? this.visitorRateLimitPerMin,
      visualEffectsMode: visualEffectsMode ?? this.visualEffectsMode,
      webConnectionId: identical(webConnectionId, _unset) ? this.webConnectionId : webConnectionId as String?,
      webConnectionIds: webConnectionIds ?? this.webConnectionIds,
      webConnectionName: identical(webConnectionName, _unset) ? this.webConnectionName : webConnectionName as String?,
      webConnectionNames: webConnectionNames ?? this.webConnectionNames,
    );
  }
}

/// Persisted edit proposal awaiting explicit human approval in the Admin Panel.
class SiteEditProposal {
  const SiteEditProposal({
    this.appliedVersion,
    required this.baseVersion,
    this.blockDiffs = const <SiteEditProposalBlockDiff>[],
    required this.createdAt,
    required this.proposalId,
    this.proposedBlocks,
    this.proposedCatalogDeletes = const <CatalogDeleteRef>[],
    this.proposedCatalogUpserts = const <ProposedCatalogUpsert>[],
    this.proposedMetaDescriptionI18n,
    this.proposedTitleI18n,
    this.rejectionReason,
    this.reviewedAt,
    this.reviewedBy,
    required this.siteId,
    required this.siteTitle,
    this.source = 'mcp',
    this.status = EditProposalStatus.pending,
    required this.summary,
    this.warnings = const <String>[],
  });

  final int? appliedVersion;
  final int baseVersion;
  final List<SiteEditProposalBlockDiff> blockDiffs;
  final DateTime createdAt;
  final String proposalId;
  final List<PageBlockSpec>? proposedBlocks;
  final List<CatalogDeleteRef> proposedCatalogDeletes;
  final List<ProposedCatalogUpsert> proposedCatalogUpserts;
  final Map<String, String>? proposedMetaDescriptionI18n;
  final Map<String, String>? proposedTitleI18n;
  final String? rejectionReason;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final String siteId;
  final String siteTitle;
  final String source;
  final EditProposalStatus status;
  final String summary;
  final List<String> warnings;

  factory SiteEditProposal.fromJson(Map<String, dynamic> json) {
    return SiteEditProposal(
      appliedVersion: (json['applied_version'] as num?)?.toInt(),
      baseVersion: (json['base_version'] as num).toInt(),
      blockDiffs: json['block_diffs'] == null ? const <SiteEditProposalBlockDiff>[] : (json['block_diffs'] as List<dynamic>).map<SiteEditProposalBlockDiff>((dynamic e) => SiteEditProposalBlockDiff.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      createdAt: DateTime.parse(json['created_at'] as String),
      proposalId: json['proposal_id'] as String,
      proposedBlocks: json['proposed_blocks'] == null ? null : (json['proposed_blocks'] as List<dynamic>).map<PageBlockSpec>((dynamic e) => PageBlockSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      proposedCatalogDeletes: json['proposed_catalog_deletes'] == null ? const <CatalogDeleteRef>[] : (json['proposed_catalog_deletes'] as List<dynamic>).map<CatalogDeleteRef>((dynamic e) => CatalogDeleteRef.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      proposedCatalogUpserts: json['proposed_catalog_upserts'] == null ? const <ProposedCatalogUpsert>[] : (json['proposed_catalog_upserts'] as List<dynamic>).map<ProposedCatalogUpsert>((dynamic e) => ProposedCatalogUpsert.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      proposedMetaDescriptionI18n: json['proposed_meta_description_i18n'] == null ? null : (json['proposed_meta_description_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      proposedTitleI18n: json['proposed_title_i18n'] == null ? null : (json['proposed_title_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      rejectionReason: json['rejection_reason'] as String?,
      reviewedAt: json['reviewed_at'] == null ? null : DateTime.parse(json['reviewed_at'] as String),
      reviewedBy: json['reviewed_by'] as String?,
      siteId: json['site_id'] as String,
      siteTitle: json['site_title'] as String,
      source: json['source'] as String? ?? 'mcp',
      status: json['status'] == null ? EditProposalStatus.pending : EditProposalStatus.fromJson(json['status'] as String),
      summary: json['summary'] as String,
      warnings: json['warnings'] == null ? const <String>[] : (json['warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (appliedVersion case final v?) 'applied_version': v,
      'base_version': baseVersion,
      'block_diffs': blockDiffs.map((SiteEditProposalBlockDiff e) => e.toJson()).toList(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'proposal_id': proposalId,
      if (proposedBlocks case final v?) 'proposed_blocks': v.map((PageBlockSpec e) => e.toJson()).toList(),
      'proposed_catalog_deletes': proposedCatalogDeletes.map((CatalogDeleteRef e) => e.toJson()).toList(),
      'proposed_catalog_upserts': proposedCatalogUpserts.map((ProposedCatalogUpsert e) => e.toJson()).toList(),
      if (proposedMetaDescriptionI18n case final v?) 'proposed_meta_description_i18n': v,
      if (proposedTitleI18n case final v?) 'proposed_title_i18n': v,
      if (rejectionReason case final v?) 'rejection_reason': v,
      if (reviewedAt case final v?) 'reviewed_at': v.toUtc().toIso8601String(),
      if (reviewedBy case final v?) 'reviewed_by': v,
      'site_id': siteId,
      'site_title': siteTitle,
      'source': source,
      'status': status.toJson(),
      'summary': summary,
      'warnings': warnings,
    };
  }

  SiteEditProposal copyWith({
    Object? appliedVersion = _unset,
    int? baseVersion,
    List<SiteEditProposalBlockDiff>? blockDiffs,
    DateTime? createdAt,
    String? proposalId,
    Object? proposedBlocks = _unset,
    List<CatalogDeleteRef>? proposedCatalogDeletes,
    List<ProposedCatalogUpsert>? proposedCatalogUpserts,
    Object? proposedMetaDescriptionI18n = _unset,
    Object? proposedTitleI18n = _unset,
    Object? rejectionReason = _unset,
    Object? reviewedAt = _unset,
    Object? reviewedBy = _unset,
    String? siteId,
    String? siteTitle,
    String? source,
    EditProposalStatus? status,
    String? summary,
    List<String>? warnings,
  }) {
    return SiteEditProposal(
      appliedVersion: identical(appliedVersion, _unset) ? this.appliedVersion : appliedVersion as int?,
      baseVersion: baseVersion ?? this.baseVersion,
      blockDiffs: blockDiffs ?? this.blockDiffs,
      createdAt: createdAt ?? this.createdAt,
      proposalId: proposalId ?? this.proposalId,
      proposedBlocks: identical(proposedBlocks, _unset) ? this.proposedBlocks : proposedBlocks as List<PageBlockSpec>?,
      proposedCatalogDeletes: proposedCatalogDeletes ?? this.proposedCatalogDeletes,
      proposedCatalogUpserts: proposedCatalogUpserts ?? this.proposedCatalogUpserts,
      proposedMetaDescriptionI18n: identical(proposedMetaDescriptionI18n, _unset) ? this.proposedMetaDescriptionI18n : proposedMetaDescriptionI18n as Map<String, String>?,
      proposedTitleI18n: identical(proposedTitleI18n, _unset) ? this.proposedTitleI18n : proposedTitleI18n as Map<String, String>?,
      rejectionReason: identical(rejectionReason, _unset) ? this.rejectionReason : rejectionReason as String?,
      reviewedAt: identical(reviewedAt, _unset) ? this.reviewedAt : reviewedAt as DateTime?,
      reviewedBy: identical(reviewedBy, _unset) ? this.reviewedBy : reviewedBy as String?,
      siteId: siteId ?? this.siteId,
      siteTitle: siteTitle ?? this.siteTitle,
      source: source ?? this.source,
      status: status ?? this.status,
      summary: summary ?? this.summary,
      warnings: warnings ?? this.warnings,
    );
  }
}

/// Human-readable before/after summary of a single block modified in a proposal.
class SiteEditProposalBlockDiff {
  const SiteEditProposalBlockDiff({
    required this.action,
    this.afterExcerpt = '',
    this.beforeExcerpt = '',
    required this.blockId,
    required this.kind,
    this.localesChanged = const <String>[],
  });

  final String action;
  final String afterExcerpt;
  final String beforeExcerpt;
  final String blockId;
  final PageBlockKind kind;
  final List<String> localesChanged;

  factory SiteEditProposalBlockDiff.fromJson(Map<String, dynamic> json) {
    return SiteEditProposalBlockDiff(
      action: json['action'] as String,
      afterExcerpt: json['after_excerpt'] as String? ?? '',
      beforeExcerpt: json['before_excerpt'] as String? ?? '',
      blockId: json['block_id'] as String,
      kind: PageBlockKind.fromJson(json['kind'] as String),
      localesChanged: json['locales_changed'] == null ? const <String>[] : (json['locales_changed'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'action': action,
      'after_excerpt': afterExcerpt,
      'before_excerpt': beforeExcerpt,
      'block_id': blockId,
      'kind': kind.toJson(),
      'locales_changed': localesChanged,
    };
  }

  SiteEditProposalBlockDiff copyWith({
    String? action,
    String? afterExcerpt,
    String? beforeExcerpt,
    String? blockId,
    PageBlockKind? kind,
    List<String>? localesChanged,
  }) {
    return SiteEditProposalBlockDiff(
      action: action ?? this.action,
      afterExcerpt: afterExcerpt ?? this.afterExcerpt,
      beforeExcerpt: beforeExcerpt ?? this.beforeExcerpt,
      blockId: blockId ?? this.blockId,
      kind: kind ?? this.kind,
      localesChanged: localesChanged ?? this.localesChanged,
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
    this.disabledVisualEffects = const <String>[],
    this.exportConfig = const ExportConfig(),
    this.footerConfig,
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
    this.selectableStyleIds = const <String>[],
    this.showThemeSelector = true,
    required this.siteId,
    this.sources = const <ContextSource>[],
    required this.specId,
    this.status = SiteStatus.published,
    required this.subdomain,
    this.supportedLocales = const <LocaleCode>[LocaleCode.es, LocaleCode.en],
    this.version = 1,
    this.visitorRateLimitPerMin = 30,
    this.visualEffectsSpeed = 'normal',
    this.webConnectionId,
    this.webConnectionIds = const <String>[],
    this.webConnectionName,
    this.webConnectionNames = const <String>[],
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
  final List<String> disabledVisualEffects;
  final ExportConfig exportConfig;
  final FooterConfig? footerConfig;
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
  final List<String> selectableStyleIds;
  final bool showThemeSelector;
  final String siteId;
  final List<ContextSource> sources;
  final String specId;
  final SiteStatus status;
  final String subdomain;
  final List<LocaleCode> supportedLocales;
  final int version;
  final int visitorRateLimitPerMin;
  final String visualEffectsSpeed;
  final String? webConnectionId;
  final List<String> webConnectionIds;
  final String? webConnectionName;
  final List<String> webConnectionNames;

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
      disabledVisualEffects: json['disabled_visual_effects'] == null ? const <String>[] : (json['disabled_visual_effects'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      exportConfig: json['export_config'] == null ? const ExportConfig() : ExportConfig.fromJson(Map<String, dynamic>.from(json['export_config'] as Map<dynamic, dynamic>)),
      footerConfig: json['footer_config'] == null ? null : FooterConfig.fromJson(Map<String, dynamic>.from(json['footer_config'] as Map<dynamic, dynamic>)),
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
      selectableStyleIds: json['selectable_style_ids'] == null ? const <String>[] : (json['selectable_style_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      showThemeSelector: json['show_theme_selector'] as bool? ?? true,
      siteId: json['site_id'] as String,
      sources: json['sources'] == null ? const <ContextSource>[] : (json['sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      specId: json['spec_id'] as String,
      status: json['status'] == null ? SiteStatus.published : SiteStatus.fromJson(json['status'] as String),
      subdomain: json['subdomain'] as String,
      supportedLocales: json['supported_locales'] == null ? const <LocaleCode>[LocaleCode.es, LocaleCode.en] : (json['supported_locales'] as List<dynamic>).map<LocaleCode>((dynamic e) => LocaleCode.fromJson(e as String)).toList(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      visitorRateLimitPerMin: (json['visitor_rate_limit_per_min'] as num?)?.toInt() ?? 30,
      visualEffectsSpeed: json['visual_effects_speed'] as String? ?? 'normal',
      webConnectionId: json['web_connection_id'] as String?,
      webConnectionIds: json['web_connection_ids'] == null ? const <String>[] : (json['web_connection_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      webConnectionName: json['web_connection_name'] as String?,
      webConnectionNames: json['web_connection_names'] == null ? const <String>[] : (json['web_connection_names'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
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
      'disabled_visual_effects': disabledVisualEffects,
      'export_config': exportConfig.toJson(),
      if (footerConfig case final v?) 'footer_config': v.toJson(),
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
      'selectable_style_ids': selectableStyleIds,
      'show_theme_selector': showThemeSelector,
      'site_id': siteId,
      'sources': sources.map((ContextSource e) => e.toJson()).toList(),
      'spec_id': specId,
      'status': status.toJson(),
      'subdomain': subdomain,
      'supported_locales': supportedLocales.map((LocaleCode e) => e.toJson()).toList(),
      'version': version,
      'visitor_rate_limit_per_min': visitorRateLimitPerMin,
      'visual_effects_speed': visualEffectsSpeed,
      if (webConnectionId case final v?) 'web_connection_id': v,
      'web_connection_ids': webConnectionIds,
      if (webConnectionName case final v?) 'web_connection_name': v,
      'web_connection_names': webConnectionNames,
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
    List<String>? disabledVisualEffects,
    ExportConfig? exportConfig,
    Object? footerConfig = _unset,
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
    List<String>? selectableStyleIds,
    bool? showThemeSelector,
    String? siteId,
    List<ContextSource>? sources,
    String? specId,
    SiteStatus? status,
    String? subdomain,
    List<LocaleCode>? supportedLocales,
    int? version,
    int? visitorRateLimitPerMin,
    String? visualEffectsSpeed,
    Object? webConnectionId = _unset,
    List<String>? webConnectionIds,
    Object? webConnectionName = _unset,
    List<String>? webConnectionNames,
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
      disabledVisualEffects: disabledVisualEffects ?? this.disabledVisualEffects,
      exportConfig: exportConfig ?? this.exportConfig,
      footerConfig: identical(footerConfig, _unset) ? this.footerConfig : footerConfig as FooterConfig?,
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
      selectableStyleIds: selectableStyleIds ?? this.selectableStyleIds,
      showThemeSelector: showThemeSelector ?? this.showThemeSelector,
      siteId: siteId ?? this.siteId,
      sources: sources ?? this.sources,
      specId: specId ?? this.specId,
      status: status ?? this.status,
      subdomain: subdomain ?? this.subdomain,
      supportedLocales: supportedLocales ?? this.supportedLocales,
      version: version ?? this.version,
      visitorRateLimitPerMin: visitorRateLimitPerMin ?? this.visitorRateLimitPerMin,
      visualEffectsSpeed: visualEffectsSpeed ?? this.visualEffectsSpeed,
      webConnectionId: identical(webConnectionId, _unset) ? this.webConnectionId : webConnectionId as String?,
      webConnectionIds: webConnectionIds ?? this.webConnectionIds,
      webConnectionName: identical(webConnectionName, _unset) ? this.webConnectionName : webConnectionName as String?,
      webConnectionNames: webConnectionNames ?? this.webConnectionNames,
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

/// Compact snapshot descriptor for published SiteSpec version history & rollback.
class SiteVersionSummary {
  const SiteVersionSummary({
    this.changeSummary = '',
    this.isActive = false,
    required this.publishedAt,
    required this.specId,
    required this.status,
    required this.version,
  });

  final String changeSummary;
  final bool isActive;
  final DateTime publishedAt;
  final String specId;
  final SiteStatus status;
  final int version;

  factory SiteVersionSummary.fromJson(Map<String, dynamic> json) {
    return SiteVersionSummary(
      changeSummary: json['change_summary'] as String? ?? '',
      isActive: json['is_active'] as bool? ?? false,
      publishedAt: DateTime.parse(json['published_at'] as String),
      specId: json['spec_id'] as String,
      status: SiteStatus.fromJson(json['status'] as String),
      version: (json['version'] as num).toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'change_summary': changeSummary,
      'is_active': isActive,
      'published_at': publishedAt.toUtc().toIso8601String(),
      'spec_id': specId,
      'status': status.toJson(),
      'version': version,
    };
  }

  SiteVersionSummary copyWith({
    String? changeSummary,
    bool? isActive,
    DateTime? publishedAt,
    String? specId,
    SiteStatus? status,
    int? version,
  }) {
    return SiteVersionSummary(
      changeSummary: changeSummary ?? this.changeSummary,
      isActive: isActive ?? this.isActive,
      publishedAt: publishedAt ?? this.publishedAt,
      specId: specId ?? this.specId,
      status: status ?? this.status,
      version: version ?? this.version,
    );
  }
}

/// Per-source synchronization outcome for diagnostics and UI/Telegram feedback.
class SourceSyncDetail {
  const SourceSyncDetail({
    this.error,
    this.extractor = '',
    this.httpStatus,
    this.itemsExtracted = 0,
    required this.sourceId,
    required this.status,
    this.url = '',
  });

  final String? error;
  final String extractor;
  final int? httpStatus;
  final int itemsExtracted;
  final String sourceId;
  final String status;
  final String url;

  factory SourceSyncDetail.fromJson(Map<String, dynamic> json) {
    return SourceSyncDetail(
      error: json['error'] as String?,
      extractor: json['extractor'] as String? ?? '',
      httpStatus: (json['http_status'] as num?)?.toInt(),
      itemsExtracted: (json['items_extracted'] as num?)?.toInt() ?? 0,
      sourceId: json['source_id'] as String,
      status: json['status'] as String,
      url: json['url'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (error case final v?) 'error': v,
      'extractor': extractor,
      if (httpStatus case final v?) 'http_status': v,
      'items_extracted': itemsExtracted,
      'source_id': sourceId,
      'status': status,
      'url': url,
    };
  }

  SourceSyncDetail copyWith({
    Object? error = _unset,
    String? extractor,
    Object? httpStatus = _unset,
    int? itemsExtracted,
    String? sourceId,
    String? status,
    String? url,
  }) {
    return SourceSyncDetail(
      error: identical(error, _unset) ? this.error : error as String?,
      extractor: extractor ?? this.extractor,
      httpStatus: identical(httpStatus, _unset) ? this.httpStatus : httpStatus as int?,
      itemsExtracted: itemsExtracted ?? this.itemsExtracted,
      sourceId: sourceId ?? this.sourceId,
      status: status ?? this.status,
      url: url ?? this.url,
    );
  }
}

/// Repeatable special section configured in Block 4 of the unified v3 studio.
class SpecialSectionSpec {
  const SpecialSectionSpec({
    this.catalogConfig,
    this.evaluatorConfig,
    this.instructions = '',
    required this.kind,
    this.ragConfig,
    this.referenceSources = const <ContextSource>[],
    required this.sectionId,
    this.syncConfig,
    this.title = '',
  });

  final CatalogSectionConfig? catalogConfig;
  final EvaluatorSectionConfig? evaluatorConfig;
  final String instructions;
  final SpecialSectionKind kind;
  final RagSectionConfig? ragConfig;
  final List<ContextSource> referenceSources;
  final String sectionId;
  final SyncSourcesSectionConfig? syncConfig;
  final String title;

  factory SpecialSectionSpec.fromJson(Map<String, dynamic> json) {
    return SpecialSectionSpec(
      catalogConfig: json['catalog_config'] == null ? null : CatalogSectionConfig.fromJson(Map<String, dynamic>.from(json['catalog_config'] as Map<dynamic, dynamic>)),
      evaluatorConfig: json['evaluator_config'] == null ? null : EvaluatorSectionConfig.fromJson(Map<String, dynamic>.from(json['evaluator_config'] as Map<dynamic, dynamic>)),
      instructions: json['instructions'] as String? ?? '',
      kind: SpecialSectionKind.fromJson(json['kind'] as String),
      ragConfig: json['rag_config'] == null ? null : RagSectionConfig.fromJson(Map<String, dynamic>.from(json['rag_config'] as Map<dynamic, dynamic>)),
      referenceSources: json['reference_sources'] == null ? const <ContextSource>[] : (json['reference_sources'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      sectionId: json['section_id'] as String,
      syncConfig: json['sync_config'] == null ? null : SyncSourcesSectionConfig.fromJson(Map<String, dynamic>.from(json['sync_config'] as Map<dynamic, dynamic>)),
      title: json['title'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (catalogConfig case final v?) 'catalog_config': v.toJson(),
      if (evaluatorConfig case final v?) 'evaluator_config': v.toJson(),
      'instructions': instructions,
      'kind': kind.toJson(),
      if (ragConfig case final v?) 'rag_config': v.toJson(),
      'reference_sources': referenceSources.map((ContextSource e) => e.toJson()).toList(),
      'section_id': sectionId,
      if (syncConfig case final v?) 'sync_config': v.toJson(),
      'title': title,
    };
  }

  SpecialSectionSpec copyWith({
    Object? catalogConfig = _unset,
    Object? evaluatorConfig = _unset,
    String? instructions,
    SpecialSectionKind? kind,
    Object? ragConfig = _unset,
    List<ContextSource>? referenceSources,
    String? sectionId,
    Object? syncConfig = _unset,
    String? title,
  }) {
    return SpecialSectionSpec(
      catalogConfig: identical(catalogConfig, _unset) ? this.catalogConfig : catalogConfig as CatalogSectionConfig?,
      evaluatorConfig: identical(evaluatorConfig, _unset) ? this.evaluatorConfig : evaluatorConfig as EvaluatorSectionConfig?,
      instructions: instructions ?? this.instructions,
      kind: kind ?? this.kind,
      ragConfig: identical(ragConfig, _unset) ? this.ragConfig : ragConfig as RagSectionConfig?,
      referenceSources: referenceSources ?? this.referenceSources,
      sectionId: sectionId ?? this.sectionId,
      syncConfig: identical(syncConfig, _unset) ? this.syncConfig : syncConfig as SyncSourcesSectionConfig?,
      title: title ?? this.title,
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
    this.failedSections = const <Map<String, dynamic>>[],
    this.failedSources = 0,
    this.patchedBlocks = 0,
    required this.siteId,
    required this.skippedUnchanged,
    this.sourceResults = const <SourceSyncDetail>[],
    required this.syncedAt,
    required this.updatedSources,
    this.warnings = const <String>[],
  });

  final int checkedSources;
  final int embeddingsRecomputed;
  final List<Map<String, dynamic>> failedSections;
  final int failedSources;
  final int patchedBlocks;
  final String siteId;
  final int skippedUnchanged;
  final List<SourceSyncDetail> sourceResults;
  final DateTime syncedAt;
  final int updatedSources;
  final List<String> warnings;

  factory SyncSiteResponse.fromJson(Map<String, dynamic> json) {
    return SyncSiteResponse(
      checkedSources: (json['checked_sources'] as num).toInt(),
      embeddingsRecomputed: (json['embeddings_recomputed'] as num).toInt(),
      failedSections: json['failed_sections'] == null ? const <Map<String, dynamic>>[] : (json['failed_sections'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      failedSources: (json['failed_sources'] as num?)?.toInt() ?? 0,
      patchedBlocks: (json['patched_blocks'] as num?)?.toInt() ?? 0,
      siteId: json['site_id'] as String,
      skippedUnchanged: (json['skipped_unchanged'] as num).toInt(),
      sourceResults: json['source_results'] == null ? const <SourceSyncDetail>[] : (json['source_results'] as List<dynamic>).map<SourceSyncDetail>((dynamic e) => SourceSyncDetail.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      syncedAt: DateTime.parse(json['synced_at'] as String),
      updatedSources: (json['updated_sources'] as num).toInt(),
      warnings: json['warnings'] == null ? const <String>[] : (json['warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'checked_sources': checkedSources,
      'embeddings_recomputed': embeddingsRecomputed,
      'failed_sections': failedSections,
      'failed_sources': failedSources,
      'patched_blocks': patchedBlocks,
      'site_id': siteId,
      'skipped_unchanged': skippedUnchanged,
      'source_results': sourceResults.map((SourceSyncDetail e) => e.toJson()).toList(),
      'synced_at': syncedAt.toUtc().toIso8601String(),
      'updated_sources': updatedSources,
      'warnings': warnings,
    };
  }

  SyncSiteResponse copyWith({
    int? checkedSources,
    int? embeddingsRecomputed,
    List<Map<String, dynamic>>? failedSections,
    int? failedSources,
    int? patchedBlocks,
    String? siteId,
    int? skippedUnchanged,
    List<SourceSyncDetail>? sourceResults,
    DateTime? syncedAt,
    int? updatedSources,
    List<String>? warnings,
  }) {
    return SyncSiteResponse(
      checkedSources: checkedSources ?? this.checkedSources,
      embeddingsRecomputed: embeddingsRecomputed ?? this.embeddingsRecomputed,
      failedSections: failedSections ?? this.failedSections,
      failedSources: failedSources ?? this.failedSources,
      patchedBlocks: patchedBlocks ?? this.patchedBlocks,
      siteId: siteId ?? this.siteId,
      skippedUnchanged: skippedUnchanged ?? this.skippedUnchanged,
      sourceResults: sourceResults ?? this.sourceResults,
      syncedAt: syncedAt ?? this.syncedAt,
      updatedSources: updatedSources ?? this.updatedSources,
      warnings: warnings ?? this.warnings,
    );
  }
}

/// Special URLs/GitHub sources polled periodically for surgical LLM web patches.
class SyncSourcesSectionConfig {
  const SyncSourcesSectionConfig({
    this.lastPatchedAt,
    this.maxPatchesPerDay = 3,
    this.nextSyncAt,
    this.patchesDayUtc,
    this.patchesToday = 0,
    this.sourceUrls = const <ContextSource>[],
    this.syncInterval = SyncInterval.manual,
  });

  final DateTime? lastPatchedAt;
  final int maxPatchesPerDay;
  final DateTime? nextSyncAt;
  final String? patchesDayUtc;
  final int patchesToday;
  final List<ContextSource> sourceUrls;
  final SyncInterval syncInterval;

  factory SyncSourcesSectionConfig.fromJson(Map<String, dynamic> json) {
    return SyncSourcesSectionConfig(
      lastPatchedAt: json['last_patched_at'] == null ? null : DateTime.parse(json['last_patched_at'] as String),
      maxPatchesPerDay: (json['max_patches_per_day'] as num?)?.toInt() ?? 3,
      nextSyncAt: json['next_sync_at'] == null ? null : DateTime.parse(json['next_sync_at'] as String),
      patchesDayUtc: json['patches_day_utc'] as String?,
      patchesToday: (json['patches_today'] as num?)?.toInt() ?? 0,
      sourceUrls: json['source_urls'] == null ? const <ContextSource>[] : (json['source_urls'] as List<dynamic>).map<ContextSource>((dynamic e) => ContextSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      syncInterval: json['sync_interval'] == null ? SyncInterval.manual : SyncInterval.fromJson(json['sync_interval'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (lastPatchedAt case final v?) 'last_patched_at': v.toUtc().toIso8601String(),
      'max_patches_per_day': maxPatchesPerDay,
      if (nextSyncAt case final v?) 'next_sync_at': v.toUtc().toIso8601String(),
      if (patchesDayUtc case final v?) 'patches_day_utc': v,
      'patches_today': patchesToday,
      'source_urls': sourceUrls.map((ContextSource e) => e.toJson()).toList(),
      'sync_interval': syncInterval.toJson(),
    };
  }

  SyncSourcesSectionConfig copyWith({
    Object? lastPatchedAt = _unset,
    int? maxPatchesPerDay,
    Object? nextSyncAt = _unset,
    Object? patchesDayUtc = _unset,
    int? patchesToday,
    List<ContextSource>? sourceUrls,
    SyncInterval? syncInterval,
  }) {
    return SyncSourcesSectionConfig(
      lastPatchedAt: identical(lastPatchedAt, _unset) ? this.lastPatchedAt : lastPatchedAt as DateTime?,
      maxPatchesPerDay: maxPatchesPerDay ?? this.maxPatchesPerDay,
      nextSyncAt: identical(nextSyncAt, _unset) ? this.nextSyncAt : nextSyncAt as DateTime?,
      patchesDayUtc: identical(patchesDayUtc, _unset) ? this.patchesDayUtc : patchesDayUtc as String?,
      patchesToday: patchesToday ?? this.patchesToday,
      sourceUrls: sourceUrls ?? this.sourceUrls,
      syncInterval: syncInterval ?? this.syncInterval,
    );
  }
}

/// Structured telemetry event stored with 30-day TTL and anonymized visitor hash.
class TelemetryEventItem {
  const TelemetryEventItem({
    this.assetId,
    this.assetKind,
    this.cached = false,
    this.country = '',
    this.detail,
    this.deviceType = 'unknown',
    this.engineUsed,
    required this.eventId,
    required this.eventType,
    this.inputTokens = 0,
    this.latencyMs,
    this.modelUsed,
    this.outputTokens = 0,
    this.path = '',
    this.promptText,
    this.providerUsed,
    this.responseText,
    required this.siteId,
    this.statusCode,
    required this.timestamp,
    required this.visitorHash,
    this.widgetId,
  });

  final String? assetId;
  final String? assetKind;
  final bool cached;
  final String country;
  final String? detail;
  final String deviceType;
  final String? engineUsed;
  final String eventId;
  final TelemetryEventType eventType;
  final int inputTokens;
  final double? latencyMs;
  final String? modelUsed;
  final int outputTokens;
  final String path;
  final String? promptText;
  final String? providerUsed;
  final String? responseText;
  final String siteId;
  final int? statusCode;
  final DateTime timestamp;
  final String visitorHash;
  final String? widgetId;

  factory TelemetryEventItem.fromJson(Map<String, dynamic> json) {
    return TelemetryEventItem(
      assetId: json['asset_id'] as String?,
      assetKind: json['asset_kind'] as String?,
      cached: json['cached'] as bool? ?? false,
      country: json['country'] as String? ?? '',
      detail: json['detail'] as String?,
      deviceType: json['device_type'] as String? ?? 'unknown',
      engineUsed: json['engine_used'] as String?,
      eventId: json['event_id'] as String,
      eventType: TelemetryEventType.fromJson(json['event_type'] as String),
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num?)?.toDouble(),
      modelUsed: json['model_used'] as String?,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      path: json['path'] as String? ?? '',
      promptText: json['prompt_text'] as String?,
      providerUsed: json['provider_used'] as String?,
      responseText: json['response_text'] as String?,
      siteId: json['site_id'] as String,
      statusCode: (json['status_code'] as num?)?.toInt(),
      timestamp: DateTime.parse(json['timestamp'] as String),
      visitorHash: json['visitor_hash'] as String,
      widgetId: json['widget_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (assetId case final v?) 'asset_id': v,
      if (assetKind case final v?) 'asset_kind': v,
      'cached': cached,
      'country': country,
      if (detail case final v?) 'detail': v,
      'device_type': deviceType,
      if (engineUsed case final v?) 'engine_used': v,
      'event_id': eventId,
      'event_type': eventType.toJson(),
      'input_tokens': inputTokens,
      if (latencyMs case final v?) 'latency_ms': v,
      if (modelUsed case final v?) 'model_used': v,
      'output_tokens': outputTokens,
      'path': path,
      if (promptText case final v?) 'prompt_text': v,
      if (providerUsed case final v?) 'provider_used': v,
      if (responseText case final v?) 'response_text': v,
      'site_id': siteId,
      if (statusCode case final v?) 'status_code': v,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'visitor_hash': visitorHash,
      if (widgetId case final v?) 'widget_id': v,
    };
  }

  TelemetryEventItem copyWith({
    Object? assetId = _unset,
    Object? assetKind = _unset,
    bool? cached,
    String? country,
    Object? detail = _unset,
    String? deviceType,
    Object? engineUsed = _unset,
    String? eventId,
    TelemetryEventType? eventType,
    int? inputTokens,
    Object? latencyMs = _unset,
    Object? modelUsed = _unset,
    int? outputTokens,
    String? path,
    Object? promptText = _unset,
    Object? providerUsed = _unset,
    Object? responseText = _unset,
    String? siteId,
    Object? statusCode = _unset,
    DateTime? timestamp,
    String? visitorHash,
    Object? widgetId = _unset,
  }) {
    return TelemetryEventItem(
      assetId: identical(assetId, _unset) ? this.assetId : assetId as String?,
      assetKind: identical(assetKind, _unset) ? this.assetKind : assetKind as String?,
      cached: cached ?? this.cached,
      country: country ?? this.country,
      detail: identical(detail, _unset) ? this.detail : detail as String?,
      deviceType: deviceType ?? this.deviceType,
      engineUsed: identical(engineUsed, _unset) ? this.engineUsed : engineUsed as String?,
      eventId: eventId ?? this.eventId,
      eventType: eventType ?? this.eventType,
      inputTokens: inputTokens ?? this.inputTokens,
      latencyMs: identical(latencyMs, _unset) ? this.latencyMs : latencyMs as double?,
      modelUsed: identical(modelUsed, _unset) ? this.modelUsed : modelUsed as String?,
      outputTokens: outputTokens ?? this.outputTokens,
      path: path ?? this.path,
      promptText: identical(promptText, _unset) ? this.promptText : promptText as String?,
      providerUsed: identical(providerUsed, _unset) ? this.providerUsed : providerUsed as String?,
      responseText: identical(responseText, _unset) ? this.responseText : responseText as String?,
      siteId: siteId ?? this.siteId,
      statusCode: identical(statusCode, _unset) ? this.statusCode : statusCode as int?,
      timestamp: timestamp ?? this.timestamp,
      visitorHash: visitorHash ?? this.visitorHash,
      widgetId: identical(widgetId, _unset) ? this.widgetId : widgetId as String?,
    );
  }
}

/// Filtered list of recent telemetry events (AI prompts/responses, downloads, security).
class TelemetryEventsResponse {
  const TelemetryEventsResponse({
    this.events = const <TelemetryEventItem>[],
    this.total = 0,
  });

  final List<TelemetryEventItem> events;
  final int total;

  factory TelemetryEventsResponse.fromJson(Map<String, dynamic> json) {
    return TelemetryEventsResponse(
      events: json['events'] == null ? const <TelemetryEventItem>[] : (json['events'] as List<dynamic>).map<TelemetryEventItem>((dynamic e) => TelemetryEventItem.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'events': events.map((TelemetryEventItem e) => e.toJson()).toList(),
      'total': total,
    };
  }

  TelemetryEventsResponse copyWith({
    List<TelemetryEventItem>? events,
    int? total,
  }) {
    return TelemetryEventsResponse(
      events: events ?? this.events,
      total: total ?? this.total,
    );
  }
}

/// Aggregated telemetry counters per site.
class TelemetrySiteCounters {
  const TelemetrySiteCounters({
    this.aiActions = 0,
    this.cacheHits = 0,
    this.downloads = 0,
    this.guardrailBlocks = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.pageviews = 0,
    this.providerErrors = 0,
    this.rateLimited = 0,
    required this.siteId,
  });

  final int aiActions;
  final int cacheHits;
  final int downloads;
  final int guardrailBlocks;
  final int inputTokens;
  final int outputTokens;
  final int pageviews;
  final int providerErrors;
  final int rateLimited;
  final String siteId;

  factory TelemetrySiteCounters.fromJson(Map<String, dynamic> json) {
    return TelemetrySiteCounters(
      aiActions: (json['ai_actions'] as num?)?.toInt() ?? 0,
      cacheHits: (json['cache_hits'] as num?)?.toInt() ?? 0,
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      guardrailBlocks: (json['guardrail_blocks'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      pageviews: (json['pageviews'] as num?)?.toInt() ?? 0,
      providerErrors: (json['provider_errors'] as num?)?.toInt() ?? 0,
      rateLimited: (json['rate_limited'] as num?)?.toInt() ?? 0,
      siteId: json['site_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'ai_actions': aiActions,
      'cache_hits': cacheHits,
      'downloads': downloads,
      'guardrail_blocks': guardrailBlocks,
      'input_tokens': inputTokens,
      'output_tokens': outputTokens,
      'pageviews': pageviews,
      'provider_errors': providerErrors,
      'rate_limited': rateLimited,
      'site_id': siteId,
    };
  }

  TelemetrySiteCounters copyWith({
    int? aiActions,
    int? cacheHits,
    int? downloads,
    int? guardrailBlocks,
    int? inputTokens,
    int? outputTokens,
    int? pageviews,
    int? providerErrors,
    int? rateLimited,
    String? siteId,
  }) {
    return TelemetrySiteCounters(
      aiActions: aiActions ?? this.aiActions,
      cacheHits: cacheHits ?? this.cacheHits,
      downloads: downloads ?? this.downloads,
      guardrailBlocks: guardrailBlocks ?? this.guardrailBlocks,
      inputTokens: inputTokens ?? this.inputTokens,
      outputTokens: outputTokens ?? this.outputTokens,
      pageviews: pageviews ?? this.pageviews,
      providerErrors: providerErrors ?? this.providerErrors,
      rateLimited: rateLimited ?? this.rateLimited,
      siteId: siteId ?? this.siteId,
    );
  }
}

/// Persistent operational KPIs across sites for the Admin Monitor tab.
class TelemetrySummaryResponse {
  const TelemetrySummaryResponse({
    this.bySite = const <TelemetrySiteCounters>[],
    this.cacheHitRatio = 0.0,
    this.gcpLogsExplorerUrl = '',
    this.grafanaDashboardUrl = '',
    this.totalAiActions = 0,
    this.totalDownloads = 0,
    this.totalGuardrailBlocks = 0,
    this.totalInputTokens = 0,
    this.totalOutputTokens = 0,
    this.totalPageviews = 0,
    this.totalProviderErrors = 0,
    this.totalRateLimited = 0,
    this.uniqueVisitorsEstimate = 0,
    this.windowDays = 7,
  });

  final List<TelemetrySiteCounters> bySite;
  final double cacheHitRatio;
  final String gcpLogsExplorerUrl;
  final String grafanaDashboardUrl;
  final int totalAiActions;
  final int totalDownloads;
  final int totalGuardrailBlocks;
  final int totalInputTokens;
  final int totalOutputTokens;
  final int totalPageviews;
  final int totalProviderErrors;
  final int totalRateLimited;
  final int uniqueVisitorsEstimate;
  final int windowDays;

  factory TelemetrySummaryResponse.fromJson(Map<String, dynamic> json) {
    return TelemetrySummaryResponse(
      bySite: json['by_site'] == null ? const <TelemetrySiteCounters>[] : (json['by_site'] as List<dynamic>).map<TelemetrySiteCounters>((dynamic e) => TelemetrySiteCounters.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      cacheHitRatio: (json['cache_hit_ratio'] as num?)?.toDouble() ?? 0.0,
      gcpLogsExplorerUrl: json['gcp_logs_explorer_url'] as String? ?? '',
      grafanaDashboardUrl: json['grafana_dashboard_url'] as String? ?? '',
      totalAiActions: (json['total_ai_actions'] as num?)?.toInt() ?? 0,
      totalDownloads: (json['total_downloads'] as num?)?.toInt() ?? 0,
      totalGuardrailBlocks: (json['total_guardrail_blocks'] as num?)?.toInt() ?? 0,
      totalInputTokens: (json['total_input_tokens'] as num?)?.toInt() ?? 0,
      totalOutputTokens: (json['total_output_tokens'] as num?)?.toInt() ?? 0,
      totalPageviews: (json['total_pageviews'] as num?)?.toInt() ?? 0,
      totalProviderErrors: (json['total_provider_errors'] as num?)?.toInt() ?? 0,
      totalRateLimited: (json['total_rate_limited'] as num?)?.toInt() ?? 0,
      uniqueVisitorsEstimate: (json['unique_visitors_estimate'] as num?)?.toInt() ?? 0,
      windowDays: (json['window_days'] as num?)?.toInt() ?? 7,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'by_site': bySite.map((TelemetrySiteCounters e) => e.toJson()).toList(),
      'cache_hit_ratio': cacheHitRatio,
      'gcp_logs_explorer_url': gcpLogsExplorerUrl,
      'grafana_dashboard_url': grafanaDashboardUrl,
      'total_ai_actions': totalAiActions,
      'total_downloads': totalDownloads,
      'total_guardrail_blocks': totalGuardrailBlocks,
      'total_input_tokens': totalInputTokens,
      'total_output_tokens': totalOutputTokens,
      'total_pageviews': totalPageviews,
      'total_provider_errors': totalProviderErrors,
      'total_rate_limited': totalRateLimited,
      'unique_visitors_estimate': uniqueVisitorsEstimate,
      'window_days': windowDays,
    };
  }

  TelemetrySummaryResponse copyWith({
    List<TelemetrySiteCounters>? bySite,
    double? cacheHitRatio,
    String? gcpLogsExplorerUrl,
    String? grafanaDashboardUrl,
    int? totalAiActions,
    int? totalDownloads,
    int? totalGuardrailBlocks,
    int? totalInputTokens,
    int? totalOutputTokens,
    int? totalPageviews,
    int? totalProviderErrors,
    int? totalRateLimited,
    int? uniqueVisitorsEstimate,
    int? windowDays,
  }) {
    return TelemetrySummaryResponse(
      bySite: bySite ?? this.bySite,
      cacheHitRatio: cacheHitRatio ?? this.cacheHitRatio,
      gcpLogsExplorerUrl: gcpLogsExplorerUrl ?? this.gcpLogsExplorerUrl,
      grafanaDashboardUrl: grafanaDashboardUrl ?? this.grafanaDashboardUrl,
      totalAiActions: totalAiActions ?? this.totalAiActions,
      totalDownloads: totalDownloads ?? this.totalDownloads,
      totalGuardrailBlocks: totalGuardrailBlocks ?? this.totalGuardrailBlocks,
      totalInputTokens: totalInputTokens ?? this.totalInputTokens,
      totalOutputTokens: totalOutputTokens ?? this.totalOutputTokens,
      totalPageviews: totalPageviews ?? this.totalPageviews,
      totalProviderErrors: totalProviderErrors ?? this.totalProviderErrors,
      totalRateLimited: totalRateLimited ?? this.totalRateLimited,
      uniqueVisitorsEstimate: uniqueVisitorsEstimate ?? this.uniqueVisitorsEstimate,
      windowDays: windowDays ?? this.windowDays,
    );
  }
}

/// Direct 0-token edit payload for a published site's text, HTML, scoped CSS, footer, and blocks.
class UpdateSiteContentRequest {
  const UpdateSiteContentRequest({
    required this.blocks,
    this.changeSummary = 'Edición manual de contenido y código',
    this.footerConfig,
    this.metaDescriptionI18n,
    this.titleI18n,
  });

  final List<PageBlockSpec> blocks;
  final String changeSummary;
  final FooterConfig? footerConfig;
  final Map<String, String>? metaDescriptionI18n;
  final Map<String, String>? titleI18n;

  factory UpdateSiteContentRequest.fromJson(Map<String, dynamic> json) {
    return UpdateSiteContentRequest(
      blocks: (json['blocks'] as List<dynamic>).map<PageBlockSpec>((dynamic e) => PageBlockSpec.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      changeSummary: json['change_summary'] as String? ?? 'Edición manual de contenido y código',
      footerConfig: json['footer_config'] == null ? null : FooterConfig.fromJson(Map<String, dynamic>.from(json['footer_config'] as Map<dynamic, dynamic>)),
      metaDescriptionI18n: json['meta_description_i18n'] == null ? null : (json['meta_description_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      titleI18n: json['title_i18n'] == null ? null : (json['title_i18n'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'blocks': blocks.map((PageBlockSpec e) => e.toJson()).toList(),
      'change_summary': changeSummary,
      if (footerConfig case final v?) 'footer_config': v.toJson(),
      if (metaDescriptionI18n case final v?) 'meta_description_i18n': v,
      if (titleI18n case final v?) 'title_i18n': v,
    };
  }

  UpdateSiteContentRequest copyWith({
    List<PageBlockSpec>? blocks,
    String? changeSummary,
    Object? footerConfig = _unset,
    Object? metaDescriptionI18n = _unset,
    Object? titleI18n = _unset,
  }) {
    return UpdateSiteContentRequest(
      blocks: blocks ?? this.blocks,
      changeSummary: changeSummary ?? this.changeSummary,
      footerConfig: identical(footerConfig, _unset) ? this.footerConfig : footerConfig as FooterConfig?,
      metaDescriptionI18n: identical(metaDescriptionI18n, _unset) ? this.metaDescriptionI18n : metaDescriptionI18n as Map<String, String>?,
      titleI18n: identical(titleI18n, _unset) ? this.titleI18n : titleI18n as Map<String, String>?,
    );
  }
}

/// Result after manually updating a published site's content and code at 0 tokens.
class UpdateSiteContentResponse {
  const UpdateSiteContentResponse({
    required this.siteSpec,
    required this.version,
    this.warnings = const <String>[],
  });

  final SiteSpec siteSpec;
  final int version;
  final List<String> warnings;

  factory UpdateSiteContentResponse.fromJson(Map<String, dynamic> json) {
    return UpdateSiteContentResponse(
      siteSpec: SiteSpec.fromJson(Map<String, dynamic>.from(json['site_spec'] as Map<dynamic, dynamic>)),
      version: (json['version'] as num).toInt(),
      warnings: json['warnings'] == null ? const <String>[] : (json['warnings'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'site_spec': siteSpec.toJson(),
      'version': version,
      'warnings': warnings,
    };
  }

  UpdateSiteContentResponse copyWith({
    SiteSpec? siteSpec,
    int? version,
    List<String>? warnings,
  }) {
    return UpdateSiteContentResponse(
      siteSpec: siteSpec ?? this.siteSpec,
      version: version ?? this.version,
      warnings: warnings ?? this.warnings,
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

/// Toggle maintenance mode, root portfolio flag, system theme pairing, or layout preferences.
class UpdateSiteStateRequest {
  const UpdateSiteStateRequest({
    this.autoSystemTheme,
    this.darkStyleId,
    this.desktopLayout,
    this.disabledVisualEffects,
    this.isRootPortfolio,
    this.layoutDensity,
    this.layoutWidth,
    this.lightStyleId,
    this.maintenanceMode,
    this.selectableStyleIds,
    this.showThemeSelector,
    this.styleId,
    this.visualEffectsSpeed,
  });

  final bool? autoSystemTheme;
  final String? darkStyleId;
  final DesktopLayoutMode? desktopLayout;
  final List<String>? disabledVisualEffects;
  final bool? isRootPortfolio;
  final LayoutDensityMode? layoutDensity;
  final LayoutWidthMode? layoutWidth;
  final String? lightStyleId;
  final bool? maintenanceMode;
  final List<String>? selectableStyleIds;
  final bool? showThemeSelector;
  final String? styleId;
  final String? visualEffectsSpeed;

  factory UpdateSiteStateRequest.fromJson(Map<String, dynamic> json) {
    return UpdateSiteStateRequest(
      autoSystemTheme: json['auto_system_theme'] as bool?,
      darkStyleId: json['dark_style_id'] as String?,
      desktopLayout: json['desktop_layout'] == null ? null : DesktopLayoutMode.fromJson(json['desktop_layout'] as String),
      disabledVisualEffects: json['disabled_visual_effects'] == null ? null : (json['disabled_visual_effects'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      isRootPortfolio: json['is_root_portfolio'] as bool?,
      layoutDensity: json['layout_density'] == null ? null : LayoutDensityMode.fromJson(json['layout_density'] as String),
      layoutWidth: json['layout_width'] == null ? null : LayoutWidthMode.fromJson(json['layout_width'] as String),
      lightStyleId: json['light_style_id'] as String?,
      maintenanceMode: json['maintenance_mode'] as bool?,
      selectableStyleIds: json['selectable_style_ids'] == null ? null : (json['selectable_style_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      showThemeSelector: json['show_theme_selector'] as bool?,
      styleId: json['style_id'] as String?,
      visualEffectsSpeed: json['visual_effects_speed'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (autoSystemTheme case final v?) 'auto_system_theme': v,
      if (darkStyleId case final v?) 'dark_style_id': v,
      if (desktopLayout case final v?) 'desktop_layout': v.toJson(),
      if (disabledVisualEffects case final v?) 'disabled_visual_effects': v,
      if (isRootPortfolio case final v?) 'is_root_portfolio': v,
      if (layoutDensity case final v?) 'layout_density': v.toJson(),
      if (layoutWidth case final v?) 'layout_width': v.toJson(),
      if (lightStyleId case final v?) 'light_style_id': v,
      if (maintenanceMode case final v?) 'maintenance_mode': v,
      if (selectableStyleIds case final v?) 'selectable_style_ids': v,
      if (showThemeSelector case final v?) 'show_theme_selector': v,
      if (styleId case final v?) 'style_id': v,
      if (visualEffectsSpeed case final v?) 'visual_effects_speed': v,
    };
  }

  UpdateSiteStateRequest copyWith({
    Object? autoSystemTheme = _unset,
    Object? darkStyleId = _unset,
    Object? desktopLayout = _unset,
    Object? disabledVisualEffects = _unset,
    Object? isRootPortfolio = _unset,
    Object? layoutDensity = _unset,
    Object? layoutWidth = _unset,
    Object? lightStyleId = _unset,
    Object? maintenanceMode = _unset,
    Object? selectableStyleIds = _unset,
    Object? showThemeSelector = _unset,
    Object? styleId = _unset,
    Object? visualEffectsSpeed = _unset,
  }) {
    return UpdateSiteStateRequest(
      autoSystemTheme: identical(autoSystemTheme, _unset) ? this.autoSystemTheme : autoSystemTheme as bool?,
      darkStyleId: identical(darkStyleId, _unset) ? this.darkStyleId : darkStyleId as String?,
      desktopLayout: identical(desktopLayout, _unset) ? this.desktopLayout : desktopLayout as DesktopLayoutMode?,
      disabledVisualEffects: identical(disabledVisualEffects, _unset) ? this.disabledVisualEffects : disabledVisualEffects as List<String>?,
      isRootPortfolio: identical(isRootPortfolio, _unset) ? this.isRootPortfolio : isRootPortfolio as bool?,
      layoutDensity: identical(layoutDensity, _unset) ? this.layoutDensity : layoutDensity as LayoutDensityMode?,
      layoutWidth: identical(layoutWidth, _unset) ? this.layoutWidth : layoutWidth as LayoutWidthMode?,
      lightStyleId: identical(lightStyleId, _unset) ? this.lightStyleId : lightStyleId as String?,
      maintenanceMode: identical(maintenanceMode, _unset) ? this.maintenanceMode : maintenanceMode as bool?,
      selectableStyleIds: identical(selectableStyleIds, _unset) ? this.selectableStyleIds : selectableStyleIds as List<String>?,
      showThemeSelector: identical(showThemeSelector, _unset) ? this.showThemeSelector : showThemeSelector as bool?,
      styleId: identical(styleId, _unset) ? this.styleId : styleId as String?,
      visualEffectsSpeed: identical(visualEffectsSpeed, _unset) ? this.visualEffectsSpeed : visualEffectsSpeed as String?,
    );
  }
}

/// Create or update an individual catalog item (requires >= 1 populated field).
class UpsertCatalogItemRequest {
  const UpsertCatalogItemRequest({
    this.attributes = const <String, dynamic>{},
    this.category,
    this.collectionName = 'catalog',
    this.description,
    this.manuallyEdited = true,
    this.mediaAssetIds = const <String>[],
    this.summary,
    this.tags = const <String>[],
    this.title,
    this.translations = const <String, dynamic>{},
    this.url,
  });

  final Map<String, dynamic> attributes;
  final String? category;
  final String collectionName;
  final String? description;
  final bool manuallyEdited;
  final List<String> mediaAssetIds;
  final String? summary;
  final List<String> tags;
  final String? title;
  final Map<String, dynamic> translations;
  final String? url;

  factory UpsertCatalogItemRequest.fromJson(Map<String, dynamic> json) {
    return UpsertCatalogItemRequest(
      attributes: json['attributes'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['attributes'] as Map<dynamic, dynamic>),
      category: json['category'] as String?,
      collectionName: json['collection_name'] as String? ?? 'catalog',
      description: json['description'] as String?,
      manuallyEdited: json['manually_edited'] as bool? ?? true,
      mediaAssetIds: json['media_asset_ids'] == null ? const <String>[] : (json['media_asset_ids'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      summary: json['summary'] as String?,
      tags: json['tags'] == null ? const <String>[] : (json['tags'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      title: json['title'] as String?,
      translations: json['translations'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['translations'] as Map<dynamic, dynamic>),
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attributes': attributes,
      if (category case final v?) 'category': v,
      'collection_name': collectionName,
      if (description case final v?) 'description': v,
      'manually_edited': manuallyEdited,
      'media_asset_ids': mediaAssetIds,
      if (summary case final v?) 'summary': v,
      'tags': tags,
      if (title case final v?) 'title': v,
      'translations': translations,
      if (url case final v?) 'url': v,
    };
  }

  UpsertCatalogItemRequest copyWith({
    Map<String, dynamic>? attributes,
    Object? category = _unset,
    String? collectionName,
    Object? description = _unset,
    bool? manuallyEdited,
    List<String>? mediaAssetIds,
    Object? summary = _unset,
    List<String>? tags,
    Object? title = _unset,
    Map<String, dynamic>? translations,
    Object? url = _unset,
  }) {
    return UpsertCatalogItemRequest(
      attributes: attributes ?? this.attributes,
      category: identical(category, _unset) ? this.category : category as String?,
      collectionName: collectionName ?? this.collectionName,
      description: identical(description, _unset) ? this.description : description as String?,
      manuallyEdited: manuallyEdited ?? this.manuallyEdited,
      mediaAssetIds: mediaAssetIds ?? this.mediaAssetIds,
      summary: identical(summary, _unset) ? this.summary : summary as String?,
      tags: tags ?? this.tags,
      title: identical(title, _unset) ? this.title : title as String?,
      translations: translations ?? this.translations,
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
    this.filters = const <String, String>{},
    required this.inputText,
    this.locale = LocaleCode.es,
    this.requestedRagMode,
    this.structuredInputs = const <String, dynamic>{},
    required this.widgetId,
  });

  final String? comparisonInputText;
  final Map<String, dynamic> comparisonStructuredInputs;
  final Map<String, String> filters;
  final String inputText;
  final LocaleCode locale;
  final RagMode? requestedRagMode;
  final Map<String, dynamic> structuredInputs;
  final String widgetId;

  factory VisitorAIActionRequest.fromJson(Map<String, dynamic> json) {
    return VisitorAIActionRequest(
      comparisonInputText: json['comparison_input_text'] as String?,
      comparisonStructuredInputs: json['comparison_structured_inputs'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['comparison_structured_inputs'] as Map<dynamic, dynamic>),
      filters: json['filters'] == null ? const <String, String>{} : (json['filters'] as Map<dynamic, dynamic>).map<String, String>((dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String)),
      inputText: json['input_text'] as String,
      locale: json['locale'] == null ? LocaleCode.es : LocaleCode.fromJson(json['locale'] as String),
      requestedRagMode: json['requested_rag_mode'] == null ? null : RagMode.fromJson(json['requested_rag_mode'] as String),
      structuredInputs: json['structured_inputs'] == null ? const <String, dynamic>{} : Map<String, dynamic>.from(json['structured_inputs'] as Map<dynamic, dynamic>),
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (comparisonInputText case final v?) 'comparison_input_text': v,
      'comparison_structured_inputs': comparisonStructuredInputs,
      'filters': filters,
      'input_text': inputText,
      'locale': locale.toJson(),
      if (requestedRagMode case final v?) 'requested_rag_mode': v.toJson(),
      'structured_inputs': structuredInputs,
      'widget_id': widgetId,
    };
  }

  VisitorAIActionRequest copyWith({
    Object? comparisonInputText = _unset,
    Map<String, dynamic>? comparisonStructuredInputs,
    Map<String, String>? filters,
    String? inputText,
    LocaleCode? locale,
    Object? requestedRagMode = _unset,
    Map<String, dynamic>? structuredInputs,
    String? widgetId,
  }) {
    return VisitorAIActionRequest(
      comparisonInputText: identical(comparisonInputText, _unset) ? this.comparisonInputText : comparisonInputText as String?,
      comparisonStructuredInputs: comparisonStructuredInputs ?? this.comparisonStructuredInputs,
      filters: filters ?? this.filters,
      inputText: inputText ?? this.inputText,
      locale: locale ?? this.locale,
      requestedRagMode: identical(requestedRagMode, _unset) ? this.requestedRagMode : requestedRagMode as RagMode?,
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
    this.comparisonExtractedSummary,
    this.comparisonGlobalScore,
    this.comparisonRetrievedSources = const <RetrievedWebSource>[],
    this.comparisonWinner,
    this.decisionAnswers,
    required this.engineUsed,
    this.extractedSummary,
    this.generatedText,
    this.globalScore,
    this.inputTokens = 0,
    required this.latencyMs,
    this.latexSource,
    required this.modelUsed,
    this.outputTokens = 0,
    required this.providerUsed,
    this.ragMode,
    this.records,
    this.retrievedSources = const <RetrievedWebSource>[],
    required this.siteId,
    this.webEnrichmentUsed = false,
    required this.widgetId,
  });

  final bool cached;
  final Map<String, DecisionAnswerResult>? comparisonDecisionAnswers;
  final String? comparisonExtractedSummary;
  final GlobalDecisionScore? comparisonGlobalScore;
  final List<RetrievedWebSource> comparisonRetrievedSources;
  final ComparisonWinner? comparisonWinner;
  final Map<String, DecisionAnswerResult>? decisionAnswers;
  final InferenceEngineType engineUsed;
  final String? extractedSummary;
  final String? generatedText;
  final GlobalDecisionScore? globalScore;
  final int inputTokens;
  final double latencyMs;
  final String? latexSource;
  final String modelUsed;
  final int outputTokens;
  final String providerUsed;
  final RagMode? ragMode;
  final List<Map<String, dynamic>>? records;
  final List<RetrievedWebSource> retrievedSources;
  final String siteId;
  final bool webEnrichmentUsed;
  final String widgetId;

  factory VisitorAIActionResponse.fromJson(Map<String, dynamic> json) {
    return VisitorAIActionResponse(
      cached: json['cached'] as bool? ?? false,
      comparisonDecisionAnswers: json['comparison_decision_answers'] == null ? null : (json['comparison_decision_answers'] as Map<dynamic, dynamic>).map<String, DecisionAnswerResult>((dynamic k, dynamic v) => MapEntry<String, DecisionAnswerResult>(k as String, DecisionAnswerResult.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>)))),
      comparisonExtractedSummary: json['comparison_extracted_summary'] as String?,
      comparisonGlobalScore: json['comparison_global_score'] == null ? null : GlobalDecisionScore.fromJson(Map<String, dynamic>.from(json['comparison_global_score'] as Map<dynamic, dynamic>)),
      comparisonRetrievedSources: json['comparison_retrieved_sources'] == null ? const <RetrievedWebSource>[] : (json['comparison_retrieved_sources'] as List<dynamic>).map<RetrievedWebSource>((dynamic e) => RetrievedWebSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      comparisonWinner: json['comparison_winner'] == null ? null : ComparisonWinner.fromJson(json['comparison_winner'] as String),
      decisionAnswers: json['decision_answers'] == null ? null : (json['decision_answers'] as Map<dynamic, dynamic>).map<String, DecisionAnswerResult>((dynamic k, dynamic v) => MapEntry<String, DecisionAnswerResult>(k as String, DecisionAnswerResult.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>)))),
      engineUsed: InferenceEngineType.fromJson(json['engine_used'] as String),
      extractedSummary: json['extracted_summary'] as String?,
      generatedText: json['generated_text'] as String?,
      globalScore: json['global_score'] == null ? null : GlobalDecisionScore.fromJson(Map<String, dynamic>.from(json['global_score'] as Map<dynamic, dynamic>)),
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num).toDouble(),
      latexSource: json['latex_source'] as String?,
      modelUsed: json['model_used'] as String,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      providerUsed: json['provider_used'] as String,
      ragMode: json['rag_mode'] == null ? null : RagMode.fromJson(json['rag_mode'] as String),
      records: json['records'] == null ? null : (json['records'] as List<dynamic>).map<Map<String, dynamic>>((dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)).toList(),
      retrievedSources: json['retrieved_sources'] == null ? const <RetrievedWebSource>[] : (json['retrieved_sources'] as List<dynamic>).map<RetrievedWebSource>((dynamic e) => RetrievedWebSource.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      siteId: json['site_id'] as String,
      webEnrichmentUsed: json['web_enrichment_used'] as bool? ?? false,
      widgetId: json['widget_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cached': cached,
      if (comparisonDecisionAnswers case final v?) 'comparison_decision_answers': v.map<String, dynamic>((String k, DecisionAnswerResult item) => MapEntry<String, dynamic>(k, item.toJson())),
      if (comparisonExtractedSummary case final v?) 'comparison_extracted_summary': v,
      if (comparisonGlobalScore case final v?) 'comparison_global_score': v.toJson(),
      'comparison_retrieved_sources': comparisonRetrievedSources.map((RetrievedWebSource e) => e.toJson()).toList(),
      if (comparisonWinner case final v?) 'comparison_winner': v.toJson(),
      if (decisionAnswers case final v?) 'decision_answers': v.map<String, dynamic>((String k, DecisionAnswerResult item) => MapEntry<String, dynamic>(k, item.toJson())),
      'engine_used': engineUsed.toJson(),
      if (extractedSummary case final v?) 'extracted_summary': v,
      if (generatedText case final v?) 'generated_text': v,
      if (globalScore case final v?) 'global_score': v.toJson(),
      'input_tokens': inputTokens,
      'latency_ms': latencyMs,
      if (latexSource case final v?) 'latex_source': v,
      'model_used': modelUsed,
      'output_tokens': outputTokens,
      'provider_used': providerUsed,
      if (ragMode case final v?) 'rag_mode': v.toJson(),
      if (records case final v?) 'records': v,
      'retrieved_sources': retrievedSources.map((RetrievedWebSource e) => e.toJson()).toList(),
      'site_id': siteId,
      'web_enrichment_used': webEnrichmentUsed,
      'widget_id': widgetId,
    };
  }

  VisitorAIActionResponse copyWith({
    bool? cached,
    Object? comparisonDecisionAnswers = _unset,
    Object? comparisonExtractedSummary = _unset,
    Object? comparisonGlobalScore = _unset,
    List<RetrievedWebSource>? comparisonRetrievedSources,
    Object? comparisonWinner = _unset,
    Object? decisionAnswers = _unset,
    InferenceEngineType? engineUsed,
    Object? extractedSummary = _unset,
    Object? generatedText = _unset,
    Object? globalScore = _unset,
    int? inputTokens,
    double? latencyMs,
    Object? latexSource = _unset,
    String? modelUsed,
    int? outputTokens,
    String? providerUsed,
    Object? ragMode = _unset,
    Object? records = _unset,
    List<RetrievedWebSource>? retrievedSources,
    String? siteId,
    bool? webEnrichmentUsed,
    String? widgetId,
  }) {
    return VisitorAIActionResponse(
      cached: cached ?? this.cached,
      comparisonDecisionAnswers: identical(comparisonDecisionAnswers, _unset) ? this.comparisonDecisionAnswers : comparisonDecisionAnswers as Map<String, DecisionAnswerResult>?,
      comparisonExtractedSummary: identical(comparisonExtractedSummary, _unset) ? this.comparisonExtractedSummary : comparisonExtractedSummary as String?,
      comparisonGlobalScore: identical(comparisonGlobalScore, _unset) ? this.comparisonGlobalScore : comparisonGlobalScore as GlobalDecisionScore?,
      comparisonRetrievedSources: comparisonRetrievedSources ?? this.comparisonRetrievedSources,
      comparisonWinner: identical(comparisonWinner, _unset) ? this.comparisonWinner : comparisonWinner as ComparisonWinner?,
      decisionAnswers: identical(decisionAnswers, _unset) ? this.decisionAnswers : decisionAnswers as Map<String, DecisionAnswerResult>?,
      engineUsed: engineUsed ?? this.engineUsed,
      extractedSummary: identical(extractedSummary, _unset) ? this.extractedSummary : extractedSummary as String?,
      generatedText: identical(generatedText, _unset) ? this.generatedText : generatedText as String?,
      globalScore: identical(globalScore, _unset) ? this.globalScore : globalScore as GlobalDecisionScore?,
      inputTokens: inputTokens ?? this.inputTokens,
      latencyMs: latencyMs ?? this.latencyMs,
      latexSource: identical(latexSource, _unset) ? this.latexSource : latexSource as String?,
      modelUsed: modelUsed ?? this.modelUsed,
      outputTokens: outputTokens ?? this.outputTokens,
      providerUsed: providerUsed ?? this.providerUsed,
      ragMode: identical(ragMode, _unset) ? this.ragMode : ragMode as RagMode?,
      records: identical(records, _unset) ? this.records : records as List<Map<String, dynamic>>?,
      retrievedSources: retrievedSources ?? this.retrievedSources,
      siteId: siteId ?? this.siteId,
      webEnrichmentUsed: webEnrichmentUsed ?? this.webEnrichmentUsed,
      widgetId: widgetId ?? this.widgetId,
    );
  }
}

/// Lightweight cookieless beacon event sent by public websites (pageview or download).
class VisitorEventRequest {
  const VisitorEventRequest({
    this.assetId,
    this.assetKind,
    required this.eventType,
    this.locale,
    this.path = '/',
    this.widgetId,
  });

  final String? assetId;
  final String? assetKind;
  final VisitorEventType eventType;
  final String? locale;
  final String path;
  final String? widgetId;

  factory VisitorEventRequest.fromJson(Map<String, dynamic> json) {
    return VisitorEventRequest(
      assetId: json['asset_id'] as String?,
      assetKind: json['asset_kind'] as String?,
      eventType: VisitorEventType.fromJson(json['event_type'] as String),
      locale: json['locale'] as String?,
      path: json['path'] as String? ?? '/',
      widgetId: json['widget_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (assetId case final v?) 'asset_id': v,
      if (assetKind case final v?) 'asset_kind': v,
      'event_type': eventType.toJson(),
      if (locale case final v?) 'locale': v,
      'path': path,
      if (widgetId case final v?) 'widget_id': v,
    };
  }

  VisitorEventRequest copyWith({
    Object? assetId = _unset,
    Object? assetKind = _unset,
    VisitorEventType? eventType,
    Object? locale = _unset,
    String? path,
    Object? widgetId = _unset,
  }) {
    return VisitorEventRequest(
      assetId: identical(assetId, _unset) ? this.assetId : assetId as String?,
      assetKind: identical(assetKind, _unset) ? this.assetKind : assetKind as String?,
      eventType: eventType ?? this.eventType,
      locale: identical(locale, _unset) ? this.locale : locale as String?,
      path: path ?? this.path,
      widgetId: identical(widgetId, _unset) ? this.widgetId : widgetId as String?,
    );
  }
}

/// Confirmation payload after accepting a cookieless visitor event.
class VisitorEventResponse {
  const VisitorEventResponse({
    this.accepted = true,
    required this.eventId,
  });

  final bool accepted;
  final String eventId;

  factory VisitorEventResponse.fromJson(Map<String, dynamic> json) {
    return VisitorEventResponse(
      accepted: json['accepted'] as bool? ?? true,
      eventId: json['event_id'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'accepted': accepted,
      'event_id': eventId,
    };
  }

  VisitorEventResponse copyWith({
    bool? accepted,
    String? eventId,
  }) {
    return VisitorEventResponse(
      accepted: accepted ?? this.accepted,
      eventId: eventId ?? this.eventId,
    );
  }
}

/// Metadata descriptor for a curated React Bits declarative visual effect.
class VisualEffectDescriptor {
  const VisualEffectDescriptor({
    required this.attrName,
    required this.category,
    this.defaultEnabled = true,
    required this.descriptionEn,
    required this.descriptionEs,
    required this.effectId,
    required this.name,
    required this.usageHint,
  });

  final String attrName;
  final String category;
  final bool defaultEnabled;
  final String descriptionEn;
  final String descriptionEs;
  final String effectId;
  final String name;
  final String usageHint;

  factory VisualEffectDescriptor.fromJson(Map<String, dynamic> json) {
    return VisualEffectDescriptor(
      attrName: json['attr_name'] as String,
      category: json['category'] as String,
      defaultEnabled: json['default_enabled'] as bool? ?? true,
      descriptionEn: json['description_en'] as String,
      descriptionEs: json['description_es'] as String,
      effectId: json['effect_id'] as String,
      name: json['name'] as String,
      usageHint: json['usage_hint'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'attr_name': attrName,
      'category': category,
      'default_enabled': defaultEnabled,
      'description_en': descriptionEn,
      'description_es': descriptionEs,
      'effect_id': effectId,
      'name': name,
      'usage_hint': usageHint,
    };
  }

  VisualEffectDescriptor copyWith({
    String? attrName,
    String? category,
    bool? defaultEnabled,
    String? descriptionEn,
    String? descriptionEs,
    String? effectId,
    String? name,
    String? usageHint,
  }) {
    return VisualEffectDescriptor(
      attrName: attrName ?? this.attrName,
      category: category ?? this.category,
      defaultEnabled: defaultEnabled ?? this.defaultEnabled,
      descriptionEn: descriptionEn ?? this.descriptionEn,
      descriptionEs: descriptionEs ?? this.descriptionEs,
      effectId: effectId ?? this.effectId,
      name: name ?? this.name,
      usageHint: usageHint ?? this.usageHint,
    );
  }
}

/// Catalog of curated React Bits visual effects and live preview base URL.
class VisualEffectsCatalogResponse {
  const VisualEffectsCatalogResponse({
    this.effects = const <VisualEffectDescriptor>[],
    this.previewBaseUrl = '',
  });

  final List<VisualEffectDescriptor> effects;
  final String previewBaseUrl;

  factory VisualEffectsCatalogResponse.fromJson(Map<String, dynamic> json) {
    return VisualEffectsCatalogResponse(
      effects: json['effects'] == null ? const <VisualEffectDescriptor>[] : (json['effects'] as List<dynamic>).map<VisualEffectDescriptor>((dynamic e) => VisualEffectDescriptor.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))).toList(),
      previewBaseUrl: json['preview_base_url'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'effects': effects.map((VisualEffectDescriptor e) => e.toJson()).toList(),
      'preview_base_url': previewBaseUrl,
    };
  }

  VisualEffectsCatalogResponse copyWith({
    List<VisualEffectDescriptor>? effects,
    String? previewBaseUrl,
  }) {
    return VisualEffectsCatalogResponse(
      effects: effects ?? this.effects,
      previewBaseUrl: previewBaseUrl ?? this.previewBaseUrl,
    );
  }
}

/// Shared optional live web enrichment submodules for Evaluator and RAG sections.
class WebContextSubmodulesConfig {
  const WebContextSubmodulesConfig({
    this.allowedDomains = const <String>[],
    this.cacheTtlSeconds = 900,
    this.completenessCheckEnabled = true,
    this.enableUrlFetch = false,
    this.enableWebSearch = false,
  });

  final List<String> allowedDomains;
  final int cacheTtlSeconds;
  final bool completenessCheckEnabled;
  final bool enableUrlFetch;
  final bool enableWebSearch;

  factory WebContextSubmodulesConfig.fromJson(Map<String, dynamic> json) {
    return WebContextSubmodulesConfig(
      allowedDomains: json['allowed_domains'] == null ? const <String>[] : (json['allowed_domains'] as List<dynamic>).map<String>((dynamic e) => e as String).toList(),
      cacheTtlSeconds: (json['cache_ttl_seconds'] as num?)?.toInt() ?? 900,
      completenessCheckEnabled: json['completeness_check_enabled'] as bool? ?? true,
      enableUrlFetch: json['enable_url_fetch'] as bool? ?? false,
      enableWebSearch: json['enable_web_search'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'allowed_domains': allowedDomains,
      'cache_ttl_seconds': cacheTtlSeconds,
      'completeness_check_enabled': completenessCheckEnabled,
      'enable_url_fetch': enableUrlFetch,
      'enable_web_search': enableWebSearch,
    };
  }

  WebContextSubmodulesConfig copyWith({
    List<String>? allowedDomains,
    int? cacheTtlSeconds,
    bool? completenessCheckEnabled,
    bool? enableUrlFetch,
    bool? enableWebSearch,
  }) {
    return WebContextSubmodulesConfig(
      allowedDomains: allowedDomains ?? this.allowedDomains,
      cacheTtlSeconds: cacheTtlSeconds ?? this.cacheTtlSeconds,
      completenessCheckEnabled: completenessCheckEnabled ?? this.completenessCheckEnabled,
      enableUrlFetch: enableUrlFetch ?? this.enableUrlFetch,
      enableWebSearch: enableWebSearch ?? this.enableWebSearch,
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
