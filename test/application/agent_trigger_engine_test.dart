import 'package:antic/application/agent/agent_trigger_engine.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_trigger.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/memory_agent_repository.dart';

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

void main() {
  late MemoryAgentRepository repo;
  late AgentTriggerStore store;
  late AgentEntity root;
  late AgentEntity worker;
  late AgentEntity ctxManager;

  setUp(() async {
    repo = MemoryAgentRepository();
    store = AgentTriggerStore(repo);
    root = _agent('a-root', 'Personal Intelligence');
    worker = _agent('a-worker', 'Webhook Worker', parentId: 'a-root');
    ctxManager = _agent('a-ctx', 'Context Manager', parentId: 'a-root');
    for (final a in [root, worker, ctxManager]) {
      await repo.saveAgent(a);
      await repo.saveBrain(
        AgentBrain(agentId: a.id, delegationStrategy: 'Automatic'),
      );
      await repo.savePermissions(
        AgentPermissions(
          agentId: a.id,
          allowManualExecution: true,
          allowScheduledExecution: true,
          allowEventExecution: true,
          allowInboundInvocation: true,
          canDelegate: a.id == root.id,
        ),
      );
    }
  });

  test('1. Manual invocation activates agent and records log', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-manual',
        agentId: 'a-root',
        workspaceId: 'ws-1',
        name: 'Manual Chat',
        category: TriggerCategory.manual,
        eventSource: TriggerEventSource.userInvocation,
      ),
    );
    String? receivedPrompt;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        receivedPrompt = prompt;
        return 'Manual reply';
      },
    );

    final recs = await engine.invokeManual(
      workspaceId: 'ws-1',
      agentId: 'a-root',
      prompt: 'Summarize today',
    );
    expect(recs.first.status, TriggerActivationStatus.completed);
    expect(receivedPrompt, 'Summarize today');
    expect((await repo.listExecutionLogs('a-root')).isNotEmpty, isTrue);
    engine.dispose();
  });

  test('2. Parent-agent invocation activates child agent when permitted', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-parent',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Parent Task',
        category: TriggerCategory.manual,
        eventSource: TriggerEventSource.parentAgentInvocation,
      ),
    );
    String? ranFor;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        ranFor = agent.id;
        return 'Child done';
      },
    );

    final recs = await engine.invokeFromParent(
      workspaceId: 'ws-1',
      parentAgentId: 'a-root',
      targetAgentId: 'a-worker',
      prompt: 'Process invoice #42',
    );
    expect(recs.first.status, TriggerActivationStatus.completed);
    expect(ranFor, 'a-worker');
    engine.dispose();
  });

  test('3. Webhook event activates subscribed agent with payload mapping', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-wh',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Stripe Paid Webhook',
        category: TriggerCategory.eventBased,
        eventSource: TriggerEventSource.webhookReceived,
        eventTopic: 'webhook.stripe.paid',
        inputPayloadTemplate:
            'Handle payment {{payload.invoice_id}} for {{payload.customer}}',
      ),
    );
    String? mappedPrompt;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        mappedPrompt = prompt;
        return 'Processed';
      },
    );

    final recs = await engine.ingestWebhook(
      workspaceId: 'ws-1',
      routeTopic: 'webhook.stripe.paid',
      payload: {'invoice_id': 'INV-99', 'customer': 'Acme'},
    );
    expect(recs.first.status, TriggerActivationStatus.completed);
    expect(mappedPrompt, 'Handle payment INV-99 for Acme');
    engine.dispose();
  });

  test('4. Scheduled trigger executes only at the correct scheduled time', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-sched',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Daily 09:00 UTC+2',
        category: TriggerCategory.scheduled,
        eventSource: TriggerEventSource.dailySchedule,
        scheduleExpression: '09:00',
        timezone: 'UTC+2',
      ),
    );
    var runs = 0;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        runs++;
        return 'Daily run ok';
      },
    );

    // 06:30 UTC == 08:30 UTC+2 -> too early, must NOT fire
    final early = await engine.tickSchedule('ws-1', DateTime.utc(2026, 12, 20, 6, 30));
    expect(early, isEmpty);
    expect(runs, 0);

    // 07:05 UTC == 09:05 UTC+2 -> due, MUST fire once
    final onTime = await engine.tickSchedule('ws-1', DateTime.utc(2026, 12, 20, 7, 5));
    expect(onTime.first.status, TriggerActivationStatus.completed);
    expect(runs, 1);

    // 07:10 UTC same day -> already ran today, must NOT fire again
    final againSameDay = await engine.tickSchedule('ws-1', DateTime.utc(2026, 12, 20, 7, 10));
    expect(againSameDay, isEmpty);
    expect(runs, 1);
    engine.dispose();
  });

  test('5. Conditional trigger activates only when threshold matches (Context Manager)', () async {
    for (final t in AgentTriggerStore.defaultContextManagerTriggers(
      workspaceId: 'ws-1',
      agentId: 'a-ctx',
    )) {
      await store.saveTrigger(t);
    }
    var activations = 0;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        activations++;
        return 'Compressed context';
      },
    );

    // Below threshold (65 < 80) -> must NOT activate
    final below = await engine.ingestEvent(
      AgentEvent(
        id: 'ev-low',
        workspaceId: 'ws-1',
        source: TriggerEventSource.thresholdCrossed,
        topic: 'context.usage',
        payload: {'usage_pct': 65},
      ),
    );
    expect(below, isEmpty);
    expect(activations, 0);

    // Above threshold (85 >= 80) -> MUST activate Context Manager
    final above = await engine.ingestEvent(
      AgentEvent(
        id: 'ev-high',
        workspaceId: 'ws-1',
        source: TriggerEventSource.thresholdCrossed,
        topic: 'context.usage',
        payload: {'usage_pct': 85},
      ),
    );
    expect(above.first.status, TriggerActivationStatus.completed);
    expect(activations, 1);
    engine.dispose();
  });

  test('6. Disabled trigger never activates agent', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-off',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Disabled Webhook',
        category: TriggerCategory.eventBased,
        eventSource: TriggerEventSource.webhookReceived,
        eventTopic: 'webhook.test',
        enabled: false,
      ),
    );
    var ran = false;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        ran = true;
        return 'ok';
      },
    );

    final recs = await engine.ingestWebhook(
      workspaceId: 'ws-1',
      routeTopic: 'webhook.test',
      payload: {'x': 1},
    );
    expect(recs, isEmpty);
    expect(ran, isFalse);
    engine.dispose();
  });

  test('7. Duplicate events do not cause duplicate execution', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-dup',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Idempotent Webhook',
        category: TriggerCategory.eventBased,
        eventSource: TriggerEventSource.webhookReceived,
        eventTopic: 'webhook.order',
      ),
    );
    var runs = 0;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        runs++;
        return 'ok';
      },
    );

    final first = await engine.ingestWebhook(
      workspaceId: 'ws-1',
      routeTopic: 'webhook.order',
      eventId: 'evt-123',
      payload: {'order': 1},
    );
    final dup = await engine.ingestWebhook(
      workspaceId: 'ws-1',
      routeTopic: 'webhook.order',
      eventId: 'evt-123',
      payload: {'order': 1},
    );
    expect(first.first.status, TriggerActivationStatus.completed);
    expect(dup.first.status, TriggerActivationStatus.deduplicated);
    expect(runs, 1);
    engine.dispose();
  });

  test('8. Permissions and delegation policies are enforced', () async {
    await repo.savePermissions(
      const AgentPermissions(
        agentId: 'a-worker',
        allowEventExecution: false,
        allowInboundInvocation: true,
      ),
    );
    await repo.saveBrain(
      const AgentBrain(agentId: 'a-root', delegationStrategy: 'Disabled'),
    );
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-ev-blocked',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Event Trigger',
        category: TriggerCategory.eventBased,
        eventSource: TriggerEventSource.webhookReceived,
        eventTopic: 'webhook.blocked',
      ),
    );
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-del-blocked',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Parent Trigger',
        category: TriggerCategory.manual,
        eventSource: TriggerEventSource.parentAgentInvocation,
      ),
    );

    var runs = 0;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        runs++;
        return 'ok';
      },
    );

    final evRec = await engine.ingestWebhook(
      workspaceId: 'ws-1',
      routeTopic: 'webhook.blocked',
      payload: {},
    );
    final delRec = await engine.invokeFromParent(
      workspaceId: 'ws-1',
      parentAgentId: 'a-root',
      targetAgentId: 'a-worker',
      prompt: 'Do X',
    );
    expect(evRec.first.status, TriggerActivationStatus.blocked);
    expect(delRec.first.status, TriggerActivationStatus.blocked);
    expect(runs, 0);
    engine.dispose();
  });

  test('9. Failures and retries are recorded in history and execution logs', () async {
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-retry',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Flaky Job',
        category: TriggerCategory.eventBased,
        eventSource: TriggerEventSource.appEventEmitted,
        eventTopic: 'job.run',
        executionPolicy: TriggerExecutionPolicy(maxRetries: 2, retryDelayMs: 1),
      ),
    );
    var attempts = 0;
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        attempts++;
        throw Exception('Downstream service 503');
      },
    );

    final recs = await engine.ingestEvent(
      AgentEvent(
        id: 'ev-fail',
        workspaceId: 'ws-1',
        source: TriggerEventSource.appEventEmitted,
        topic: 'job.run',
      ),
    );
    expect(recs.first.status, TriggerActivationStatus.failed);
    expect(recs.first.attempts, 3); // 1 initial + 2 retries
    expect(attempts, 3);
    expect(recs.first.error, contains('503'));
    final history = await store.listHistory('ws-1', 'a-worker');
    expect(history.first.status, TriggerActivationStatus.failed);
    final logs = await repo.listExecutionLogs('a-worker');
    expect(logs.first.status, ExecutionStatus.failed);
    engine.dispose();
  });

  test('10. Agent-to-agent activation prevents uncontrolled infinite loops', () async {
    // Circular subscription: root completes -> triggers worker -> worker completes -> tries to trigger root
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-root-start',
        agentId: 'a-root',
        workspaceId: 'ws-1',
        name: 'Root Manual',
        category: TriggerCategory.manual,
        eventSource: TriggerEventSource.userInvocation,
      ),
    );
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-worker-on-done',
        agentId: 'a-worker',
        workspaceId: 'ws-1',
        name: 'Worker on Task Completed',
        category: TriggerCategory.agentToAgent,
        eventSource: TriggerEventSource.taskCompleted,
        eventTopic: 'agent.task_completed',
      ),
    );
    await store.saveTrigger(
      const AgentTrigger(
        id: 't-root-on-done',
        agentId: 'a-root',
        workspaceId: 'ws-1',
        name: 'Root on Task Completed (loop)',
        category: TriggerCategory.agentToAgent,
        eventSource: TriggerEventSource.taskCompleted,
        eventTopic: 'agent.task_completed',
      ),
    );

    final ranAgents = <String>[];
    final engine = AgentTriggerEngine(
      repo: repo,
      store: store,
      executor: ({
        required AgentEntity agent,
        required AgentTrigger trigger,
        required AgentEvent event,
        required String prompt,
        required CancelToken cancelToken,
      }) async {
        ranAgents.add(agent.id);
        return 'done by ${agent.id}';
      },
    );

    final recs = await engine.invokeManual(
      workspaceId: 'ws-1',
      agentId: 'a-root',
      prompt: 'Start chain',
    );
    // Root runs once -> Worker runs once -> Root re-entry is blocked as loopPrevented!
    expect(ranAgents, ['a-root', 'a-worker']);
    expect(
      recs.any((r) => r.status == TriggerActivationStatus.loopPrevented),
      isTrue,
    );
    engine.dispose();
  });
}
