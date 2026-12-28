import 'package:antic/application/agent/agent_execution_layer.dart';
import 'package:antic/application/chat/context_compactor.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_capabilities.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/model/provider_request_templates.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/playground/conversation_retrieval_service.dart';
import 'package:antic/infrastructure/playground/playground_tool_executor.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/memory_agent_repository.dart';

class _OverflowTestingGateway extends ModelProviderGateway {
  _OverflowTestingGateway(this.handler) : super(Dio());

  final Future<AnticInteractionResponse> Function(
    int attempt,
    AnticInteractionRequest request,
  ) handler;
  final List<AnticInteractionRequest> requests = [];
  int _attempt = 0;

  @override
  Future<AnticInteractionResponse> executeInteraction({
    required AnticInteractionRequest request,
    required ProviderConnection provider,
    ProviderRequestTemplateKind? templateOverride,
    CancelToken? cancelToken,
    void Function(AnticStreamEvent event)? onStreamEvent,
  }) async {
    _attempt++;
    requests.add(request);
    return handler(_attempt, request);
  }
}

void main() {
  const ollamaProv = ProviderConnection(
    id: 'p-oll',
    workspaceId: 'ws-low',
    name: 'Ollama',
    kind: ProviderKind.ollama,
    endpointUrl: 'http://127.0.0.1:11434',
    isConnected: true,
  );

  WorkspaceModel makeModel(String id) => WorkspaceModel(
    id: 'm-$id',
    workspaceId: 'ws-low',
    name: id,
    modelIdentifier: id,
    providerConnectionId: ollamaProv.id,
    category: ModelCategory.endpointExposed,
    source: ModelAcquisitionSource.ollamaLibrary,
    format: ModelFormat.ollamaBlob,
    inferenceStatus: InferenceConfigStatus.ready,
    createdAt: DateTime(2026),
  );

  test('1. Low-end model capabilities & Ollama num_ctx cap prevent KV/RoPE explosion', () {
    final tinyCaps = ModelCapabilitiesResolver.resolve(
      makeModel('tinyllama:latest'),
      connection: ollamaProv,
    );
    expect(tinyCaps.maxContextTokens, 2048);
    expect(tinyCaps.defaultMaxTokens, 512);

    final smolCaps = ModelCapabilitiesResolver.resolve(
      makeModel('smollm2:135m'),
      connection: ollamaProv,
    );
    expect(smolCaps.maxContextTokens, 4096);
    expect(smolCaps.defaultMaxTokens, 1024);

    final qwenTinyCaps = ModelCapabilitiesResolver.resolve(
      makeModel('qwen2.5:0.5b'),
      connection: ollamaProv,
    );
    expect(qwenTinyCaps.maxContextTokens, 32768);

    final qwen4bCaps = ModelCapabilitiesResolver.resolve(
      makeModel('qwen3.5:4b'),
      connection: ollamaProv,
    );
    expect(qwen4bCaps.maxContextTokens, 262144);

    // OllamaChatTemplate caps num_ctx to 2048 & clamps num_predict safely for tinyllama
    final prep = const OllamaChatTemplate().buildRequest(
      AnticInteractionRequest(
        modelIdentifier: 'tinyllama:latest',
        maxTokens: 4096,
        maxContextTokens: tinyCaps.maxContextTokens,
        messages: [AnticInteractionMessage.human('Hello')],
      ),
      ollamaProv,
    );
    final opts = prep.body['options'] as Map<String, dynamic>;
    expect(opts['num_ctx'], 2048);
    expect((opts['num_predict'] as int), lessThanOrEqualTo(1792));
  });

  test('2. AnticContextCompactor genuinely compacts long histories, giant tool outputs, and 30KB prompts for 2048-ctx models without orphaning toolResult', () {
    final hugeHistory = <AnticInteractionMessage>[
      AnticInteractionMessage.human('Primary mission: audit quarterly revenue across all regions.'),
      for (var i = 1; i <= 10; i++) ...[
        AnticInteractionMessage.agent(
          'Checking batch $i',
          toolCalls: [
            AnticToolCall(id: 'tc-$i', name: 'read_file', arguments: {'path': 'report_$i.txt'}),
          ],
        ),
        AnticInteractionMessage.toolResult(
          AnticToolResult(
            toolCallId: 'tc-$i',
            toolName: 'read_file',
            output: 'Row $i data: ${'X' * 1800} END_ROW_$i',
          ),
        ),
        AnticInteractionMessage.agent('Finished batch $i with summary metrics.'),
        AnticInteractionMessage.human('Great, now inspect region #$i details.'),
      ],
      AnticInteractionMessage.human('Final question: summarize the top risk in 1 sentence.'),
    ];

    final res = AnticContextCompactor.compact(
      hugeHistory,
      policy: 'Adaptive',
      maxContextTokens: 2048,
      systemPromptChars: 1200,
      toolSchemaChars: 800,
      maxOutputTokens: 512,
    );

    expect(res.wasCompacted, isTrue);
    expect(res.compactedChars, lessThanOrEqualTo(res.budgetChars));
    expect(res.compactedMessageCount, lessThan(res.originalMessageCount));
    expect(res.messages.first.plainText, contains('Initial goal: Primary mission: audit quarterly revenue'));
    expect(res.messages.last.plainText, contains('Final question: summarize the top risk'));
    // Never leave an orphaned toolResult at the start of the kept tail (index 1 after summary)
    for (var i = 0; i < res.messages.length; i++) {
      if (res.messages[i].role == AnticMessageRole.toolResult) {
        expect(i, greaterThan(0));
        final prev = res.messages[i - 1];
        expect(
          prev.role == AnticMessageRole.agent && prev.toolCalls.isNotEmpty ||
              prev.role == AnticMessageRole.toolResult,
          isTrue,
        );
      }
    }

    // Single massive 30KB prompt on a 2048-ctx model MUST compact cleanly rather than overflowing
    final giantPrompt = 'START_DOC ${'A' * 30000} END_DOC';
    final singleRes = AnticContextCompactor.compact(
      [AnticInteractionMessage.human(giantPrompt)],
      maxContextTokens: 2048,
      maxOutputTokens: 512,
    );
    expect(singleRes.wasCompacted, isTrue);
    expect(singleRes.compactedChars, lessThanOrEqualTo(singleRes.budgetChars));
    expect(singleRes.messages.single.plainText, contains('START_DOC'));
    expect(singleRes.messages.single.plainText, contains('END_DOC'));
  });

  test('3. AgentExecutionLayer compacts proactively for low-end model AND auto-recovers from context-overflow errors', () async {
    final tinyModel = makeModel('tinyllama:latest');
    final agent = AgentEntity(
      id: 'ag-tiny',
      workspaceId: 'ws-low',
      name: 'TinyAgent',
      type: AgentType.rootOrchestrator,
      iconKey: 'sparkles',
      status: AgentStatus.idle,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final resources = AgentResourcesBundle(
      soul: AgentSoul(agentId: agent.id, purpose: 'Assist on tiny hardware.'),
      brain: AgentBrain(agentId: agent.id, contextManagement: 'Adaptive', maxTokens: 2048),
      permissions: AgentPermissions(agentId: agent.id, executeTools: true),
      memories: const [],
      conversations: const [],
      skills: const [],
      tools: const [],
      mcpServers: const [],
      knowledgeFiles: const [],
    );

    final gw = _OverflowTestingGateway((attempt, req) async {
      if (attempt == 1) {
        throw Exception('HTTP 400: prompt is too long, exceeds maximum context length (2048)');
      }
      return const AnticInteractionResponse(text: 'Compacted and recovered cleanly!');
    });

    final layer = AgentExecutionLayer(
      gateway: gw,
      toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
    );
    final longHistory = <AnticInteractionMessage>[
      AnticInteractionMessage.human('Initial brief: organize operations cleanly.'),
      for (var i = 0; i < 14; i++)
        AnticInteractionMessage.human('Historical log entry #$i: ${'detail ' * 120}'),
      AnticInteractionMessage.human('Reply with OK if you received the compacted context.'),
    ];

    final turn = await layer.runTurn(
      agent: agent,
      model: tinyModel,
      provider: ollamaProv,
      resources: resources,
      initialMessages: longHistory,
    );

    expect(turn.finalResponse.text, 'Compacted and recovered cleanly!');
    expect(gw.requests.length, 2);
    expect(gw.requests[0].maxContextTokens, 2048);
    expect(gw.requests[0].messages.length, lessThan(longHistory.length));
    // Attempt 2 compacted even more aggressively after provider overflow error
    final chars1 = gw.requests[0].messages.fold<int>(0, (s, m) => s + m.plainText.length);
    final chars2 = gw.requests[1].messages.fold<int>(0, (s, m) => s + m.plainText.length);
    expect(chars2, lessThanOrEqualTo(chars1));
    expect(turn.toolRecords.any((r) => r.toolName == '_context_compacted'), isTrue);
    expect(
      turn.timelineEvents.any((e) => e.toLowerCase().contains('context overflow detected')),
      isTrue,
    );
  });

  test('4. PlaygroundAgenticRunner compacts overflowing threads & recovers from context overflow without crashing', () async {
    final smolModel = makeModel('smollm2:135m');
    final gw = _OverflowTestingGateway((attempt, req) async {
      if (attempt == 1) {
        throw Exception('context_length_exceeded: n_ctx overflow');
      }
      return const AnticInteractionResponse(text: 'Playground compacted cleanly!');
    });
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final executor = PlaygroundToolExecutor(
      workspaceId: 'ws-low',
      workspaceRootPath: '.',
      retrievalService: ConversationRetrievalService(DriftModelRepository(db)),
    );
    final runner = PlaygroundAgenticRunner(gateway: gw, executor: executor);

    final bigMsgs = <AnticInteractionMessage>[
      AnticInteractionMessage.human('Goal: test playground compaction on tiny model.'),
      for (var i = 0; i < 16; i++)
        AnticInteractionMessage.human('Note #$i: ${'payload ' * 140}'),
      AnticInteractionMessage.human('Give a 3-word status.'),
    ];

    final res = await runner.run(
      provider: ollamaProv,
      model: smolModel,
      maxContextTokens: 4096,
      baseRequest: AnticInteractionRequest(
        modelIdentifier: smolModel.modelIdentifier,
        systemInstructions: 'Be concise.',
        messages: bigMsgs,
        maxTokens: 1024,
      ),
      supportsNativeTools: false,
      policy: const PlaygroundToolPermissionPolicy(enableStructuredToolFallback: false),
      onTimelineUpdate: (_) {},
      onTextDelta: (_) {},
    );

    expect(res.finalText, 'Playground compacted cleanly!');
    expect(gw.requests.length, 2);
    expect(gw.requests[0].messages.length, lessThan(bigMsgs.length));
    expect(res.toolRecords.any((r) => r.toolName == '_context_compacted'), isTrue);
  });
}
