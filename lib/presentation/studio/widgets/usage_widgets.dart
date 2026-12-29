import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/usage/ai_usage_service.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/usage/usage_entities.dart';
import '../../../domain/workspace/workspace.dart';

const int _kUsageHistoryPageSize = 25;

/// Reactive task usage summary watched by chat views (refreshes automatically
/// whenever any model request completes or links to a message).
final taskUsageSummaryProvider = FutureProvider.autoDispose
    .family<TaskUsageSummary, ({String taskId, String fallbackTitle})>((
      ref,
      arg,
    ) async {
      ref.watch(usageRefreshTickProvider);
      return ref
          .watch(aiUsageServiceProvider)
          .summarizeTask(arg.taskId, fallbackTitle: arg.fallbackTitle);
    });

/// Compact expandable usage summary rendered beneath each PAID AI response
/// in Agent Chat and Model Agentic Mode.
/// Automatically hides for free local models (`isLocal == true`).
class AnticMessageUsageBadge extends StatefulWidget {
  const AnticMessageUsageBadge({
    super.key,
    required this.records,
    this.compact = false,
  });

  final List<AiUsageRecord> records;
  final bool compact;

  @override
  State<AnticMessageUsageBadge> createState() => _AnticMessageUsageBadgeState();
}

class _AnticMessageUsageBadgeState extends State<AnticMessageUsageBadge> {
  bool _expanded = false;
  final ScrollController _detailScrollCtrl = ScrollController();

  @override
  void dispose() {
    _detailScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final paid = widget.records
        .where((r) => !r.isLocal)
        .toList(growable: false);
    if (paid.isEmpty) return const SizedBox.shrink();

    final inTok = paid.fold<int>(0, (s, r) => s + r.inputTokens);
    final outTok = paid.fold<int>(0, (s, r) => s + r.outputTokens);
    final reasTok = paid.fold<int>(0, (s, r) => s + r.reasoningTokens);
    final cacheTok = paid.fold<int>(0, (s, r) => s + r.cachedTokens);
    final totalCost = paid.fold<double>(0.0, (s, r) => s + r.totalCostUsd);
    final toolCost = paid.fold<double>(0.0, (s, r) => s + r.toolCostUsd);
    final latest = paid.last;
    final modelName = latest.modelName.isNotEmpty
        ? latest.modelName
        : latest.modelIdentifier;
    final costColor = _costSourceColor(latest.costSource);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: ValueKey('msg-usage-pill-${latest.messageId ?? latest.id}'),
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(AnticRadii.pill),
              border: Border.all(
                color: _expanded
                    ? AnticColors.emeraldLine
                    : AnticColors.hairline,
              ),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  Icons.token_outlined,
                  size: 11.5,
                  color: AnticColors.emerald,
                ),
                if (modelName.isNotEmpty)
                  Text(
                    modelName,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.textPrimary,
                    ),
                  ),
                Text(
                  '${AiUsageService.formatTokens(inTok)} in · ${AiUsageService.formatTokens(outTok)} out',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AnticColors.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  (latest.costSource == UsageCostSource.providerTokensOnly &&
                          totalCost == 0)
                      ? 'Tokens only'
                      : AiUsageService.formatCost(totalCost),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: costColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                _UsageSourcePill(
                  label: latest.costSource.label,
                  color: costColor,
                ),
                if (toolCost > 0)
                  Text(
                    'Tools ${AiUsageService.formatCost(toolCost)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: AnticColors.heritageGold,
                    ),
                  ),
                if (paid.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${formatCompactCount(paid.length)} reqs',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 13,
                  color: AnticColors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          Container(
            key: ValueKey('msg-usage-detail-${latest.messageId ?? latest.id}'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AnticColors.surfaceRaised,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Request Usage Breakdown',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                    _UsageSourcePill(
                      label: latest.costSource.label,
                      color: costColor,
                    ),
                    _UsageSourcePill(
                      label: latest.usageSource.label,
                      color: AnticColors.textSecondary,
                    ),
                    if (reasTok > 0)
                      Text(
                        'Reasoning: ${AiUsageService.formatTokens(reasTok)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    if (cacheTok > 0)
                      Text(
                        'Cached: ${AiUsageService.formatTokens(cacheTok)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AnticColors.emerald,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: math.min(220.0, paid.length * 44.0 + 8.0),
                  child: AnticKeyboardScrollScope(
                    controller: _detailScrollCtrl,
                    builder: (_, ctrl) => ListView.builder(
                      controller: ctrl,
                      itemCount: paid.length,
                      itemBuilder: (_, i) => _UsageRecordRow(record: paid[i]),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Collapsible task-level PAID cost & iteration ledger displayed at the top of
/// Agent Chat and Model Agentic Mode conversations.
/// Uses virtualized `ListView.builder` + `AnticKeyboardScrollScope` (never holds
/// every row in RAM) and hides cleanly when all requests are free local models.
class AnticTaskUsageHeader extends ConsumerStatefulWidget {
  const AnticTaskUsageHeader({
    super.key,
    required this.taskId,
    this.fallbackTitle = '',
  });

  final String taskId;
  final String fallbackTitle;

  @override
  ConsumerState<AnticTaskUsageHeader> createState() =>
      _AnticTaskUsageHeaderState();
}

class _AnticTaskUsageHeaderState extends ConsumerState<AnticTaskUsageHeader> {
  bool _expanded = false;
  final ScrollController _ledgerScrollCtrl = ScrollController();

  @override
  void dispose() {
    _ledgerScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (widget.taskId.trim().isEmpty) return const SizedBox.shrink();
    final rawAsync = ref.watch(
      taskUsageSummaryProvider((
        taskId: widget.taskId,
        fallbackTitle: widget.fallbackTitle,
      )),
    );
    final rawSummary = rawAsync.asData?.value;
    if (rawSummary == null || rawSummary.isEmpty) {
      return const SizedBox.shrink();
    }
    final paidRecords = rawSummary.records
        .where((r) => !r.isLocal)
        .toList(growable: false);
    if (paidRecords.isEmpty) return const SizedBox.shrink();

    final summary = AiUsageService.summarizeRecordsForTask(
      taskId: widget.taskId,
      records: paidRecords,
      fallbackTitle: widget.fallbackTitle,
    );

    return Container(
      key: ValueKey('task-usage-header-${widget.taskId}'),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        border: Border(bottom: BorderSide(color: AnticColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: ValueKey('task-usage-toggle-${widget.taskId}'),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 14,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Task Cost: ${AiUsageService.formatCost(summary.cumulativeCostUsd)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          '${AiUsageService.formatTokens(summary.totalInputTokens)} in / ${AiUsageService.formatTokens(summary.totalOutputTokens)} out',
                          style: TextStyle(
                            fontSize: 11,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${formatCompactCount(summary.requestCount)} req${summary.requestCount == 1 ? '' : 's'}'
                          '${summary.refinementRounds > 0 ? ' (${summary.refinementRounds} refinement${summary.refinementRounds == 1 ? '' : 's'})' : ''}',
                          style: TextStyle(
                            fontSize: 11,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                        if (summary.toolCostUsd > 0)
                          Text(
                            'Tools: ${AiUsageService.formatCost(summary.toolCostUsd)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.heritageGold,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 16,
                    color: AnticColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 10),
                  if (summary.modelBreakdown.isNotEmpty) ...[
                    Text(
                      'Model & Provider Breakdown',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final mb in summary.modelBreakdown)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AnticColors.surfaceRaised,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AnticColors.hairline),
                            ),
                            child: Text(
                              '${mb.label} (${mb.sublabel}): ${mb.requests} req · ${AiUsageService.formatCost(mb.costUsd)}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    'All Individual Requests (${formatCompactCount(summary.records.length)})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: math.min(220.0, summary.records.length * 44.0 + 8.0),
                    child: AnticKeyboardScrollScope(
                      controller: _ledgerScrollCtrl,
                      builder: (_, ctrl) => ListView.builder(
                        controller: ctrl,
                        itemCount: summary.records.length,
                        itemBuilder: (_, i) =>
                            _UsageRecordRow(record: summary.records[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _UsageRecordRow extends StatelessWidget {
  const _UsageRecordRow({required this.record});

  final AiUsageRecord record;

  @override
  Widget build(BuildContext context) {
    final ts =
        '${record.createdAt.month.toString().padLeft(2, '0')}-${record.createdAt.day.toString().padLeft(2, '0')} '
        '${record.createdAt.hour.toString().padLeft(2, '0')}:${record.createdAt.minute.toString().padLeft(2, '0')}:${record.createdAt.second.toString().padLeft(2, '0')}';
    final statusColor = switch (record.status) {
      UsageRequestStatus.completed => AnticColors.emerald,
      UsageRequestStatus.budgetRerouted => AnticColors.heritageGold,
      UsageRequestStatus.budgetBlocked ||
      UsageRequestStatus.failed => AnticColors.danger,
      UsageRequestStatus.cancelled => AnticColors.textMuted,
    };

    return Container(
      key: ValueKey('usage-record-row-${record.id}'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AnticColors.hairline.withValues(alpha: 0.7)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '#${record.iterationNumber}',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: AnticColors.emerald,
            ),
          ),
          Text(
            '${record.modelName} (${record.providerName})',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AnticColors.textPrimary,
            ),
          ),
          if (record.taskTitle.isNotEmpty)
            Text(
              record.taskTitle,
              style: TextStyle(fontSize: 10, color: AnticColors.textMuted),
            ),
          Text(
            '${AiUsageService.formatTokens(record.inputTokens)} in · ${AiUsageService.formatTokens(record.outputTokens)} out',
            style: TextStyle(
              fontSize: 10.5,
              color: AnticColors.textSecondary,
            ),
          ),
          if (record.reasoningTokens > 0)
            Text(
              '${AiUsageService.formatTokens(record.reasoningTokens)} reason',
              style: TextStyle(fontSize: 10, color: AnticColors.textMuted),
            ),
          if (record.cachedTokens > 0)
            Text(
              '${AiUsageService.formatTokens(record.cachedTokens)} cached',
              style: TextStyle(fontSize: 10, color: AnticColors.emerald),
            ),
          if (record.imageCount > 0)
            Text(
              '${record.imageCount} img',
              style: TextStyle(fontSize: 10, color: AnticColors.heritageGold),
            ),
          if (record.toolCallsCount > 0)
            Text(
              '${record.toolCallsCount} tool${record.toolCallsCount == 1 ? '' : 's'}'
              '${record.toolCostUsd > 0 ? ' (${AiUsageService.formatCost(record.toolCostUsd)})' : ''}',
              style: TextStyle(fontSize: 10, color: AnticColors.heritageGold),
            ),
          Text(
            (record.costSource == UsageCostSource.providerTokensOnly &&
                    record.totalCostUsd == 0)
                ? 'Tokens only'
                : AiUsageService.formatCost(record.totalCostUsd),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: _costSourceColor(record.costSource),
            ),
          ),
          Text(
            '${record.durationMs}ms · $ts',
            style: TextStyle(fontSize: 10, color: AnticColors.textMuted),
          ),
          _UsageSourcePill(label: record.status.label, color: statusColor),
        ],
      ),
    );
  }
}

class _UsageSourcePill extends StatelessWidget {
  const _UsageSourcePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

Color _costSourceColor(UsageCostSource source) => switch (source) {
  UsageCostSource.actualApi => AnticColors.heritageGold,
  UsageCostSource.estimatedLocal => AnticColors.emerald,
  UsageCostSource.estimatedApi => AnticColors.steelBright,
  UsageCostSource.providerTokensOnly => AnticColors.steelBright,
  UsageCostSource.unknown => AnticColors.textMuted,
};

/// Opens the Registered Third-Party Model Usage Popover dialog.
Future<void> showModelUsagePopover(
  BuildContext context, {
  required String workspaceId,
  required WorkspaceModel model,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        ModelUsagePopoverDialog(workspaceId: workspaceId, model: model),
  );
}

/// Detailed per-model usage modal for registered third-party paid models:
/// - Date filters (Today, 7d, 30d, Current Month, Previous Month, Custom)
/// - KPIs, Daily & Monthly charts, Usage by Agent, Usage by Task, Budget Limits
/// - Virtualized infinite-scroll Usage History (`SliverList.builder`, 25/page)
///   with full `PageUp` / `PageDown` / `Home` / `End` true-end scrolling.
class ModelUsagePopoverDialog extends ConsumerStatefulWidget {
  const ModelUsagePopoverDialog({
    super.key,
    required this.workspaceId,
    required this.model,
  });

  final String workspaceId;
  final WorkspaceModel model;

  @override
  ConsumerState<ModelUsagePopoverDialog> createState() =>
      _ModelUsagePopoverDialogState();
}

class _ModelUsagePopoverDialogState
    extends ConsumerState<ModelUsagePopoverDialog> {
  static const _uuid = Uuid();
  final ScrollController _scrollCtrl = ScrollController();

  UsageDatePreset _preset = UsageDatePreset.last30Days;
  UsageDateRange _range = UsageDateRange.forPreset(UsageDatePreset.last30Days);
  ModelUsageSummary? _summary;
  List<UsageBudgetRule> _modelBudgets = const [];
  final List<AiUsageRecord> _historyItems = [];
  bool _hasMoreHistory = false;
  bool _loadingMoreHistory = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _historyItems.clear();
      _hasMoreHistory = false;
    });
    final svc = ref.read(aiUsageServiceProvider);
    final repo = ref.read(usageRepositoryProvider);
    final data = await svc.summarizeModel(
      workspaceId: widget.workspaceId,
      modelId: widget.model.id,
      modelName: widget.model.name,
      range: _range,
    );
    final allBudgets = await repo.listBudgetRules(
      workspaceId: widget.workspaceId,
    );
    final matching = allBudgets
        .where(
          (b) =>
              (b.scope == BudgetScope.model &&
                  (b.targetId == widget.model.id || b.targetId == '*')) ||
              b.scope == BudgetScope.global,
        )
        .toList(growable: false);
    final firstPage = await repo.listUsageRecords(
      workspaceId: widget.workspaceId,
      modelId: widget.model.id,
      isLocal: false,
      from: _range.start,
      to: _range.end,
      limit: _kUsageHistoryPageSize,
      offset: 0,
    );
    if (!mounted) return;
    setState(() {
      _summary = data;
      _modelBudgets = matching;
      _historyItems
        ..clear()
        ..addAll(firstPage);
      _hasMoreHistory = firstPage.length == _kUsageHistoryPageSize;
      _loading = false;
    });
  }

  Future<bool> _loadNextHistoryPage() async {
    if (_loading || _loadingMoreHistory || !_hasMoreHistory) {
      return false;
    }
    setState(() => _loadingMoreHistory = true);
    try {
      final repo = ref.read(usageRepositoryProvider);
      final next = await repo.listUsageRecords(
        workspaceId: widget.workspaceId,
        modelId: widget.model.id,
        isLocal: false,
        from: _range.start,
        to: _range.end,
        limit: _kUsageHistoryPageSize,
        offset: _historyItems.length,
      );
      if (!mounted) return false;
      final existingIds = {for (final r in _historyItems) r.id};
      final added = next.where((r) => !existingIds.contains(r.id)).toList();
      setState(() {
        _historyItems.addAll(added);
        _hasMoreHistory =
            next.length == _kUsageHistoryPageSize && added.isNotEmpty;
        _loadingMoreHistory = false;
      });
      return added.isNotEmpty;
    } catch (_) {
      if (mounted) setState(() => _loadingMoreHistory = false);
      return false;
    }
  }

  Future<void> _selectPreset(UsageDatePreset preset) async {
    if (preset == UsageDatePreset.custom) {
      final picked = await showCompactUsageDateRangePopup(
        context,
        initial: _range,
      );
      if (picked == null) return;
      _preset = UsageDatePreset.custom;
      _range = picked;
    } else {
      _preset = preset;
      _range = UsageDateRange.forPreset(preset);
    }
    await _load();
  }

  Future<void> _openLimitEditor() async {
    var period = BudgetPeriod.monthly;
    var policy = BudgetPolicy.pauseAndNotify;
    final limitCtrl = TextEditingController(text: '20.00');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AnticColors.obsidian,
          title: Text(
            'Set Spending Limit · ${widget.model.name}',
            style: TextStyle(fontSize: 14.5, color: AnticColors.textPrimary),
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<BudgetPeriod>(
                  initialValue: period,
                  decoration: const InputDecoration(labelText: 'Period'),
                  items: [
                    for (final p in BudgetPeriod.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: (v) => setDlg(() => period = v ?? period),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: limitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Limit (USD)',
                    prefixText: r'$',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<BudgetPolicy>(
                  initialValue: policy,
                  decoration: const InputDecoration(labelText: 'When Reached'),
                  items: [
                    for (final p in BudgetPolicy.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: (v) => setDlg(() => policy = v ?? policy),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            AnticButton(
              label: 'Save Limit',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final limit = double.tryParse(limitCtrl.text.trim()) ?? 20.0;
      await ref.read(usageRepositoryProvider).saveBudgetRule(
        UsageBudgetRule(
          id: _uuid.v4(),
          workspaceId: widget.workspaceId,
          scope: BudgetScope.model,
          targetId: widget.model.id,
          targetLabel: widget.model.name,
          period: period,
          limitUsd: math.max(0.01, limit),
          policy: policy,
          updatedAt: DateTime.now(),
        ),
      );
      ref.read(usageRefreshTickProvider.notifier).bump();
      await _load();
    }
    limitCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final dialogW = math.min(screenW - 24, 780.0);
    final s = _summary;

    return Dialog(
      key: ValueKey('model-usage-popover-${widget.model.id}'),
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AnticColors.emeraldLine),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: SizedBox(
        width: dialogW,
        height: math.min(MediaQuery.sizeOf(context).height * 0.88, 760.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.model.name} · Usage & Spend',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                        Text(
                          widget.model.modelIdentifier,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: UsageDateFilterBar(
                  selected: _preset,
                  range: _range,
                  onSelect: _selectPreset,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading || s == null
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : AnticKeyboardScrollScope(
                      controller: _scrollCtrl,
                      hasMoreForEdge: () => _hasMoreHistory,
                      onLoadMoreForEdge: _loadNextHistoryPage,
                      builder: (ctx, ctrl) =>
                          NotificationListener<ScrollNotification>(
                            onNotification: (n) {
                              if (n.metrics.pixels >=
                                  n.metrics.maxScrollExtent - 240) {
                                unawaited(_loadNextHistoryPage());
                              }
                              return false;
                            },
                            child: CustomScrollView(
                              controller: ctrl,
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    14,
                                    14,
                                    10,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        LayoutBuilder(
                                          builder: (ctx, c) {
                                            final cols = c.maxWidth < 444
                                                ? 2
                                                : 4;
                                            final cardW =
                                                (c.maxWidth - (cols - 1) * 8) /
                                                cols;
                                            final lastLabel = s.lastUsedAt == null
                                                ? 'Never used'
                                                : 'Last ${s.lastUsedAt!.month}/${s.lastUsedAt!.day}';
                                            final metrics = [
                                              (
                                                'Total Spend',
                                                AiUsageService.formatCost(
                                                  s.totalSpendUsd,
                                                ),
                                                'Avg ${AiUsageService.formatCost(s.avgCostPerRequestUsd)} / req',
                                                AnticColors.heritageGold,
                                              ),
                                              (
                                                'Total Requests',
                                                formatCompactCount(s.totalRequests),
                                                lastLabel,
                                                AnticColors.emerald,
                                              ),
                                              (
                                                'Input / Output',
                                                '${AiUsageService.formatTokens(s.inputTokens)} / ${AiUsageService.formatTokens(s.outputTokens)}',
                                                'Cached ${AiUsageService.formatTokens(s.cachedTokens)} · Reason ${AiUsageService.formatTokens(s.reasoningTokens)}',
                                                null,
                                              ),
                                              (
                                                'Avg Latency',
                                                '${s.avgLatencyMs.round()} ms',
                                                widget.model.modelIdentifier,
                                                null,
                                              ),
                                            ];
                                            return Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                for (final m in metrics)
                                                  SizedBox(
                                                    width: cardW,
                                                    child: UsageMetricTile(
                                                      label: m.$1,
                                                      value: m.$2,
                                                      subtitle: m.$3,
                                                      accent: m.$4,
                                                    ),
                                                  ),
                                              ],
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 12),
                                        UsageMiniBarChart(
                                          title: 'Daily Spend',
                                          points: s.dailySeries,
                                          barColor: AnticColors.heritageGold,
                                          height: 124,
                                        ),
                                        const SizedBox(height: 12),
                                        LayoutBuilder(
                                          builder: (ctx, c) {
                                            final agents = UsageBreakdownCard(
                                              title: 'Usage by Agent',
                                              rows: s.byAgent,
                                              emptyText:
                                                  'No agent usage in range.',
                                            );
                                            final tasks = UsageBreakdownCard(
                                              title: 'Usage by Task',
                                              rows: s.byTask,
                                              emptyText:
                                                  'No task usage in range.',
                                            );
                                            if (c.maxWidth < 560) {
                                              return Column(
                                                children: [
                                                  agents,
                                                  const SizedBox(height: 10),
                                                  tasks,
                                                ],
                                              );
                                            }
                                            return Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(child: agents),
                                                const SizedBox(width: 10),
                                                Expanded(child: tasks),
                                              ],
                                            );
                                          },
                                        ),
                                        const SizedBox(height: 12),
                                        _buildModelBudgetsCard(),
                                        const SizedBox(height: 12),
                                        Text(
                                          'Usage History (${_historyItems.length}${_hasMoreHistory ? '+' : ''} of ${s.totalRequests})',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AnticColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_historyItems.isEmpty)
                                  SliverPadding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    sliver: SliverToBoxAdapter(
                                      child: Text(
                                        'No individual requests recorded in this range.',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AnticColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  SliverPadding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    sliver: SliverList.builder(
                                      itemCount: _historyItems.length,
                                      itemBuilder: (_, i) => _UsageRecordRow(
                                        record: _historyItems[i],
                                      ),
                                    ),
                                  ),
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    8,
                                    14,
                                    16,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: _loadingMoreHistory
                                        ? const Center(
                                            child: SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          )
                                        : _hasMoreHistory
                                        ? Center(
                                            child: TextButton(
                                              onPressed: _loadNextHistoryPage,
                                              child: const Text(
                                                'Load more usage history',
                                                style: TextStyle(fontSize: 11),
                                              ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModelBudgetsCard() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Spending Limits (Backend Enforced)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
              ),
              AnticButton(
                key: ValueKey('model-usage-add-limit-${widget.model.id}'),
                label: 'Add Limit',
                icon: Icons.shield_outlined,
                variant: AnticButtonVariant.outline,
                onPressed: _openLimitEditor,
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_modelBudgets.isEmpty)
            Text(
              'No spending limit configured for this model.',
              style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
            )
          else
            for (final b in _modelBudgets)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${b.scope.label} · ${b.period.label} ≤ ${AiUsageService.formatCost(b.limitUsd)} (${b.policy.label})',
                        style: TextStyle(
                          fontSize: 11,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete limit',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(4),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 14,
                        color: AnticColors.danger,
                      ),
                      onPressed: () async {
                        await ref
                            .read(usageRepositoryProvider)
                            .deleteBudgetRule(b.id);
                        ref.read(usageRefreshTickProvider.notifier).bump();
                        await _load();
                      },
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// Opens the complete Aggregate AI Costs & Budget Overview modal right inside
/// the Models section (zero extra sidebar tabs, infinite virtualized history).
Future<void> showGlobalUsageOverviewModal(
  BuildContext context, {
  required Workspace workspace,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => GlobalUsageOverviewModalDialog(workspace: workspace),
  );
}

class GlobalUsageOverviewModalDialog extends ConsumerStatefulWidget {
  const GlobalUsageOverviewModalDialog({super.key, required this.workspace});

  final Workspace workspace;

  @override
  ConsumerState<GlobalUsageOverviewModalDialog> createState() =>
      _GlobalUsageOverviewModalDialogState();
}

class _GlobalUsageOverviewModalDialogState
    extends ConsumerState<GlobalUsageOverviewModalDialog> {
  static const _uuid = Uuid();
  final ScrollController _scrollCtrl = ScrollController();

  UsageDatePreset _preset = UsageDatePreset.last30Days;
  UsageDateRange _range = UsageDateRange.forPreset(UsageDatePreset.last30Days);
  GlobalUsageSummary? _summary;
  GlobalUsageSummary? _unfilteredSummary;
  List<UsageBudgetRule> _budgets = const [];
  List<ProviderBillingSnapshot> _billingSnapshots = const [];
  final List<AiUsageRecord> _historyItems = [];
  int _rawHistoryOffset = 0;
  bool _hasMoreHistory = false;
  bool _loadingMoreHistory = false;
  bool _loading = true;
  bool _syncingProviders = false;
  bool _showHistoryAccordion = false;
  String? _selectedProviderId;
  String? _selectedModelId;
  int _breakdownTab = 0; // 0 = Models & Providers, 1 = Agents & Tasks, 2 = Limits
  List<({String id, String label})> _selectableModels = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _historyItems.clear();
      _hasMoreHistory = false;
    });
    final svc = ref.read(aiUsageServiceProvider);
    final repo = ref.read(usageRepositoryProvider);
    final modelRepo = ref.read(modelRepositoryProvider);
    final speechRepo = ref.read(speechRepositoryProvider);
    final wsId = widget.workspace.id;

    final unfiltered = await svc.summarizeGlobal(
      workspaceId: wsId,
      range: _range,
    );
    final summary = (_selectedProviderId == null && _selectedModelId == null)
        ? unfiltered
        : await svc.summarizeGlobal(
            workspaceId: wsId,
            range: _range,
            providerId: _selectedProviderId,
            modelId: _selectedModelId,
          );
    final budgets = await repo.listBudgetRules(workspaceId: wsId);

    // Build complete paid model + speech dropdown options for this workspace
    // (includes registered paid third-party models AND any model/speech with
    // recorded spend in this period).
    final models = await modelRepo.listModels(wsId);
    final providers = await modelRepo.listProviders(wsId);
    final provById = {for (final p in providers) p.id: p};
    final speechConns = await speechRepo.listConnections(wsId);
    final modelOptions = <String, String>{};
    for (final m in models) {
      final p = m.providerConnectionId == null
          ? null
          : provById[m.providerConnectionId!];
      if (p != null && !AiUsageService.isProviderUnbilled(p)) {
        modelOptions[m.id] = '${m.name} (${p.name})';
      }
    }
    for (final sc in speechConns) {
      if (!sc.kind.isLocal &&
          !AiUsageService.isLocalOrSelfHostedEndpoint(sc.endpointUrl)) {
        if (sc.kind.supportsTts) {
          modelOptions['speech:${sc.id}:tts'] = '${sc.name} (TTS)';
        }
        if (sc.kind.supportsStt) {
          modelOptions['speech:${sc.id}:stt'] = '${sc.name} (STT)';
        }
      }
    }
    for (final row in unfiltered.byModel) {
      modelOptions.putIfAbsent(
        row.key,
        () => row.sublabel.isEmpty ? row.label : '${row.label} (${row.sublabel})',
      );
    }

    final firstPage = await repo.listUsageRecords(
      workspaceId: wsId,
      modelId: _selectedModelId,
      isLocal: false,
      from: _range.start,
      to: _range.end,
      limit: _kUsageHistoryPageSize,
      offset: 0,
    );
    final filteredFirst = _selectedProviderId == null
        ? firstPage
        : firstPage
              .where((r) => r.providerId == _selectedProviderId)
              .toList(growable: false);
    if (!mounted) return;
    setState(() {
      _unfilteredSummary = unfiltered;
      _summary = summary;
      _budgets = budgets;
      _selectableModels = [
        for (final e in modelOptions.entries) (id: e.key, label: e.value),
      ];
      _historyItems
        ..clear()
        ..addAll(filteredFirst);
      _rawHistoryOffset = firstPage.length;
      _hasMoreHistory = firstPage.length == _kUsageHistoryPageSize;
      _loading = false;
    });
  }

  Future<void> _syncProviders() async {
    if (_syncingProviders) return;
    setState(() => _syncingProviders = true);
    try {
      final svc = ref.read(aiUsageServiceProvider);
      final gw = ref.read(modelProviderGatewayProvider);
      final snaps = await svc.syncWorkspaceProviderBilling(
        workspaceId: widget.workspace.id,
        gateway: gw,
      );
      if (!mounted) return;
      setState(() {
        _billingSnapshots = snaps;
        _syncingProviders = false;
      });
    } catch (_) {
      if (mounted) setState(() => _syncingProviders = false);
    }
  }

  Future<bool> _loadNextHistoryPage() async {
    if (_loading || _loadingMoreHistory || !_hasMoreHistory) {
      return false;
    }
    setState(() => _loadingMoreHistory = true);
    try {
      final repo = ref.read(usageRepositoryProvider);
      final next = await repo.listUsageRecords(
        workspaceId: widget.workspace.id,
        modelId: _selectedModelId,
        isLocal: false,
        from: _range.start,
        to: _range.end,
        limit: _kUsageHistoryPageSize,
        offset: _rawHistoryOffset,
      );
      if (!mounted) return false;
      final existingIds = {for (final r in _historyItems) r.id};
      final added = next
          .where(
            (r) =>
                !existingIds.contains(r.id) &&
                (_selectedProviderId == null ||
                    r.providerId == _selectedProviderId),
          )
          .toList();
      setState(() {
        _rawHistoryOffset += next.length;
        _historyItems.addAll(added);
        _hasMoreHistory = next.length == _kUsageHistoryPageSize;
        _loadingMoreHistory = false;
      });
      return added.isNotEmpty || _hasMoreHistory;
    } catch (_) {
      if (mounted) setState(() => _loadingMoreHistory = false);
      return false;
    }
  }

  Future<void> _selectPreset(UsageDatePreset preset) async {
    if (preset == UsageDatePreset.custom) {
      final picked = await showCompactUsageDateRangePopup(
        context,
        initial: _range,
      );
      if (picked == null) return;
      _preset = UsageDatePreset.custom;
      _range = picked;
    } else {
      _preset = preset;
      _range = UsageDateRange.forPreset(preset);
    }
    await _load();
  }

  Future<void> _openBudgetDialog({UsageBudgetRule? editing}) async {
    final hub = ref.read(modelHubControllerProvider(widget.workspace.id));
    var scope = editing?.scope ?? BudgetScope.global;
    var period = editing?.period ?? BudgetPeriod.monthly;
    var policy = editing?.policy ?? BudgetPolicy.pauseAndNotify;
    final targetIdCtrl = TextEditingController(text: editing?.targetId ?? '*');
    final targetLabelCtrl = TextEditingController(
      text: editing?.targetLabel ?? 'All',
    );
    final limitCtrl = TextEditingController(
      text: (editing?.limitUsd ?? 25.0).toStringAsFixed(2),
    );
    String? fallbackModelId = editing?.fallbackModelId;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AnticColors.obsidian,
          title: Text(
            editing == null ? 'Add Spending Budget Limit' : 'Edit Budget Limit',
            style: TextStyle(fontSize: 15, color: AnticColors.textPrimary),
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<BudgetScope>(
                    initialValue: scope,
                    decoration: const InputDecoration(labelText: 'Scope'),
                    items: [
                      for (final s in BudgetScope.values)
                        DropdownMenuItem(value: s, child: Text(s.label)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setDlg(() {
                        scope = v;
                        if (scope == BudgetScope.global) {
                          targetIdCtrl.text = '*';
                          targetLabelCtrl.text = 'All';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  if (scope == BudgetScope.model && hub.models.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue:
                          hub.models.any((m) => m.id == targetIdCtrl.text)
                          ? targetIdCtrl.text
                          : '*',
                      decoration: const InputDecoration(labelText: 'Model'),
                      items: [
                        const DropdownMenuItem(
                          value: '*',
                          child: Text('Any Model (*)'),
                        ),
                        for (final m in hub.models)
                          DropdownMenuItem(value: m.id, child: Text(m.name)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setDlg(() {
                          targetIdCtrl.text = v;
                          targetLabelCtrl.text = v == '*'
                              ? 'All Models'
                              : (hub.models
                                        .where((m) => m.id == v)
                                        .firstOrNull
                                        ?.name ??
                                    v);
                        });
                      },
                    )
                  else if (scope != BudgetScope.global)
                    TextField(
                      controller: targetIdCtrl,
                      decoration: InputDecoration(
                        labelText: '${scope.label} ID (* for all)',
                      ),
                    ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<BudgetPeriod>(
                    initialValue: period,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: [
                      for (final p in BudgetPeriod.values)
                        DropdownMenuItem(value: p, child: Text(p.label)),
                    ],
                    onChanged: (v) => setDlg(() => period = v ?? period),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: limitCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Spending Limit (USD)',
                      prefixText: r'$',
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<BudgetPolicy>(
                    initialValue: policy,
                    decoration: const InputDecoration(
                      labelText: 'When Limit Reached (Backend Policy)',
                    ),
                    items: [
                      for (final p in BudgetPolicy.values)
                        DropdownMenuItem(value: p, child: Text(p.label)),
                    ],
                    onChanged: (v) => setDlg(() => policy = v ?? policy),
                  ),
                  if (policy != BudgetPolicy.pauseAndNotify &&
                      hub.models.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String?>(
                      initialValue: fallbackModelId,
                      decoration: const InputDecoration(
                        labelText: 'Approved Fallback Model (optional)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Auto-select cheapest / local model'),
                        ),
                        for (final m in hub.models)
                          DropdownMenuItem<String?>(
                            value: m.id,
                            child: Text(m.name),
                          ),
                      ],
                      onChanged: (v) => setDlg(() => fallbackModelId = v),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            AnticButton(
              label: 'Save Rule',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      final limit = double.tryParse(limitCtrl.text.trim()) ?? 25.0;
      await ref.read(usageRepositoryProvider).saveBudgetRule(
        UsageBudgetRule(
          id: editing?.id ?? _uuid.v4(),
          workspaceId: scope == BudgetScope.global ? '*' : widget.workspace.id,
          scope: scope,
          targetId: targetIdCtrl.text.trim().isEmpty
              ? '*'
              : targetIdCtrl.text.trim(),
          targetLabel: targetLabelCtrl.text.trim().isEmpty
              ? targetIdCtrl.text.trim()
              : targetLabelCtrl.text.trim(),
          period: period,
          limitUsd: math.max(0.01, limit),
          policy: policy,
          fallbackModelId: fallbackModelId,
          enabled: editing?.enabled ?? true,
          updatedAt: DateTime.now(),
        ),
      );
      ref.read(usageRefreshTickProvider.notifier).bump();
      await _load();
    }
    targetIdCtrl.dispose();
    targetLabelCtrl.dispose();
    limitCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final dialogW = math.min(screenW - 24, 980.0);
    final s = _summary;

    return Dialog(
      key: const ValueKey('global-usage-overview-modal'),
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AnticColors.emeraldLine),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: SizedBox(
        width: dialogW,
        height: math.min(MediaQuery.sizeOf(context).height * 0.90, 820.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.analytics_outlined,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Model Costs',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                  Tooltip(
                    message:
                        'Fetch live billing & model pricing directly from connected providers',
                    child: AnticButton(
                      key: const ValueKey('model-costs-sync-providers-btn'),
                      label: _syncingProviders ? 'Syncing…' : 'Sync Providers',
                      icon: Icons.sync_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: _syncingProviders ? null : _syncProviders,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.surfaceInput,
                      borderRadius: BorderRadius.circular(AnticRadii.pill),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                    child: Text(
                      widget.workspace.name,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  UsageDateFilterBar(
                    selected: _preset,
                    range: _range,
                    onSelect: _selectPreset,
                  ),
                  _buildModelPickerDropdown(),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading || s == null
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : AnticKeyboardScrollScope(
                      controller: _scrollCtrl,
                      hasMoreForEdge: () =>
                          _showHistoryAccordion && _hasMoreHistory,
                      onLoadMoreForEdge: _loadNextHistoryPage,
                      builder: (ctx, ctrl) =>
                          NotificationListener<ScrollNotification>(
                            onNotification: (n) {
                              if (_showHistoryAccordion &&
                                  n.metrics.pixels >=
                                      n.metrics.maxScrollExtent - 240) {
                                unawaited(_loadNextHistoryPage());
                              }
                              return false;
                            },
                            child: CustomScrollView(
                              controller: ctrl,
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    14,
                                    14,
                                    10,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: _buildOverviewBody(s),
                                  ),
                                ),
                                if (_showHistoryAccordion) ...[
                                  if (_historyItems.isEmpty)
                                    SliverPadding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 6,
                                      ),
                                      sliver: SliverToBoxAdapter(
                                        child: Text(
                                          'No paid third-party API requests in this range. Local & self-hosted models cost \$0.00.',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AnticColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    )
                                  else
                                    SliverPadding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      sliver: SliverList.builder(
                                        itemCount: _historyItems.length,
                                        itemBuilder: (_, i) => _UsageRecordRow(
                                          record: _historyItems[i],
                                        ),
                                      ),
                                    ),
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      8,
                                      14,
                                      16,
                                    ),
                                    sliver: SliverToBoxAdapter(
                                      child: _loadingMoreHistory
                                          ? const Center(
                                              child: SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            )
                                          : _hasMoreHistory
                                          ? Center(
                                              child: TextButton(
                                                onPressed: _loadNextHistoryPage,
                                                child: const Text(
                                                  'Load more requests',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ),
                                ] else
                                  const SliverPadding(
                                    padding: EdgeInsets.only(bottom: 14),
                                  ),
                              ],
                            ),
                          ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _activePeriodLabel() {
    if (_preset == UsageDatePreset.custom) {
      String fmt(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return '${fmt(_range.start)} → ${fmt(_range.end)}';
    }
    return _preset.label;
  }

  Widget _buildModelPickerDropdown() {
    final currentLabel = _selectedModelId == null
        ? 'All Paid Models'
        : (_selectableModels
                  .where((m) => m.id == _selectedModelId)
                  .firstOrNull
                  ?.label ??
              'Selected Model');
    return Tooltip(
      message: 'Filter costs by a specific paid model or speech provider',
      child: PopupMenuButton<String>(
        key: const ValueKey('model-costs-model-dropdown'),
        color: AnticColors.obsidian,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AnticColors.emeraldLine),
        ),
        onSelected: (val) {
          setState(() {
            _selectedModelId = val == '__all__' ? null : val;
            _selectedProviderId = null;
          });
          _load();
        },
        itemBuilder: (_) => [
          PopupMenuItem<String>(
            value: '__all__',
            child: Row(
              children: [
                Icon(
                  _selectedModelId == null
                      ? Icons.check_rounded
                      : Icons.layers_outlined,
                  size: 14,
                  color: _selectedModelId == null
                      ? AnticColors.emerald
                      : AnticColors.textMuted,
                ),
                const SizedBox(width: 8),
                const Text('All Paid Models', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          if (_selectableModels.isEmpty)
            const PopupMenuItem<String>(
              enabled: false,
              value: '__none__',
              child: Text(
                'No paid third-party models registered yet',
                style: TextStyle(fontSize: 11.5),
              ),
            )
          else
            for (final m in _selectableModels)
              PopupMenuItem<String>(
                value: m.id,
                child: Row(
                  children: [
                    Icon(
                      _selectedModelId == m.id
                          ? Icons.check_rounded
                          : Icons.memory_rounded,
                      size: 14,
                      color: _selectedModelId == m.id
                          ? AnticColors.heritageGold
                          : AnticColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        m.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _selectedModelId != null
                ? AnticColors.heritageGold.withValues(alpha: 0.14)
                : AnticColors.surfaceInput,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _selectedModelId != null
                  ? AnticColors.heritageGold
                  : AnticColors.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.memory_rounded,
                size: 13.5,
                color: _selectedModelId != null
                    ? AnticColors.heritageGold
                    : AnticColors.textSecondary,
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 210),
                child: Text(
                  currentLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: _selectedModelId != null
                        ? AnticColors.heritageGold
                        : AnticColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 15,
                color: AnticColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewBody(GlobalUsageSummary s) {
    final allSnap = _unfilteredSummary ?? s;
    return LayoutBuilder(
      builder: (ctx, c) {
        final isNarrow = c.maxWidth < 600;
        final cols = c.maxWidth < 420 ? 1 : (c.maxWidth < 760 ? 2 : 4);
        final tileW = (c.maxWidth - (cols - 1) * 8) / cols;
        final budgetVal = s.remainingBudgetUsd != null
            ? AiUsageService.formatCost(s.remainingBudgetUsd!)
            : 'Unlimited';
        final budgetSub = s.monthlyBudgetLimitUsd != null
            ? 'of ${AiUsageService.formatCost(s.monthlyBudgetLimitUsd!)} monthly limit'
            : 'No monthly cap set';

        Widget pair(Widget a, Widget b) => isNarrow
            ? Column(children: [a, const SizedBox(height: 10), b])
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: a),
                  const SizedBox(width: 10),
                  Expanded(child: b),
                ],
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Interactive Provider & Model Selector Strip (grouped cleanly)
            if (allSnap.byProvider.isNotEmpty || allSnap.byModel.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ModelFilterPill(
                    label: 'All Paid Models',
                    selected:
                        _selectedProviderId == null && _selectedModelId == null,
                    onTap: () {
                      setState(() {
                        _selectedProviderId = null;
                        _selectedModelId = null;
                      });
                      _load();
                    },
                  ),
                  for (final p in allSnap.byProvider)
                    _ModelFilterPill(
                      label: '${p.label} · ${AiUsageService.formatCost(p.costUsd)}',
                      selected:
                          _selectedProviderId == p.key &&
                          _selectedModelId == null,
                      accent: AnticColors.emerald,
                      onTap: () {
                        setState(() {
                          _selectedProviderId = p.key;
                          _selectedModelId = null;
                        });
                        _load();
                      },
                    ),
                  for (final m in allSnap.byModel)
                    _ModelFilterPill(
                      label: m.label,
                      selected: _selectedModelId == m.key,
                      accent: AnticColors.heritageGold,
                      onTap: () {
                        setState(() {
                          _selectedModelId = m.key;
                          _selectedProviderId = null;
                        });
                        _load();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            // Live Provider Account Billing strip (populated via Sync Providers)
            if (_billingSnapshots.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AnticColors.emerald.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AnticColors.emeraldLine.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final b in _billingSnapshots)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              b.providerName,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                            _UsageSourcePill(
                              label: b.billingSource,
                              color: b.hasLiveAccountNumbers
                                  ? AnticColors.emerald
                                  : AnticColors.textSecondary,
                            ),
                            if (b.accountSpendUsd != null)
                              Text(
                                'Billed ${AiUsageService.formatCost(b.accountSpendUsd!)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AnticColors.heritageGold,
                                ),
                              ),
                            if (b.accountRemainingUsd != null)
                              Text(
                                'Balance ${b.currency} ${b.accountRemainingUsd!.toStringAsFixed(2)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AnticColors.emerald,
                                ),
                              ),
                            Text(
                              b.statusMessage,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            // Clean Period-Accurate 4-KPI Row (dynamically reflects selected period & model!)
            Builder(
              builder: (_) {
                final periodLbl = _activePeriodLabel();
                final avgReq = s.cloudRequests > 0
                    ? s.cloudActualCostUsd / s.cloudRequests
                    : 0.0;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: tileW,
                      child: UsageMetricTile(
                        label: 'Period Spend',
                        value: AiUsageService.formatCost(s.cloudActualCostUsd),
                        subtitle: '$periodLbl · Paid third-party',
                        accent: AnticColors.heritageGold,
                      ),
                    ),
                    SizedBox(
                      width: tileW,
                      child: UsageMetricTile(
                        label: 'Requests',
                        value: formatCompactCount(s.cloudRequests),
                        subtitle: s.cloudRequests > 0
                            ? 'Avg ${AiUsageService.formatCost(avgReq)} / req'
                            : 'In $periodLbl',
                        accent: AnticColors.emerald,
                      ),
                    ),
                    SizedBox(
                      width: tileW,
                      child: UsageMetricTile(
                        label: 'Remaining Budget',
                        value: budgetVal,
                        subtitle: budgetSub,
                        accent: (s.remainingBudgetUsd != null &&
                                s.remainingBudgetUsd! <= 0)
                            ? AnticColors.danger
                            : AnticColors.emerald,
                      ),
                    ),
                    SizedBox(
                      width: tileW,
                      child: UsageMetricTile(
                        label: 'Tokens (In / Out)',
                        value:
                            '${AiUsageService.formatTokens(s.totalInputTokens)} / ${AiUsageService.formatTokens(s.totalOutputTokens)}',
                        subtitle:
                            'Cached ${AiUsageService.formatTokens(s.totalCachedTokens)} · Reason ${AiUsageService.formatTokens(s.totalReasoningTokens)}',
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            UsageMiniBarChart(
              title: 'Spending Trend (${_activePeriodLabel()})',
              points: s.dailySpendSeries,
              barColor: AnticColors.heritageGold,
              height: 128,
            ),
            const SizedBox(height: 12),
            // Minimal Segmented Breakdown Switcher (zero visual bloat)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _ModelFilterPill(
                  label: 'Models & Providers',
                  selected: _breakdownTab == 0,
                  onTap: () => setState(() => _breakdownTab = 0),
                ),
                _ModelFilterPill(
                  label: 'Agents & Tasks',
                  selected: _breakdownTab == 1,
                  onTap: () => setState(() => _breakdownTab = 1),
                ),
                _ModelFilterPill(
                  label: 'Limits (${formatCompactCount(_budgets.length)})',
                  selected: _breakdownTab == 2,
                  onTap: () => setState(() => _breakdownTab = 2),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_breakdownTab == 0)
              pair(
                UsageBreakdownCard(
                  title: 'Spending by Provider',
                  rows: s.byProvider,
                  emptyText: 'No paid provider spend in this range.',
                ),
                UsageBreakdownCard(
                  title: 'Spending by Model',
                  rows: s.byModel,
                  emptyText: 'No paid model spend in this range.',
                ),
              )
            else if (_breakdownTab == 1)
              pair(
                UsageBreakdownCard(
                  title: 'Spending by Agent',
                  rows: s.byAgent,
                  emptyText: 'No paid agent spend in this range.',
                ),
                UsageBreakdownCard(
                  title: 'Most Expensive Tasks',
                  rows: s.mostExpensiveTasks,
                  emptyText: 'No paid tasks in this range.',
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Spending Limits (Backend Enforced)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                        AnticButton(
                          key: const ValueKey('global-usage-add-budget-btn'),
                          label: 'Add Budget',
                          icon: Icons.add_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: () => _openBudgetDialog(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_budgets.isEmpty)
                      Text(
                        'No spending limits set. Add Global, Model, Agent, or Task caps.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AnticColors.textMuted,
                        ),
                      )
                    else
                      for (final b in _budgets)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${b.scope.label} (${b.targetLabel}) · ${b.period.label} ≤ ${AiUsageService.formatCost(b.limitUsd)} · ${b.policy.label}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AnticColors.textSecondary,
                                  ),
                                ),
                              ),
                              Switch(
                                value: b.enabled,
                                onChanged: (v) async {
                                  await ref
                                      .read(usageRepositoryProvider)
                                      .saveBudgetRule(
                                        b.copyWith(
                                          enabled: v,
                                          updatedAt: DateTime.now(),
                                        ),
                                      );
                                  ref
                                      .read(usageRefreshTickProvider.notifier)
                                      .bump();
                                  await _load();
                                },
                              ),
                              IconButton(
                                tooltip: 'Delete rule',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 15,
                                  color: AnticColors.danger,
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(usageRepositoryProvider)
                                      .deleteBudgetRule(b.id);
                                  ref
                                      .read(usageRefreshTickProvider.notifier)
                                      .bump();
                                  await _load();
                                },
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            InkWell(
              key: const ValueKey('usage-history-accordion-toggle'),
              borderRadius: BorderRadius.circular(8),
              onTap: () =>
                  setState(() => _showHistoryAccordion = !_showHistoryAccordion),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 14,
                      color: AnticColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Request History (${formatCompactCount(_historyItems.length)}${_hasMoreHistory ? '+' : ''})',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      _showHistoryAccordion ? 'Hide' : 'Show log',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showHistoryAccordion
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: AnticColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ModelFilterPill extends StatelessWidget {
  const _ModelFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accent,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final c = accent ?? AnticColors.emerald;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AnticRadii.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
        decoration: BoxDecoration(
          color: selected
              ? c.withValues(alpha: 0.16)
              : AnticColors.surfaceInput,
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          border: Border.all(
            color: selected ? c : AnticColors.hairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? c : AnticColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Opens a sleek compact inline popup dialog for selecting a custom date range
/// (never launches Flutter's full-screen date picker route).
Future<UsageDateRange?> showCompactUsageDateRangePopup(
  BuildContext context, {
  required UsageDateRange initial,
}) {
  final now = DateTime.now();
  var startDate = DateTime(
    initial.start.year,
    initial.start.month,
    initial.start.day,
  );
  var endDate = DateTime(initial.end.year, initial.end.month, initial.end.day);
  if (endDate.isAfter(now)) {
    endDate = DateTime(now.year, now.month, now.day);
  }
  if (startDate.isAfter(endDate)) startDate = endDate;
  var editingStart = true;

  String fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  return showDialog<UsageDateRange>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) {
        AnticColors.of(ctx);
        return Dialog(
          key: const ValueKey('compact-date-range-popup'),
          backgroundColor: AnticColors.obsidian,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AnticColors.emeraldLine),
          ),
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.date_range_rounded,
                        size: 16,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Custom Date Range',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _ModelFilterPill(
                          label: 'From: ${fmt(startDate)}',
                          selected: editingStart,
                          onTap: () => setDlg(() => editingStart = true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _ModelFilterPill(
                          label: 'To: ${fmt(endDate)}',
                          selected: !editingStart,
                          onTap: () => setDlg(() => editingStart = false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 290,
                    child: CalendarDatePicker(
                      key: ValueKey('cal-${editingStart ? 'start' : 'end'}'),
                      initialDate: editingStart ? startDate : endDate,
                      firstDate: DateTime(2024, 1, 1),
                      lastDate: DateTime(now.year, now.month, now.day),
                      onDateChanged: (picked) {
                        setDlg(() {
                          if (editingStart) {
                            startDate = picked;
                            if (startDate.isAfter(endDate)) endDate = startDate;
                            editingStart = false;
                          } else {
                            endDate = picked;
                            if (endDate.isBefore(startDate)) startDate = endDate;
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Cancel'),
                      ),
                      AnticButton(
                        key: const ValueKey('compact-date-range-apply'),
                        label: 'Apply',
                        onPressed: () => Navigator.of(ctx).pop(
                          UsageDateRange(
                            start: startDate,
                            end: DateTime(
                              endDate.year,
                              endDate.month,
                              endDate.day,
                              23,
                              59,
                              59,
                            ),
                            preset: UsageDatePreset.custom,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Compact dropdown date range selector (Today, 7d, 30d, Current Month,
/// Previous Month, Custom popup) — keeps modals clean and uncluttered.
class UsageDateFilterBar extends StatelessWidget {
  const UsageDateFilterBar({
    super.key,
    required this.selected,
    required this.range,
    required this.onSelect,
  });

  final UsageDatePreset selected;
  final UsageDateRange range;
  final ValueChanged<UsageDatePreset> onSelect;

  String _displayLabel() {
    if (selected == UsageDatePreset.custom) {
      String fmt(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return '${fmt(range.start)} → ${fmt(range.end)}';
    }
    return selected.label;
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Semantics(
      container: true,
      button: true,
      label: 'Select date range period ${_displayLabel()}',
      child: Tooltip(
        message: 'Select date range period',
        child: PopupMenuButton<UsageDatePreset>(
        key: const ValueKey('usage-date-dropdown'),
        tooltip: '',
        color: AnticColors.obsidian,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AnticColors.emeraldLine),
        ),
        onSelected: onSelect,
        itemBuilder: (_) => [
          for (final p in UsageDatePreset.values)
            PopupMenuItem<UsageDatePreset>(
              key: ValueKey('usage-filter-${p.wireName}'),
              value: p,
              child: Row(
                children: [
                  Icon(
                    selected == p
                        ? Icons.check_rounded
                        : (p == UsageDatePreset.custom
                              ? Icons.date_range_rounded
                              : Icons.calendar_today_outlined),
                    size: 14,
                    color: selected == p
                        ? AnticColors.emerald
                        : AnticColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    p == UsageDatePreset.custom ? 'Custom Range…' : p.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          selected == p ? FontWeight.w600 : FontWeight.w400,
                      color: selected == p
                          ? AnticColors.emerald
                          : AnticColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AnticColors.emerald.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AnticColors.emerald),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 13,
                color: AnticColors.emerald,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  _displayLabel(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.emerald,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 15,
                color: AnticColors.emerald,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class UsageMetricTile extends StatelessWidget {
  const UsageMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.accent,
  });

  final String label;
  final String value;
  final String? subtitle;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: AnticColors.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: accent ?? AnticColors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: AnticColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pro-Max minimal responsive bar chart for daily paid API spend (capped bar
/// width with gradient fill, subtle Y-axis reference scale, and clean empty state
/// — never stretches a 1-day bar into a full-width rectangle).
class UsageMiniBarChart extends StatelessWidget {
  const UsageMiniBarChart({
    super.key,
    required this.title,
    required this.points,
    required this.barColor,
    this.height = 128,
  });

  final String title;
  final List<UsageChartPoint> points;
  final Color barColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final useCost = points.any((p) => p.costUsd > 0);
    final maxVal = points.fold<double>(
      0.0,
      (m, p) => math.max(m, useCost ? p.costUsd : p.tokens.toDouble()),
    );
    final visible = points.length > 20
        ? points.sublist(points.length - 20)
        : points;
    final topAxisLabel = useCost
        ? AiUsageService.formatCost(maxVal)
        : AiUsageService.formatTokens(maxVal.round());
    final midAxisLabel = useCost
        ? AiUsageService.formatCost(maxVal / 2)
        : AiUsageService.formatTokens((maxVal / 2).round());

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
              ),
              Text(
                useCost ? 'Provider USD' : 'Provider Tokens',
                style: TextStyle(fontSize: 10, color: AnticColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (visible.isEmpty)
            SizedBox(
              height: height - 34,
              child: Center(
                child: Text(
                  'No paid third-party spend recorded in this period — local & self-hosted models cost \$0.00.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
                ),
              ),
            )
          else
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Crisp Y-axis reference scale
                  SizedBox(
                    width: 48,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 18, right: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            topAxisLabel,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9,
                              color: AnticColors.textMuted,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            midAxisLabel,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9,
                              color: AnticColors.textMuted.withValues(alpha: 0.7),
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            useCost ? r'$0' : '0',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 9,
                              color: AnticColors.textMuted.withValues(alpha: 0.7),
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        // Subtle horizontal hairline gridlines
                        Positioned.fill(
                          bottom: 18,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Divider(
                                height: 1,
                                color: AnticColors.hairline.withValues(alpha: 0.55),
                              ),
                              Divider(
                                height: 1,
                                color: AnticColors.hairline.withValues(alpha: 0.35),
                              ),
                              Divider(
                                height: 1,
                                color: AnticColors.hairline.withValues(alpha: 0.75),
                              ),
                            ],
                          ),
                        ),
                        // Slim capped-width rounded gradient bars
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: visible.length <= 5
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.spaceBetween,
                          children: [
                            for (final pt in visible)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 3),
                                  child: Tooltip(
                                    message:
                                        '${pt.label}\n${AiUsageService.formatCost(pt.costUsd)} · ${pt.requests} req · ${AiUsageService.formatTokens(pt.tokens)} tok',
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Expanded(
                                          child: Align(
                                            alignment: Alignment.bottomCenter,
                                            child: FractionallySizedBox(
                                              heightFactor: maxVal <= 0
                                                  ? 0.08
                                                  : ((useCost
                                                              ? pt.costUsd
                                                              : pt.tokens
                                                                    .toDouble()) /
                                                          maxVal)
                                                      .clamp(0.08, 1.0),
                                              child: ConstrainedBox(
                                                constraints: const BoxConstraints(
                                                  maxWidth: 24,
                                                  minWidth: 6,
                                                ),
                                                child: Container(
                                                  width: double.infinity,
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      begin: Alignment.topCenter,
                                                      end: Alignment.bottomCenter,
                                                      colors: [
                                                        barColor,
                                                        barColor.withValues(
                                                          alpha: 0.45,
                                                        ),
                                                      ],
                                                    ),
                                                    borderRadius:
                                                        const BorderRadius.vertical(
                                                          top: Radius.circular(5),
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          pt.label.length >= 10
                                              ? pt.label.substring(5)
                                              : pt.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.clip,
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: AnticColors.textMuted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class UsageBreakdownCard extends StatelessWidget {
  const UsageBreakdownCard({
    super.key,
    required this.title,
    required this.rows,
    this.emptyText = 'No usage recorded yet.',
  });

  final String title;
  final List<UsageBreakdownRow> rows;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final maxCost = rows.fold<double>(0.0, (m, r) => math.max(m, r.costUsd));
    final maxReqs = rows.fold<int>(0, (m, r) => math.max(m, r.requests));

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AnticColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            Text(
              emptyText,
              style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
            )
          else
            for (final r in rows.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.sublabel.isEmpty
                                ? r.label
                                : '${r.label} · ${r.sublabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${formatCompactCount(r.requests)} req · ${AiUsageService.formatTokens(r.totalTokens)} · ${AiUsageService.formatCost(r.costUsd)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.emerald,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        minHeight: 4,
                        value: maxCost > 0
                            ? (r.costUsd / maxCost).clamp(0.05, 1.0)
                            : (maxReqs > 0
                                  ? (r.requests / maxReqs).clamp(0.05, 1.0)
                                  : 0.0),
                        backgroundColor: AnticColors.hairline,
                        valueColor: AlwaysStoppedAnimation(AnticColors.emerald),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
