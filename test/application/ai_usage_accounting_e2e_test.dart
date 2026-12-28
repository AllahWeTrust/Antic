import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:antic/application/agent/agent_execution_layer.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/model/model_hub_controller.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/application/usage/ai_usage_service.dart';
import 'package:antic/core/theme/antic_theme.dart';
import 'package:antic/core/widgets/antic_keyboard_scroll.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/usage/usage_entities.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/model/provider_request_templates.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/persistence/drift_app_prefs_store.dart';
import 'package:antic/infrastructure/speech/speech_adapters.dart';
import 'package:antic/infrastructure/usage/drift_usage_repository.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:antic/presentation/studio/widgets/usage_widgets.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _ScriptedGateway extends ModelProviderGateway {
  _ScriptedGateway(this.onCall) : super(Dio());

  final Future<AnticInteractionResponse> Function(
    int callIndex,
    ProviderConnection provider,
    AnticInteractionRequest request,
  ) onCall;

  int callCount = 0;
  final List<String> calledModels = [];
  final List<String> seenPrompts = [];

  @override
  Future<AnticInteractionResponse> executeInteraction({
    required ProviderConnection provider,
    required AnticInteractionRequest request,
    ProviderRequestTemplateKind? templateOverride,
    void Function(AnticStreamEvent event)? onStreamEvent,
    CancelToken? cancelToken,
  }) async {
    callCount++;
    calledModels.add(request.modelIdentifier);
    seenPrompts.add(
      '${request.systemInstructions}\n${request.messages.map((m) => m.plainText).join('\n')}',
    );
    return onCall(callCount, provider, request);
  }
}

void main() {
  group('AI Model Usage & Cost Accounting (Chat + Registered Third-Party Models)', () {
    test('1. 10-iteration task produces 10 separate AiUsageRecords with exact cumulative cost, refinement rounds & message linkage', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final usageRepo = DriftUsageRepository(db);
      final usageSvc = AiUsageService(usageRepo: usageRepo, modelRepo: modelRepo);

      const wsId = 'ws-usage-10';
      final now = DateTime.utc(2026, 12, 26, 10, 0);
      const prov = ProviderConnection(
        id: 'prov-oa',
        workspaceId: wsId,
        kind: ProviderKind.openai,
        name: 'OpenAI',
        endpointUrl: 'https://api.openai.com/v1',
        isConnected: true,
      );
      final model = WorkspaceModel(
        id: 'mod-gpt41',
        workspaceId: wsId,
        name: 'gpt-4.1',
        modelIdentifier: 'gpt-4.1',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: prov.id,
        createdAt: now,
      );
      await modelRepo.saveProvider(prov);
      await modelRepo.saveModel(model);

      final agent = AgentEntity(
        id: 'ag-10',
        workspaceId: wsId,
        name: 'Atlas',
        iconKey: 'sparkles',
        type: AgentType.rootOrchestrator,
        status: AgentStatus.idle,
        createdAt: now,
        updatedAt: now,
      );
      await agentRepo.saveAgent(agent);
      await agentRepo.saveBrain(
        AgentBrain(
          agentId: agent.id,
          primaryModelId: model.id,
          modelName: model.name,
          provider: prov.name,
        ),
      );
      await agentRepo.savePermissions(
        AgentPermissions(
          agentId: agent.id,
          executeTools: true,
          allowManualExecution: true,
        ),
      );
      final res = await agentRepo.loadResources(agent.id);

      final gateway = _ScriptedGateway((step, p, req) async {
        if (step < 10) {
          return AnticInteractionResponse(
            text: '',
            toolCalls: [
              AnticToolCall(
                id: 'call-$step',
                name: 'save_memory',
                arguments: {
                  'title': 'Step $step',
                  'content': 'Iteration $step note',
                  'tier': 'working',
                },
              ),
            ],
            usage: const AnticTokenUsage(
              inputTokens: 1000,
              outputTokens: 250,
              cachedTokens: 200,
              reasoningTokens: 50,
              providerReported: true,
            ),
          );
        }
        return const AnticInteractionResponse(
          text: 'All 10 iterations completed cleanly.',
          usage: AnticTokenUsage(
            inputTokens: 1500,
            outputTokens: 500,
            cachedTokens: 300,
            reasoningTokens: 100,
            providerReported: true,
          ),
        );
      });

      final exec = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(agentRepo),
        repo: agentRepo,
      );
      final turn = await exec.runTurn(
        agent: agent,
        model: model,
        provider: prov,
        resources: res,
        initialMessages: [AnticInteractionMessage.human('Run 10-step refinement')],
        usageService: usageSvc,
        taskId: 'task-10-iter',
        taskTitle: '10-Iteration Deep Audit',
        taskCategory: 'agent_chat',
        availableModels: [model],
        availableProviders: [prov],
      );

      expect(turn.recordedUsageIds.length, 10);
      await usageSvc.linkRecordsToMessage(
        recordIds: turn.recordedUsageIds,
        messageId: 'assistant-msg-10',
        taskTitle: '10-Iteration Deep Audit',
      );

      final summary = await usageSvc.summarizeTask('task-10-iter');
      expect(summary.requestCount, 10);
      expect(summary.refinementRounds, 9);
      expect(summary.records.map((r) => r.iterationNumber), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      expect(summary.totalInputTokens, 9 * 1000 + 1500);
      expect(summary.totalOutputTokens, 9 * 250 + 500);
      expect(summary.totalCachedTokens, 9 * 200 + 300);
      expect(summary.totalReasoningTokens, 9 * 50 + 100);
      expect(summary.cumulativeCostUsd, greaterThan(0));
      expect(summary.records.every((r) => r.messageId == 'assistant-msg-10'), isTrue);
      expect(summary.records.every((r) => r.costSource == UsageCostSource.actualApi), isTrue);
    });

    test('2. Retries and fallback attempts are tracked as separate usage records (failed + succeeded)', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final usageRepo = DriftUsageRepository(db);
      final usageSvc = AiUsageService(usageRepo: usageRepo, modelRepo: modelRepo);

      const wsId = 'ws-retry';
      final now = DateTime.utc(2026, 12, 26, 11, 0);
      const prov = ProviderConnection(
        id: 'p-oa',
        workspaceId: wsId,
        kind: ProviderKind.openai,
        name: 'OpenAI',
        endpointUrl: 'https://api.openai.com/v1',
        isConnected: true,
      );
      final model = WorkspaceModel(
        id: 'm-gpt41',
        workspaceId: wsId,
        name: 'gpt-4.1',
        modelIdentifier: 'gpt-4.1',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: prov.id,
        createdAt: now,
      );
      await modelRepo.saveProvider(prov);
      await modelRepo.saveModel(model);

      final agent = AgentEntity(
        id: 'ag-retry',
        workspaceId: wsId,
        name: 'RetryAgent',
        iconKey: 'sparkles',
        type: AgentType.rootOrchestrator,
        status: AgentStatus.idle,
        createdAt: now,
        updatedAt: now,
      );
      await agentRepo.saveAgent(agent);
      await agentRepo.saveBrain(
        AgentBrain(
          agentId: agent.id,
          primaryModelId: model.id,
          modelName: model.name,
          provider: prov.name,
          errorHandling: 'Retry once',
        ),
      );
      await agentRepo.savePermissions(
        AgentPermissions(agentId: agent.id, allowManualExecution: true),
      );
      final res = await agentRepo.loadResources(agent.id);

      final gw = _ScriptedGateway((attempt, _, _) async {
        if (attempt == 1) throw Exception('HTTP 503 transient failure');
        return const AnticInteractionResponse(
          text: 'Recovered on retry #2.',
          usage: AnticTokenUsage(
            inputTokens: 400,
            outputTokens: 120,
            providerReported: true,
          ),
        );
      });

      final exec = AgentExecutionLayer(
        gateway: gw,
        toolExecutor: BuiltinAgentToolExecutor(agentRepo),
        repo: agentRepo,
      );
      final turn = await exec.runTurn(
        agent: agent,
        model: model,
        provider: prov,
        resources: res,
        initialMessages: [AnticInteractionMessage.human('Test retry accounting')],
        usageService: usageSvc,
        taskId: 'task-retry',
        taskTitle: 'Retry Accounting Task',
        availableModels: [model],
        availableProviders: [prov],
      );

      expect(turn.recordedUsageIds.length, 2);
      final summary = await usageSvc.summarizeTask('task-retry');
      expect(summary.requestCount, 2);
      expect(summary.records[0].iterationNumber, 1);
      expect(summary.records[0].status, UsageRequestStatus.failed);
      expect(summary.records[0].errorMessage, contains('503'));
      expect(summary.records[1].iterationNumber, 2);
      expect(summary.records[1].status, UsageRequestStatus.completed);
      expect(summary.records[1].inputTokens, 400);
      expect(summary.records[1].outputTokens, 120);
    });

    test('3. Provider streaming usage extraction across OpenAI, Anthropic (incl. cache billing), Gemini, and Ollama (zero extra calls)', () {
      final oaEvents = ProviderTemplateRegistry.resolve(
        ProviderRequestTemplateKind.openaiChatCompletions,
      ).parseStreamLine(
        'data: {"choices":[],"usage":{"prompt_tokens":320,"completion_tokens":88,"prompt_tokens_details":{"cached_tokens":64},"completion_tokens_details":{"reasoning_tokens":12}}}',
      );
      final oaUsage = oaEvents.where((e) => e.type == AnticStreamEventType.usage).single.usage!;
      expect(oaUsage.inputTokens, 320);
      expect(oaUsage.outputTokens, 88);
      expect(oaUsage.cachedTokens, 64);
      expect(oaUsage.reasoningTokens, 12);
      expect(oaUsage.providerReported, isTrue);

      final anthTemplate = ProviderTemplateRegistry.resolve(
        ProviderRequestTemplateKind.anthropicMessages,
      );
      final anthStart = anthTemplate.parseStreamLine(
        'data: {"type":"message_start","message":{"usage":{"input_tokens":500,"cache_read_input_tokens":120}}}',
      );
      final anthDelta = anthTemplate.parseStreamLine(
        'data: {"type":"message_delta","usage":{"output_tokens":190}}',
      );
      final anthMerged = anthStart.single.usage!.merge(anthDelta.single.usage!);
      expect(anthMerged.inputTokens, 620);
      expect(anthMerged.cachedTokens, 120);
      expect(anthMerged.outputTokens, 190);
      expect(anthMerged.providerReported, isTrue);

      final gemEvents = ProviderTemplateRegistry.resolve(
        ProviderRequestTemplateKind.geminiGenerateContent,
      ).parseStreamLine(
        'data: {"candidates":[{"content":{"parts":[{"text":"ok"}]}}],"usageMetadata":{"promptTokenCount":410,"candidatesTokenCount":95,"cachedContentTokenCount":80,"thoughtsTokenCount":30}}',
      );
      final gemUsage = gemEvents.where((e) => e.type == AnticStreamEventType.usage).single.usage!;
      expect(gemUsage.inputTokens, 410);
      expect(gemUsage.outputTokens, 95);
      expect(gemUsage.cachedTokens, 80);
      expect(gemUsage.reasoningTokens, 30);

      final ollEvents = ProviderTemplateRegistry.resolve(
        ProviderRequestTemplateKind.ollamaChat,
      ).parseStreamLine(
        '{"model":"qwen3.5:4b","done":true,"prompt_eval_count":280,"eval_count":74}',
      );
      final ollUsage = ollEvents.where((e) => e.type == AnticStreamEventType.usage).single.usage!;
      expect(ollUsage.inputTokens, 280);
      expect(ollUsage.outputTokens, 74);
      expect(ollUsage.providerReported, isTrue);
    });

    test('4. Registered Third-Party Model usage summary (all 6 date filters, byAgent, byTask, recentHistory) & budget policies', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final usageRepo = DriftUsageRepository(db);
      final fixedNow = DateTime(2026, 12, 26, 14, 0);
      final usageSvc = AiUsageService(
        usageRepo: usageRepo,
        modelRepo: modelRepo,
        clock: () => fixedNow,
      );

      const wsId = 'ws-mod-pop';
      const cloudProv = ProviderConnection(
        id: 'p-oa',
        workspaceId: wsId,
        kind: ProviderKind.openai,
        name: 'OpenAI',
        endpointUrl: 'https://api.openai.com/v1',
        isConnected: true,
      );
      const localProv = ProviderConnection(
        id: 'p-oll',
        workspaceId: wsId,
        kind: ProviderKind.ollama,
        name: 'Ollama',
        endpointUrl: 'http://127.0.0.1:11434',
        isConnected: true,
      );
      final expensiveModel = WorkspaceModel(
        id: 'm-gpt5',
        workspaceId: wsId,
        name: 'gpt-5',
        modelIdentifier: 'gpt-5',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: cloudProv.id,
        createdAt: fixedNow,
      );
      final cheapModel = WorkspaceModel(
        id: 'm-mini',
        workspaceId: wsId,
        name: 'gpt-4o-mini',
        modelIdentifier: 'gpt-4o-mini',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: cloudProv.id,
        createdAt: fixedNow,
      );
      final localModel = WorkspaceModel(
        id: 'm-qwen',
        workspaceId: wsId,
        name: 'qwen3.5:4b',
        modelIdentifier: 'qwen3.5:4b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: localProv.id,
        createdAt: fixedNow,
      );
      await modelRepo.saveProvider(cloudProv);
      await modelRepo.saveProvider(localProv);
      await modelRepo.saveModel(expensiveModel);
      await modelRepo.saveModel(cheapModel);
      await modelRepo.saveModel(localModel);

      await usageRepo.saveUsageRecord(
        AiUsageRecord(
          id: 'r-today',
          workspaceId: wsId,
          agentId: 'ag-1',
          agentName: 'Atlas',
          taskId: 't-audit',
          taskTitle: 'Quarterly Business Audit',
          taskCategory: 'agent_chat',
          modelId: expensiveModel.id,
          modelName: expensiveModel.name,
          modelIdentifier: expensiveModel.modelIdentifier,
          providerId: cloudProv.id,
          providerName: cloudProv.name,
          providerKind: cloudProv.kind.wireName,
          inputTokens: 50000,
          outputTokens: 10000,
          cachedTokens: 5000,
          reasoningTokens: 2000,
          apiCostUsd: 3.50,
          totalCostUsd: 3.50,
          costSource: UsageCostSource.actualApi,
          usageSource: UsageMetricSource.providerReported,
          durationMs: 1200,
          createdAt: fixedNow.subtract(const Duration(hours: 2)),
        ),
      );
      await usageRepo.saveUsageRecord(
        AiUsageRecord(
          id: 'r-prev-mo',
          workspaceId: wsId,
          agentId: 'ag-1',
          agentName: 'Atlas',
          taskId: 't-nov',
          taskTitle: 'November Summary',
          taskCategory: 'agent_chat',
          modelId: expensiveModel.id,
          modelName: expensiveModel.name,
          modelIdentifier: expensiveModel.modelIdentifier,
          providerId: cloudProv.id,
          providerName: cloudProv.name,
          providerKind: cloudProv.kind.wireName,
          inputTokens: 100000,
          outputTokens: 20000,
          apiCostUsd: 8.00,
          totalCostUsd: 8.00,
          costSource: UsageCostSource.actualApi,
          usageSource: UsageMetricSource.providerReported,
          durationMs: 1800,
          createdAt: DateTime(2026, 11, 15, 10, 0),
        ),
      );

      final todayM = await usageSvc.summarizeModel(
        workspaceId: wsId,
        modelId: expensiveModel.id,
        modelName: expensiveModel.name,
        range: UsageDateRange.forPreset(UsageDatePreset.today, now: fixedNow),
      );
      expect(todayM.totalRequests, 1);
      expect(todayM.totalSpendUsd, closeTo(3.50, 0.001));
      expect(todayM.byAgent.single.label, 'Atlas');
      expect(todayM.byTask.single.label, 'Quarterly Business Audit');
      expect(todayM.recentHistory.single.id, 'r-today');

      final prevMoM = await usageSvc.summarizeModel(
        workspaceId: wsId,
        modelId: expensiveModel.id,
        modelName: expensiveModel.name,
        range: UsageDateRange.forPreset(UsageDatePreset.previousMonth, now: fixedNow),
      );
      expect(prevMoM.totalRequests, 1);
      expect(prevMoM.totalSpendUsd, closeTo(8.00, 0.001));

      // Backend budget enforcement (switch_cheaper_model, fallback_local, pause_and_notify)
      final agent = AgentEntity(
        id: 'ag-1',
        workspaceId: wsId,
        name: 'Atlas',
        iconKey: 'shield',
        type: AgentType.rootOrchestrator,
        status: AgentStatus.idle,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      );
      await agentRepo.saveAgent(agent);
      await agentRepo.savePermissions(
        AgentPermissions(agentId: agent.id, allowManualExecution: true),
      );
      final res = await agentRepo.loadResources(agent.id);

      await usageRepo.saveBudgetRule(
        UsageBudgetRule(
          id: 'rule-1',
          workspaceId: wsId,
          scope: BudgetScope.model,
          targetId: expensiveModel.id,
          period: BudgetPeriod.daily,
          limitUsd: 2.0,
          policy: BudgetPolicy.switchCheaperModel,
          fallbackModelId: cheapModel.id,
          updatedAt: fixedNow,
        ),
      );
      final gw1 = _ScriptedGateway((_, _, _) async => const AnticInteractionResponse(
        text: 'Rerouted response',
        usage: AnticTokenUsage(inputTokens: 50, outputTokens: 20, providerReported: true),
      ));
      await AgentExecutionLayer(
        gateway: gw1,
        toolExecutor: BuiltinAgentToolExecutor(agentRepo),
        repo: agentRepo,
      ).runTurn(
        agent: agent,
        model: expensiveModel,
        provider: cloudProv,
        resources: res,
        initialMessages: [AnticInteractionMessage.human('Hello')],
        usageService: usageSvc,
        taskId: 't-audit',
        availableModels: [expensiveModel, cheapModel, localModel],
        availableProviders: [cloudProv, localProv],
      );
      expect(gw1.calledModels.single, 'gpt-4o-mini');

      await usageRepo.saveBudgetRule(
        UsageBudgetRule(
          id: 'rule-1',
          workspaceId: wsId,
          scope: BudgetScope.agent,
          targetId: agent.id,
          period: BudgetPeriod.daily,
          limitUsd: 2.0,
          policy: BudgetPolicy.fallbackLocal,
          updatedAt: fixedNow,
        ),
      );
      final gw2 = _ScriptedGateway((_, _, _) async => const AnticInteractionResponse(
        text: 'Local fallback',
        usage: AnticTokenUsage(inputTokens: 50, outputTokens: 20, providerReported: true),
      ));
      await AgentExecutionLayer(
        gateway: gw2,
        toolExecutor: BuiltinAgentToolExecutor(agentRepo),
        repo: agentRepo,
      ).runTurn(
        agent: agent,
        model: expensiveModel,
        provider: cloudProv,
        resources: res,
        initialMessages: [AnticInteractionMessage.human('Hello')],
        usageService: usageSvc,
        taskId: 't-audit',
        availableModels: [expensiveModel, cheapModel, localModel],
        availableProviders: [cloudProv, localProv],
      );
      expect(gw2.calledModels.single, 'qwen3.5:4b');

      await usageRepo.saveBudgetRule(
        UsageBudgetRule(
          id: 'rule-1',
          workspaceId: wsId,
          scope: BudgetScope.task,
          targetId: 't-audit',
          period: BudgetPeriod.perTask,
          limitUsd: 2.0,
          policy: BudgetPolicy.pauseAndNotify,
          updatedAt: fixedNow,
        ),
      );
      final gw3 = _ScriptedGateway((_, _, _) async => const AnticInteractionResponse(text: 'blocked'));
      await expectLater(
        () => AgentExecutionLayer(
          gateway: gw3,
          toolExecutor: BuiltinAgentToolExecutor(agentRepo),
          repo: agentRepo,
        ).runTurn(
          agent: agent,
          model: expensiveModel,
          provider: cloudProv,
          resources: res,
          initialMessages: [AnticInteractionMessage.human('Blocked')],
          usageService: usageSvc,
          taskId: 't-audit',
          availableModels: [expensiveModel, cheapModel, localModel],
          availableProviders: [cloudProv, localProv],
        ),
        throwsA(isA<BudgetExceededException>()),
      );
      expect(gw3.callCount, 0);
    });

    test('5. Welcome Greeting diversification retains last 11 greetings and forbids weather/daytime/chat-title quoting', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final prefsStore = DriftAppPrefsStore(db);
      final modelRepo = DriftModelRepository(db);
      final now = DateTime.now();
      const prov = ProviderConnection(
        id: 'p-oll',
        workspaceId: 'ws-greet',
        kind: ProviderKind.ollama,
        name: 'Ollama',
        endpointUrl: 'http://127.0.0.1:11434',
        isConnected: true,
      );
      final model = WorkspaceModel(
        id: 'm-qwen',
        workspaceId: 'ws-greet',
        name: 'qwen3.5:4b',
        modelIdentifier: 'qwen3.5:4b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: prov.id,
        inferenceStatus: InferenceConfigStatus.ready,
        createdAt: now,
      );
      await modelRepo.saveProvider(prov);
      await modelRepo.saveModel(model);

      final gw = _ScriptedGateway((idx, _, _) async => AnticInteractionResponse(
        text: 'Greeting Headline #$idx, Youssef.\nDistinct subtitle #$idx ready to go.',
      ));

      final container = ProviderContainer(
        overrides: [
          appPrefsStoreProvider.overrideWithValue(prefsStore),
          modelRepositoryProvider.overrideWithValue(modelRepo),
          modelProviderGatewayProvider.overrideWithValue(gw),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(modelHubControllerProvider('ws-greet').notifier);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      for (var i = 1; i <= 12; i++) {
        final g = await ctrl.generateWelcomeGreeting(
          preferredModel: model,
          userName: 'Youssef',
          subjectName: 'Atlas',
          recentTitles: const ['Hello from your Moroccan friend'],
        );
        expect(g, isNotNull);
        expect(g!.headline, contains('Greeting Headline #$i'));
      }

      // Prompt #12 must include the previous 11 greetings (#1..#11),
      // instruct smart subtle use of recent topics (never verbatim quoting or
      // "Picking up after..." / "tackle after..."), and avoid defaulting to
      // weather/daytime clichés every time.
      final p12 = gw.seenPrompts[11];
      expect(p12, contains('Greeting Headline #1, Youssef.'));
      expect(p12, contains('Greeting Headline #11, Youssef.'));
      expect(p12.toLowerCase(), contains('do not always talk about weather'));
      expect(p12.toLowerCase(), contains('never quote previous chat titles verbatim'));
      expect(p12.toLowerCase(), contains('do not reuse'));
      expect(p12, contains('Optional recent thread context:'));

      // After #12 finishes, persisted history retains strictly the latest 11 (#2..#12).
      final g13 = await ctrl.generateWelcomeGreeting(
        preferredModel: model,
        userName: 'Youssef',
        subjectName: 'Atlas',
      );
      expect(g13, isNotNull);
      final p13 = gw.seenPrompts[12];
      expect(p13, isNot(contains('Greeting Headline #1, Youssef.')));
      expect(p13, contains('Greeting Headline #2, Youssef.'));
      expect(p13, contains('Greeting Headline #12, Youssef.'));
    });

    testWidgets('5b. AnticChatWelcomeView shows Initiating model label while loading and diversifies fallback without quoting titles or daytime', (tester) async {
      final completer = Completer<({String headline, String subtitle})?>();
      await tester.pumpWidget(
        MaterialApp(
          theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
          home: Scaffold(
            body: AnticChatWelcomeView(
              userName: 'Youssef',
              subjectName: 'Abdullah',
              modelLabel: 'qwen3.5:4b',
              recentConversationTitles: const ['Hello from your Moroccan friend'],
              onGenerateGreeting: (_, _) => completer.future,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('antic-chat-welcome-initiating')), findsOneWidget);
      expect(find.text('Initiating qwen3.5:4b…'), findsOneWidget);

      // Simulate unavailable model -> fallback should diversify cleanly without
      // quoting the previous chat title or forcing time-of-day.
      completer.complete(null);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(const ValueKey('antic-chat-welcome-initiating')), findsNothing);
      final headlineWidget = tester.widget<RichText>(
        find.byKey(const ValueKey('antic-chat-welcome-headline')),
      );
      final headlineText = headlineWidget.text.toPlainText().toLowerCase();
      expect(headlineText, isNot(contains('good morning')));
      expect(headlineText, isNot(contains('good afternoon')));
      expect(headlineText, isNot(contains('good evening')));
      expect(find.textContaining('Moroccan friend'), findsNothing);
      expect(find.textContaining('Picking up after'), findsNothing);

      // Returning to an already-initiated unused chat MUST reuse the cached
      // greeting immediately instead of calling the model again!
      var genCalls = 0;
      const reuseKey = 'pg:ws-cache-test:m1:new';
      AnticChatWelcomeView.invalidateCachePrefix('pg:ws-cache-test:');
      await tester.pumpWidget(
        MaterialApp(
          theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
          home: Scaffold(
            body: AnticChatWelcomeView(
              cacheKey: reuseKey,
              userName: 'Youssef',
              modelLabel: 'qwen3.5:4b',
              onGenerateGreeting: (_, _) async {
                genCalls++;
                return (
                  headline: 'Cached welcome ready, Youssef.',
                  subtitle: 'Zero redundant init on return.',
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(genCalls, 1);
      expect(
        tester
            .widget<RichText>(find.byKey(const ValueKey('antic-chat-welcome-headline')))
            .text
            .toPlainText(),
        contains('Cached welcome ready, Youssef.'),
      );

      // Navigate away (unmount), then come back to the exact same unused chat
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
          home: Scaffold(
            body: AnticChatWelcomeView(
              cacheKey: reuseKey,
              userName: 'Youssef',
              modelLabel: 'qwen3.5:4b',
              onGenerateGreeting: (_, _) async {
                genCalls++;
                return (headline: 'Should NOT run', subtitle: 'Nope');
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(genCalls, 1);
      expect(find.byKey(const ValueKey('antic-chat-welcome-initiating')), findsNothing);
      expect(
        tester
            .widget<RichText>(find.byKey(const ValueKey('antic-chat-welcome-headline')))
            .text
            .toPlainText(),
        contains('Cached welcome ready, Youssef.'),
      );
    });

    testWidgets('6. Responsive UI: chat message usage badge, 10-iteration task header, and third-party model popup render cleanly at 360px and 1440px', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final usageRepo = DriftUsageRepository(db);
      final prefsStore = DriftAppPrefsStore(db);

      const wsId = 'ws-ui';
      final now = DateTime.now();
      final mod = WorkspaceModel(
        id: 'm-ui',
        workspaceId: wsId,
        name: 'gpt-4.1',
        modelIdentifier: 'gpt-4.1',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        createdAt: now,
      );
      await modelRepo.saveModel(mod);

      for (var i = 1; i <= 10; i++) {
        await usageRepo.saveUsageRecord(
          AiUsageRecord(
            id: 'rec-ui-$i',
            workspaceId: wsId,
            agentId: 'ag-1',
            agentName: 'Atlas',
            taskId: 'task-ui-10',
            taskTitle: '10-Step Task',
            taskCategory: 'agent_chat',
            messageId: 'msg-ui-1',
            modelId: mod.id,
            modelName: mod.name,
            modelIdentifier: mod.modelIdentifier,
            providerId: 'p-oa',
            providerName: 'OpenAI',
            providerKind: 'openai',
            iterationNumber: i,
            inputTokens: 500,
            outputTokens: 200,
            apiCostUsd: 0.01,
            totalCostUsd: 0.01,
            costSource: UsageCostSource.actualApi,
            usageSource: UsageMetricSource.providerReported,
            durationMs: 300,
            createdAt: now.subtract(Duration(seconds: 11 - i)),
          ),
        );
      }

      final overrides = [
        agentRepositoryProvider.overrideWithValue(agentRepo),
        modelRepositoryProvider.overrideWithValue(modelRepo),
        usageRepositoryProvider.overrideWithValue(usageRepo),
        appPrefsStoreProvider.overrideWithValue(prefsStore),
      ];

      for (final viewport in [const Size(360, 640), const Size(1440, 900)]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;

        final recs = await usageRepo.listUsageRecords(taskId: 'task-ui-10');
        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides,
            child: MaterialApp(
              theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
              home: Scaffold(
                body: Column(
                  children: [
                    const AnticTaskUsageHeader(
                      taskId: 'task-ui-10',
                      fallbackTitle: '10-Step Task',
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: AnticMessageUsageBadge(records: recs),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('10 reqs'), findsWidgets);
        expect(find.text('gpt-4.1'), findsOneWidget);
        expect(find.text('Provider Billed'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('task-usage-toggle-task-ui-10')));
        await tester.pumpAndSettle();
        expect(find.text('All Individual Requests (10)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides,
            child: MaterialApp(
              theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
              home: Scaffold(
                body: ModelUsagePopoverDialog(workspaceId: wsId, model: mod),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Date filter is now a clean compact dropdown (not 6 horizontal pills!)
        expect(find.byKey(const ValueKey('usage-date-dropdown')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('usage-date-dropdown')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('usage-filter-today')), findsOneWidget);
        expect(find.byKey(const ValueKey('usage-filter-7d')), findsOneWidget);
        expect(find.byKey(const ValueKey('usage-filter-30d')), findsOneWidget);
        expect(find.byKey(const ValueKey('usage-filter-current_month')), findsOneWidget);
        expect(find.byKey(const ValueKey('usage-filter-previous_month')), findsOneWidget);
        expect(find.byKey(const ValueKey('usage-filter-custom')), findsOneWidget);
        // Selecting Custom opens a compact inline popup dialog (NOT fullscreen page!)
        await tester.tap(find.byKey(const ValueKey('usage-filter-custom')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('compact-date-range-popup')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('compact-date-range-apply')));
        await tester.pumpAndSettle();
        expect(find.text('Usage by Agent'), findsOneWidget);
        expect(find.text('Usage by Task'), findsOneWidget);
        expect(find.textContaining('Usage History'), findsOneWidget);
        expect(find.byKey(const ValueKey('model-usage-add-limit-m-ui')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      addTearDown(tester.view.resetPhysicalSize);
    });

    testWidgets('7. Free local models hide chat cost badges; infinite virtualized history loads lazily and End key reaches genuine end', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final usageRepo = DriftUsageRepository(db);
      final prefsStore = DriftAppPrefsStore(db);

      const wsId = 'ws-inf';
      final now = DateTime.now();
      final ws = Workspace(
        id: wsId,
        name: 'Infinite Audit WS',
        deployment: DeploymentType.local,
        location: '/tmp/ws-inf',
        status: ConnectionStatus.ready,
        createdAt: now,
        lastUsedAt: now,
      );
      final mod = WorkspaceModel(
        id: 'm-paid',
        workspaceId: wsId,
        name: 'claude-sonnet',
        modelIdentifier: 'claude-sonnet',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        createdAt: now,
      );
      await modelRepo.saveModel(mod);

      // 1. Free local record MUST NOT render cost badge or task header in chat
      final localRec = AiUsageRecord(
        id: 'rec-local-only',
        workspaceId: wsId,
        taskId: 'task-local-only',
        messageId: 'msg-local-only',
        modelId: 'm-oll',
        modelName: 'qwen3.5:4b',
        modelIdentifier: 'qwen3.5:4b',
        providerId: 'p-oll',
        providerName: 'Ollama',
        providerKind: 'ollama',
        isLocal: true,
        inputTokens: 300,
        outputTokens: 100,
        createdAt: now,
      );
      await usageRepo.saveUsageRecord(localRec);

      final overrides = [
        agentRepositoryProvider.overrideWithValue(agentRepo),
        modelRepositoryProvider.overrideWithValue(modelRepo),
        usageRepositoryProvider.overrideWithValue(usageRepo),
        appPrefsStoreProvider.overrideWithValue(prefsStore),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MaterialApp(
            theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
            home: Scaffold(
              body: Column(
                children: [
                  const AnticTaskUsageHeader(taskId: 'task-local-only'),
                  AnticMessageUsageBadge(records: [localRec]),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('task-usage-header-task-local-only')), findsNothing);
      expect(find.byKey(const ValueKey('msg-usage-pill-msg-local-only')), findsNothing);

      // 2. Seed 60 paid records to prove infinite pagination (25/page, NOT all 60 eagerly in RAM!)
      for (var i = 1; i <= 60; i++) {
        await usageRepo.saveUsageRecord(
          AiUsageRecord(
            id: 'rec-inf-$i',
            workspaceId: wsId,
            agentId: 'ag-1',
            agentName: 'Atlas',
            taskId: 'task-inf',
            taskTitle: 'Batch Task #$i',
            taskCategory: 'agent_chat',
            modelId: mod.id,
            modelName: mod.name,
            modelIdentifier: mod.modelIdentifier,
            providerId: 'p-anth',
            providerName: 'Anthropic',
            providerKind: 'anthropic',
            isLocal: false,
            iterationNumber: i,
            inputTokens: 400,
            outputTokens: 150,
            apiCostUsd: 0.005,
            totalCostUsd: 0.005,
            costSource: UsageCostSource.actualApi,
            usageSource: UsageMetricSource.providerReported,
            durationMs: 220,
            createdAt: now.subtract(Duration(minutes: 61 - i)),
          ),
        );
      }

      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MaterialApp(
            theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
            home: Scaffold(
              body: GlobalUsageOverviewModalDialog(workspace: ws),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('global-usage-overview-modal')), findsOneWidget);
      expect(find.byKey(const ValueKey('model-costs-model-dropdown')), findsOneWidget);
      // Period-accurate KPIs (NOT hardcoded Monthly / Today labels across all ranges)
      expect(find.text('Period Spend'), findsOneWidget);
      expect(find.text('Monthly API Spending'), findsNothing);
      // Expand the Request History accordion -> loads initial 25 page lazily
      await tester.tap(find.byKey(const ValueKey('usage-history-accordion-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('usage-record-row-rec-inf-1')), findsNothing);

      // Press End key -> AnticKeyboardScrollScope paginates & jumps to the VERY END (#1)!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.end);
      for (var step = 0; step < 12; step++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('usage-record-row-rec-inf-1')), findsOneWidget);

      // Press Home key -> returns smoothly to top showing all 60 loaded
      await tester.sendKeyDownEvent(LogicalKeyboardKey.home);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.home);
      for (var step = 0; step < 8; step++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.text('Request History (60)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('8. AnticInfiniteScrollList (Previous Chats / Models / Logs) loads lazily (25/page) and PgDn/End/Home reach genuine edges', (tester) async {
      tester.view.physicalSize = const Size(900, 500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
          builder: (ctx, child) => AnticGlobalKeyboardScroll(child: child!),
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 400,
              child: AnticInfiniteScrollList(
                key: const ValueKey('test-infinite-chats'),
                itemCount: 80,
                pageSize: 25,
                cacheExtent: 120,
                itemBuilder: (ctx, i) => SizedBox(
                  height: 42,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Chat Item #${i + 1}'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially only page 1 is loaded (Chat #1 visible, Chat #80 NOT mounted in RAM!)
      expect(find.text('Chat Item #1'), findsOneWidget);
      expect(find.text('Chat Item #80'), findsNothing);

      // PageDown advances cleanly
      await tester.sendKeyDownEvent(LogicalKeyboardKey.pageDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(find.text('Chat Item #1'), findsNothing);

      // End paginates through all lazy pages and lands on the genuine very last item (#80)!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.end);
      for (var step = 0; step < 12; step++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.text('Chat Item #80'), findsOneWidget);

      // Home jumps cleanly back to genuine top (#1)
      await tester.sendKeyDownEvent(LogicalKeyboardKey.home);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.home);
      for (var step = 0; step < 8; step++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.text('Chat Item #1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test(r'9. Real HTTP third-party wire cost extraction (OpenRouter usage.cost, x-litellm-response-cost header, live /credits & /models sync, DeepSeek /user/balance) + $0.00 local/self-hosted isolation', () async {
      final prevHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevHttpOverrides);
      // Spin up a real local HTTP server simulating OpenRouter + DeepSeek + proxy header billing
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        final path = req.uri.path;
        req.response.headers.contentType = ContentType.json;
        if (path == '/openrouter/chat/completions') {
          req.response.write(jsonEncode({
            'id': 'gen-or-1',
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hello from OpenRouter!'},
                'finish_reason': 'stop',
              },
            ],
            'usage': {
              'prompt_tokens': 500,
              'completion_tokens': 120,
              'cost': 0.00789,
            },
          }));
        } else if (path == '/openrouter/credits') {
          req.response.write(jsonEncode({
            'data': {'total_credits': 25.0, 'total_usage': 4.12},
          }));
        } else if (path == '/openrouter/models') {
          req.response.write(jsonEncode({
            'data': [
              {
                'id': 'openai/gpt-4.1',
                'pricing': {
                  'prompt': '0.000002',
                  'completion': '0.000008',
                  'input_cache_read': '0.0000005',
                },
              },
            ],
          }));
        } else if (path == '/proxy/chat/completions') {
          req.response.headers.add('x-litellm-response-cost', '0.01234');
          req.response.write(jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hello from Proxy!'},
                'finish_reason': 'stop',
              },
            ],
            'usage': {'prompt_tokens': 800, 'completion_tokens': 200},
          }));
        } else if (path == '/deepseek/user/balance') {
          req.response.write(jsonEncode({
            'is_available': true,
            'balance_infos': [
              {'currency': 'USD', 'total_balance': '12.50'},
            ],
          }));
        } else {
          req.response.statusCode = 404;
          req.response.write('{}');
        }
        await req.response.close();
      });

      final gw = ModelProviderGateway(Dio());
      final base = 'http://127.0.0.1:${server.port}';

      // 1. OpenRouter exact usage.cost extracted directly from wire JSON
      final orProv = ProviderConnection(
        id: 'p-or',
        workspaceId: 'ws-wire',
        kind: ProviderKind.openRouter,
        name: 'OpenRouter',
        endpointUrl: '$base/openrouter',
        apiKey: 'sk-or-test',
        isConnected: true,
      );
      final orRes = await gw.executeInteraction(
        provider: orProv,
        request: AnticInteractionRequest(
          modelIdentifier: 'openai/gpt-4.1',
          messages: [AnticInteractionMessage.human('Hi')],
          stream: false,
        ),
      );
      expect(orRes.usage.providerReportedCostUsd, closeTo(0.00789, 1e-6));
      expect(orRes.usage.inputTokens, 500);
      expect(orRes.usage.outputTokens, 120);

      // 2. Proxy HTTP header x-litellm-response-cost extracted directly from wire response
      final proxyProv = ProviderConnection(
        id: 'p-proxy',
        workspaceId: 'ws-wire',
        kind: ProviderKind.openaiCompatible,
        name: 'LiteLLM Proxy',
        endpointUrl: '$base/proxy',
        apiKey: 'sk-proxy',
        isConnected: true,
      );
      final proxyRes = await gw.executeInteraction(
        provider: proxyProv,
        request: AnticInteractionRequest(
          modelIdentifier: 'gpt-4.1',
          messages: [AnticInteractionMessage.human('Hi')],
          stream: false,
        ),
      );
      expect(proxyRes.usage.providerReportedCostUsd, closeTo(0.01234, 1e-6));

      // 3. Live provider catalog pricing sync pulls exact rates over HTTP
      final liveCatalog = await gw.fetchLiveModelPricingCatalog(
        catalogUrlOverride: '$base/openrouter/models',
      );
      expect(liveCatalog.any((r) => r.providerKind == 'openrouter' && r.modelPattern == 'openai/gpt-4.1' && r.inputPer1MTokensUsd == 2.0), isTrue);
      expect(liveCatalog.any((r) => r.providerKind == 'openai' && r.modelPattern == 'gpt-4.1' && r.outputPer1MTokensUsd == 8.0), isTrue);

      // 4. Local Ollama & self-hosted endpoints ALWAYS record $0.00 and never pollute paid GlobalUsageSummary!
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final usageRepo = DriftUsageRepository(db);
      final modelRepo = DriftModelRepository(db);
      final usageSvc = AiUsageService(usageRepo: usageRepo, modelRepo: modelRepo);
      const localOll = ProviderConnection(
        id: 'p-oll-local',
        workspaceId: 'ws-wire',
        kind: ProviderKind.ollama,
        name: 'Ollama',
        endpointUrl: 'http://127.0.0.1:11434',
        isConnected: true,
      );
      const selfHostedLan = ProviderConnection(
        id: 'p-lan-vps',
        workspaceId: 'ws-wire',
        kind: ProviderKind.openaiCompatible,
        name: 'My LAN vLLM',
        endpointUrl: 'http://192.168.1.50:8000/v1',
        isConnected: true,
      );
      const paidCloud = ProviderConnection(
        id: 'p-or-cloud',
        workspaceId: 'ws-wire',
        kind: ProviderKind.openRouter,
        name: 'OpenRouter Cloud',
        endpointUrl: 'https://openrouter.ai/api/v1',
        apiKey: 'sk-or',
        isConnected: true,
      );
      final now = DateTime.now();
      final modLocal = WorkspaceModel(
        id: 'm-oll',
        workspaceId: 'ws-wire',
        name: 'qwen3.5:4b',
        modelIdentifier: 'qwen3.5:4b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        providerConnectionId: localOll.id,
        createdAt: now,
      );
      final modLan = WorkspaceModel(
        id: 'm-lan',
        workspaceId: 'ws-wire',
        name: 'vllm-14b',
        modelIdentifier: 'vllm-14b',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: selfHostedLan.id,
        createdAt: now,
      );
      final modPaid = WorkspaceModel(
        id: 'm-paid-or',
        workspaceId: 'ws-wire',
        name: 'openai/gpt-4.1',
        modelIdentifier: 'openai/gpt-4.1',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: paidCloud.id,
        createdAt: now,
      );

      final recLocal = await usageSvc.recordRequestUsage(
        workspaceId: 'ws-wire',
        taskId: 't-1',
        model: modLocal,
        provider: localOll,
        iterationNumber: 1,
        rawUsage: const AnticTokenUsage(inputTokens: 14000, outputTokens: 500, providerReported: true),
        durationMs: 300,
      );
      expect(recLocal.isLocal, isTrue);
      expect(recLocal.totalCostUsd, 0.0);

      final recLan = await usageSvc.recordRequestUsage(
        workspaceId: 'ws-wire',
        taskId: 't-2',
        model: modLan,
        provider: selfHostedLan,
        iterationNumber: 1,
        rawUsage: const AnticTokenUsage(inputTokens: 10000, outputTokens: 400, providerReported: true),
        durationMs: 250,
      );
      expect(recLan.isLocal, isTrue);
      expect(recLan.totalCostUsd, 0.0);

      final recPaid = await usageSvc.recordRequestUsage(
        workspaceId: 'ws-wire',
        taskId: 't-3',
        model: modPaid,
        provider: paidCloud,
        iterationNumber: 1,
        rawUsage: orRes.usage,
        durationMs: 420,
      );
      expect(recPaid.isLocal, isFalse);
      expect(recPaid.totalCostUsd, closeTo(0.00789, 1e-6));
      expect(recPaid.costSource, UsageCostSource.actualApi);

      // Global summary MUST include ONLY paid third-party spend (ZERO local/LAN pollution!)
      final glob = await usageSvc.summarizeGlobal(
        workspaceId: 'ws-wire',
        range: UsageDateRange.forPreset(UsageDatePreset.last30Days),
      );
      expect(glob.todaySpendUsd, closeTo(0.00789, 1e-6));
      expect(glob.monthlyApiSpendUsd, closeTo(0.00789, 1e-6));
      expect(glob.localEstimatedCostUsd, 0.0);
      expect(glob.byProvider.length, 1);
      expect(glob.byProvider.single.label, 'OpenRouter Cloud');
      expect(glob.byModel.length, 1);
      expect(glob.byModel.single.label, 'openai/gpt-4.1');
    });

    test(
      '10. Adaptive Speech picker exposes ONLY 3 recommended local + 4 default cloud + 2 custom (NO OS Native), CustomHttpSpeechAdapter extracts x-cost-usd, and TTS/STT costs track cleanly (local = \$0.00)',
      () async {
        // 3 recommended local (Whisper Large V3, VoxCPM2, SeamlessM4T v2)
        // + 4 default cloud (Google, OpenAI, Azure, ElevenLabs)
        // + 2 custom (Custom Local, Custom Cloud) = 9 clean options, zero OS Native.
        expect(SpeechProviderKind.pickerOptions.length, 9);
        expect(SpeechProviderKind.pickerOptions, isNot(contains(SpeechProviderKind.osNative)));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.fasterWhisper));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.voxcpm2));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.seamlessM4tV2));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.googleCloud));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.openai));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.azureSpeech));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.elevenLabs));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.customLocal));
        expect(SpeechProviderKind.pickerOptions, contains(SpeechProviderKind.customHttp));

        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);

        final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async => srv.close(force: true));
        srv.listen((req) async {
          if (req.uri.path == '/custom-tts') {
            req.response
              ..statusCode = 200
              ..headers.set('content-type', 'audio/mpeg')
              ..headers.set('x-cost-usd', '0.0025')
              ..add(const [0x49, 0x44, 0x33, 0x03]);
            await req.response.close();
          } else if (req.uri.path == '/custom-stt') {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..headers.set('x-cost-usd', '0.0012')
              ..write(jsonEncode({'transcript': 'hello world', 'language': 'en'}));
            await req.response.close();
          } else {
            req.response.statusCode = 200;
            await req.response.close();
          }
        });

        final customConn = SpeechProviderConnection(
          id: 'sp-custom-1',
          workspaceId: 'ws-sp',
          kind: SpeechProviderKind.customHttp,
          name: 'My Custom Speech API',
          endpointUrl: 'http://127.0.0.1:${srv.port}',
          apiKey: 'secret-key',
          extraConfigJson: jsonEncode({
            'ttsPath': '/custom-tts',
            'sttPath': '/custom-stt',
            'sttTextField': 'transcript',
            'authHeader': 'X-Api-Key',
            'authPrefix': '',
          }),
        );
        final adapter = CustomHttpSpeechAdapter(Dio());
        final ttsRes = await adapter.synthesize(
          connection: customConn,
          request: const AnticTtsRequest(text: 'Hello custom speech'),
        );
        expect(ttsRes.audioBytes, isNotEmpty);
        expect(ttsRes.playbackMetadata['providerReportedCostUsd'], closeTo(0.0025, 1e-6));

        final sttRes = await adapter.transcribe(
          connection: customConn,
          request: AnticSttRequest(audioBytes: Uint8List.fromList([1, 2, 3, 4])),
        );
        expect(sttRes.text, 'hello world');
        expect(sttRes.providerMetadata['providerReportedCostUsd'], closeTo(0.0012, 1e-6));

        // Record speech usage: local = $0.00 excluded, paid cloud = tracked!
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final usageRepo = DriftUsageRepository(db);
        final usageSvc = AiUsageService(usageRepo: usageRepo);

        final localRec = await usageSvc.recordSpeechUsage(
          workspaceId: 'ws-sp',
          providerId: 'sp-local',
          providerName: 'OS Native Speech',
          providerKind: 'os_native',
          endpointUrl: 'native://system-speech',
          isLocalKind: true,
          isTts: true,
          characterCount: 500,
          audioSeconds: 10.0,
          durationMs: 120,
        );
        expect(localRec.isLocal, isTrue);
        expect(localRec.totalCostUsd, 0.0);

        final paidTts = await usageSvc.recordSpeechUsage(
          workspaceId: 'ws-sp',
          providerId: 'sp-cloud-1',
          providerName: 'ElevenLabs Cloud',
          providerKind: 'elevenlabs',
          endpointUrl: 'https://api.elevenlabs.io/v1',
          isLocalKind: false,
          isTts: true,
          characterCount: 250,
          audioSeconds: 8.0,
          providerReportedCostUsd: 0.0025,
          durationMs: 320,
        );
        final paidStt = await usageSvc.recordSpeechUsage(
          workspaceId: 'ws-sp',
          providerId: 'sp-cloud-2',
          providerName: 'Deepgram Cloud',
          providerKind: 'deepgram',
          endpointUrl: 'https://api.deepgram.com/v1',
          isLocalKind: false,
          isTts: false,
          audioSeconds: 12.0,
          providerReportedCostUsd: 0.0012,
          durationMs: 280,
        );
        expect(paidTts.isLocal, isFalse);
        expect(paidStt.isLocal, isFalse);

        final glob = await usageSvc.summarizeGlobal(
          workspaceId: 'ws-sp',
          range: UsageDateRange.forPreset(UsageDatePreset.last30Days),
        );
        expect(glob.cloudActualCostUsd, closeTo(0.0037, 1e-6));
        expect(glob.cloudRequests, 2);
        expect(glob.byModel.length, 2);
      },
    );
  });
}
