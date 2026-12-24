import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/chat/change_diff_engine.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../domain/playground/playground_tools.dart';
import 'rich_message_renderer.dart';

export '../../../application/chat/change_diff_engine.dart';

/// Callback fired when the user clicks an edited file row or the "View changes"
/// button inside a chat turn so the host opens the dockable right-side Diff Viewer.
typedef AnticOpenDiffCallback = void Function(
  List<AnticChangeDiff> diffs, {
  String? focusedDiffId,
});

/// Single DRY widget shared identically by **Model Playground Agentic Mode**
/// and **Agent Studio Chat** rendering true Antigravity-style chronological
/// interleaved phases:
///   `Thought for Xs v` -> `[step 1 actions/edits]` -> `Thought for Ys v` -> `[step 2 actions/edits]`
/// with optional inline Plan Checklist (`showPlanCard`) and Modified Changes
/// summary card (`showChangesCard`).
class AnticTurnActivityBlock extends StatelessWidget {
  const AnticTurnActivityBlock({
    super.key,
    required this.records,
    this.isLive = false,
    this.onOpenDiff,
    this.showPlanCard = true,
    this.showChangesCard = true,
  });

  final List<PlaygroundToolExecutionRecord> records;
  final bool isLive;
  final AnticOpenDiffCallback? onOpenDiff;
  final bool showPlanCard;
  final bool showChangesCard;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (records.isEmpty) return const SizedBox.shrink();

    final planSteps = AnticChangeDiffEngine.extractLatestPlan(records);
    final diffs = AnticChangeDiffEngine.extractDiffs(records);

    // Build chronological segments: interleaved `_thinking_phase` accordions
    // and compact tool-activity feeds in exact execution order.
    final segments = <Widget>[];
    final currentBatch = <PlaygroundToolExecutionRecord>[];
    void flushBatch() {
      if (currentBatch.isEmpty) return;
      final batch = List<PlaygroundToolExecutionRecord>.unmodifiable(
        currentBatch,
      );
      currentBatch.clear();
      segments.add(
        _AnticCompactActivityFeed(
          records: batch,
          allDiffs: diffs,
          isLive: isLive,
          onOpenDiff: onOpenDiff,
        ),
      );
    }

    for (final rec in records) {
      if (rec.toolName == 'update_plan') continue;
      if (rec.toolName == '_thinking_phase') {
        flushBatch();
        final thought = rec.output.trim();
        if (thought.isNotEmpty) {
          final secs = (rec.arguments['elapsedSeconds'] as num?)?.toInt() ??
              (rec.durationMs > 0 ? (rec.durationMs / 1000).round().clamp(1, 86400) : null);
          segments.add(
            AnticThinkingAccordion(
              key: ValueKey('phase-${rec.id}'),
              thinkingText: thought,
              isStreaming: false,
              elapsedSeconds: secs,
            ),
          );
        }
      } else {
        currentBatch.add(rec);
      }
    }
    flushBatch();

    if (segments.isEmpty &&
        (!showPlanCard || planSteps.isEmpty) &&
        (!showChangesCard || diffs.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          segments[i],
        ],
        if (showChangesCard && diffs.isNotEmpty) ...[
          if (segments.isNotEmpty) const SizedBox(height: 8),
          AnticModifiedChangesCard(
            diffs: diffs,
            onOpenDiff: onOpenDiff,
          ),
        ],
        if (showPlanCard && planSteps.isNotEmpty) ...[
          if (segments.isNotEmpty || (showChangesCard && diffs.isNotEmpty))
            const SizedBox(height: 8),
          AnticPlanChecklistCard(steps: planSteps),
        ],
      ],
    );
  }
}

/// Antigravity-style collapsible live plan checklist card (pinned cleanly above
/// the composer while active, or compact inside finished turns).
class AnticPlanChecklistCard extends StatefulWidget {
  const AnticPlanChecklistCard({
    super.key,
    required this.steps,
    this.initiallyExpanded = true,
  });

  final List<AnticPlanStep> steps;
  final bool initiallyExpanded;

  @override
  State<AnticPlanChecklistCard> createState() => _AnticPlanChecklistCardState();
}

class _AnticPlanChecklistCardState extends State<AnticPlanChecklistCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final doneCount = widget.steps.where((s) {
      final st = s.status.toLowerCase();
      return st == 'done' || st == 'completed';
    }).length;
    final activeStep = widget.steps.where((s) {
      final st = s.status.toLowerCase();
      return st == 'in_progress' || st == 'running';
    }).firstOrNull;

    return Container(
      key: const ValueKey('antic-plan-checklist'),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectionContainer.disabled(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    if (activeStep != null)
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: AnticColors.emerald,
                        ),
                      )
                    else
                      Icon(
                        doneCount == widget.steps.length
                            ? Icons.check_circle_outline_rounded
                            : Icons.checklist_rounded,
                        size: 14,
                        color: AnticColors.emerald,
                      ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        activeStep != null && !_expanded
                            ? activeStep.title
                            : 'Plan · $doneCount/${widget.steps.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_up_rounded,
                      size: 16,
                      color: AnticColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < widget.steps.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      _buildStepRow(widget.steps[i]),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepRow(AnticPlanStep step) {
    final s = step.status.toLowerCase();
    final isDone = s == 'done' || s == 'completed';
    final isInProgress = s == 'in_progress' || s == 'running';
    final isFailed = s == 'failed' || s == 'error';

    final Widget icon;
    if (isDone) {
      icon = Icon(
        Icons.check_circle_outline_rounded,
        size: 15,
        color: AnticColors.emerald.withValues(alpha: 0.85),
      );
    } else if (isInProgress) {
      icon = SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AnticColors.emerald,
        ),
      );
    } else if (isFailed) {
      icon = Icon(
        Icons.error_outline_rounded,
        size: 15,
        color: AnticColors.danger,
      );
    } else {
      icon = Icon(
        Icons.radio_button_unchecked_rounded,
        size: 15,
        color: AnticColors.textMuted.withValues(alpha: 0.7),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: 18, child: Center(child: icon)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            step.title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isInProgress ? FontWeight.w600 : FontWeight.w400,
              color: isDone
                  ? AnticColors.textMuted
                  : (isFailed
                      ? AnticColors.danger
                      : (isInProgress
                          ? AnticColors.textPrimary
                          : AnticColors.textSecondary)),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnticCompactActivityFeed extends StatefulWidget {
  const _AnticCompactActivityFeed({
    required this.records,
    required this.allDiffs,
    required this.isLive,
    this.onOpenDiff,
  });

  final List<PlaygroundToolExecutionRecord> records;
  final List<AnticChangeDiff> allDiffs;
  final bool isLive;
  final AnticOpenDiffCallback? onOpenDiff;

  @override
  State<_AnticCompactActivityFeed> createState() =>
      _AnticCompactActivityFeedState();
}

class _AnticCompactActivityFeedState extends State<_AnticCompactActivityFeed> {
  final Set<String> _expandedIds = {};
  bool _collapsedAll = false;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final totalDiffs = widget.allDiffs.length;
    final totalAdded = widget.allDiffs.fold<int>(0, (s, d) => s + d.addedLines);
    final totalRemoved =
        widget.allDiffs.fold<int>(0, (s, d) => s + d.removedLines);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => setState(() => _collapsedAll = !_collapsedAll),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
            child: Row(
              children: [
                if (widget.isLive &&
                    widget.records.any(
                      (r) => r.status == ToolExecutionStatus.running,
                    )) ...[
                  SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: AnticColors.emerald,
                    ),
                  ),
                  const SizedBox(width: 7),
                ] else ...[
                  Icon(
                    Icons.terminal_rounded,
                    size: 13,
                    color: AnticColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  '${widget.records.length} action${widget.records.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AnticColors.textSecondary,
                  ),
                ),
                if (totalDiffs > 0) ...[
                  const SizedBox(width: 8),
                  _DiffCountBadge(added: totalAdded, removed: totalRemoved),
                ],
                const SizedBox(width: 4),
                Icon(
                  _collapsedAll
                      ? Icons.chevron_right_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 15,
                  color: AnticColors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (!_collapsedAll) ...[
          const SizedBox(height: 2),
          for (final rec in widget.records) _buildRow(rec),
        ],
      ],
    );
  }

  Widget _buildRow(PlaygroundToolExecutionRecord rec) {
    final diff = rec.diff;
    final expanded = _expandedIds.contains(rec.id);
    final isRunning = rec.status == ToolExecutionStatus.running;
    final isError = rec.status == ToolExecutionStatus.failed ||
        rec.status == ToolExecutionStatus.denied;

    final String verb;
    final String subject;
    if (diff != null) {
      verb = 'Edited';
      subject = diff.title;
    } else if (rec.toolName == 'antic_discover_platform') {
      verb = 'Analyzed';
      subject = 'ANTIC platform state';
    } else if (rec.toolName == 'read_file' || rec.toolName == 'search_files') {
      verb = 'Analyzed';
      subject = rec.arguments['path']?.toString() ??
          rec.arguments['query']?.toString() ??
          rec.toolName;
    } else if (rec.toolName == 'run_command' ||
        rec.toolName == 'run_tests' ||
        rec.toolName == 'run_build') {
      verb = 'Ran';
      subject = rec.arguments['command']?.toString() ?? rec.toolName;
    } else {
      final act = rec.arguments['action']?.toString();
      verb = isRunning ? 'Running' : 'Called';
      subject = act != null && act.isNotEmpty
          ? '${rec.toolName} ($act)'
          : rec.toolName;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              if (diff != null && widget.onOpenDiff != null) {
                widget.onOpenDiff!(widget.allDiffs, focusedDiffId: diff.id);
              } else {
                setState(() {
                  if (expanded) {
                    _expandedIds.remove(rec.id);
                  } else {
                    _expandedIds.add(rec.id);
                  }
                });
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
              child: Row(
                children: [
                  if (isRunning)
                    SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: AnticColors.emerald,
                      ),
                    )
                  else if (isError)
                    Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: AnticColors.danger,
                    )
                  else
                    Icon(
                      diff != null
                          ? Icons.description_outlined
                          : Icons.check_rounded,
                      size: 13,
                      color: diff != null
                          ? AnticColors.heritageGold
                          : AnticColors.emerald.withValues(alpha: 0.8),
                    ),
                  const SizedBox(width: 7),
                  Text(
                    verb,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AnticColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: isError
                            ? AnticColors.danger
                            : AnticColors.textPrimary,
                      ),
                    ),
                  ),
                  if (diff != null) ...[
                    const SizedBox(width: 8),
                    _DiffCountBadge(
                      added: diff.addedLines,
                      removed: diff.removedLines,
                    ),
                  ],
                  if (rec.durationMs > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      rec.durationMs >= 1000
                          ? '${(rec.durationMs / 1000).toStringAsFixed(1)}s'
                          : '${rec.durationMs}ms',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AnticColors.textMuted.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                  if (diff == null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.chevron_right_rounded,
                      size: 13,
                      color: AnticColors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              margin: const EdgeInsets.fromLTRB(22, 2, 4, 4),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AnticColors.surfaceInput,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AnticColors.hairline),
              ),
              child: Text(
                'Args: ${jsonEncode(rec.arguments)}\n'
                '${rec.output.length > 800 ? '${rec.output.substring(0, 800)}…' : rec.output}',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: AnticColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Codex/ChatGPT-style **Modified Changes Summary Card** rendered inside chat
/// whenever the agent edited files or ANTIC settings/entities.
class AnticModifiedChangesCard extends StatelessWidget {
  const AnticModifiedChangesCard({
    super.key,
    required this.diffs,
    this.onOpenDiff,
  });

  final List<AnticChangeDiff> diffs;
  final AnticOpenDiffCallback? onOpenDiff;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (diffs.isEmpty) return const SizedBox.shrink();

    final totalAdded = diffs.fold<int>(0, (s, d) => s + d.addedLines);
    final totalRemoved = diffs.fold<int>(0, (s, d) => s + d.removedLines);
    final noun = diffs.every((d) => d.kind == 'file')
        ? (diffs.length == 1 ? 'file modified' : 'files modified')
        : (diffs.length == 1 ? 'change modified' : 'changes modified');

    return Container(
      key: const ValueKey('antic-modified-changes-card'),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AnticColors.surfaceInput,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                  child: Icon(
                    Icons.difference_outlined,
                    size: 15,
                    color: AnticColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${diffs.length} $noun',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      _DiffCountBadge(
                        added: totalAdded,
                        removed: totalRemoved,
                      ),
                    ],
                  ),
                ),
                if (onOpenDiff != null)
                  SelectionContainer.disabled(
                    child: Semantics(
                      button: true,
                      label: 'View changes',
                      child: InkWell(
                        key: const ValueKey('antic-open-diff-viewer'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onOpenDiff!(diffs),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceInput,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AnticColors.emeraldLine),
                          ),
                          child: Text(
                            'View changes',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: AnticColors.hairline),
          for (var i = 0; i < diffs.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                color: AnticColors.hairline.withValues(alpha: 0.55),
              ),
            _ModifiedFileRow(
              diff: diffs[i],
              onTap: onOpenDiff == null
                  ? null
                  : () => onOpenDiff!(diffs, focusedDiffId: diffs[i].id),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModifiedFileRow extends StatelessWidget {
  const _ModifiedFileRow({
    required this.diff,
    this.onTap,
  });

  final AnticChangeDiff diff;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final path = diff.targetPath.replaceAll('\\', '/');
    final slashIdx = path.lastIndexOf('/');
    final dirPart = slashIdx >= 0 ? path.substring(0, slashIdx + 1) : '';
    final filePart = slashIdx >= 0 ? path.substring(slashIdx + 1) : path;

    return SelectionContainer.disabled(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
        child: Row(
          children: [
            Icon(
              _iconForDiff(diff),
              size: 14,
              color: _iconColorForDiff(diff),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    if (dirPart.isNotEmpty)
                      TextSpan(
                        text: dirPart,
                        style: TextStyle(
                          fontSize: 12,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    TextSpan(
                      text: filePart,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            _DiffCountBadge(
              added: diff.addedLines,
              removed: diff.removedLines,
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class _DiffCountBadge extends StatelessWidget {
  const _DiffCountBadge({
    required this.added,
    required this.removed,
  });

  final int added;
  final int removed;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '+$added',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
            color: AnticColors.emerald,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '-$removed',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
            color: AnticColors.danger,
          ),
        ),
      ],
    );
  }
}

IconData _iconForDiff(AnticChangeDiff d) => switch (d.kind) {
  'agent' => Icons.hub_outlined,
  'capability' => Icons.extension_outlined,
  'model' || 'provider' => Icons.memory_rounded,
  'workspace' => Icons.workspaces_outlined,
  'setting' => Icons.tune_rounded,
  _ => Icons.code_rounded,
};

Color _iconColorForDiff(AnticChangeDiff d) => switch (d.kind) {
  'agent' => AnticColors.emerald,
  'capability' => AnticColors.heritageGold,
  'model' || 'provider' => AnticColors.steelBright,
  'workspace' => AnticColors.softEmerald,
  'setting' => AnticColors.steel,
  _ => AnticColors.emerald,
};

// ─────────────────────────────────────────────────────────────────────────────
// DOCKABLE RIGHT-SIDE ANTIGRAVITY-STYLE VIRTUALIZED SPLIT DIFF VIEWER
// ─────────────────────────────────────────────────────────────────────────────

/// Responsive DRY split host placing any chat widget on the left and a
/// resizable, dockable Antigravity-styled Diff Viewer on the right (identical
/// to ChatGPT/Codex's right-docked Changes pane + Antigravity's VS Code inline
/// word-diff highlight & virtualized infinite scrolling).
class AnticChatWithDockableDiff extends StatefulWidget {
  const AnticChatWithDockableDiff({
    super.key,
    required this.child,
    required this.activeDiffs,
    this.focusedDiffId,
    required this.onCloseDiffs,
  });

  final Widget child;
  final List<AnticChangeDiff>? activeDiffs;
  final String? focusedDiffId;
  final VoidCallback onCloseDiffs;

  @override
  State<AnticChatWithDockableDiff> createState() =>
      _AnticChatWithDockableDiffState();
}

class _AnticChatWithDockableDiffState extends State<AnticChatWithDockableDiff> {
  double _diffFraction = 0.50;
  bool _maximized = false;
  final GlobalKey _rowKey = GlobalKey();
  final GlobalKey _chatSlotKey = GlobalKey();

  @override
  void didUpdateWidget(covariant AnticChatWithDockableDiff oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeDiffs == null || widget.activeDiffs!.isEmpty) {
      _maximized = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final diffs = widget.activeDiffs;
    final isOpen = diffs != null && diffs.isNotEmpty;

    // Always keep `widget.child` mounted in the exact same invariant tree slot
    // (`LayoutBuilder -> Stack -> Row -> Expanded -> KeyedSubtree`) whether
    // the Changes pane is closed, docked side-by-side, overlaid, or maximized,
    // so opening/closing diffs NEVER remounts the chat list or resets scroll.
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 680;
        final viewer = isOpen
            ? AnticDockableDiffViewer(
                diffs: diffs,
                focusedDiffId: widget.focusedDiffId,
                isMaximized: _maximized,
                onToggleMaximize: () =>
                    setState(() => _maximized = !_maximized),
                onClose: widget.onCloseDiffs,
              )
            : null;
        final maxDiffW = (box.maxWidth - 280.0).clamp(0.0, box.maxWidth);
        final minDiffW = maxDiffW < 300.0 ? maxDiffW : 300.0;
        final diffW = (box.maxWidth * _diffFraction).clamp(minDiffW, maxDiffW);

        return Stack(
          children: [
            Row(
              key: _rowKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: KeyedSubtree(
                    key: _chatSlotKey,
                    child: widget.child,
                  ),
                ),
                if (isOpen && wide && !_maximized) ...[
                  MouseRegion(
                    cursor: SystemMouseCursors.resizeColumn,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) {
                        final rb = _rowKey.currentContext?.findRenderObject()
                            as RenderBox?;
                        if (rb == null) return;
                        final local = rb.globalToLocal(d.globalPosition);
                        final frac =
                            ((box.maxWidth - local.dx) / box.maxWidth).clamp(
                              0.25,
                              0.78,
                            );
                        if ((_diffFraction - frac).abs() > 0.0005) {
                          setState(() => _diffFraction = frac);
                        }
                      },
                      child: Container(
                        width: 7,
                        color: Colors.transparent,
                        alignment: Alignment.center,
                        child: Container(
                          width: 1.5,
                          color: AnticColors.hairline,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: diffW, child: viewer!),
                ],
              ],
            ),
            if (isOpen && _maximized)
              Positioned.fill(
                child: Material(
                  color: AnticColors.obsidian,
                  child: viewer!,
                ),
              )
            else if (isOpen && !wide)
              Positioned.fill(
                child: Row(
                  children: [
                    if (box.maxWidth >= 460)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onCloseDiffs,
                        child: Container(
                          width: (box.maxWidth * 0.14).clamp(32.0, 96.0),
                          color: AnticColors.barrier,
                        ),
                      ),
                    Expanded(
                      child: Material(
                        color: AnticColors.obsidian,
                        elevation: 12,
                        child: viewer!,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

sealed class _VirtualDiffEntry {
  const _VirtualDiffEntry();
}

class _FileHeaderEntry extends _VirtualDiffEntry {
  const _FileHeaderEntry(this.diff);
  final AnticChangeDiff diff;
}

class _GapEntry extends _VirtualDiffEntry {
  const _GapEntry(this.diffId, this.section);
  final String diffId;
  final AnticDiffCollapsedSection section;
}

class _SplitRowEntry extends _VirtualDiffEntry {
  const _SplitRowEntry(this.diffId, this.row);
  final String diffId;
  final AnticSplitDiffRow row;
}

class _FileSpacerEntry extends _VirtualDiffEntry {
  const _FileSpacerEntry();
}

/// Antigravity / VS Code styled, fully **virtualized** (`ListView.builder`)
/// right-docked Diff Viewer with syntax highlighting, character-level inline
/// diff highlights, line-number +/- gutters, collapsible unmodified bands,
/// Split/Unified mode toggle, and native `PgUp`/`PgDn`/`Home`/`End` support.
class AnticDockableDiffViewer extends StatefulWidget {
  const AnticDockableDiffViewer({
    super.key,
    required this.diffs,
    this.focusedDiffId,
    this.isMaximized = false,
    this.onToggleMaximize,
    required this.onClose,
  });

  final List<AnticChangeDiff> diffs;
  final String? focusedDiffId;
  final bool isMaximized;
  final VoidCallback? onToggleMaximize;
  final VoidCallback onClose;

  @override
  State<AnticDockableDiffViewer> createState() =>
      _AnticDockableDiffViewerState();
}

class _AnticDockableDiffViewerState extends State<AnticDockableDiffViewer> {
  final ScrollController _scrollCtrl = ScrollController();
  final Set<String> _collapsedFileIds = {};
  final Set<String> _expandedGapKeys = {};
  bool _splitMode = true;

  // Cached computed sections per diff ID so scrolling never recomputes LCS.
  final Map<String, List<AnticDiffSection>> _sectionsCache = {};

  List<AnticDiffSection> _sectionsFor(AnticChangeDiff diff) =>
      _sectionsCache.putIfAbsent(
        diff.id,
        () => AnticChangeDiffEngine.computeSections(
          diff.beforeText,
          diff.afterText,
        ),
      );

  @override
  void initState() {
    super.initState();
    _scrollToFocusedIfNeeded();
  }

  @override
  void didUpdateWidget(covariant AnticDockableDiffViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.diffs != widget.diffs) {
      _sectionsCache.clear();
    }
    if (oldWidget.focusedDiffId != widget.focusedDiffId &&
        widget.focusedDiffId != null) {
      _collapsedFileIds.remove(widget.focusedDiffId);
      _scrollToFocusedIfNeeded();
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  List<_VirtualDiffEntry> _buildVirtualEntries() {
    final entries = <_VirtualDiffEntry>[];
    for (final diff in widget.diffs) {
      entries.add(_FileHeaderEntry(diff));
      if (!_collapsedFileIds.contains(diff.id)) {
        final sections = _sectionsFor(diff);
        for (final sec in sections) {
          switch (sec) {
            case AnticDiffCollapsedSection():
              final gapKey = '${diff.id}:${sec.id}';
              if (_expandedGapKeys.contains(gapKey)) {
                for (final r in sec.rows) {
                  entries.add(_SplitRowEntry(diff.id, r));
                }
              } else {
                entries.add(_GapEntry(diff.id, sec));
              }
            case AnticDiffHunkSection():
              for (final r in sec.rows) {
                entries.add(_SplitRowEntry(diff.id, r));
              }
          }
        }
      }
      entries.add(const _FileSpacerEntry());
    }
    return entries;
  }

  void _scrollToFocusedIfNeeded() {
    final focusId = widget.focusedDiffId;
    if (focusId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final entries = _buildVirtualEntries();
      final idx = entries.indexWhere(
        (e) => e is _FileHeaderEntry && e.diff.id == focusId,
      );
      if (idx > 0) {
        final est = (idx * 24.0).clamp(
          0.0,
          _scrollCtrl.position.maxScrollExtent,
        );
        _scrollCtrl.jumpTo(est);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final entries = _buildVirtualEntries();
    final totalAdded = widget.diffs.fold<int>(0, (s, d) => s + d.addedLines);
    final totalRemoved = widget.diffs.fold<int>(0, (s, d) => s + d.removedLines);
    final allCollapsed =
        widget.diffs.isNotEmpty && _collapsedFileIds.length == widget.diffs.length;

    return Container(
      key: const ValueKey('antic-dockable-diff-viewer'),
      color: AnticColors.canvasBlack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Dock Tab Bar (matching ChatGPT/Codex Changes tab)
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AnticColors.obsidian,
              border: Border(
                bottom: BorderSide(color: AnticColors.hairline),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.surfaceRaised,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.difference_outlined,
                        size: 13.5,
                        color: AnticColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Changes',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Close Changes pane',
                        child: SelectionContainer.disabled(
                          child: InkWell(
                            key: const ValueKey('antic-diff-close'),
                            borderRadius: BorderRadius.circular(4),
                            onTap: widget.onClose,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.close_rounded,
                                size: 13.5,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Tooltip(
                  message: _splitMode
                      ? 'Switch to Unified diff'
                      : 'Switch to Side-by-Side Split diff',
                  child: IconButton(
                    key: const ValueKey('antic-diff-mode-toggle'),
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                    icon: Icon(
                      _splitMode
                          ? Icons.view_agenda_outlined
                          : Icons.view_column_outlined,
                      size: 16,
                      color: AnticColors.textSecondary,
                    ),
                    onPressed: () => setState(() => _splitMode = !_splitMode),
                  ),
                ),
                Tooltip(
                  message: allCollapsed ? 'Expand all files' : 'Collapse all files',
                  child: IconButton(
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                    icon: Icon(
                      allCollapsed
                          ? Icons.unfold_more_rounded
                          : Icons.unfold_less_rounded,
                      size: 16,
                      color: AnticColors.textSecondary,
                    ),
                    onPressed: () => setState(() {
                      if (allCollapsed) {
                        _collapsedFileIds.clear();
                      } else {
                        _collapsedFileIds.addAll(widget.diffs.map((d) => d.id));
                      }
                    }),
                  ),
                ),
                if (widget.onToggleMaximize != null)
                  Tooltip(
                    message: widget.isMaximized ? 'Restore split view' : 'Maximize diff pane',
                    child: IconButton(
                      key: const ValueKey('antic-diff-maximize'),
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                      icon: Icon(
                        widget.isMaximized
                            ? Icons.close_fullscreen_rounded
                            : Icons.open_in_full_rounded,
                        size: 15,
                        color: AnticColors.textSecondary,
                      ),
                      onPressed: widget.onToggleMaximize,
                    ),
                  ),
              ],
            ),
          ),

          // Sub-header totals bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AnticColors.surface,
              border: Border(
                bottom: BorderSide(color: AnticColors.hairline),
              ),
            ),
            child: Row(
              children: [
                Text(
                  '${widget.diffs.length} modified',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AnticColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                _DiffCountBadge(added: totalAdded, removed: totalRemoved),
                const Spacer(),
                Text(
                  _splitMode ? 'Split' : 'Unified',
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.textMuted,
                  ),
                ),
              ],
            ),
          ),

          // Virtualized Infinite-Scroll Diff Body (never loads all lines into RAM)
          Expanded(
            child: LayoutBuilder(
              builder: (context, paneBox) {
                final effectiveSplit = _splitMode && paneBox.maxWidth >= 520;
                return AnticKeyboardScrollScope(
                  controller: _scrollCtrl,
                  builder: (context, ctrl) => SelectionArea(
                    child: ListView.builder(
                      controller: ctrl,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      scrollCacheExtent: const ScrollCacheExtent.pixels(320),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return switch (entry) {
                          _FileHeaderEntry() => _buildFileHeader(entry.diff),
                          _GapEntry() => _buildCollapsedGap(
                              entry.diffId,
                              entry.section,
                            ),
                          _SplitRowEntry() => effectiveSplit
                              ? _AntigravitySplitDiffRow(row: entry.row)
                              : _AntigravityUnifiedDiffRow(row: entry.row),
                          _FileSpacerEntry() => const SizedBox(height: 10),
                        };
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileHeader(AnticChangeDiff diff) {
    final collapsed = _collapsedFileIds.contains(diff.id);
    final path = diff.targetPath.replaceAll('\\', '/');
    final slashIdx = path.lastIndexOf('/');
    final dirPart = slashIdx >= 0 ? path.substring(0, slashIdx + 1) : '';
    final filePart = slashIdx >= 0 ? path.substring(slashIdx + 1) : path;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.vertical(
          top: const Radius.circular(8),
          bottom: collapsed ? const Radius.circular(8) : Radius.zero,
        ),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: InkWell(
        onTap: () => setState(() {
          if (collapsed) {
            _collapsedFileIds.remove(diff.id);
          } else {
            _collapsedFileIds.add(diff.id);
          }
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Icon(
                collapsed
                    ? Icons.chevron_right_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: AnticColors.textMuted,
              ),
              const SizedBox(width: 4),
              Icon(
                _iconForDiff(diff),
                size: 14,
                color: _iconColorForDiff(diff),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (dirPart.isNotEmpty)
                        TextSpan(
                          text: dirPart,
                          style: TextStyle(
                            fontSize: 12,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      TextSpan(
                        text: filePart,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              _DiffCountBadge(
                added: diff.addedLines,
                removed: diff.removedLines,
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Copy updated content',
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => Clipboard.setData(
                    ClipboardData(text: diff.afterText),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.copy_rounded,
                      size: 13,
                      color: AnticColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCollapsedGap(String diffId, AnticDiffCollapsedSection sec) {
    final gapKey = '$diffId:${sec.id}';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        border: Border.symmetric(
          vertical: BorderSide(color: AnticColors.hairline),
          horizontal: BorderSide(
            color: AnticColors.hairline.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: InkWell(
        onTap: () => setState(() => _expandedGapKeys.add(gapKey)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Icon(
                Icons.unfold_more_rounded,
                size: 13,
                color: AnticColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                '${sec.lineCount} unmodified lines',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: AnticColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Antigravity-styled side-by-side split diff row with line-number +/- gutters,
/// word-level inline highlights, dynamic theme syntax coloring, and diagonal
/// stripe filler for opposite empty rows.
class _AntigravitySplitDiffRow extends StatelessWidget {
  const _AntigravitySplitDiffRow({required this.row});

  final AnticSplitDiffRow row;

  static Color get delRowBg =>
      AnticColors.danger.withValues(alpha: AnticColors.isDark ? 0.16 : 0.11);
  static Color get delWordBg =>
      AnticColors.danger.withValues(alpha: AnticColors.isDark ? 0.36 : 0.25);
  static Color get addRowBg =>
      AnticColors.emerald.withValues(alpha: AnticColors.isDark ? 0.15 : 0.11);
  static Color get addWordBg =>
      AnticColors.emerald.withValues(alpha: AnticColors.isDark ? 0.34 : 0.24);

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final bothModified = row.oldKind == AnticDiffLineKind.removed &&
        row.newKind == AnticDiffLineKind.added;
    final inlineSpan = bothModified
        ? AnticChangeDiffEngine.computeInlineChangeSpan(
            row.oldText,
            row.newText,
          )
        : null;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AnticColors.canvasBlack,
        border: Border.symmetric(
          vertical: BorderSide(color: AnticColors.hairline),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _buildHalf(
                lineNo: row.oldLineNo,
                text: row.oldText,
                kind: row.oldKind,
                highlightStart: inlineSpan?.oldStart,
                highlightEnd: inlineSpan?.oldEnd,
              ),
            ),
            Container(width: 1, color: AnticColors.hairline),
            Expanded(
              child: _buildHalf(
                lineNo: row.newLineNo,
                text: row.newText,
                kind: row.newKind,
                highlightStart: inlineSpan?.newStart,
                highlightEnd: inlineSpan?.newEnd,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHalf({
    required int? lineNo,
    required String text,
    required AnticDiffLineKind kind,
    int? highlightStart,
    int? highlightEnd,
  }) {
    if (kind == AnticDiffLineKind.empty) {
      return CustomPaint(
        painter: _DiagonalStripePainter(
          bgColor: AnticColors.surfaceInput,
          stripeColor: AnticColors.hairline.withValues(alpha: 0.6),
        ),
        child: const SizedBox(height: 21),
      );
    }

    final isDel = kind == AnticDiffLineKind.removed;
    final isAdd = kind == AnticDiffLineKind.added;
    final bg = isDel
        ? delRowBg
        : (isAdd ? addRowBg : Colors.transparent);
    final wordBg = isDel ? delWordBg : (isAdd ? addWordBg : null);
    final sign = isDel ? '-' : (isAdd ? '+' : ' ');
    final gutterColor = isDel
        ? AnticColors.danger
        : (isAdd ? AnticColors.emerald : AnticColors.textMuted);

    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                lineNo != null ? '$lineNo$sign' : '',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: gutterColor,
                  height: 1.45,
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text.rich(
                _AnticCodeHighlighter.highlightLine(
                  text,
                  highlightStart: highlightStart,
                  highlightEnd: highlightEnd,
                  highlightBg: wordBg,
                ),
                softWrap: true,
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  color: AnticColors.textPrimary,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AntigravityUnifiedDiffRow extends StatelessWidget {
  const _AntigravityUnifiedDiffRow({required this.row});

  final AnticSplitDiffRow row;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final both = row.oldKind == AnticDiffLineKind.removed &&
        row.newKind == AnticDiffLineKind.added;
    if (both) {
      final span = AnticChangeDiffEngine.computeInlineChangeSpan(
        row.oldText,
        row.newText,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _singleLine(
            oldNo: row.oldLineNo,
            newNo: null,
            sign: '-',
            text: row.oldText,
            bg: _AntigravitySplitDiffRow.delRowBg,
            wordBg: _AntigravitySplitDiffRow.delWordBg,
            gutterColor: AnticColors.danger,
            hStart: span.oldStart,
            hEnd: span.oldEnd,
          ),
          _singleLine(
            oldNo: null,
            newNo: row.newLineNo,
            sign: '+',
            text: row.newText,
            bg: _AntigravitySplitDiffRow.addRowBg,
            wordBg: _AntigravitySplitDiffRow.addWordBg,
            gutterColor: AnticColors.emerald,
            hStart: span.newStart,
            hEnd: span.newEnd,
          ),
        ],
      );
    }

    if (row.oldKind == AnticDiffLineKind.removed) {
      return _singleLine(
        oldNo: row.oldLineNo,
        newNo: null,
        sign: '-',
        text: row.oldText,
        bg: _AntigravitySplitDiffRow.delRowBg,
        gutterColor: AnticColors.danger,
      );
    }
    if (row.newKind == AnticDiffLineKind.added) {
      return _singleLine(
        oldNo: null,
        newNo: row.newLineNo,
        sign: '+',
        text: row.newText,
        bg: _AntigravitySplitDiffRow.addRowBg,
        gutterColor: AnticColors.emerald,
      );
    }
    return _singleLine(
      oldNo: row.oldLineNo,
      newNo: row.newLineNo,
      sign: ' ',
      text: row.newText,
      bg: Colors.transparent,
      gutterColor: AnticColors.textMuted,
    );
  }

  Widget _singleLine({
    required int? oldNo,
    required int? newNo,
    required String sign,
    required String text,
    required Color bg,
    required Color gutterColor,
    Color? wordBg,
    int? hStart,
    int? hEnd,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: bg == Colors.transparent ? AnticColors.canvasBlack : bg,
        border: Border.symmetric(
          vertical: BorderSide(color: AnticColors.hairline),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Text(
              oldNo?.toString() ?? '',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: AnticColors.textMuted,
                height: 1.45,
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              newNo?.toString() ?? '',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: AnticColors.textMuted,
                height: 1.45,
              ),
            ),
          ),
          SizedBox(
            width: 18,
            child: Text(
              sign,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                color: gutterColor,
                height: 1.45,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text.rich(
                _AnticCodeHighlighter.highlightLine(
                  text,
                  highlightStart: hStart,
                  highlightEnd: hEnd,
                  highlightBg: wordBg,
                ),
                softWrap: true,
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: 'monospace',
                  color: AnticColors.textPrimary,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagonalStripePainter extends CustomPainter {
  const _DiagonalStripePainter({
    required this.bgColor,
    required this.stripeColor,
  });

  final Color bgColor;
  final Color stripeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = bgColor;
    canvas.drawRect(Offset.zero & size, bgPaint);
    final stripe = Paint()
      ..color = stripeColor
      ..strokeWidth = 1.0;
    const step = 10.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DiagonalStripePainter oldDelegate) =>
      oldDelegate.bgColor != bgColor || oldDelegate.stripeColor != stripeColor;
}

/// Fast zero-dependency dynamic-theme syntax highlighter supporting JSON, Dart,
/// JS/TS, Python, and config files — composited cleanly with inline diff spans.
abstract final class _AnticCodeHighlighter {
  static final RegExp _tokenRegex = RegExp(
    r'(//.*$)|("(?:\\.|[^"\\])*"\s*:)|("(?:\\.|[^"\\])*"|'
    r"'(?:\\.|[^'\\])*')"
    r'|\b(true|false|null|final|const|var|void|return|async|await|class|import|export|if|else|for|while|switch|case|try|catch|def|function|let)\b'
    r'|\b(\d+(?:\.\d+)?)\b',
  );

  static Color get _comment => AnticColors.textMuted;
  static Color get _key => AnticColors.softEmerald;
  static Color get _string => AnticColors.heritageGold;
  static Color get _keyword => AnticColors.emerald;
  static Color get _number => AnticColors.steelBright;
  static Color get _defaultText => AnticColors.textPrimary;

  static TextSpan highlightLine(
    String line, {
    int? highlightStart,
    int? highlightEnd,
    Color? highlightBg,
  }) {
    if (line.isEmpty) return const TextSpan(text: '');
    final hasWordHighlight = highlightBg != null &&
        highlightStart != null &&
        highlightEnd != null &&
        highlightEnd > highlightStart &&
        highlightStart < line.length;

    // Step 1: assign per-character syntax color.
    final colors = List<Color>.filled(line.length, _defaultText);
    for (final m in _tokenRegex.allMatches(line)) {
      Color c = _defaultText;
      if (m.group(1) != null) {
        c = _comment;
      } else if (m.group(2) != null) {
        c = _key;
      } else if (m.group(3) != null) {
        c = _string;
      } else if (m.group(4) != null) {
        c = _keyword;
      } else if (m.group(5) != null) {
        c = _number;
      }
      for (var i = m.start; i < m.end; i++) {
        colors[i] = c;
      }
    }

    // Step 2: coalesce adjacent characters sharing the same (color, highlighted) pair.
    final spans = <InlineSpan>[];
    var runStart = 0;
    Color runColor = colors[0];
    bool runHl = hasWordHighlight && 0 >= highlightStart && 0 < highlightEnd;

    void flush(int end) {
      spans.add(
        TextSpan(
          text: line.substring(runStart, end),
          style: TextStyle(
            color: runColor,
            backgroundColor: runHl ? highlightBg : null,
          ),
        ),
      );
    }

    for (var i = 1; i < line.length; i++) {
      final c = colors[i];
      final hl = hasWordHighlight && i >= highlightStart && i < highlightEnd;
      if (c != runColor || hl != runHl) {
        flush(i);
        runStart = i;
        runColor = c;
        runHl = hl;
      }
    }
    flush(line.length);
    return TextSpan(children: spans);
  }
}
