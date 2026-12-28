import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/usage/usage_entities.dart';
import '../persistence/app_database.dart';

class DriftUsageRepository implements UsageRepository {
  DriftUsageRepository(this._db);

  final AppDatabase _db;

  @override
  Future<void> saveUsageRecord(AiUsageRecord r) =>
      _db.into(_db.aiUsageRecords).insertOnConflictUpdate(
        AiUsageRecordsCompanion.insert(
          id: r.id,
          workspaceId: r.workspaceId,
          agentId: Value(r.agentId),
          agentName: Value(r.agentName),
          taskId: r.taskId,
          taskTitle: Value(r.taskTitle),
          taskCategory: Value(r.taskCategory),
          messageId: Value(r.messageId),
          modelId: r.modelId,
          modelName: r.modelName,
          modelIdentifier: r.modelIdentifier,
          providerId: r.providerId,
          providerName: r.providerName,
          providerKind: r.providerKind,
          isLocal: Value(r.isLocal),
          iterationNumber: Value(r.iterationNumber),
          inputTokens: Value(r.inputTokens),
          outputTokens: Value(r.outputTokens),
          reasoningTokens: Value(r.reasoningTokens),
          cachedTokens: Value(r.cachedTokens),
          imageCount: Value(r.imageCount),
          audioSeconds: Value(r.audioSeconds),
          videoSeconds: Value(r.videoSeconds),
          toolCallsCount: Value(r.toolCallsCount),
          toolNamesJson: Value(jsonEncode(r.toolNames)),
          toolCostUsd: Value(r.toolCostUsd),
          apiCostUsd: Value(r.apiCostUsd),
          totalCostUsd: Value(r.totalCostUsd),
          costSource: Value(r.costSource.wireName),
          usageSource: Value(r.usageSource.wireName),
          pricingSnapshotJson: Value(r.pricingSnapshotJson),
          durationMs: Value(r.durationMs),
          status: Value(r.status.wireName),
          errorMessage: Value(r.errorMessage),
          createdAt: r.createdAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> linkRecordsToMessage({
    required List<String> recordIds,
    required String messageId,
    String? taskTitle,
  }) async {
    if (recordIds.isEmpty) return;
    await (_db.update(_db.aiUsageRecords)..where((t) => t.id.isIn(recordIds)))
        .write(
          AiUsageRecordsCompanion(
            messageId: Value(messageId),
            taskTitle: (taskTitle != null && taskTitle.trim().isNotEmpty)
                ? Value(taskTitle.trim())
                : const Value.absent(),
          ),
        );
  }

  @override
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
  }) async {
    final q = _db.select(_db.aiUsageRecords)
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
        (t) => OrderingTerm.desc(t.iterationNumber),
      ]);
    if (workspaceId != null && workspaceId.isNotEmpty) {
      q.where((t) => t.workspaceId.equals(workspaceId));
    }
    if (taskId != null && taskId.isNotEmpty) {
      q.where((t) => t.taskId.equals(taskId));
    }
    if (messageId != null && messageId.isNotEmpty) {
      q.where((t) => t.messageId.equals(messageId));
    }
    if (modelId != null && modelId.isNotEmpty) {
      q.where((t) => t.modelId.equals(modelId));
    }
    if (agentId != null && agentId.isNotEmpty) {
      q.where((t) => t.agentId.equals(agentId));
    }
    if (isLocal != null) {
      q.where((t) => t.isLocal.equals(isLocal));
    }
    if (from != null) {
      q.where((t) => t.createdAt.isBiggerOrEqualValue(from.millisecondsSinceEpoch));
    }
    if (to != null) {
      q.where((t) => t.createdAt.isSmallerOrEqualValue(to.millisecondsSinceEpoch));
    }
    if (limit != null && limit > 0) {
      q.limit(limit, offset: offset > 0 ? offset : null);
    }
    final rows = await q.get();
    return rows.map(_mapUsageRow).toList(growable: false);
  }

  @override
  Future<void> deleteUsageRecordsForWorkspace(String workspaceId) =>
      (_db.delete(_db.aiUsageRecords)
            ..where((t) => t.workspaceId.equals(workspaceId)))
          .go();

  @override
  Future<List<ModelPricingRate>> listPricingRates() async {
    final rows = await (_db.select(_db.modelPricingRates)
          ..orderBy([(t) => OrderingTerm.desc(t.effectiveFrom)]))
        .get();
    return rows
        .map(
          (r) => ModelPricingRate(
            id: r.id,
            providerKind: r.providerKind,
            modelPattern: r.modelPattern,
            inputPer1MTokensUsd: r.inputPer1MTokensUsd,
            outputPer1MTokensUsd: r.outputPer1MTokensUsd,
            cachedInputPer1MTokensUsd: r.cachedInputPer1MTokensUsd,
            reasoningPer1MTokensUsd: r.reasoningPer1MTokensUsd,
            imageCostUsd: r.imageCostUsd,
            audioPerMinuteUsd: r.audioPerMinuteUsd,
            videoPerSecondUsd: r.videoPerSecondUsd,
            toolCallCostUsd: r.toolCallCostUsd,
            localComputePer1MTokensUsd: r.localComputePer1MTokensUsd,
            effectiveFrom: DateTime.fromMillisecondsSinceEpoch(r.effectiveFrom),
            notes: r.notes,
            updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> savePricingRate(ModelPricingRate rate) =>
      _db.into(_db.modelPricingRates).insertOnConflictUpdate(
        ModelPricingRatesCompanion.insert(
          id: rate.id,
          providerKind: rate.providerKind,
          modelPattern: rate.modelPattern,
          inputPer1MTokensUsd: Value(rate.inputPer1MTokensUsd),
          outputPer1MTokensUsd: Value(rate.outputPer1MTokensUsd),
          cachedInputPer1MTokensUsd: Value(rate.cachedInputPer1MTokensUsd),
          reasoningPer1MTokensUsd: Value(rate.reasoningPer1MTokensUsd),
          imageCostUsd: Value(rate.imageCostUsd),
          audioPerMinuteUsd: Value(rate.audioPerMinuteUsd),
          videoPerSecondUsd: Value(rate.videoPerSecondUsd),
          toolCallCostUsd: Value(rate.toolCallCostUsd),
          localComputePer1MTokensUsd: Value(rate.localComputePer1MTokensUsd),
          effectiveFrom: rate.effectiveFrom.millisecondsSinceEpoch,
          notes: Value(rate.notes),
          updatedAt: rate.updatedAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> deletePricingRate(String id) =>
      (_db.delete(_db.modelPricingRates)..where((t) => t.id.equals(id))).go();

  @override
  Future<List<UsageBudgetRule>> listBudgetRules({String? workspaceId}) async {
    final q = _db.select(_db.usageBudgetRules)
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    if (workspaceId != null && workspaceId.isNotEmpty) {
      q.where(
        (t) => t.workspaceId.equals(workspaceId) | t.workspaceId.equals('*'),
      );
    }
    final rows = await q.get();
    return rows
        .map(
          (r) => UsageBudgetRule(
            id: r.id,
            workspaceId: r.workspaceId,
            scope: BudgetScope.fromWire(r.scope),
            targetId: r.targetId,
            targetLabel: r.targetLabel,
            period: BudgetPeriod.fromWire(r.period),
            limitUsd: r.limitUsd,
            policy: BudgetPolicy.fromWire(r.policy),
            fallbackModelId: r.fallbackModelId,
            enabled: r.enabled,
            updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> saveBudgetRule(UsageBudgetRule rule) =>
      _db.into(_db.usageBudgetRules).insertOnConflictUpdate(
        UsageBudgetRulesCompanion.insert(
          id: rule.id,
          workspaceId: rule.workspaceId,
          scope: rule.scope.wireName,
          targetId: Value(rule.targetId),
          targetLabel: Value(rule.targetLabel),
          period: Value(rule.period.wireName),
          limitUsd: rule.limitUsd,
          policy: Value(rule.policy.wireName),
          fallbackModelId: Value(rule.fallbackModelId),
          enabled: Value(rule.enabled),
          updatedAt: rule.updatedAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> deleteBudgetRule(String id) =>
      (_db.delete(_db.usageBudgetRules)..where((t) => t.id.equals(id))).go();

  AiUsageRecord _mapUsageRow(AiUsageRecordRow r) {
    List<String> tools = const [];
    try {
      final d = jsonDecode(r.toolNamesJson);
      if (d is List) tools = d.map((e) => e.toString()).toList(growable: false);
    } catch (_) {}
    return AiUsageRecord(
      id: r.id,
      workspaceId: r.workspaceId,
      agentId: r.agentId,
      agentName: r.agentName,
      taskId: r.taskId,
      taskTitle: r.taskTitle,
      taskCategory: r.taskCategory,
      messageId: r.messageId,
      modelId: r.modelId,
      modelName: r.modelName,
      modelIdentifier: r.modelIdentifier,
      providerId: r.providerId,
      providerName: r.providerName,
      providerKind: r.providerKind,
      isLocal: r.isLocal,
      iterationNumber: r.iterationNumber,
      inputTokens: r.inputTokens,
      outputTokens: r.outputTokens,
      reasoningTokens: r.reasoningTokens,
      cachedTokens: r.cachedTokens,
      imageCount: r.imageCount,
      audioSeconds: r.audioSeconds,
      videoSeconds: r.videoSeconds,
      toolCallsCount: r.toolCallsCount,
      toolNames: tools,
      toolCostUsd: r.toolCostUsd,
      apiCostUsd: r.apiCostUsd,
      totalCostUsd: r.totalCostUsd,
      costSource: UsageCostSource.fromWire(r.costSource),
      usageSource: UsageMetricSource.fromWire(r.usageSource),
      pricingSnapshotJson: r.pricingSnapshotJson,
      durationMs: r.durationMs,
      status: UsageRequestStatus.fromWire(r.status),
      errorMessage: r.errorMessage,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
    );
  }
}
