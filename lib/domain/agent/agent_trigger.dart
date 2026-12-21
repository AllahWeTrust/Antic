import 'dart:convert';

/// High-level category of what activates an agent.
/// Architectural separation: Triggers define *when/why* an agent activates,
/// strictly separate from Soul (identity) and Brain (reasoning strategy).
enum TriggerCategory {
  manual('manual', 'Manual'),
  eventBased('event_based', 'Event-based'),
  scheduled('scheduled', 'Scheduled'),
  conditional('conditional', 'Conditional'),
  agentToAgent('agent_to_agent', 'Agent-to-agent');

  const TriggerCategory(this.wireName, this.label);

  final String wireName;
  final String label;

  static TriggerCategory fromWire(String? value) =>
      TriggerCategory.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => TriggerCategory.manual,
      );
}

/// Specific event source / activation mechanism within a [TriggerCategory].
enum TriggerEventSource {
  // Manual
  userInvocation('user_invocation', 'User Invocation', TriggerCategory.manual),
  explicitExecution(
    'explicit_execution',
    'Explicit Execution',
    TriggerCategory.manual,
  ),
  parentAgentInvocation(
    'parent_agent_invocation',
    'Parent-Agent Invocation',
    TriggerCategory.manual,
  ),

  // Event-based
  webhookReceived(
    'webhook_received',
    'Webhook Received',
    TriggerCategory.eventBased,
  ),
  appEventEmitted(
    'app_event_emitted',
    'Application Event',
    TriggerCategory.eventBased,
  ),
  dbRecordChanged(
    'db_record_changed',
    'Database Record Change',
    TriggerCategory.eventBased,
  ),
  fileChanged(
    'file_changed',
    'File Uploaded / Changed',
    TriggerCategory.eventBased,
  ),
  externalIntegration(
    'external_integration',
    'External Integration Event',
    TriggerCategory.eventBased,
  ),

  // Scheduled
  oneTime('one_time', 'One-time Execution', TriggerCategory.scheduled),
  recurringInterval(
    'recurring_interval',
    'Recurring Interval',
    TriggerCategory.scheduled,
  ),
  dailySchedule('daily_schedule', 'Daily Schedule', TriggerCategory.scheduled),
  weeklySchedule(
    'weekly_schedule',
    'Weekly Schedule',
    TriggerCategory.scheduled,
  ),
  monthlySchedule(
    'monthly_schedule',
    'Monthly Schedule',
    TriggerCategory.scheduled,
  ),

  // Conditional
  thresholdCrossed(
    'threshold_crossed',
    'Threshold Crossed',
    TriggerCategory.conditional,
  ),
  stateTransition(
    'state_transition',
    'State Transition',
    TriggerCategory.conditional,
  ),
  expressionMatch(
    'expression_match',
    'Data Condition Match',
    TriggerCategory.conditional,
  ),

  // Agent-to-agent
  delegationRequest(
    'delegation_request',
    'Delegation Request',
    TriggerCategory.agentToAgent,
  ),
  taskAssigned('task_assigned', 'Task Assigned', TriggerCategory.agentToAgent),
  taskCompleted(
    'task_completed',
    'Task Completed',
    TriggerCategory.agentToAgent,
  ),
  agentEventEmitted(
    'agent_event_emitted',
    'Agent Event Subscription',
    TriggerCategory.agentToAgent,
  );

  const TriggerEventSource(this.wireName, this.label, this.category);

  final String wireName;
  final String label;
  final TriggerCategory category;

  static List<TriggerEventSource> forCategory(TriggerCategory cat) =>
      TriggerEventSource.values
          .where((s) => s.category == cat)
          .toList(growable: false);

  static TriggerEventSource fromWire(String? value) =>
      TriggerEventSource.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => TriggerEventSource.userInvocation,
      );
}

/// Evaluates a structured condition against incoming event/application data
/// (supports numeric thresholds, equality, substring checks, and state transitions).
class TriggerCondition {
  const TriggerCondition({
    required this.field,
    required this.operator,
    required this.value,
  });

  /// Dot-delimited field path inside `event.payload` (e.g. `context.usage_pct`
  /// or `order.status`).
  final String field;

  /// One of: `==`, `!=`, `>`, `>=`, `<`, `<=`, `contains`, `changed_to`.
  final String operator;

  /// Expected threshold or target value as string (parsed numerically for `>`, `>=`, `<`, `<=`).
  final String value;

  static const supportedOperators = [
    '==',
    '!=',
    '>',
    '>=',
    '<',
    '<=',
    'contains',
    'changed_to',
  ];

  bool evaluate(
    Map<String, dynamic> payload, {
    dynamic previousValue,
  }) {
    final actual = resolveField(payload, field);
    if (actual == null) return false;

    switch (operator) {
      case '==':
        return actual.toString().trim().toLowerCase() ==
            value.trim().toLowerCase();
      case '!=':
        return actual.toString().trim().toLowerCase() !=
            value.trim().toLowerCase();
      case 'contains':
        return actual.toString().toLowerCase().contains(value.toLowerCase());
      case 'changed_to':
        final matchesTarget =
            actual.toString().trim().toLowerCase() ==
            value.trim().toLowerCase();
        final changed =
            previousValue == null ||
            previousValue.toString().trim().toLowerCase() !=
                actual.toString().trim().toLowerCase();
        return matchesTarget && changed;
      case '>':
      case '>=':
      case '<':
      case '<=':
        final aNum = _toDouble(actual);
        final bNum = double.tryParse(value.trim());
        if (aNum == null || bNum == null) return false;
        return switch (operator) {
          '>' => aNum > bNum,
          '>=' => aNum >= bNum,
          '<' => aNum < bNum,
          '<=' => aNum <= bNum,
          _ => false,
        };
      default:
        return false;
    }
  }

  static dynamic resolveField(Map<String, dynamic> data, String path) {
    if (path.trim().isEmpty) return null;
    if (data.containsKey(path)) return data[path];
    dynamic current = data;
    for (final segment in path.split('.')) {
      if (current is Map && current.containsKey(segment)) {
        current = current[segment];
      } else {
        return null;
      }
    }
    return current;
  }

  static double? _toDouble(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString().trim());
  }

  Map<String, dynamic> toJson() => {
    'field': field,
    'operator': operator,
    'value': value,
  };

  factory TriggerCondition.fromJson(Map<String, dynamic> j) => TriggerCondition(
    field: j['field']?.toString() ?? '',
    operator: j['operator']?.toString() ?? '==',
    value: j['value']?.toString() ?? '',
  );
}

/// Runtime execution & safety guardrails for a trigger.
class TriggerExecutionPolicy {
  const TriggerExecutionPolicy({
    this.maxRetries = 1,
    this.retryDelayMs = 250,
    this.maxConcurrent = 1,
    this.cooldownSeconds = 0,
    this.dedupeWindowSeconds = 60,
    this.maxActivationDepth = 4,
  });

  final int maxRetries;
  final int retryDelayMs;
  final int maxConcurrent;
  final int cooldownSeconds;
  final int dedupeWindowSeconds;
  final int maxActivationDepth;

  TriggerExecutionPolicy copyWith({
    int? maxRetries,
    int? retryDelayMs,
    int? maxConcurrent,
    int? cooldownSeconds,
    int? dedupeWindowSeconds,
    int? maxActivationDepth,
  }) => TriggerExecutionPolicy(
    maxRetries: maxRetries ?? this.maxRetries,
    retryDelayMs: retryDelayMs ?? this.retryDelayMs,
    maxConcurrent: maxConcurrent ?? this.maxConcurrent,
    cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
    dedupeWindowSeconds: dedupeWindowSeconds ?? this.dedupeWindowSeconds,
    maxActivationDepth: maxActivationDepth ?? this.maxActivationDepth,
  );

  Map<String, dynamic> toJson() => {
    'maxRetries': maxRetries,
    'retryDelayMs': retryDelayMs,
    'maxConcurrent': maxConcurrent,
    'cooldownSeconds': cooldownSeconds,
    'dedupeWindowSeconds': dedupeWindowSeconds,
    'maxActivationDepth': maxActivationDepth,
  };

  factory TriggerExecutionPolicy.fromJson(Map<String, dynamic> j) =>
      TriggerExecutionPolicy(
        maxRetries: (j['maxRetries'] as num?)?.toInt() ?? 1,
        retryDelayMs: (j['retryDelayMs'] as num?)?.toInt() ?? 250,
        maxConcurrent: (j['maxConcurrent'] as num?)?.toInt() ?? 1,
        cooldownSeconds: (j['cooldownSeconds'] as num?)?.toInt() ?? 0,
        dedupeWindowSeconds: (j['dedupeWindowSeconds'] as num?)?.toInt() ?? 60,
        maxActivationDepth: (j['maxActivationDepth'] as num?)?.toInt() ?? 4,
      );
}

/// Executable activation rule / event subscription attached to an agent.
class AgentTrigger {
  const AgentTrigger({
    required this.id,
    required this.agentId,
    required this.workspaceId,
    required this.name,
    required this.category,
    required this.eventSource,
    this.description = '',
    this.eventTopic = '',
    this.enabled = true,
    this.condition,
    this.filters = const {},
    this.inputPayloadTemplate = '',
    this.scheduleExpression = '',
    this.timezone = 'UTC',
    this.executionPolicy = const TriggerExecutionPolicy(),
    this.lastActivatedAt,
    this.lastStatus,
    this.lastError,
    this.activationCount = 0,
  });

  final String id;
  final String agentId;
  final String workspaceId;
  final String name;
  final String description;
  final TriggerCategory category;
  final TriggerEventSource eventSource;

  /// Event topic / webhook route / subscription channel (e.g. `webhook.github`,
  /// `context.threshold`, `agent.task_completed`).
  final String eventTopic;
  final bool enabled;
  final TriggerCondition? condition;
  final Map<String, String> filters;

  /// Optional template mapping event payload keys into the agent prompt
  /// (e.g. `Prepare context for {{payload.task}} (usage={{payload.usage_pct}}%)`).
  final String inputPayloadTemplate;

  /// Schedule expression for [TriggerCategory.scheduled]:
  /// - `oneTime`: ISO-8601 datetime (`2026-12-20T09:00:00`)
  /// - `recurringInterval`: interval in seconds (e.g. `300`) or `5m` / `1h`
  /// - `dailySchedule`: `HH:mm` (e.g. `09:00`)
  /// - `weeklySchedule`: `MON 09:00` (MON..SUN)
  /// - `monthlySchedule`: `1 09:00` (day-of-month 1..31)
  final String scheduleExpression;

  /// Timezone label (e.g. `UTC`, `UTC+1`, `UTC-5`).
  final String timezone;
  final TriggerExecutionPolicy executionPolicy;
  final DateTime? lastActivatedAt;
  final String? lastStatus;
  final String? lastError;
  final int activationCount;

  AgentTrigger copyWith({
    String? name,
    String? description,
    TriggerCategory? category,
    TriggerEventSource? eventSource,
    String? eventTopic,
    bool? enabled,
    TriggerCondition? Function()? condition,
    Map<String, String>? filters,
    String? inputPayloadTemplate,
    String? scheduleExpression,
    String? timezone,
    TriggerExecutionPolicy? executionPolicy,
    DateTime? Function()? lastActivatedAt,
    String? Function()? lastStatus,
    String? Function()? lastError,
    int? activationCount,
  }) => AgentTrigger(
    id: id,
    agentId: agentId,
    workspaceId: workspaceId,
    name: name ?? this.name,
    description: description ?? this.description,
    category: category ?? this.category,
    eventSource: eventSource ?? this.eventSource,
    eventTopic: eventTopic ?? this.eventTopic,
    enabled: enabled ?? this.enabled,
    condition: condition != null ? condition() : this.condition,
    filters: filters ?? this.filters,
    inputPayloadTemplate: inputPayloadTemplate ?? this.inputPayloadTemplate,
    scheduleExpression: scheduleExpression ?? this.scheduleExpression,
    timezone: timezone ?? this.timezone,
    executionPolicy: executionPolicy ?? this.executionPolicy,
    lastActivatedAt:
        lastActivatedAt != null ? lastActivatedAt() : this.lastActivatedAt,
    lastStatus: lastStatus != null ? lastStatus() : this.lastStatus,
    lastError: lastError != null ? lastError() : this.lastError,
    activationCount: activationCount ?? this.activationCount,
  );

  /// Renders the prompt sent to the activated agent from [inputPayloadTemplate]
  /// and [event], substituting `{{payload.key}}` and `{{event.topic}}`.
  String renderPrompt(AgentEvent event) {
    if (inputPayloadTemplate.trim().isEmpty) {
      final explicitPrompt = event.payload['prompt']?.toString().trim();
      if (explicitPrompt != null && explicitPrompt.isNotEmpty) {
        return explicitPrompt;
      }
      return 'Trigger "$name" activated by ${event.source.label}'
          '${event.topic.isNotEmpty ? ' (${event.topic})' : ''}.\n'
          'Payload: ${jsonEncode(event.payload)}';
    }
    return inputPayloadTemplate.replaceAllMapped(
      RegExp(r'\{\{\s*([a-zA-Z0-9_.-]+)\s*\}\}'),
      (m) {
        final key = m.group(1)!;
        if (key == 'event.topic') return event.topic;
        if (key == 'event.id') return event.id;
        if (key == 'event.source') return event.source.wireName;
        if (key.startsWith('payload.')) {
          final v = TriggerCondition.resolveField(
            event.payload,
            key.substring('payload.'.length),
          );
          return v?.toString() ?? '';
        }
        final direct = TriggerCondition.resolveField(event.payload, key);
        return direct?.toString() ?? '';
      },
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'agentId': agentId,
    'workspaceId': workspaceId,
    'name': name,
    'description': description,
    'category': category.wireName,
    'eventSource': eventSource.wireName,
    'eventTopic': eventTopic,
    'enabled': enabled,
    if (condition != null) 'condition': condition!.toJson(),
    'filters': filters,
    'inputPayloadTemplate': inputPayloadTemplate,
    'scheduleExpression': scheduleExpression,
    'timezone': timezone,
    'executionPolicy': executionPolicy.toJson(),
    if (lastActivatedAt != null)
      'lastActivatedAt': lastActivatedAt!.toIso8601String(),
    if (lastStatus != null) 'lastStatus': lastStatus,
    if (lastError != null) 'lastError': lastError,
    'activationCount': activationCount,
  };

  factory AgentTrigger.fromJson(Map<String, dynamic> j) => AgentTrigger(
    id: j['id']?.toString() ?? '',
    agentId: j['agentId']?.toString() ?? '',
    workspaceId: j['workspaceId']?.toString() ?? '',
    name: j['name']?.toString() ?? 'Trigger',
    description: j['description']?.toString() ?? '',
    category: TriggerCategory.fromWire(j['category']?.toString()),
    eventSource: TriggerEventSource.fromWire(j['eventSource']?.toString()),
    eventTopic: j['eventTopic']?.toString() ?? '',
    enabled: j['enabled'] as bool? ?? true,
    condition: j['condition'] is Map<String, dynamic>
        ? TriggerCondition.fromJson(j['condition'] as Map<String, dynamic>)
        : null,
    filters: j['filters'] is Map
        ? (j['filters'] as Map).map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          )
        : const {},
    inputPayloadTemplate: j['inputPayloadTemplate']?.toString() ?? '',
    scheduleExpression: j['scheduleExpression']?.toString() ?? '',
    timezone: j['timezone']?.toString() ?? 'UTC',
    executionPolicy: j['executionPolicy'] is Map<String, dynamic>
        ? TriggerExecutionPolicy.fromJson(
            j['executionPolicy'] as Map<String, dynamic>,
          )
        : const TriggerExecutionPolicy(),
    lastActivatedAt: j['lastActivatedAt'] != null
        ? DateTime.tryParse(j['lastActivatedAt'].toString())
        : null,
    lastStatus: j['lastStatus']?.toString(),
    lastError: j['lastError']?.toString(),
    activationCount: (j['activationCount'] as num?)?.toInt() ?? 0,
  );
}

/// Standardized event envelope ingested by [AgentTriggerEngine].
class AgentEvent {
  AgentEvent({
    required this.id,
    required this.workspaceId,
    required this.source,
    this.topic = '',
    this.payload = const {},
    this.sourceAgentId,
    this.targetAgentId,
    this.correlationId,
    this.depth = 0,
    this.visitedAgentIds = const {},
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Unique event ID used for duplicate-event protection (idempotency).
  final String id;
  final String workspaceId;
  final TriggerEventSource source;
  final String topic;
  final Map<String, dynamic> payload;
  final String? sourceAgentId;
  final String? targetAgentId;
  final String? correlationId;

  /// Recursive activation hop depth (incremented on agent-to-agent chains).
  final int depth;

  /// Agents already activated in this event chain (prevents cycles/loops).
  final Set<String> visitedAgentIds;
  final DateTime timestamp;
}

enum TriggerActivationStatus {
  completed('completed', 'Completed'),
  failed('failed', 'Failed'),
  blocked('blocked', 'Blocked'),
  deduplicated('deduplicated', 'Deduplicated'),
  loopPrevented('loop_prevented', 'Loop Prevented'),
  cancelled('cancelled', 'Cancelled');

  const TriggerActivationStatus(this.wireName, this.label);

  final String wireName;
  final String label;

  static TriggerActivationStatus fromWire(String? value) =>
      TriggerActivationStatus.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => TriggerActivationStatus.completed,
      );
}

/// Persisted execution record for a single trigger activation attempt.
class TriggerActivationRecord {
  const TriggerActivationRecord({
    required this.id,
    required this.triggerId,
    required this.triggerName,
    required this.agentId,
    required this.eventId,
    required this.status,
    required this.attempts,
    required this.durationMs,
    required this.timestamp,
    this.error,
    this.outputPreview,
  });

  final String id;
  final String triggerId;
  final String triggerName;
  final String agentId;
  final String eventId;
  final TriggerActivationStatus status;
  final int attempts;
  final int durationMs;
  final DateTime timestamp;
  final String? error;
  final String? outputPreview;

  Map<String, dynamic> toJson() => {
    'id': id,
    'triggerId': triggerId,
    'triggerName': triggerName,
    'agentId': agentId,
    'eventId': eventId,
    'status': status.wireName,
    'attempts': attempts,
    'durationMs': durationMs,
    'timestamp': timestamp.toIso8601String(),
    if (error != null) 'error': error,
    if (outputPreview != null) 'outputPreview': outputPreview,
  };

  factory TriggerActivationRecord.fromJson(Map<String, dynamic> j) =>
      TriggerActivationRecord(
        id: j['id']?.toString() ?? '',
        triggerId: j['triggerId']?.toString() ?? '',
        triggerName: j['triggerName']?.toString() ?? '',
        agentId: j['agentId']?.toString() ?? '',
        eventId: j['eventId']?.toString() ?? '',
        status: TriggerActivationStatus.fromWire(j['status']?.toString()),
        attempts: (j['attempts'] as num?)?.toInt() ?? 1,
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        timestamp:
            DateTime.tryParse(j['timestamp']?.toString() ?? '') ??
            DateTime.now(),
        error: j['error']?.toString(),
        outputPreview: j['outputPreview']?.toString(),
      );
}
