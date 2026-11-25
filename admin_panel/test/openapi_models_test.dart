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
      for (final HarnessSkillId skill in HarnessSkillId.values) {
        expect(HarnessSkillId.fromJson(skill.toJson()), equals(skill));
      }
      for (final RagMode mode in RagMode.values) {
        expect(RagMode.fromJson(mode.toJson()), equals(mode));
      }
      expect(
        () => StyleTheme.fromJson('unknown_theme'),
        throwsArgumentError,
      );
    });

    test('v3 CatalogItem, CustomStyleTheme and CatalogBatchGenerateRequest roundtrip',
        () {
      const CatalogItem item = CatalogItem(
        itemId: 'cat-1',
        collectionName: 'projects',
        mediaAssetIds: <String>['asset-1'],
        tags: <String>['Cloud Run', 'AI'],
      );
      final CatalogItem decodedItem = CatalogItem.fromJson(
        jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>,
      );
      expect(decodedItem.itemId, equals('cat-1'));
      expect(decodedItem.mediaAssetIds, equals(<String>['asset-1']));

      const CustomStyleTheme style = CustomStyleTheme(
        styleId: 'obsidian-pro',
        name: 'Obsidian Pro',
        primaryColor: '#635BFF',
        accentColor: '#2DD4BF',
      );
      final CustomStyleTheme decodedStyle = CustomStyleTheme.fromJson(
        jsonDecode(jsonEncode(style.toJson())) as Map<String, dynamic>,
      );
      expect(decodedStyle.styleId, equals('obsidian-pro'));
      expect(decodedStyle.primaryColor, equals('#635BFF'));

      const CatalogBatchGenerateRequest batchReq = CatalogBatchGenerateRequest(
        targetColumns: <CatalogGeneratableField>[
          CatalogGeneratableField.summary,
          CatalogGeneratableField.tags,
        ],
        allowedTags: <String>['Cloud', 'IA'],
      );
      final CatalogBatchGenerateRequest decodedBatch =
          CatalogBatchGenerateRequest.fromJson(
        jsonDecode(jsonEncode(batchReq.toJson())) as Map<String, dynamic>,
      );
      expect(decodedBatch.onlyEmptyFields, isTrue);
      expect(decodedBatch.targetColumns.length, equals(2));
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
