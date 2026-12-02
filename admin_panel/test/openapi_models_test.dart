import 'dart:convert';
import 'dart:io';

import 'package:admin_panel/data/models/openapi_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OpenAPI 3.1 Dart Models Parity & Serialization', () {
    test('Enum roundtrip and unknown value rejection', () {
      for (final StyleTheme theme in StyleTheme.values) {
        expect(StyleTheme.fromJson(theme.toJson()), equals(theme));
      }
      for (final InferenceEngineType eng in InferenceEngineType.values) {
        expect(InferenceEngineType.fromJson(eng.toJson()), equals(eng));
      }
      for (final ModelTier tier in ModelTier.values) {
        expect(ModelTier.fromJson(tier.toJson()), equals(tier));
      }
      for (final ReasoningEffort effort in ReasoningEffort.values) {
        expect(ReasoningEffort.fromJson(effort.toJson()), equals(effort));
      }
      for (final SyncInterval iv in SyncInterval.values) {
        expect(SyncInterval.fromJson(iv.toJson()), equals(iv));
      }
      expect(SyncInterval.v6h.toJson(), equals('6h'));
      expect(SyncInterval.fromJson('24h'), equals(SyncInterval.v24h));
      expect(StyleTheme.values.length, equals(9));
      expect(StyleTheme.showcase.toJson(), equals('showcase'));
      expect(
        () => StyleTheme.fromJson('unknown_theme'),
        throwsArgumentError,
      );
    });

    test('validateModelAndEffort enforces hydrogen-only minimal and xhigh', () {
      validateModelAndEffort(
        modelTier: ModelTier.low,
        reasoningEffort: ReasoningEffort.xhigh,
      );
      validateModelAndEffort(
        modelTier: ModelTier.low,
        reasoningEffort: ReasoningEffort.minimal,
      );
      validateModelAndEffort(
        modelName: 'gemini-4-argon',
        modelTier: ModelTier.mid,
        reasoningEffort: ReasoningEffort.high,
      );

      expect(
        () => validateModelAndEffort(
          modelTier: ModelTier.mid,
          reasoningEffort: ReasoningEffort.xhigh,
        ),
        throwsArgumentError,
      );
      expect(
        () => validateModelAndEffort(
          modelName: 'gemini-4-carbon',
          modelTier: ModelTier.high,
          reasoningEffort: ReasoningEffort.minimal,
        ),
        throwsArgumentError,
      );
      validateModelAndEffort(
        modelName: 'gemma3:4b',
        modelTier: ModelTier.low,
        reasoningEffort: null,
        provider: 'ollama_local',
      );
      expect(
        allowedEffortsForModel(
          modelName: '',
          provider: 'gemini_ai_studio',
        ),
        isEmpty,
      );
      expect(
        allowedEffortsForModel(
          modelName: 'gemma3:4b',
          provider: 'ollama_local',
        ),
        isEmpty,
      );
      expect(
        allowedEffortsForModel(
          modelName: 'qwen3:8b',
          provider: 'ollama_local',
        ).length,
        equals(4),
      );
      expect(
        allowedEffortsForModel(
          modelName: 'gemini-decision-1',
          provider: 'gemini_decisions',
        ),
        isEmpty,
      );
    });

    test('PlanSiteRequest, SiteBlueprint, InferenceBinding, and SiteSpec JSON roundtrip', () {
      const PlanSiteRequest req = PlanSiteRequest(
        siteId: 'portfolio',
        subdomain: 'portfolio',
        siteTitle: 'Portfolio Cloud & AI',
        goalPrompt: 'Build portfolio with Firestore projects + RAG CV',
        preferredTheme: StyleTheme.bento,
        plannerModelTier: ModelTier.low,
        plannerEffort: ReasoningEffort.xhigh,
        sources: <ContextSource>[
          ContextSource(
            sourceId: 'gh-1',
            sourceType: SourceType.githubRepo,
            uriOrRef: 'https://github.com/flm33p/gcp-agentic-web-builder',
            title: 'Repo',
          ),
        ],
      );
      final Map<String, dynamic> reqJson = req.toJson();
      final PlanSiteRequest decodedReq = PlanSiteRequest.fromJson(reqJson);
      expect(decodedReq.siteId, equals('portfolio'));
      expect(decodedReq.plannerEffort, equals(ReasoningEffort.xhigh));
      expect(decodedReq.supportedLocales, equals(<LocaleCode>[LocaleCode.es, LocaleCode.en]));
      expect(decodedReq.sources.single.sourceType, equals(SourceType.githubRepo));

      final DateTime now = DateTime.utc(2026, 11, 17, 12, 0);
      final SiteBlueprint bp = SiteBlueprint(
        blueprintId: 'bp-123',
        siteId: 'portfolio',
        subdomain: 'portfolio',
        siteTitle: 'Portfolio',
        siteDescription: 'Desc',
        plannerRationale: 'Rationale',
        createdAt: now,
        updatedAt: now,
        inferenceBindings: const <InferenceBinding>[
          InferenceBinding(
            bindingId: 'b-1',
            widgetId: 'system1-evaluator',
            engineType: InferenceEngineType.decisionModel,
            primaryProvider: 'gemini_decisions',
            modelName: 'gemini-decision-1',
            decisionQuestions: <DecisionQuestionSpec>[
              DecisionQuestionSpec(
                questionId: 'gpu_score',
                type: DecisionQuestionType.score,
                instructions: 'Rate GPU',
                scoreCriteria: <String>['Weak', 'Medium', 'Strong'],
              ),
            ],
          ),
        ],
      );
      final SiteBlueprint bpDecoded = SiteBlueprint.fromJson(
        jsonDecode(jsonEncode(bp.toJson())) as Map<String, dynamic>,
      );
      expect(bpDecoded.blueprintId, equals('bp-123'));
      expect(bpDecoded.recommendedTheme, equals(StyleTheme.bento));
      expect(bpDecoded.inferenceBindings.single.primaryProvider, equals('gemini_decisions'));

      final SiteBlueprint cleared = bpDecoded.copyWith(
        siteTitle: 'Updated Title',
      );
      expect(cleared.siteTitle, equals('Updated Title'));

      final BuildSiteRequest buildReq = BuildSiteRequest(
        blueprint: bpDecoded,
        customDomain: 'portfolio.dev',
      );
      expect(
        buildReq.copyWith(customDomain: null).customDomain,
        isNull,
      );

      const SpecialSectionSpec specialCat = SpecialSectionSpec(
        sectionId: 'cat-1',
        kind: SpecialSectionKind.catalog,
        title: 'Catalogo Manual',
        catalogConfig: CatalogSectionConfig(
          mode: CatalogMode.manual,
          collectionName: 'cat_1',
          manualItems: <CatalogManualItem>[
            CatalogManualItem(
              itemId: 'i-1',
              title: 'Proyecto 1',
              description: 'Desc',
              tags: <String>['gcp'],
            ),
          ],
        ),
      );
      expect(
        SpecialSectionSpec.fromJson(specialCat.toJson()).catalogConfig?.mode,
        equals(CatalogMode.manual),
      );

      const GlobalDecisionScore score = GlobalDecisionScore(
        weightedScore: 0.85,
        percentage: 85,
        semaphore: SemaphoreLevel.strong,
        totalWeight: 3.0,
        criteriaCount: 2,
      );
      expect(
        GlobalDecisionScore.fromJson(score.toJson()).percentage,
        equals(85),
      );

      expect(DeploymentTarget.values.length, equals(2));
      expect(
        () => DeploymentTarget.fromJson('cloudflare_edge'),
        throwsArgumentError,
      );

      const CustomStyleTheme customStyle = CustomStyleTheme(
        styleId: 'studio-neon',
        name: 'Studio Neon',
        basePreset: StyleTheme.bento,
        primaryColor: '#635BFF',
        accentColor: '#2DD4BF',
        backgroundColor: '#0B1020',
        surfaceColor: '#151C2E',
        textColor: '#F8FAFC',
        mutedTextColor: '#94A3B8',
        activeBgColor: '#635BFF',
        activeTextColor: '#FFFFFF',
      );
      expect(
        CustomStyleTheme.fromJson(customStyle.toJson()).styleId,
        equals('studio-neon'),
      );

      const EvaluatorSectionConfig evalCfg = EvaluatorSectionConfig(
        decisionsPrompt: 'Compare A vs B',
        supportsComparison: true,
      );
      expect(
        EvaluatorSectionConfig.fromJson(evalCfg.toJson()).supportsComparison,
        isTrue,
      );

      const RagSectionConfig ragCfg = RagSectionConfig(
        ragIndexId: 'rag-cv',
        ragMode: RagMode.latexDocument,
        latexPdfMode: true,
        taskGuardrailInstructions: 'Only CV answers',
      );
      final RagSectionConfig ragDecoded =
          RagSectionConfig.fromJson(ragCfg.toJson());
      expect(ragDecoded.latexPdfMode, isTrue);
      expect(ragDecoded.ragMode, equals(RagMode.latexDocument));

      const CatalogItem catalogItem = CatalogItem(
        itemId: 'cat-1',
        collectionName: 'projects',
        title: 'GCP Web Engine',
        manuallyEdited: true,
        tags: <String>['gcp', 'astro'],
      );
      expect(
        CatalogItem.fromJson(catalogItem.toJson()).manuallyEdited,
        isTrue,
      );
      expect(bpDecoded.showThemeSelector, isTrue);
    });

    test('Dart models cover all schemas in ../backend/openapi.json if present', () {
      final File openapiFile = File('../backend/openapi.json');
      if (!openapiFile.existsSync()) {
        return;
      }
      final Map<String, dynamic> doc =
          jsonDecode(openapiFile.readAsStringSync()) as Map<String, dynamic>;
      final Map<String, dynamic> schemas =
          (doc['components'] as Map<String, dynamic>)['schemas'] as Map<String, dynamic>;
      final String dartCode =
          File('lib/data/models/openapi_models.dart').readAsStringSync();
      for (final String schemaName in schemas.keys) {
        final bool hasEnum = dartCode.contains('enum $schemaName {');
        final bool hasClass = dartCode.contains('class $schemaName {');
        expect(hasEnum || hasClass, isTrue, reason: 'Missing $schemaName');
      }
    });
  });
}
