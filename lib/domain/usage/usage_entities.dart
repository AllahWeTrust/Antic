import 'dart:convert';

enum UsageCostSource {
  actualApi('actual_api', 'Provider Billed'),
  estimatedLocal('estimated_local', 'Free / Local'),
  estimatedApi('estimated_api', 'Synced Rate'),
  providerTokensOnly('provider_tokens_only', 'Tokens Only'),
  unknown('unknown', 'Unreported');

  const UsageCostSource(this.wireName, this.label);
  final String wireName;
  final String label;

  static UsageCostSource fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => UsageCostSource.unknown,
  );
}

enum UsageMetricSource {
  providerReported('provider_reported', 'Provider-reported'),
  estimated('estimated', 'Estimated'),
  unknown('unknown', 'Unreported');

  const UsageMetricSource(this.wireName, this.label);
  final String wireName;
  final String label;

  static UsageMetricSource fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => UsageMetricSource.unknown,
  );
}

enum UsageRequestStatus {
  completed('completed', 'Completed'),
  failed('failed', 'Failed'),
  budgetBlocked('budget_blocked', 'Budget Blocked'),
  budgetRerouted('budget_rerouted', 'Budget Rerouted'),
  cancelled('cancelled', 'Cancelled');

  const UsageRequestStatus(this.wireName, this.label);
  final String wireName;
  final String label;

  static UsageRequestStatus fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => UsageRequestStatus.completed,
  );
}

enum BudgetScope {
  global('global', 'Global'),
  model('model', 'Model'),
  agent('agent', 'Agent'),
  task('task', 'Task');

  const BudgetScope(this.wireName, this.label);
  final String wireName;
  final String label;

  static BudgetScope fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => BudgetScope.global,
  );
}

enum BudgetPeriod {
  daily('daily', 'Daily'),
  monthly('monthly', 'Monthly'),
  perTask('per_task', 'Per Task');

  const BudgetPeriod(this.wireName, this.label);
  final String wireName;
  final String label;

  static BudgetPeriod fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => BudgetPeriod.monthly,
  );
}

enum BudgetPolicy {
  switchCheaperModel('switch_cheaper_model', 'Switch to Approved Cheaper Model'),
  fallbackLocal('fallback_local', 'Fall Back to Local Inference'),
  pauseAndNotify('pause_and_notify', 'Pause & Notify User');

  const BudgetPolicy(this.wireName, this.label);
  final String wireName;
  final String label;

  static BudgetPolicy fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => BudgetPolicy.pauseAndNotify,
  );
}

enum UsageDatePreset {
  today('today', 'Today'),
  last7Days('7d', '7 Days'),
  last30Days('30d', '30 Days'),
  currentMonth('current_month', 'Current Month'),
  previousMonth('previous_month', 'Previous Month'),
  custom('custom', 'Custom');

  const UsageDatePreset(this.wireName, this.label);
  final String wireName;
  final String label;

  static UsageDatePreset fromWire(String? raw) => values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => UsageDatePreset.last30Days,
  );
}

class UsageDateRange {
  const UsageDateRange({
    required this.start,
    required this.end,
    this.preset = UsageDatePreset.last30Days,
  });

  final DateTime start;
  final DateTime end;
  final UsageDatePreset preset;

  static UsageDateRange forPreset(UsageDatePreset preset, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final endOfToday = DateTime(n.year, n.month, n.day, 23, 59, 59, 999);
    return switch (preset) {
      UsageDatePreset.today => UsageDateRange(
        start: DateTime(n.year, n.month, n.day),
        end: endOfToday,
        preset: preset,
      ),
      UsageDatePreset.last7Days => UsageDateRange(
        start: DateTime(n.year, n.month, n.day).subtract(const Duration(days: 6)),
        end: endOfToday,
        preset: preset,
      ),
      UsageDatePreset.last30Days => UsageDateRange(
        start: DateTime(n.year, n.month, n.day).subtract(const Duration(days: 29)),
        end: endOfToday,
        preset: preset,
      ),
      UsageDatePreset.currentMonth => UsageDateRange(
        start: DateTime(n.year, n.month, 1),
        end: endOfToday,
        preset: preset,
      ),
      UsageDatePreset.previousMonth => () {
        final firstThisMonth = DateTime(n.year, n.month, 1);
        final lastPrevMonth = firstThisMonth.subtract(const Duration(milliseconds: 1));
        final firstPrevMonth = DateTime(lastPrevMonth.year, lastPrevMonth.month, 1);
        return UsageDateRange(
          start: firstPrevMonth,
          end: lastPrevMonth,
          preset: preset,
        );
      }(),
      UsageDatePreset.custom => UsageDateRange(
        start: DateTime(n.year, n.month, n.day).subtract(const Duration(days: 29)),
        end: endOfToday,
        preset: preset,
      ),
    };
  }

  bool contains(DateTime dt) => !dt.isBefore(start) && !dt.isAfter(end);
}

/// Individual model/API request usage record (one row per LLM/media request).
/// Refinement rounds and tool-loop iterations are ALWAYS recorded separately.
class AiUsageRecord {
  const AiUsageRecord({
    required this.id,
    required this.workspaceId,
    this.agentId,
    this.agentName = '',
    required this.taskId,
    this.taskTitle = '',
    this.taskCategory = 'agent_chat',
    this.messageId,
    required this.modelId,
    required this.modelName,
    required this.modelIdentifier,
    required this.providerId,
    required this.providerName,
    required this.providerKind,
    this.isLocal = false,
    this.iterationNumber = 1,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.reasoningTokens = 0,
    this.cachedTokens = 0,
    this.imageCount = 0,
    this.audioSeconds = 0.0,
    this.videoSeconds = 0.0,
    this.toolCallsCount = 0,
    this.toolNames = const [],
    this.toolCostUsd = 0.0,
    this.apiCostUsd = 0.0,
    this.totalCostUsd = 0.0,
    this.costSource = UsageCostSource.unknown,
    this.usageSource = UsageMetricSource.unknown,
    this.pricingSnapshotJson = '{}',
    this.durationMs = 0,
    this.status = UsageRequestStatus.completed,
    this.errorMessage,
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String? agentId;
  final String agentName;
  final String taskId;
  final String taskTitle;
  final String taskCategory;
  final String? messageId;
  final String modelId;
  final String modelName;
  final String modelIdentifier;
  final String providerId;
  final String providerName;
  final String providerKind;
  final bool isLocal;
  final int iterationNumber;
  final int inputTokens;
  final int outputTokens;
  final int reasoningTokens;
  final int cachedTokens;
  final int imageCount;
  final double audioSeconds;
  final double videoSeconds;
  final int toolCallsCount;
  final List<String> toolNames;
  final double toolCostUsd;
  final double apiCostUsd;
  final double totalCostUsd;
  final UsageCostSource costSource;
  final UsageMetricSource usageSource;
  final String pricingSnapshotJson;
  final int durationMs;
  final UsageRequestStatus status;
  final String? errorMessage;
  final DateTime createdAt;

  int get totalTokens => inputTokens + outputTokens;

  AiUsageRecord copyWith({
    String? messageId,
    String? taskTitle,
    int? toolCallsCount,
    List<String>? toolNames,
    double? toolCostUsd,
    double? totalCostUsd,
    UsageRequestStatus? status,
    String? errorMessage,
  }) => AiUsageRecord(
    id: id,
    workspaceId: workspaceId,
    agentId: agentId,
    agentName: agentName,
    taskId: taskId,
    taskTitle: taskTitle ?? this.taskTitle,
    taskCategory: taskCategory,
    messageId: messageId ?? this.messageId,
    modelId: modelId,
    modelName: modelName,
    modelIdentifier: modelIdentifier,
    providerId: providerId,
    providerName: providerName,
    providerKind: providerKind,
    isLocal: isLocal,
    iterationNumber: iterationNumber,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
    reasoningTokens: reasoningTokens,
    cachedTokens: cachedTokens,
    imageCount: imageCount,
    audioSeconds: audioSeconds,
    videoSeconds: videoSeconds,
    toolCallsCount: toolCallsCount ?? this.toolCallsCount,
    toolNames: toolNames ?? this.toolNames,
    toolCostUsd: toolCostUsd ?? this.toolCostUsd,
    apiCostUsd: apiCostUsd,
    totalCostUsd: totalCostUsd ?? this.totalCostUsd,
    costSource: costSource,
    usageSource: usageSource,
    pricingSnapshotJson: pricingSnapshotJson,
    durationMs: durationMs,
    status: status ?? this.status,
    errorMessage: errorMessage ?? this.errorMessage,
    createdAt: createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'workspaceId': workspaceId,
    'agentId': agentId,
    'agentName': agentName,
    'taskId': taskId,
    'taskTitle': taskTitle,
    'taskCategory': taskCategory,
    'messageId': messageId,
    'modelId': modelId,
    'modelName': modelName,
    'modelIdentifier': modelIdentifier,
    'providerId': providerId,
    'providerName': providerName,
    'providerKind': providerKind,
    'isLocal': isLocal,
    'iterationNumber': iterationNumber,
    'inputTokens': inputTokens,
    'outputTokens': outputTokens,
    'reasoningTokens': reasoningTokens,
    'cachedTokens': cachedTokens,
    'imageCount': imageCount,
    'audioSeconds': audioSeconds,
    'videoSeconds': videoSeconds,
    'toolCallsCount': toolCallsCount,
    'toolNames': toolNames,
    'toolCostUsd': toolCostUsd,
    'apiCostUsd': apiCostUsd,
    'totalCostUsd': totalCostUsd,
    'costSource': costSource.wireName,
    'usageSource': usageSource.wireName,
    'pricingSnapshotJson': pricingSnapshotJson,
    'durationMs': durationMs,
    'status': status.wireName,
    'errorMessage': errorMessage,
    'createdAt': createdAt.toIso8601String(),
  };

  factory AiUsageRecord.fromJson(Map<String, dynamic> m) {
    final rawTools = m['toolNames'];
    final tools = rawTools is List
        ? rawTools.map((e) => e.toString()).toList(growable: false)
        : (m['toolNamesJson'] is String
              ? _decodeStringList(m['toolNamesJson'].toString())
              : const <String>[]);
    return AiUsageRecord(
      id: m['id']?.toString() ?? '',
      workspaceId: m['workspaceId']?.toString() ?? '',
      agentId: m['agentId']?.toString(),
      agentName: m['agentName']?.toString() ?? '',
      taskId: m['taskId']?.toString() ?? '',
      taskTitle: m['taskTitle']?.toString() ?? '',
      taskCategory: m['taskCategory']?.toString() ?? 'agent_chat',
      messageId: m['messageId']?.toString(),
      modelId: m['modelId']?.toString() ?? '',
      modelName: m['modelName']?.toString() ?? '',
      modelIdentifier: m['modelIdentifier']?.toString() ?? '',
      providerId: m['providerId']?.toString() ?? '',
      providerName: m['providerName']?.toString() ?? '',
      providerKind: m['providerKind']?.toString() ?? '',
      isLocal: m['isLocal'] == true,
      iterationNumber: (m['iterationNumber'] as num?)?.toInt() ?? 1,
      inputTokens: (m['inputTokens'] as num?)?.toInt() ?? 0,
      outputTokens: (m['outputTokens'] as num?)?.toInt() ?? 0,
      reasoningTokens: (m['reasoningTokens'] as num?)?.toInt() ?? 0,
      cachedTokens: (m['cachedTokens'] as num?)?.toInt() ?? 0,
      imageCount: (m['imageCount'] as num?)?.toInt() ?? 0,
      audioSeconds: (m['audioSeconds'] as num?)?.toDouble() ?? 0.0,
      videoSeconds: (m['videoSeconds'] as num?)?.toDouble() ?? 0.0,
      toolCallsCount: (m['toolCallsCount'] as num?)?.toInt() ?? 0,
      toolNames: tools,
      toolCostUsd: (m['toolCostUsd'] as num?)?.toDouble() ?? 0.0,
      apiCostUsd: (m['apiCostUsd'] as num?)?.toDouble() ?? 0.0,
      totalCostUsd: (m['totalCostUsd'] as num?)?.toDouble() ?? 0.0,
      costSource: UsageCostSource.fromWire(m['costSource']?.toString()),
      usageSource: UsageMetricSource.fromWire(m['usageSource']?.toString()),
      pricingSnapshotJson: m['pricingSnapshotJson']?.toString() ?? '{}',
      durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
      status: UsageRequestStatus.fromWire(m['status']?.toString()),
      errorMessage: m['errorMessage']?.toString(),
      createdAt:
          DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  static List<String> _decodeStringList(String raw) {
    try {
      final d = jsonDecode(raw);
      if (d is List) return d.map((e) => e.toString()).toList(growable: false);
    } catch (_) {}
    return const [];
  }
}

/// Provider-specific pricing rate with effective timestamp for historical snapshots.
class ModelPricingRate {
  const ModelPricingRate({
    required this.id,
    required this.providerKind,
    required this.modelPattern,
    required this.inputPer1MTokensUsd,
    required this.outputPer1MTokensUsd,
    this.cachedInputPer1MTokensUsd = 0.0,
    this.reasoningPer1MTokensUsd = 0.0,
    this.imageCostUsd = 0.0,
    this.audioPerMinuteUsd = 0.0,
    this.videoPerSecondUsd = 0.0,
    this.toolCallCostUsd = 0.0,
    this.localComputePer1MTokensUsd = 0.0,
    required this.effectiveFrom,
    this.notes = '',
    required this.updatedAt,
  });

  final String id;
  final String providerKind;
  final String modelPattern;
  final double inputPer1MTokensUsd;
  final double outputPer1MTokensUsd;
  final double cachedInputPer1MTokensUsd;
  final double reasoningPer1MTokensUsd;
  final double imageCostUsd;
  final double audioPerMinuteUsd;
  final double videoPerSecondUsd;
  final double toolCallCostUsd;
  final double localComputePer1MTokensUsd;
  final DateTime effectiveFrom;
  final String notes;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'providerKind': providerKind,
    'modelPattern': modelPattern,
    'inputPer1MTokensUsd': inputPer1MTokensUsd,
    'outputPer1MTokensUsd': outputPer1MTokensUsd,
    'cachedInputPer1MTokensUsd': cachedInputPer1MTokensUsd,
    'reasoningPer1MTokensUsd': reasoningPer1MTokensUsd,
    'imageCostUsd': imageCostUsd,
    'audioPerMinuteUsd': audioPerMinuteUsd,
    'videoPerSecondUsd': videoPerSecondUsd,
    'toolCallCostUsd': toolCallCostUsd,
    'localComputePer1MTokensUsd': localComputePer1MTokensUsd,
    'effectiveFrom': effectiveFrom.toIso8601String(),
    'notes': notes,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ModelPricingRate.fromJson(Map<String, dynamic> m) => ModelPricingRate(
    id: m['id']?.toString() ?? '',
    providerKind: m['providerKind']?.toString() ?? '*',
    modelPattern: m['modelPattern']?.toString() ?? '*',
    inputPer1MTokensUsd: (m['inputPer1MTokensUsd'] as num?)?.toDouble() ?? 0.0,
    outputPer1MTokensUsd: (m['outputPer1MTokensUsd'] as num?)?.toDouble() ?? 0.0,
    cachedInputPer1MTokensUsd:
        (m['cachedInputPer1MTokensUsd'] as num?)?.toDouble() ?? 0.0,
    reasoningPer1MTokensUsd:
        (m['reasoningPer1MTokensUsd'] as num?)?.toDouble() ?? 0.0,
    imageCostUsd: (m['imageCostUsd'] as num?)?.toDouble() ?? 0.0,
    audioPerMinuteUsd: (m['audioPerMinuteUsd'] as num?)?.toDouble() ?? 0.0,
    videoPerSecondUsd: (m['videoPerSecondUsd'] as num?)?.toDouble() ?? 0.0,
    toolCallCostUsd: (m['toolCallCostUsd'] as num?)?.toDouble() ?? 0.0,
    localComputePer1MTokensUsd:
        (m['localComputePer1MTokensUsd'] as num?)?.toDouble() ?? 0.0,
    effectiveFrom:
        DateTime.tryParse(m['effectiveFrom']?.toString() ?? '') ??
        DateTime(2026, 1, 1),
    notes: m['notes']?.toString() ?? '',
    updatedAt:
        DateTime.tryParse(m['updatedAt']?.toString() ?? '') ?? DateTime.now(),
  );
}

/// Configurable backend budget limit rule across Global, Model, Agent, or Task scope.
class UsageBudgetRule {
  const UsageBudgetRule({
    required this.id,
    required this.workspaceId,
    required this.scope,
    this.targetId = '*',
    this.targetLabel = 'All',
    this.period = BudgetPeriod.monthly,
    required this.limitUsd,
    this.policy = BudgetPolicy.pauseAndNotify,
    this.fallbackModelId,
    this.enabled = true,
    required this.updatedAt,
  });

  final String id;
  final String workspaceId;
  final BudgetScope scope;
  final String targetId;
  final String targetLabel;
  final BudgetPeriod period;
  final double limitUsd;
  final BudgetPolicy policy;
  final String? fallbackModelId;
  final bool enabled;
  final DateTime updatedAt;

  UsageBudgetRule copyWith({
    BudgetScope? scope,
    String? targetId,
    String? targetLabel,
    BudgetPeriod? period,
    double? limitUsd,
    BudgetPolicy? policy,
    String? Function()? fallbackModelId,
    bool? enabled,
    DateTime? updatedAt,
  }) => UsageBudgetRule(
    id: id,
    workspaceId: workspaceId,
    scope: scope ?? this.scope,
    targetId: targetId ?? this.targetId,
    targetLabel: targetLabel ?? this.targetLabel,
    period: period ?? this.period,
    limitUsd: limitUsd ?? this.limitUsd,
    policy: policy ?? this.policy,
    fallbackModelId:
        fallbackModelId != null ? fallbackModelId() : this.fallbackModelId,
    enabled: enabled ?? this.enabled,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'workspaceId': workspaceId,
    'scope': scope.wireName,
    'targetId': targetId,
    'targetLabel': targetLabel,
    'period': period.wireName,
    'limitUsd': limitUsd,
    'policy': policy.wireName,
    'fallbackModelId': fallbackModelId,
    'enabled': enabled,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory UsageBudgetRule.fromJson(Map<String, dynamic> m) => UsageBudgetRule(
    id: m['id']?.toString() ?? '',
    workspaceId: m['workspaceId']?.toString() ?? '*',
    scope: BudgetScope.fromWire(m['scope']?.toString()),
    targetId: m['targetId']?.toString() ?? '*',
    targetLabel: m['targetLabel']?.toString() ?? 'All',
    period: BudgetPeriod.fromWire(m['period']?.toString()),
    limitUsd: (m['limitUsd'] as num?)?.toDouble() ?? 25.0,
    policy: BudgetPolicy.fromWire(m['policy']?.toString()),
    fallbackModelId: m['fallbackModelId']?.toString(),
    enabled: m['enabled'] != false,
    updatedAt:
        DateTime.tryParse(m['updatedAt']?.toString() ?? '') ?? DateTime.now(),
  );
}

enum BudgetEnforcementAction { allow, rerouteModel, fallbackLocal, block }

class BudgetEnforcementDecision {
  const BudgetEnforcementDecision({
    required this.action,
    this.triggeredRule,
    this.currentSpendUsd = 0.0,
    this.fallbackModelId,
    this.reason = '',
  });

  final BudgetEnforcementAction action;
  final UsageBudgetRule? triggeredRule;
  final double currentSpendUsd;
  final String? fallbackModelId;
  final String reason;

  bool get isAllowed => action != BudgetEnforcementAction.block;
  bool get isBlocked => action == BudgetEnforcementAction.block;
  bool get isRerouted =>
      action == BudgetEnforcementAction.rerouteModel ||
      action == BudgetEnforcementAction.fallbackLocal;
}

class BudgetExceededException implements Exception {
  const BudgetExceededException(this.message, {this.rule, this.currentSpendUsd = 0});
  final String message;
  final UsageBudgetRule? rule;
  final double currentSpendUsd;

  @override
  String toString() => message;
}

class UsageChartPoint {
  const UsageChartPoint({
    required this.label,
    required this.costUsd,
    required this.requests,
    required this.tokens,
  });

  final String label;
  final double costUsd;
  final int requests;
  final int tokens;

  Map<String, dynamic> toJson() => {
    'label': label,
    'costUsd': costUsd,
    'requests': requests,
    'tokens': tokens,
  };
}

class UsageBreakdownRow {
  const UsageBreakdownRow({
    required this.key,
    required this.label,
    required this.requests,
    required this.inputTokens,
    required this.outputTokens,
    required this.costUsd,
    this.sublabel = '',
  });

  final String key;
  final String label;
  final int requests;
  final int inputTokens;
  final int outputTokens;
  final double costUsd;
  final String sublabel;

  int get totalTokens => inputTokens + outputTokens;

  Map<String, dynamic> toJson() => {
    'key': key,
    'label': label,
    'sublabel': sublabel,
    'requests': requests,
    'inputTokens': inputTokens,
    'outputTokens': outputTokens,
    'totalTokens': totalTokens,
    'costUsd': costUsd,
  };
}

class TaskUsageSummary {
  const TaskUsageSummary({
    required this.taskId,
    required this.taskTitle,
    required this.records,
    required this.cumulativeCostUsd,
    required this.apiCostUsd,
    required this.toolCostUsd,
    required this.totalInputTokens,
    required this.totalOutputTokens,
    required this.totalReasoningTokens,
    required this.totalCachedTokens,
    required this.requestCount,
    required this.refinementRounds,
    required this.modelBreakdown,
  });

  final String taskId;
  final String taskTitle;
  final List<AiUsageRecord> records;
  final double cumulativeCostUsd;
  final double apiCostUsd;
  final double toolCostUsd;
  final int totalInputTokens;
  final int totalOutputTokens;
  final int totalReasoningTokens;
  final int totalCachedTokens;
  final int requestCount;
  final int refinementRounds;
  final List<UsageBreakdownRow> modelBreakdown;

  bool get isEmpty => records.isEmpty;
}

class ModelUsageSummary {
  const ModelUsageSummary({
    required this.modelId,
    required this.modelName,
    required this.range,
    required this.totalRequests,
    required this.inputTokens,
    required this.outputTokens,
    required this.cachedTokens,
    required this.reasoningTokens,
    required this.totalSpendUsd,
    required this.avgCostPerRequestUsd,
    required this.avgLatencyMs,
    this.lastUsedAt,
    required this.byAgent,
    required this.byTask,
    required this.byTaskCategory,
    required this.dailySeries,
    required this.monthlySeries,
    this.recentHistory = const [],
  });

  final String modelId;
  final String modelName;
  final UsageDateRange range;
  final int totalRequests;
  final int inputTokens;
  final int outputTokens;
  final int cachedTokens;
  final int reasoningTokens;
  final double totalSpendUsd;
  final double avgCostPerRequestUsd;
  final double avgLatencyMs;
  final DateTime? lastUsedAt;
  final List<UsageBreakdownRow> byAgent;
  final List<UsageBreakdownRow> byTask;
  final List<UsageBreakdownRow> byTaskCategory;
  final List<UsageChartPoint> dailySeries;
  final List<UsageChartPoint> monthlySeries;
  final List<AiUsageRecord> recentHistory;

  Map<String, dynamic> toJson() => {
    'modelId': modelId,
    'modelName': modelName,
    'totalRequests': totalRequests,
    'inputTokens': inputTokens,
    'outputTokens': outputTokens,
    'cachedTokens': cachedTokens,
    'reasoningTokens': reasoningTokens,
    'totalSpendUsd': totalSpendUsd,
    'avgCostPerRequestUsd': avgCostPerRequestUsd,
    'avgLatencyMs': avgLatencyMs,
    'lastUsedAt': lastUsedAt?.toIso8601String(),
    'byAgent': byAgent.map((r) => r.toJson()).toList(),
    'byTask': byTask.map((r) => r.toJson()).toList(),
    'byTaskCategory': byTaskCategory.map((r) => r.toJson()).toList(),
    'dailySeries': dailySeries.map((p) => p.toJson()).toList(),
    'monthlySeries': monthlySeries.map((p) => p.toJson()).toList(),
    'recentHistory': recentHistory.map((r) => r.toJson()).toList(),
  };
}

class GlobalUsageSummary {
  const GlobalUsageSummary({
    required this.range,
    required this.monthlyApiSpendUsd,
    required this.todaySpendUsd,
    required this.monthlyBudgetLimitUsd,
    required this.remainingBudgetUsd,
    required this.totalInputTokens,
    required this.totalOutputTokens,
    required this.totalCachedTokens,
    required this.totalReasoningTokens,
    required this.localRequests,
    required this.cloudRequests,
    required this.localTokens,
    required this.cloudTokens,
    required this.localEstimatedCostUsd,
    required this.cloudActualCostUsd,
    required this.byProvider,
    required this.byModel,
    required this.byAgent,
    required this.byTaskCategory,
    required this.dailySpendSeries,
    required this.mostExpensiveTasks,
  });

  final UsageDateRange range;
  final double monthlyApiSpendUsd;
  final double todaySpendUsd;
  final double? monthlyBudgetLimitUsd;
  final double? remainingBudgetUsd;
  final int totalInputTokens;
  final int totalOutputTokens;
  final int totalCachedTokens;
  final int totalReasoningTokens;
  final int localRequests;
  final int cloudRequests;
  final int localTokens;
  final int cloudTokens;
  final double localEstimatedCostUsd;
  final double cloudActualCostUsd;
  final List<UsageBreakdownRow> byProvider;
  final List<UsageBreakdownRow> byModel;
  final List<UsageBreakdownRow> byAgent;
  final List<UsageBreakdownRow> byTaskCategory;
  final List<UsageChartPoint> dailySpendSeries;
  final List<UsageBreakdownRow> mostExpensiveTasks;

  Map<String, dynamic> toJson() => {
    'monthlyApiSpendUsd': monthlyApiSpendUsd,
    'todaySpendUsd': todaySpendUsd,
    'monthlyBudgetLimitUsd': monthlyBudgetLimitUsd,
    'remainingBudgetUsd': remainingBudgetUsd,
    'totalInputTokens': totalInputTokens,
    'totalOutputTokens': totalOutputTokens,
    'totalCachedTokens': totalCachedTokens,
    'totalReasoningTokens': totalReasoningTokens,
    'localRequests': localRequests,
    'cloudRequests': cloudRequests,
    'localTokens': localTokens,
    'cloudTokens': cloudTokens,
    'localEstimatedCostUsd': localEstimatedCostUsd,
    'cloudActualCostUsd': cloudActualCostUsd,
    'byProvider': byProvider.map((r) => r.toJson()).toList(),
    'byModel': byModel.map((r) => r.toJson()).toList(),
    'byAgent': byAgent.map((r) => r.toJson()).toList(),
    'byTaskCategory': byTaskCategory.map((r) => r.toJson()).toList(),
    'dailySpendSeries': dailySpendSeries.map((p) => p.toJson()).toList(),
    'mostExpensiveTasks': mostExpensiveTasks.map((r) => r.toJson()).toList(),
  };
}

abstract interface class UsageRepository {
  Future<void> saveUsageRecord(AiUsageRecord record);
  Future<void> linkRecordsToMessage({
    required List<String> recordIds,
    required String messageId,
    String? taskTitle,
  });
  Future<List<AiUsageRecord>> listUsageRecords({
    String? workspaceId,
    String? taskId,
    String? messageId,
    String? modelId,
    String? agentId,
    bool? isLocal,
    DateTime? from,
    DateTime? to,
    int? limit,
    int offset = 0,
  });
  Future<void> deleteUsageRecordsForWorkspace(String workspaceId);

  Future<List<ModelPricingRate>> listPricingRates();
  Future<void> savePricingRate(ModelPricingRate rate);
  Future<void> deletePricingRate(String id);

  Future<List<UsageBudgetRule>> listBudgetRules({String? workspaceId});
  Future<void> saveBudgetRule(UsageBudgetRule rule);
  Future<void> deleteBudgetRule(String id);
}

/// Live billing/usage status fetched directly from a third-party provider's
/// billing API (e.g. OpenRouter `/credits`, DeepSeek `/user/balance`, OpenAI
/// `/organization/costs`, Anthropic `/organizations/cost_report`) or an honest
/// disclosure when the provider only reports per-request token usage.
class ProviderBillingSnapshot {
  const ProviderBillingSnapshot({
    required this.providerId,
    required this.providerName,
    required this.providerKind,
    required this.endpointUrl,
    required this.syncedAt,
    required this.billingSource,
    this.isSelfHostedFree = false,
    this.accountSpendUsd,
    this.accountCreditsUsd,
    this.accountRemainingUsd,
    this.currency = 'USD',
    this.statusMessage = '',
    this.syncedLivePricingCount = 0,
  });

  final String providerId;
  final String providerName;
  final String providerKind;
  final String endpointUrl;
  final DateTime syncedAt;
  final String billingSource;
  final bool isSelfHostedFree;
  final double? accountSpendUsd;
  final double? accountCreditsUsd;
  final double? accountRemainingUsd;
  final String currency;
  final String statusMessage;
  final int syncedLivePricingCount;

  bool get hasLiveAccountNumbers =>
      accountSpendUsd != null ||
      accountCreditsUsd != null ||
      accountRemainingUsd != null;
}
