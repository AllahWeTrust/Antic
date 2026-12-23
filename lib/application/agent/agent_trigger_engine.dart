import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_trigger.dart';
import 'agent_execution_layer.dart';

/// Persists [AgentTrigger] definitions and [TriggerActivationRecord] history
/// using the workspace's existing [AgentRepository] preference store (zero
/// schema-migration risk, compatible with both Drift SQLite and in-memory repos).
class AgentTriggerStore {
  AgentTriggerStore(this._repo);

  final AgentRepository _repo;
  static const int _maxHistoryPerAgent = 40;
  final Map<String, Future<void>> _writeQueues = {};

  Future<void> _serialized(String key, Future<void> Function() op) {
    final prev = _writeQueues[key] ?? Future<void>.value();
    final next = prev.catchError((_) {}).then((_) => op());
    _writeQueues[key] = next;
    unawaited(
      next.whenComplete(() {
        if (identical(_writeQueues[key], next)) {
          _writeQueues.remove(key);
        }
      }).catchError((_) {}),
    );
    return next;
  }

  Future<List<AgentTrigger>> listForAgent(
    String workspaceId,
    String agentId,
  ) async {
    final raw = await _repo.readStudioPref(
      workspaceId,
      'agent_triggers_$agentId',
    );
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(AgentTrigger.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveTrigger(AgentTrigger trigger) =>
      _serialized('triggers:${trigger.workspaceId}:${trigger.agentId}', () async {
        final existing = await listForAgent(
          trigger.workspaceId,
          trigger.agentId,
        );
        final next = <AgentTrigger>[];
        var replaced = false;
        for (final t in existing) {
          if (t.id == trigger.id) {
            next.add(trigger);
            replaced = true;
          } else {
            next.add(t);
          }
        }
        if (!replaced) next.add(trigger);
        await _repo.writeStudioPref(
          trigger.workspaceId,
          'agent_triggers_${trigger.agentId}',
          jsonEncode(next.map((t) => t.toJson()).toList()),
        );
      });

  Future<void> deleteTrigger(
    String workspaceId,
    String agentId,
    String triggerId,
  ) => _serialized('triggers:$workspaceId:$agentId', () async {
    final existing = await listForAgent(workspaceId, agentId);
    final next = existing.where((t) => t.id != triggerId).toList();
    await _repo.writeStudioPref(
      workspaceId,
      'agent_triggers_$agentId',
      jsonEncode(next.map((t) => t.toJson()).toList()),
    );
  });

  Future<List<AgentTrigger>> listForWorkspace(String workspaceId) async {
    final agents = await _repo.listByWorkspace(workspaceId);
    final all = <AgentTrigger>[];
    for (final a in agents) {
      all.addAll(await listForAgent(workspaceId, a.id));
    }
    return all;
  }

  Future<List<TriggerActivationRecord>> listHistory(
    String workspaceId,
    String agentId,
  ) async {
    final raw = await _repo.readStudioPref(
      workspaceId,
      'agent_trigger_history_$agentId',
    );
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(TriggerActivationRecord.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> recordHistory(
    String workspaceId,
    TriggerActivationRecord record,
  ) => _serialized('history:$workspaceId:${record.agentId}', () async {
    final existing = await listHistory(workspaceId, record.agentId);
    final next = [record, ...existing].take(_maxHistoryPerAgent).toList();
    await _repo.writeStudioPref(
      workspaceId,
      'agent_trigger_history_${record.agentId}',
      jsonEncode(next.map((r) => r.toJson()).toList()),
    );
  });

  /// Configurable starter triggers for a Context Manager agent (editable and
  /// toggleable in the Triggers UI — never hardcoded into system prompts).
  static List<AgentTrigger> defaultContextManagerTriggers({
    required String workspaceId,
    required String agentId,
  }) => [
    AgentTrigger(
      id: 'ctx-retrieval-$agentId',
      agentId: agentId,
      workspaceId: workspaceId,
      name: 'Context Retrieval Request',
      description: 'Activates when another agent requests context retrieval.',
      category: TriggerCategory.agentToAgent,
      eventSource: TriggerEventSource.agentEventEmitted,
      eventTopic: 'context.retrieval_requested',
      inputPayloadTemplate:
          'Retrieve relevant context for task "{{payload.task}}" requested by agent {{payload.requester}}.',
    ),
    AgentTrigger(
      id: 'ctx-threshold-$agentId',
      agentId: agentId,
      workspaceId: workspaceId,
      name: 'Context Threshold Exceeded',
      description:
          'Activates when active context usage crosses 80% so context can be compressed.',
      category: TriggerCategory.conditional,
      eventSource: TriggerEventSource.thresholdCrossed,
      eventTopic: 'context.usage',
      condition: const TriggerCondition(
        field: 'usage_pct',
        operator: '>=',
        value: '80',
      ),
      inputPayloadTemplate:
          'Context usage reached {{payload.usage_pct}}%. Compress and summarize active thread context.',
    ),
    AgentTrigger(
      id: 'ctx-compression-$agentId',
      agentId: agentId,
      workspaceId: workspaceId,
      name: 'Context Compression & Memory Maintenance',
      description:
          'Activates on explicit context compression or periodic memory maintenance events.',
      category: TriggerCategory.eventBased,
      eventSource: TriggerEventSource.appEventEmitted,
      eventTopic: 'memory.maintenance',
      inputPayloadTemplate:
          'Perform memory maintenance and context compaction: {{payload.reason}}.',
    ),
  ];
}

/// Pure, deterministic schedule evaluator supporting one-time, recurring
/// interval, daily, weekly, and monthly schedules with timezone offsets.
abstract final class AgentScheduleEvaluator {
  static Duration parseTimezoneOffset(String timezone) {
    final tz = timezone.trim().toUpperCase();
    if (tz.isEmpty || tz == 'UTC' || tz == 'GMT' || tz == 'Z') {
      return Duration.zero;
    }
    const named = <String, int>{
      'AMERICA/NEW_YORK': -5,
      'AMERICA/CHICAGO': -6,
      'AMERICA/LOS_ANGELES': -8,
      'EUROPE/LONDON': 0,
      'EUROPE/PARIS': 1,
      'EUROPE/BERLIN': 1,
      'ASIA/TOKYO': 9,
      'ASIA/SINGAPORE': 8,
    };
    if (named.containsKey(tz)) return Duration(hours: named[tz]!);
    final m = RegExp(r'^UTC([+-])(\d{1,2})(?::(\d{2}))?$').firstMatch(tz);
    if (m != null) {
      final sign = m.group(1) == '-' ? -1 : 1;
      final h = int.parse(m.group(2)!);
      final min = int.tryParse(m.group(3) ?? '0') ?? 0;
      return Duration(minutes: sign * (h * 60 + min));
    }
    return Duration.zero;
  }

  /// Returns true when [trigger] is due to execute at [nowUtc].
  static bool isDue(AgentTrigger trigger, DateTime nowUtc) {
    if (!trigger.enabled || trigger.category != TriggerCategory.scheduled) {
      return false;
    }
    final expr = trigger.scheduleExpression.trim();
    if (expr.isEmpty) return false;

    final offset = parseTimezoneOffset(trigger.timezone);
    final localNow = nowUtc.toUtc().add(offset);
    final last = trigger.lastActivatedAt?.toUtc();

    switch (trigger.eventSource) {
      case TriggerEventSource.oneTime:
        if (last != null) return false; // One-time already fired.
        final target = DateTime.tryParse(expr);
        if (target == null) return false;
        final hasExplicitTz = RegExp(
          r'(Z|[+-]\d{2}:?\d{2})$',
          caseSensitive: false,
        ).hasMatch(expr.trim());
        final targetUtc = hasExplicitTz
            ? target.toUtc()
            : DateTime.utc(
                target.year,
                target.month,
                target.day,
                target.hour,
                target.minute,
                target.second,
                target.millisecond,
                target.microsecond,
              ).subtract(offset);
        return !nowUtc.toUtc().isBefore(targetUtc);

      case TriggerEventSource.recurringInterval:
        final secs = _parseIntervalSeconds(expr);
        if (secs == null || secs <= 0) return false;
        if (last == null) return true;
        return nowUtc.toUtc().difference(last).inSeconds >= secs;

      case TriggerEventSource.dailySchedule:
        final hm = _parseHourMinute(expr);
        if (hm == null) return false;
        final scheduledLocal = DateTime.utc(
          localNow.year,
          localNow.month,
          localNow.day,
          hm.$1,
          hm.$2,
        );
        if (localNow.isBefore(scheduledLocal)) return false;
        if (last == null) return true;
        final lastLocal = last.add(offset);
        return lastLocal.isBefore(scheduledLocal);

      case TriggerEventSource.weeklySchedule:
        // Format: "MON 09:00"
        final parts = expr.split(RegExp(r'\s+'));
        if (parts.length < 2) return false;
        final dow = _parseWeekday(parts[0]);
        final hm = _parseHourMinute(parts[1]);
        if (dow == null || hm == null) return false;
        if (localNow.weekday != dow) return false;
        final scheduledLocal = DateTime.utc(
          localNow.year,
          localNow.month,
          localNow.day,
          hm.$1,
          hm.$2,
        );
        if (localNow.isBefore(scheduledLocal)) return false;
        if (last == null) return true;
        final lastLocal = last.add(offset);
        return lastLocal.isBefore(scheduledLocal);

      case TriggerEventSource.monthlySchedule:
        // Format: "15 09:00"
        final parts = expr.split(RegExp(r'\s+'));
        if (parts.length < 2) return false;
        final dom = int.tryParse(parts[0]);
        final hm = _parseHourMinute(parts[1]);
        if (dom == null || hm == null || localNow.day != dom) return false;
        final scheduledLocal = DateTime.utc(
          localNow.year,
          localNow.month,
          localNow.day,
          hm.$1,
          hm.$2,
        );
        if (localNow.isBefore(scheduledLocal)) return false;
        if (last == null) return true;
        final lastLocal = last.add(offset);
        return lastLocal.isBefore(scheduledLocal);

      default:
        return false;
    }
  }

  static int? _parseIntervalSeconds(String raw) {
    final lower = raw.trim().toLowerCase();
    final direct = int.tryParse(lower);
    if (direct != null) return direct;
    final m = RegExp(r'^(\d+)\s*(s|m|h|d)$').firstMatch(lower);
    if (m == null) return null;
    final n = int.parse(m.group(1)!);
    return switch (m.group(2)) {
      's' => n,
      'm' => n * 60,
      'h' => n * 3600,
      'd' => n * 86400,
      _ => null,
    };
  }

  static (int, int)? _parseHourMinute(String raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h < 0 || h > 23 || min < 0 || min > 59) return null;
    return (h, min);
  }

  static int? _parseWeekday(String raw) => switch (raw.trim().toUpperCase()) {
    'MON' || 'MONDAY' => DateTime.monday,
    'TUE' || 'TUESDAY' => DateTime.tuesday,
    'WED' || 'WEDNESDAY' => DateTime.wednesday,
    'THU' || 'THURSDAY' => DateTime.thursday,
    'FRI' || 'FRIDAY' => DateTime.friday,
    'SAT' || 'SATURDAY' => DateTime.saturday,
    'SUN' || 'SUNDAY' => DateTime.sunday,
    _ => null,
  };
}

/// Callback that performs the actual agent execution for a matched trigger.
typedef AgentTriggerExecutor = Future<String> Function({
  required AgentEntity agent,
  required AgentTrigger trigger,
  required AgentEvent event,
  required String prompt,
  required CancelToken cancelToken,
});

/// Event-driven activation pipeline:
/// Event source → Ingestion → Validation → Filtering & Condition evaluation →
/// Trigger matching → Deduplication → Concurrency / Loop protection →
/// Permission & Delegation check → Agent activation (with retries & cancellation) →
/// Execution log & completion event emission.
class AgentTriggerEngine {
  AgentTriggerEngine({
    required AgentRepository repo,
    required this.executor,
    AgentTriggerStore? store,
  }) : _repo = repo,
       store = store ?? AgentTriggerStore(repo);

  final AgentRepository _repo;
  final AgentTriggerStore store;
  final AgentTriggerExecutor executor;

  static const _uuid = Uuid();

  /// Duplicate-event protection map: `"$triggerId::$eventId"` -> expiry timestamp.
  final Map<String, DateTime> _seenEvents = {};

  /// Last observed value per `"$triggerId::${condition.field}"` for state-transition detection.
  final Map<String, dynamic> _lastConditionValues = {};

  /// Active concurrent runs per triggerId.
  final Map<String, int> _inFlightByTrigger = {};

  /// Active cancellation tokens by activation record ID.
  final Map<String, CancelToken> _activeCancels = {};

  Timer? _schedulerTimer;

  final _eventStreamCtrl = StreamController<TriggerActivationRecord>.broadcast();
  Stream<TriggerActivationRecord> get activationStream =>
      _eventStreamCtrl.stream;

  void startScheduler({
    required String workspaceId,
    Duration pollInterval = const Duration(seconds: 30),
  }) {
    stopScheduler();
    _schedulerTimer = Timer.periodic(pollInterval, (_) {
      unawaited(tickSchedule(workspaceId, DateTime.now().toUtc()));
    });
  }

  void stopScheduler() {
    _schedulerTimer?.cancel();
    _schedulerTimer = null;
  }

  void cancelActivation(String activationId) {
    _activeCancels[activationId]?.cancel('Cancelled by user');
  }

  void dispose() {
    stopScheduler();
    for (final c in _activeCancels.values) {
      c.cancel('Engine disposed');
    }
    _activeCancels.clear();
    _eventStreamCtrl.close();
  }

  /// Convenience: ingest a manual user/explicit invocation.
  Future<List<TriggerActivationRecord>> invokeManual({
    required String workspaceId,
    required String agentId,
    required String prompt,
    String? eventId,
    TriggerEventSource source = TriggerEventSource.userInvocation,
  }) => ingestEvent(
    AgentEvent(
      id: eventId ?? _uuid.v4(),
      workspaceId: workspaceId,
      source: source,
      topic: 'manual.invoke',
      targetAgentId: agentId,
      payload: {'prompt': prompt},
    ),
  );

  /// Convenience: ingest a parent-agent invocation / delegation event.
  Future<List<TriggerActivationRecord>> invokeFromParent({
    required String workspaceId,
    required String parentAgentId,
    required String targetAgentId,
    required String prompt,
    String? eventId,
    int depth = 0,
    Set<String> visitedAgentIds = const {},
  }) => ingestEvent(
    AgentEvent(
      id: eventId ?? _uuid.v4(),
      workspaceId: workspaceId,
      source: TriggerEventSource.parentAgentInvocation,
      topic: 'agent.parent_invoke',
      sourceAgentId: parentAgentId,
      targetAgentId: targetAgentId,
      depth: depth,
      visitedAgentIds: {...visitedAgentIds, parentAgentId},
      payload: {'prompt': prompt, 'parent_agent_id': parentAgentId},
    ),
  );

  /// Convenience: ingest an inbound webhook payload.
  Future<List<TriggerActivationRecord>> ingestWebhook({
    required String workspaceId,
    required String routeTopic,
    required Map<String, dynamic> payload,
    String? eventId,
  }) => ingestEvent(
    AgentEvent(
      id: eventId ?? _uuid.v4(),
      workspaceId: workspaceId,
      source: TriggerEventSource.webhookReceived,
      topic: routeTopic,
      payload: payload,
    ),
  );

  /// Evaluates all scheduled triggers in [workspaceId] against [nowUtc] and
  /// activates any due triggers.
  Future<List<TriggerActivationRecord>> tickSchedule(
    String workspaceId,
    DateTime nowUtc,
  ) async {
    final triggers = await store.listForWorkspace(workspaceId);
    final results = <TriggerActivationRecord>[];
    for (final t in triggers) {
      if (!AgentScheduleEvaluator.isDue(t, nowUtc)) continue;
      final bucket =
          '${nowUtc.toUtc().year}-${nowUtc.toUtc().month}-${nowUtc.toUtc().day}-${nowUtc.toUtc().hour}:${nowUtc.toUtc().minute}';
      final ev = AgentEvent(
        id: 'sched:${t.id}:$bucket',
        workspaceId: workspaceId,
        source: t.eventSource,
        topic: t.eventTopic.isNotEmpty ? t.eventTopic : 'schedule.tick',
        targetAgentId: t.agentId,
        timestamp: nowUtc.toUtc(),
        payload: {
          'scheduled_at': nowUtc.toUtc().toIso8601String(),
          'schedule': t.scheduleExpression,
          'timezone': t.timezone,
        },
      );
      results.addAll(await _activateSingleTrigger(t, ev));
    }
    return results;
  }

  /// Full activation pipeline for an ingested [AgentEvent].
  Future<List<TriggerActivationRecord>> ingestEvent(AgentEvent event) async {
    // 1. Validation
    if (event.id.trim().isEmpty || event.workspaceId.trim().isEmpty) {
      return const [];
    }

    // 2. Load candidate triggers (target-scoped if targetAgentId is specified)
    final candidates = event.targetAgentId != null
        ? await store.listForAgent(event.workspaceId, event.targetAgentId!)
        : await store.listForWorkspace(event.workspaceId);

    final results = <TriggerActivationRecord>[];
    for (final trigger in candidates) {
      if (!_matchesTrigger(trigger, event)) continue;
      results.addAll(await _activateSingleTrigger(trigger, event));
    }
    return results;
  }

  bool _matchesTrigger(AgentTrigger trigger, AgentEvent event) {
    // Disabled triggers NEVER activate agents.
    if (!trigger.enabled) return false;

    // Target agent filter
    if (event.targetAgentId != null && event.targetAgentId != trigger.agentId) {
      return false;
    }

    // Source match (conditional triggers can evaluate any matching topic event)
    if (trigger.category != TriggerCategory.conditional &&
        trigger.eventSource != event.source) {
      return false;
    }

    // Topic filter (if trigger specifies a topic, event topic must match or wildcard)
    final trigTopic = trigger.eventTopic.trim();
    if (trigTopic.isNotEmpty) {
      final evTopic = event.topic.trim();
      if (trigTopic.endsWith('*')) {
        final prefix = trigTopic.substring(0, trigTopic.length - 1);
        if (!evTopic.startsWith(prefix)) return false;
      } else if (evTopic != trigTopic) {
        return false;
      }
    }

    // Optional key=value payload filters
    for (final f in trigger.filters.entries) {
      final actual = TriggerCondition.resolveField(event.payload, f.key);
      if (actual == null ||
          actual.toString().trim().toLowerCase() !=
              f.value.trim().toLowerCase()) {
        return false;
      }
    }

    // Condition evaluation (thresholds & state transitions)
    if (trigger.condition != null) {
      final condKey = '${trigger.id}::${trigger.condition!.field}';
      final prev = _lastConditionValues[condKey];
      final current = TriggerCondition.resolveField(
        event.payload,
        trigger.condition!.field,
      );
      final matched = trigger.condition!.evaluate(
        event.payload,
        previousValue: prev,
      );
      if (current != null) _lastConditionValues[condKey] = current;
      if (!matched) return false;
    }

    return true;
  }

  Future<List<TriggerActivationRecord>> _activateSingleTrigger(
    AgentTrigger trigger,
    AgentEvent event,
  ) async {
    final sw = Stopwatch()..start();
    final recordId = _uuid.v4();
    final now = DateTime.now().toUtc();

    // 3. Duplicate-event protection (idempotency window)
    _pruneSeenEvents(now);
    final dedupeKey = '${trigger.id}::${event.id}';
    if (_seenEvents.containsKey(dedupeKey)) {
      final dup = TriggerActivationRecord(
        id: recordId,
        triggerId: trigger.id,
        triggerName: trigger.name,
        agentId: trigger.agentId,
        eventId: event.id,
        status: TriggerActivationStatus.deduplicated,
        attempts: 0,
        durationMs: sw.elapsedMilliseconds,
        timestamp: now,
        error: 'Duplicate event "${event.id}" suppressed within dedupe window.',
      );
      await store.recordHistory(trigger.workspaceId, dup);
      if (!_eventStreamCtrl.isClosed) _eventStreamCtrl.add(dup);
      return [dup];
    }
    _seenEvents[dedupeKey] = now.add(
      Duration(seconds: trigger.executionPolicy.dedupeWindowSeconds),
    );

    // 4. Uncontrolled recursion & cycle protection
    if (event.depth >= trigger.executionPolicy.maxActivationDepth ||
        event.visitedAgentIds.contains(trigger.agentId)) {
      final loopRec = TriggerActivationRecord(
        id: recordId,
        triggerId: trigger.id,
        triggerName: trigger.name,
        agentId: trigger.agentId,
        eventId: event.id,
        status: TriggerActivationStatus.loopPrevented,
        attempts: 0,
        durationMs: sw.elapsedMilliseconds,
        timestamp: now,
        error:
            'Blocked recursive activation loop (depth=${event.depth}, agent=${trigger.agentId}).',
      );
      await _persistOutcome(trigger, loopRec);
      return [loopRec];
    }

    // 5. Cooldown & concurrency control
    if (trigger.executionPolicy.cooldownSeconds > 0 &&
        trigger.lastActivatedAt != null &&
        now.difference(trigger.lastActivatedAt!.toUtc()).inSeconds <
            trigger.executionPolicy.cooldownSeconds) {
      final coolRec = TriggerActivationRecord(
        id: recordId,
        triggerId: trigger.id,
        triggerName: trigger.name,
        agentId: trigger.agentId,
        eventId: event.id,
        status: TriggerActivationStatus.blocked,
        attempts: 0,
        durationMs: sw.elapsedMilliseconds,
        timestamp: now,
        error: 'Trigger is in cooldown window.',
      );
      await _persistOutcome(trigger, coolRec);
      return [coolRec];
    }
    final inFlight = _inFlightByTrigger[trigger.id] ?? 0;
    if (inFlight >= trigger.executionPolicy.maxConcurrent) {
      final concRec = TriggerActivationRecord(
        id: recordId,
        triggerId: trigger.id,
        triggerName: trigger.name,
        agentId: trigger.agentId,
        eventId: event.id,
        status: TriggerActivationStatus.blocked,
        attempts: 0,
        durationMs: sw.elapsedMilliseconds,
        timestamp: now,
        error:
            'Concurrency limit reached (${trigger.executionPolicy.maxConcurrent}).',
      );
      await _persistOutcome(trigger, concRec);
      return [concRec];
    }

    // Reserve concurrency slot synchronously before any awaits so concurrent
    // calls cannot both pass the maxConcurrent gate.
    _inFlightByTrigger[trigger.id] = inFlight + 1;
    final cancelToken = CancelToken();
    _activeCancels[recordId] = cancelToken;

    final prompt = trigger.renderPrompt(event);
    final maxAttempts = 1 + trigger.executionPolicy.maxRetries.clamp(0, 5);
    var attempts = 0;
    Object? lastErr;
    String? output;
    AgentEntity? agent;

    try {
      // 6. Load agent, resources, and enforce permissions + delegation policies
      agent = await _repo.findById(trigger.agentId);
      if (agent == null) return const [];
      final resources = await _repo.loadResources(agent.id);
      final permErr = await _validatePermissions(
        agent: agent,
        resources: resources,
        trigger: trigger,
        event: event,
      );
      if (permErr != null) {
        final blocked = TriggerActivationRecord(
          id: recordId,
          triggerId: trigger.id,
          triggerName: trigger.name,
          agentId: agent.id,
          eventId: event.id,
          status: TriggerActivationStatus.blocked,
          attempts: 0,
          durationMs: sw.elapsedMilliseconds,
          timestamp: now,
          error: permErr,
        );
        await _persistOutcome(trigger, blocked);
        return [blocked];
      }

      // 7. Execute with retry policy & cancellation support
      while (attempts < maxAttempts) {
        attempts++;
        if (cancelToken.isCancelled) break;
        try {
          output = await executor(
            agent: agent,
            trigger: trigger,
            event: event,
            prompt: prompt,
            cancelToken: cancelToken,
          );
          lastErr = null;
          break;
        } catch (e) {
          lastErr = e;
          if (cancelToken.isCancelled || attempts >= maxAttempts) break;
          if (trigger.executionPolicy.retryDelayMs > 0) {
            await Future<void>.delayed(
              Duration(milliseconds: trigger.executionPolicy.retryDelayMs),
            );
          }
        }
      }
    } finally {
      _activeCancels.remove(recordId);
      final cur = (_inFlightByTrigger[trigger.id] ?? 1) - 1;
      if (cur <= 0) {
        _inFlightByTrigger.remove(trigger.id);
      } else {
        _inFlightByTrigger[trigger.id] = cur;
      }
    }

    final status = cancelToken.isCancelled
        ? TriggerActivationStatus.cancelled
        : (lastErr == null
              ? TriggerActivationStatus.completed
              : TriggerActivationStatus.failed);
    final errStr = lastErr?.toString().replaceFirst('Exception: ', '');
    final rec = TriggerActivationRecord(
      id: recordId,
      triggerId: trigger.id,
      triggerName: trigger.name,
      agentId: agent.id,
      eventId: event.id,
      status: status,
      attempts: attempts,
      durationMs: sw.elapsedMilliseconds,
      timestamp: DateTime.now().toUtc(),
      error: errStr,
      outputPreview: output != null && output.length > 240
          ? '${output.substring(0, 240)}…'
          : output,
    );
    await _persistOutcome(trigger, rec, eventTimestamp: event.timestamp);

    final allRecords = <TriggerActivationRecord>[rec];

    // 8. Emit downstream completion event for agent-to-agent subscribers
    if (status == TriggerActivationStatus.completed) {
      final completionEvent = AgentEvent(
        id: 'completed:${rec.id}',
        workspaceId: trigger.workspaceId,
        source: TriggerEventSource.taskCompleted,
        topic: 'agent.task_completed',
        sourceAgentId: agent.id,
        correlationId: event.correlationId ?? event.id,
        depth: event.depth + 1,
        visitedAgentIds: {...event.visitedAgentIds, agent.id},
        payload: {
          'source_agent_id': agent.id,
          'source_agent_name': agent.name,
          'trigger_id': trigger.id,
          'output': output ?? '',
        },
      );
      allRecords.addAll(await ingestEvent(completionEvent));
    }

    return allRecords;
  }

  Future<String?> _validatePermissions({
    required AgentEntity agent,
    required AgentResourcesBundle resources,
    required AgentTrigger trigger,
    required AgentEvent event,
  }) async {
    final p = resources.permissions;
    switch (trigger.category) {
      case TriggerCategory.manual:
        if (event.source == TriggerEventSource.parentAgentInvocation) {
          if (!p.allowInboundInvocation) {
            return 'Blocked: inbound parent invocation disabled on ${agent.name}.';
          }
          if (event.sourceAgentId != null) {
            final parentRes = await _repo.loadResources(event.sourceAgentId!);
            final delMode = AgentExecutionLayer.normalizeDelegationMode(
              parentRes.brain.delegationStrategy,
            );
            if (!parentRes.permissions.canDelegate || delMode == 'Disabled') {
              return 'Blocked: delegation is disabled on parent agent.';
            }
          }
        } else if (!p.allowManualExecution) {
          return 'Blocked: manual execution disabled on ${agent.name}.';
        }
      case TriggerCategory.scheduled:
        if (!p.allowScheduledExecution) {
          return 'Blocked: scheduled execution disabled in Permissions for ${agent.name}.';
        }
      case TriggerCategory.eventBased:
      case TriggerCategory.conditional:
        if (!p.allowEventExecution) {
          return 'Blocked: event-driven execution disabled in Permissions for ${agent.name}.';
        }
      case TriggerCategory.agentToAgent:
        if (!p.allowInboundInvocation) {
          return 'Blocked: agent-to-agent inbound invocation disabled on ${agent.name}.';
        }
        if (event.sourceAgentId != null &&
            event.source == TriggerEventSource.delegationRequest) {
          final srcRes = await _repo.loadResources(event.sourceAgentId!);
          final delMode = AgentExecutionLayer.normalizeDelegationMode(
            srcRes.brain.delegationStrategy,
          );
          if (!srcRes.permissions.canDelegate || delMode == 'Disabled') {
            return 'Blocked: source agent is not permitted to delegate.';
          }
        }
    }
    return null;
  }

  Future<void> _persistOutcome(
    AgentTrigger trigger,
    TriggerActivationRecord rec, {
    DateTime? eventTimestamp,
  }) async {
    final latestList = await store.listForAgent(
      trigger.workspaceId,
      trigger.agentId,
    );
    final fresh =
        latestList.where((t) => t.id == trigger.id).firstOrNull ?? trigger;
    final didComplete = rec.status == TriggerActivationStatus.completed;
    await store.saveTrigger(
      fresh.copyWith(
        lastActivatedAt: didComplete
            ? () => eventTimestamp?.toUtc() ?? rec.timestamp
            : null,
        lastStatus: () => rec.status.wireName,
        lastError: () => rec.error,
        activationCount: didComplete
            ? fresh.activationCount + 1
            : fresh.activationCount,
      ),
    );
    await store.recordHistory(trigger.workspaceId, rec);
    await _repo.saveExecutionLog(
      AgentExecutionLog(
        id: rec.id,
        agentId: rec.agentId,
        workspaceId: trigger.workspaceId,
        executionType: switch (trigger.category) {
          TriggerCategory.manual => ExecutionType.humanChat,
          TriggerCategory.scheduled => ExecutionType.scheduled,
          TriggerCategory.agentToAgent => ExecutionType.agentDelegation,
          TriggerCategory.eventBased ||
          TriggerCategory.conditional => ExecutionType.event,
        },
        status: switch (rec.status) {
          TriggerActivationStatus.completed => ExecutionStatus.completed,
          TriggerActivationStatus.blocked ||
          TriggerActivationStatus.deduplicated ||
          TriggerActivationStatus.loopPrevented => ExecutionStatus.blocked,
          TriggerActivationStatus.failed ||
          TriggerActivationStatus.cancelled => ExecutionStatus.failed,
        },
        summary: 'Trigger "${trigger.name}" (${rec.status.label})',
        startedAt: rec.timestamp,
        completedAt: rec.timestamp,
        durationMs: rec.durationMs,
        errorDetail: rec.error,
        eventsJson: jsonEncode([
          'Trigger: ${trigger.name} (${trigger.category.label}/${trigger.eventSource.label})',
          'Event ID: ${rec.eventId}',
          'Attempts: ${rec.attempts}',
          if (rec.error != null) 'Error: ${rec.error}',
        ]),
      ),
    );
    if (!_eventStreamCtrl.isClosed) {
      _eventStreamCtrl.add(rec);
    }
  }

  void _pruneSeenEvents(DateTime now) {
    _seenEvents.removeWhere((_, exp) => exp.isBefore(now));
  }
}
