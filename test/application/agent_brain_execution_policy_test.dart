import 'package:antic/application/agent/agent_execution_layer.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/presentation/studio/widgets/agent_config_sections.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/memory_agent_repository.dart';

class _FakeGateway extends ModelProviderGateway {
  _FakeGateway(this._responses) : super(Dio());

  final List<AnticInteractionResponse> _responses;
  final List<AnticInteractionRequest> capturedRequests = [];
  int _idx = 0;

  @override
  Future<AnticInteractionResponse> executeInteraction({
    required AnticInteractionRequest request,
    required ProviderConnection provider,
    ProviderRequestTemplateKind? templateOverride,
    CancelToken? cancelToken,
    void Function(AnticStreamEvent event)? onStreamEvent,
  }) async {
    capturedRequests.add(request);
    final resp = _responses[_idx < _responses.length ? _idx : _responses.length - 1];
    _idx++;
    return resp;
  }
}

class _FlakyToolExecutor implements AgentToolExecutor {
  _FlakyToolExecutor({this.failOnceRecoverable = false, this.failPermanent = false});

  final bool failOnceRecoverable;
  final bool failPermanent;
  int callCount = 0;

  @override
  Future<String> execute({
    required String agentId,
    required String workspaceId,
    required AnticToolCall call,
    required AgentResourcesBundle resources,
  }) async {
    callCount++;
    if (failPermanent) {
      throw Exception('Permission denied: missing API scope');
    }
    if (failOnceRecoverable && callCount == 1) {
      throw Exception('Temporary timeout while contacting upstream');
    }
    return '{"ok":true,"attempt":$callCount}';
  }
}

AgentEntity _agent(String id, String name, {String? parentId}) => AgentEntity(
  id: id,
  workspaceId: 'ws-1',
  name: name,
  type: parentId == null ? AgentType.rootOrchestrator : AgentType.specialized,
  parentId: parentId,
  iconKey: 'sparkles',
  status: AgentStatus.idle,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

WorkspaceModel _model(String id, String name) => WorkspaceModel(
  id: id,
  workspaceId: 'ws-1',
  name: name,
  modelIdentifier: name,
  providerConnectionId: 'prov-1',
  category: ModelCategory.localArtifact,
  source: ModelAcquisitionSource.ollamaLibrary,
  format: ModelFormat.ollamaBlob,
  createdAt: DateTime(2026),
);

ProviderConnection _provider() => const ProviderConnection(
  id: 'prov-1',
  workspaceId: 'ws-1',
  name: 'Local Ollama',
  kind: ProviderKind.ollama,
  endpointUrl: 'http://127.0.0.1:11434',
);

void main() {
  final root = _agent('a-root', 'Personal Intelligence');
  final child = _agent('a-child', 'Research Specialist', parentId: 'a-root');
  final model = _model('m-1', 'qwen3.5:4b');
  final provider = _provider();

  AgentResourcesBundle makeResources({
    AgentBrain? brain,
    bool canDelegate = true,
    List<AgentTool> tools = const [],
  }) => AgentResourcesBundle(
    soul: AgentSoul(agentId: root.id, purpose: 'Coordinate workspace tasks.'),
    brain: brain ?? AgentBrain(agentId: root.id),
    permissions: AgentPermissions(
      agentId: root.id,
      canDelegate: canDelegate,
      executeTools: true,
    ),
    memories: const [],
    conversations: const [],
    skills: const [],
    tools: tools,
    mcpServers: const [],
    knowledgeFiles: const [],
  );

  test('1. Simple question executes without unnecessary planning', () async {
    final gw = _FakeGateway([const AnticInteractionResponse(text: '4')]);
    final layer = AgentExecutionLayer(
      gateway: gw,
      toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
    );

    final res = await layer.runTurn(
      agent: root,
      model: model,
      provider: provider,
      resources: makeResources(),
      initialMessages: [AnticInteractionMessage.human('What is 2 + 2?')],
    );

    expect(res.finalResponse.text, '4');
    final sys = gw.capturedRequests.single.systemInstructions;
    expect(sys, isNot(contains('Planning (Adaptive)')));
    expect(sys, isNot(contains('Task Decomposition (Automatic)')));
    expect(
      res.timelineEvents.any((e) => e.contains('complexity=simple, planning=direct')),
      isTrue,
    );
  });

  test('2. Complex task triggers adaptive planning and automatic decomposition', () async {
    final gw = _FakeGateway([const AnticInteractionResponse(text: 'Done.')]);
    final layer = AgentExecutionLayer(
      gateway: gw,
      toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
    );

    final res = await layer.runTurn(
      agent: root,
      model: model,
      provider: provider,
      resources: makeResources(),
      initialMessages: [
        AnticInteractionMessage.human(
          'Audit the authentication architecture, refactor token refresh, and then design a migration plan with rollback steps.',
        ),
      ],
    );

    final sys = gw.capturedRequests.single.systemInstructions;
    expect(sys, contains('Planning (Adaptive)'));
    expect(sys, contains('Task Decomposition (Automatic)'));
    expect(
      res.timelineEvents.any(
        (e) => e.contains('complexity=complex, planning=Adaptive, decomposition=Automatic'),
      ),
      isTrue,
    );
  });

  test('3. Agent cannot delegate when delegation is disabled', () async {
    final gw = _FakeGateway([
      const AnticInteractionResponse(
        toolCalls: [
          AnticToolCall(
            id: 'tc-1',
            name: 'delegate_to_agent',
            arguments: {'to_agent_id': 'a-child', 'task': 'Research X'},
          ),
        ],
      ),
      const AnticInteractionResponse(text: 'Handled without delegation.'),
    ]);
    var delegated = false;
    final layer = AgentExecutionLayer(
      gateway: gw,
      toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
    );

    final res = await layer.runTurn(
      agent: root,
      model: model,
      provider: provider,
      resources: makeResources(
        brain: AgentBrain(agentId: root.id, delegationStrategy: 'Disabled'),
        canDelegate: true,
      ),
      initialMessages: [AnticInteractionMessage.human('Research X')],
      childAgents: [child],
      onDelegateToChild: ({required toAgentId, required prompt}) async {
        delegated = true;
        return 'child reply';
      },
    );

    expect(delegated, isFalse);
    expect(
      gw.capturedRequests.first.tools.any((t) => t.name == 'delegate_to_agent'),
      isFalse,
    );
    expect(res.executedToolNames, isNot(contains('delegate_to_agent')));
  });

  test('4. Automatic delegation works when authorized and enabled', () async {
    final gw = _FakeGateway([
      const AnticInteractionResponse(
        toolCalls: [
          AnticToolCall(
            id: 'tc-1',
            name: 'delegate_to_agent',
            arguments: {'to_agent_id': 'a-child', 'task': 'Research quantum chips'},
          ),
        ],
      ),
      const AnticInteractionResponse(text: 'Summary from Research Specialist.'),
    ]);
    String? delegatedTo;
    String? delegatedPrompt;
    final layer = AgentExecutionLayer(
      gateway: gw,
      toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
    );

    final res = await layer.runTurn(
      agent: root,
      model: model,
      provider: provider,
      resources: makeResources(
        brain: AgentBrain(
          agentId: root.id,
          autonomyLevel: 'Adaptive',
          delegationStrategy: 'Automatic',
        ),
        canDelegate: true,
      ),
      initialMessages: [
        AnticInteractionMessage.human('Delegate research on quantum chips'),
      ],
      childAgents: [child],
      onDelegateToChild: ({required toAgentId, required prompt}) async {
        delegatedTo = toAgentId;
        delegatedPrompt = prompt;
        return 'Quantum chips findings';
      },
    );

    expect(delegatedTo, 'a-child');
    expect(delegatedPrompt, 'Research quantum chips');
    expect(res.executedToolNames, contains('delegate_to_agent'));
    expect(res.finalResponse.text, 'Summary from Research Specialist.');
  });

  test('5. Adaptive context management preserves initial goal and recent turns', () {
    final history = <AnticInteractionMessage>[
      AnticInteractionMessage.human('Primary project goal: migrate billing to Stripe.'),
      for (var i = 1; i <= 16; i++)
        i.isOdd
            ? AnticInteractionMessage.agent('Step $i completed.')
            : AnticInteractionMessage.human('Follow-up question $i'),
    ];

    final condensed = AgentExecutionLayer.applyContextPolicy(history, 'Adaptive');

    expect(condensed.length, 9); // 1 summary + 8 recent
    expect(
      condensed.first.plainText,
      contains('Initial goal: Primary project goal: migrate billing to Stripe.'),
    );
    expect(condensed.last.plainText, 'Follow-up question 16');
  });

  test('6. Recoverable tool failure retries once; unrecoverable failure reports immediately', () async {
    final toolDef = AgentTool(
      id: 't-1',
      agentId: root.id,
      name: 'fetch_status',
      description: 'Check remote status',
      enabled: true,
      permissionLevel: 'Standard',
    );

    // Recoverable timeout -> retries and succeeds
    final gwRecoverable = _FakeGateway([
      const AnticInteractionResponse(
        toolCalls: [
          AnticToolCall(id: 'tc-r', name: 'fetch_status', arguments: {}),
        ],
      ),
      const AnticInteractionResponse(text: 'Recovered!'),
    ]);
    final flakyExec = _FlakyToolExecutor(failOnceRecoverable: true);
    final layerRecoverable = AgentExecutionLayer(
      gateway: gwRecoverable,
      toolExecutor: flakyExec,
    );
    final okRes = await layerRecoverable.runTurn(
      agent: root,
      model: model,
      provider: provider,
      resources: makeResources(
        brain: AgentBrain(agentId: root.id, errorHandling: 'Retry + Fallback'),
        tools: [toolDef],
      ),
      initialMessages: [AnticInteractionMessage.human('Check status')],
    );
    expect(flakyExec.callCount, 2);
    expect(okRes.executedToolNames, contains('fetch_status'));
    expect(
      okRes.timelineEvents.any((e) => e.contains('Recoverable tool failure')),
      isTrue,
    );

    // Permanent permission error -> does NOT retry, reports error
    final gwPerm = _FakeGateway([
      const AnticInteractionResponse(
        toolCalls: [
          AnticToolCall(id: 'tc-p', name: 'fetch_status', arguments: {}),
        ],
      ),
      const AnticInteractionResponse(text: 'Reported failure.'),
    ]);
    final permExec = _FlakyToolExecutor(failPermanent: true);
    final layerPerm = AgentExecutionLayer(
      gateway: gwPerm,
      toolExecutor: permExec,
    );
    final errRes = await layerPerm.runTurn(
      agent: root,
      model: model,
      provider: provider,
      resources: makeResources(
        brain: AgentBrain(agentId: root.id, errorHandling: 'Retry + Fallback'),
        tools: [toolDef],
      ),
      initialMessages: [AnticInteractionMessage.human('Check status')],
    );
    expect(permExec.callCount, 1);
    expect(
      errRes.timelineEvents.any((e) => e.contains('Tool "fetch_status" failed')),
      isTrue,
    );
  });

  testWidgets('7. Primary & Advanced Brain settings save, reload, and survive agent switching', (
    tester,
  ) async {
    final repo = MemoryAgentRepository();
    await repo.saveAgent(root);
    await repo.saveAgent(child);

    final initialBrain = AgentBrain(
      agentId: root.id,
      modelName: 'qwen3.5:4b',
      primaryModelId: 'm-1',
    );
    await repo.saveBrain(initialBrain);

    AgentBrain? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: AgentBrainSection(
              key: const ValueKey('brain-a-root'),
              brain: initialBrain,
              registeredModels: [model],
              providers: [provider],
              canDelegatePermission: true,
              onSave: (b) async {
                saved = b;
                await repo.saveBrain(b);
              },
            ),
          ),
        ),
      ),
    );

    // Primary controls visible; Advanced collapsed by default.
    expect(find.byKey(const ValueKey('brain-autonomy-Adaptive')), findsOneWidget);
    expect(find.byKey(const ValueKey('brain-adv-planning')), findsNothing);

    // Switch Autonomy -> Autonomous and expand Advanced Execution Policies.
    await tester.tap(find.byKey(const ValueKey('brain-autonomy-Autonomous')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('brain-advanced-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('brain-adv-planning')), findsOneWidget);
    expect(find.byKey(const ValueKey('brain-adv-context')), findsOneWidget);
    expect(find.byKey(const ValueKey('brain-adv-error')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('brain-save-btn')));
    await tester.tap(find.byKey(const ValueKey('brain-save-btn')));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.autonomyLevel, 'Autonomous');

    // Reload from repository and verify persistence across agent switching.
    final reloadedRoot = (await repo.loadResources(root.id)).brain;
    final reloadedChild = (await repo.loadResources(child.id)).brain;
    expect(reloadedRoot.autonomyLevel, 'Autonomous');
    expect(reloadedRoot.planningBehavior, 'Adaptive');
    expect(reloadedRoot.contextManagement, 'Adaptive');
    expect(reloadedRoot.errorHandling, 'Retry + Fallback');
    expect(reloadedChild.autonomyLevel, 'Adaptive');
  });
}
