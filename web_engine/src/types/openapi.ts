/**
 * Strict TypeScript domain & Data Plane API contracts synchronized 1:1 with
 * `backend/openapi.json` (OpenAPI 3.1.0).
 */

export type LocaleCode = "es" | "en";

export type StyleTheme =
  | "minimal"
  | "terminal"
  | "bento"
  | "brutalist"
  | "obsidian"
  | "editorial"
  | "swiss"
  | "nordic"
  | "showcase";

export type ColorSchemeMode = "light" | "dark";

export type LayoutWidthMode = "standard" | "wide" | "ultrawide";

export type LayoutDensityMode = "compact" | "balanced" | "editorial";

export type DesktopLayoutMode =
  | "vertical_grids"
  | "horizontal_split"
  | "horizontal_tabs";

export type PageBlockKind = "free_html" | "special_slot" | "sandbox_iframe";

export type GuardrailFailurePolicy = "fail_open" | "fail_closed";

export type StorageStrategy =
  | "firestore_collection"
  | "firestore_vector_rag"
  | "static_cdn";

export type InferenceEngineType =
  | "DATABASE_ONLY"
  | "DECISION_MODEL"
  | "GENERATIVE_RAG"
  | "SCHEDULED_EXTRACTOR";

export type InferencePlane = "control_plane" | "data_plane";

export type DecisionProvider =
  | "gemini_decisions"
  | "cloudflare_clef"
  | "jev_api"
  | "ollama_local"
  | "calibrated_fallback";

export type GenerativeProvider =
  | "gemini_ai_studio"
  | "vertex_ai"
  | "ollama_local"
  | "byok_openai_compatible";

export type ModelTier = "low" | "mid" | "high";

export type ReasoningEffort = "minimal" | "low" | "medium" | "high" | "xhigh";

export type DecisionQuestionType = "noul" | "choice" | "score";

export type DecisionCriterionRole = "component" | "alert" | "verdict";

export type WebSourceMode = "url_fetch" | "web_search";

export interface WebContextSubmodulesConfig {
  enable_url_fetch: boolean;
  enable_web_search: boolean;
  completeness_check_enabled: boolean;
  allowed_domains: string[];
  cache_ttl_seconds: number;
}

export interface RetrievedWebSource {
  url: string;
  title: string;
  mode: WebSourceMode;
  snippet: string;
  cached: boolean;
}

export type SemaphoreLevel = "strong" | "medium" | "weak";

export type SiteStatus =
  | "draft"
  | "planned"
  | "building"
  | "published"
  | "archived"
  | "error";

export type SourceType =
  | "github_repo"
  | "pdf_document"
  | "markdown_url"
  | "raw_text"
  | "media_asset";

export type EvaluatorInputFieldType =
  | "text"
  | "textarea"
  | "number"
  | "select"
  | "boolean";

export type RagMode = "markdown_assistant" | "latex_document";

export type ComparisonWinner = "a" | "b" | "tie";

export interface ContextSource {
  source_id: string;
  source_type: SourceType;
  uri_or_ref: string;
  title?: string | null;
  etag?: string | null;
  content_sha256?: string | null;
  metadata?: Record<string, string>;
  applies_to_sections?: string[];
  sync_enabled?: boolean;
}

export interface CatalogItem {
  item_id: string;
  collection_name: string;
  title?: string | null;
  category?: string | null;
  summary?: string | null;
  description?: string | null;
  url?: string | null;
  tags: string[];
  media_asset_ids: string[];
  attributes: Record<string, unknown>;
  translations?: Record<string, Record<string, unknown>>;
  manually_edited: boolean;
  updated_at?: string | null;
}

export interface CustomStyleTheme {
  style_id: string;
  name: string;
  description: string;
  is_builtin: boolean;
  base_preset: StyleTheme;
  primary_color: string;
  accent_color: string;
  background_color: string;
  surface_color: string;
  text_color: string;
  muted_text_color: string;
  active_bg_color: string;
  active_text_color: string;
  font_heading: string;
  font_body: string;
  border_radius_px: number;
  color_scheme?: ColorSchemeMode;
  custom_design_md?: string | null;
  custom_css_vars?: Record<string, string>;
  created_at?: string | null;
  updated_at?: string | null;
}

export interface DesignTokens {
  theme: StyleTheme;
  style_id?: string | null;
  style_name?: string | null;
  auto_system_theme?: boolean;
  light_style_id?: string | null;
  dark_style_id?: string | null;
  layout_width?: LayoutWidthMode;
  layout_density?: LayoutDensityMode;
  desktop_layout?: DesktopLayoutMode;
  primary_color: string;
  accent_color: string;
  background_color: string;
  surface_color: string;
  text_color?: string;
  muted_color?: string;
  muted_text_color?: string;
  border_color?: string;
  active_bg_color?: string;
  active_text_color?: string;
  font_heading: string;
  font_body: string;
  border_radius_px: number;
  color_scheme?: ColorSchemeMode;
  custom_design_md?: string | null;
  custom_css_vars?: Record<string, string>;
}

export interface MediaAssetRef {
  asset_id: string;
  gcs_object_path: string;
  cdn_url: string;
  mime_type: string;
  size_bytes: number;
  alt_text_es: string;
  alt_text_en: string;
}

export interface SandboxIframeConfig {
  enabled: boolean;
  html_content: string;
  sandbox_attributes: string[];
  title_es?: string | null;
  title_en?: string | null;
  frameless?: boolean;
  height_px?: number;
}

export interface EvaluatorInputField {
  field_id: string;
  field_type: EvaluatorInputFieldType;
  label_es: string;
  label_en: string;
  placeholder_es: string;
  placeholder_en: string;
  required: boolean;
  options: string[];
  options_es?: string[];
  options_en?: string[];
  min_value?: number | null;
  max_value?: number | null;
  unit?: string | null;
}

export interface EvaluatorInputSchema {
  fields: EvaluatorInputField[];
  supports_comparison: boolean;
  comparison_label_a_es: string;
  comparison_label_a_en: string;
  comparison_label_b_es: string;
  comparison_label_b_en: string;
  example_input_es: string;
  example_input_en: string;
  example_comparison_es?: string | null;
  example_comparison_en?: string | null;
  submit_label_es: string;
  submit_label_en: string;
}

export interface ComponentSpec {
  component_id: string;
  widget_id: string;
  component_kind: string;
  engine_type: InferenceEngineType;
  binding_id: string;
  collection_name: string | null;
  evaluator_input_schema?: EvaluatorInputSchema | null;
  rag_mode?: RagMode;
  latex_pdf_mode?: boolean;
  props: Record<string, unknown>;
  sandbox_iframe: SandboxIframeConfig | null;
}

export interface PageSectionSpec {
  section_id: string;
  order: number;
  title_i18n: Record<string, string>;
  layout_variant: string;
  components: ComponentSpec[];
}

export interface PageBlockSpec {
  block_id: string;
  kind: PageBlockKind;
  order: number;
  source_section_id?: string | null;
  html_i18n: Record<string, string>;
  scoped_css: string;
  slot_section_id?: string | null;
  component?: ComponentSpec | null;
  sandbox_iframe?: SandboxIframeConfig | null;
}

export interface PageSpec {
  page_id: string;
  slug: string;
  title_i18n: Record<string, string>;
  meta_description_i18n: Record<string, string>;
  sections: PageSectionSpec[];
  blocks?: PageBlockSpec[];
}

export type DeploymentTarget =
  | "gcp_primary"
  | "hybrid_load_balanced";

export interface ExportConfig {
  zip_export_enabled: boolean;
  cloudflare_pages_ready: boolean;
  github_pages_ready: boolean;
  deployment_target?: DeploymentTarget;
}

export type CollectionFieldType =
  | "string"
  | "number"
  | "boolean"
  | "string_array"
  | "datetime"
  | "url";

export interface CollectionFieldSpec {
  name: string;
  field_type: CollectionFieldType;
  filterable: boolean;
  sortable: boolean;
  required: boolean;
  description: string;
}

export interface FirestoreCollectionSchema {
  collection_name: string;
  firestore_path_template: string;
  purpose: string;
  fields: CollectionFieldSpec[];
  zero_token_runtime: boolean;
}

export interface RagIndexConfig {
  index_id: string;
  collection_name: string;
  embedding_model: string;
  dimensions: number;
  distance_measure: "COSINE" | "EUCLIDEAN" | "DOT_PRODUCT";
  top_k_default: number;
  source_ids: string[];
}

export interface RateLimitPolicy {
  requests_per_minute: number;
  requests_per_day: number;
  burst_limit: number;
}

export interface CachePolicy {
  enabled: boolean;
  ttl_seconds: number;
  hash_algorithm: "sha256";
}

export interface FallbackPolicy {
  circuit_breaker_enabled: boolean;
  failure_threshold: number;
  cooldown_seconds: number;
  fallback_providers: string[];
}

export interface MultimodalAttachment {
  source_id: string;
  mime_type: string;
  gcs_object_path?: string | null;
  cdn_url?: string | null;
  inline_base64?: string | null;
  alt_text?: string;
}

export interface GlobalDecisionScore {
  weighted_score: number;
  percentage: number;
  semaphore: SemaphoreLevel;
  total_weight: number;
  criteria_count: number;
}

export interface DecisionQuestionSpec {
  question_id: string;
  type: DecisionQuestionType;
  criterion_role?: DecisionCriterionRole;
  instructions: string;
  title_es?: string;
  title_en?: string;
  label?: string | null;
  weight?: number;
  noul_true_description?: string | null;
  noul_false_description?: string | null;
  choice_criteria?: Record<string, string> | null;
  score_criteria?: string[] | null;
}

export interface DecisionOptionProbability {
  option_id: string;
  label: string | null;
  probability: number;
}

export interface DecisionAnswerResult {
  question_id: string;
  type: DecisionQuestionType;
  winning_option: string;
  noul_probability: number | null;
  expected_score: number | null;
  normalized_score: number;
  confidence: number;
  semaphore: SemaphoreLevel;
  probabilities: DecisionOptionProbability[];
}

export interface InferenceBinding {
  binding_id: string;
  widget_id: string;
  plane: InferencePlane;
  engine_type: InferenceEngineType;
  primary_provider: DecisionProvider | GenerativeProvider | "firestore_native";
  connection_id?: string | null;
  connection_name?: string | null;
  connection_ids?: string[];
  connection_names?: string[];
  section_id?: string | null;
  model_name: string;
  model_tier: ModelTier;
  reasoning_effort: ReasoningEffort | null;
  use_vertex_ai: boolean;
  system_instructions: string | null;
  decision_questions: DecisionQuestionSpec[];
  evaluator_input_schema?: EvaluatorInputSchema | null;
  rag_mode?: RagMode;
  latex_pdf_mode?: boolean;
  latex_template?: string;
  reference_context_text?: string | null;
  reference_images?: MultimodalAttachment[];
  pass_images_at_runtime?: boolean;
  task_guardrail_instructions?: string | null;
  guardrail_system1_enabled?: boolean;
  guardrail_connection_id?: string | null;
  guardrail_failure_policy?: GuardrailFailurePolicy;
  web_context_config?: WebContextSubmodulesConfig;
  include_sync_sources?: boolean;
  rag_collection: string | null;
  top_k: number;
  temperature: number;
  max_output_tokens: number;
  rate_limit: RateLimitPolicy;
  cache: CachePolicy;
  fallback: FallbackPolicy;
}

export interface SiteSpec {
  spec_id: string;
  site_id: string;
  blueprint_id: string;
  version: number;
  status: SiteStatus;
  deployment_target?: DeploymentTarget;
  is_root_portfolio: boolean;
  maintenance_mode: boolean;
  live_urls: string[];
  subdomain: string;
  custom_domain: string | null;
  supported_locales: LocaleCode[];
  default_locale: LocaleCode;
  show_theme_selector: boolean;
  visual_effects_speed?: "slow" | "normal" | "fast";
  disabled_visual_effects?: string[];
  selectable_style_ids?: string[];
  design_tokens: DesignTokens;
  available_styles: CustomStyleTheme[];
  pages: PageSpec[];
  sources: ContextSource[];
  collections: FirestoreCollectionSchema[];
  rag_indexes: RagIndexConfig[];
  inference_bindings: InferenceBinding[];
  creation_connection_id: string | null;
  creation_connection_name: string | null;
  web_connection_id: string | null;
  web_connection_name: string | null;
  web_connection_ids: string[];
  web_connection_names: string[];
  decision_connection_id: string | null;
  decision_connection_name: string | null;
  guardrail_connection_id: string | null;
  guardrail_connection_name: string | null;
  visitor_rate_limit_per_min: number;
  media_catalogue: MediaAssetRef[];
  i18n_dictionary: Record<string, Record<string, string>>;
  footer_config?: FooterConfig | null;
  export_config: ExportConfig;
  published_at: string;
}

export interface FooterLinkSpec {
  label_es: string;
  label_en: string;
  url: string;
}

export interface FooterConfig {
  brand_i18n: Record<string, string>;
  tagline_i18n: Record<string, string>;
  copyright_i18n: Record<string, string>;
  show_powered_by: boolean;
  show_sections: boolean;
  custom_links: FooterLinkSpec[];
}

export interface PublicLegalConfig {
  owner_name: string;
  contact_email: string;
  retention_days: number;
  ai_logging_enabled: boolean;
}

export interface ResolveSiteResponse {
  found: boolean;
  maintenance_mode: boolean;
  is_root_portfolio: boolean;
  reason: string;
  site_id: string | null;
  subdomain: string | null;
  site_title: string | null;
  site_spec: SiteSpec | null;
  legal?: PublicLegalConfig;
}

export type VisitorEventType = "pageview" | "download";

export interface VisitorEventRequest {
  event_type: VisitorEventType;
  path?: string;
  asset_id?: string | null;
  asset_kind?: string | null;
  widget_id?: string | null;
  locale?: LocaleCode | null;
}

export interface VisitorEventResponse {
  accepted: boolean;
  event_id: string;
}

export interface CollectionQueryResponse {
  site_id: string;
  collection_name: string;
  items: Record<string, unknown>[];
  catalog_items?: CatalogItem[];
  total: number;
  tokens_consumed: number;
}

export interface VisitorAIActionRequest {
  widget_id: string;
  locale: LocaleCode;
  input_text: string;
  comparison_input_text?: string | null;
  structured_inputs?: Record<string, unknown>;
  comparison_structured_inputs?: Record<string, unknown>;
  filters?: Record<string, string>;
  requested_rag_mode?: RagMode | null;
}

export interface VisitorAIActionResponse {
  site_id: string;
  widget_id: string;
  engine_used: InferenceEngineType;
  provider_used?: string;
  model_used?: string;
  cached?: boolean;
  latency_ms?: number;
  input_tokens?: number;
  output_tokens?: number;
  decision_answers: Record<string, DecisionAnswerResult> | null;
  global_score?: GlobalDecisionScore | null;
  comparison_decision_answers?: Record<string, DecisionAnswerResult> | null;
  comparison_global_score?: GlobalDecisionScore | null;
  comparison_winner?: ComparisonWinner | null;
  rag_mode?: RagMode | null;
  latex_source?: string | null;
  generated_text: string | null;
  records: Record<string, unknown>[] | null;
  retrieved_sources?: RetrievedWebSource[];
  extracted_summary?: string | null;
  comparison_retrieved_sources?: RetrievedWebSource[];
  comparison_extracted_summary?: string | null;
  web_enrichment_used?: boolean;
}

export type HarnessRunStatus =
  | "running"
  | "completed"
  | "failed"
  | "cancelled"
  | "interrupted";

export type HarnessEventKind =
  | "run_started"
  | "step_started"
  | "thinking"
  | "tool_call"
  | "tool_result"
  | "checkpoint_saved"
  | "repair_attempt"
  | "heartbeat"
  | "warning"
  | "error"
  | "run_completed";

export interface HarnessTraceEvent {
  event_id: string;
  run_id: string;
  seq: number;
  kind: HarnessEventKind;
  step_index: number;
  step_name: string;
  message: string;
  provider?: string | null;
  model_name?: string | null;
  input_tokens: number;
  output_tokens: number;
  latency_ms?: number | null;
  details: Record<string, unknown>;
  timestamp: string;
}

export interface HarnessRunRecord {
  run_id: string;
  blueprint_id: string;
  site_id: string;
  status: HarnessRunStatus;
  current_step: number;
  total_steps_estimate: number;
  last_completed_step: number;
  resumable_from_step?: number | null;
  total_input_tokens: number;
  total_output_tokens: number;
  error_message?: string | null;
  events: HarnessTraceEvent[];
  checkpoint_state: Record<string, unknown>;
  started_at: string;
  updated_at: string;
  finished_at?: string | null;
}

export interface HarnessExecuteRequest {
  blueprint: Record<string, unknown>;
  resume_from_run_id?: string | null;
  resume_from_step?: number | null;
  custom_domain?: string | null;
}

export interface CancelRunResponse {
  run_id: string;
  status: HarnessRunStatus;
  message: string;
}

export interface ListRunsResponse {
  runs: HarnessRunRecord[];
  total: number;
}

export interface SiteVersionSummary {
  spec_id: string;
  version: number;
  status: SiteStatus;
  published_at: string;
  change_summary: string;
  is_active: boolean;
}

export interface ListSiteVersionsResponse {
  site_id: string;
  active_version: number;
  versions: SiteVersionSummary[];
}

export interface RestoreVersionResponse {
  site_id: string;
  restored_from_version: number;
  site_spec: SiteSpec;
}

export interface ApplyConfigNoAiRequest {
  blueprint: Record<string, unknown>;
  custom_domain?: string | null;
}

export interface ApplyConfigNoAiResponse {
  blueprint: Record<string, unknown>;
  site_spec: SiteSpec;
  collections_updated: string[];
  version: number;
}

export interface ParseDesignMdRequest {
  raw_markdown: string;
  base_theme?: StyleTheme;
}

export interface ParseDesignMdResponse {
  design_tokens: DesignTokens;
  extracted_vars_count: number;
  warnings: string[];
}

export interface DispatchSyncResponse {
  checked_sites: number;
  due_sections: number;
  patched_sections: number;
  skipped_unchanged: number;
  skipped_rate_limited: number;
  failed_sections: number;
  details: Array<Record<string, unknown>>;
  dispatched_at: string;
}
