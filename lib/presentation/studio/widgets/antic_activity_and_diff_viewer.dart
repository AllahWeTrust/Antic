import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/chat/change_diff_engine.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/utils/antic_number_format.dart';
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
/// and **Agent Studio Chat** matching Antigravity IDE's exact 3-tier layout:
///   1. **Top level**: Inline **Plan Checklist Card** (attached cleanly right
///      above the work phase, same level as final prose & bottom diff bar)
///   2. **Work-Phase Accordion**: Expanded automatically while live
///      (`<Active step>  Xs v`) with a bounded inner scrollable timeline
///      beneath it, collapsing cleanly to a 1-line summary (`Explored, edited
///      files >`) once completed
///   3. **Embedded inside the scrollable work phase**: Chronological
///      `Thought for Xs >` accordions interleaved with `Analyzed / Edited / Ran`
///      rows.
class AnticTurnActivityBlock extends StatelessWidget {
  const AnticTurnActivityBlock({
    super.key,
    required this.records,
    this.isLive = false,
    this.onOpenDiff,
    this.showPlanCard = true,
    this.showChangesCard = true,
    this.liveTailWidget,
  });

  final List<PlaygroundToolExecutionRecord> records;
  final bool isLive;
  final AnticOpenDiffCallback? onOpenDiff;
  final bool showPlanCard;
  final bool showChangesCard;
  final Widget? liveTailWidget;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (records.isEmpty) return const SizedBox.shrink();

    final planSteps = AnticChangeDiffEngine.extractLatestPlan(records);
    final diffs = AnticChangeDiffEngine.extractDiffs(records);

    // Collect every chronological timeline entry (embedded `_thinking_phase`
    // accordions interleaved with tool/file/setting execution rows), skipping
    // raw `update_plan` calls because they render as the top-level Plan Card.
    final timelineItems = <PlaygroundToolExecutionRecord>[
      for (final rec in records)
        if (rec.toolName != 'update_plan' &&
            (rec.toolName != '_thinking_phase' || rec.output.trim().isNotEmpty))
          rec,
    ];

    if (timelineItems.isEmpty &&
        liveTailWidget == null &&
        (!showPlanCard || planSteps.isEmpty) &&
        (!showChangesCard || diffs.isEmpty)) {
      return const SizedBox.shrink();
    }

    // Active plan step title powers the live Work-Phase header while running.
    final activePlanStep = planSteps.where((s) {
      final st = s.status.toLowerCase();
      return st == 'in_progress' || st == 'running';
    }).firstOrNull;
    final hasWorkPhase = timelineItems.isNotEmpty || liveTailWidget != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showPlanCard && planSteps.isNotEmpty) ...[
          AnticPlanChecklistCard(steps: planSteps),
          if (hasWorkPhase) const SizedBox(height: 8),
        ],
        if (hasWorkPhase)
          _AnticWorkPhaseAccordion(
            key: ValueKey(
              isLive
                  ? 'work-phase-live'
                  : 'work-phase-${timelineItems.isNotEmpty ? timelineItems.first.id : 'done'}',
            ),
            records: timelineItems,
            allDiffs: diffs,
            isLive: isLive,
            focusTitle: isLive ? activePlanStep?.title : null,
            liveTailWidget: isLive ? liveTailWidget : null,
            onOpenDiff: onOpenDiff,
          ),
        if (showChangesCard && diffs.isNotEmpty) ...[
          if ((showPlanCard && planSteps.isNotEmpty) || hasWorkPhase)
            const SizedBox(height: 8),
          AnticModifiedChangesCard(
            diffs: diffs,
            onOpenDiff: onOpenDiff,
          ),
        ],
      ],
    );
  }
}

/// Antigravity-style 2×2 pulsing 4-dot matrix indicator for the active step
/// inside [AnticPlanChecklistCard].
class _AntigravityFourDotSpinner extends StatefulWidget {
  const _AntigravityFourDotSpinner({required this.color});

  final Color color;

  @override
  State<_AntigravityFourDotSpinner> createState() =>
      _AntigravityFourDotSpinnerState();
}

class _AntigravityFourDotSpinnerState extends State<_AntigravityFourDotSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) {
          double opacityFor(int idx) {
            final phase = (_ctrl.value - idx * 0.22) % 1.0;
            final dist = (phase < 0 ? phase + 1.0 : phase);
            return dist < 0.35
                ? (1.0 - dist * 1.4).clamp(0.32, 1.0)
                : 0.32;
          }

          Widget dot(int idx) => Container(
            width: 3.6,
            height: 3.6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: opacityFor(idx)),
            ),
          );

          return Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [dot(0), dot(1)],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [dot(3), dot(2)],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Antigravity-style scroll boundary lock: while scrolling inside a nested
/// accordion (`AnticPlanChecklistCard`, `_AnticWorkPhaseAccordion`, or
/// `AnticThinkingAccordion`), blocks wheel scroll chaining to the parent chat
/// even after reaching the top (`0.0`) or bottom (`maxScrollExtent`), until the
/// user nudges the mouse slightly (`>= 6px`). Keeps the user's focus anchored!
class AnticScrollLockTrap extends StatefulWidget {
  const AnticScrollLockTrap({
    super.key,
    required this.controller,
    required this.child,
  });

  final ScrollController controller;
  final Widget child;

  @override
  State<AnticScrollLockTrap> createState() => _AnticScrollLockTrapState();
}

class _AnticScrollLockTrapState extends State<AnticScrollLockTrap> {
  @override
  void dispose() {
    AnticWheelScrollArbiter.releaseIfOwner(widget.controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (e) => AnticWheelScrollArbiter.onPointerMoved(e.position),
      onPointerMove: (e) => AnticWheelScrollArbiter.onPointerMoved(e.position),
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;
        final dy = event.scrollDelta.dy;
        if (dy == 0) return;

        final ctrl = widget.controller;
        // Parent -> Child lock: if an ancestor scrollable already owns the
        // wheel and the cursor hasn't moved >= 14px, keep scrolling the parent
        // smoothly right past this nested box without snagging!
        final other = AnticWheelScrollArbiter.otherOwnerAt(ctrl, event.position);
        if (other != null) {
          GestureBinding.instance.pointerSignalResolver.register(event, (ev) {
            if (ev is! PointerScrollEvent || !other.hasClients) return;
            final cur = other.position;
            final target = (cur.pixels + ev.scrollDelta.dy).clamp(
              cur.minScrollExtent,
              cur.maxScrollExtent,
            );
            if ((target - cur.pixels).abs() > 0.01) {
              other.jumpTo(target);
            }
          });
          return;
        }

        if (!ctrl.hasClients) return;
        final pos = ctrl.position;
        if (pos.maxScrollExtent <= 0.5) return;

        final atTop = pos.pixels <= 0.5;
        final atBottom = pos.pixels >= pos.maxScrollExtent - 0.5;
        final canScrollInner = (dy < 0 && !atTop) || (dy > 0 && !atBottom);
        final isLocked = AnticWheelScrollArbiter.isOwner(ctrl);

        if (!canScrollInner && !isLocked) {
          // User moved >= 14px while sitting at the top/bottom edge:
          // allow this wheel gesture to scroll the parent chat naturally.
          return;
        }

        // Child -> Parent lock: hold ownership inside this nested box until
        // the cursor moves >= 14px.
        AnticWheelScrollArbiter.claim(ctrl, event.position);
        GestureBinding.instance.pointerSignalResolver.register(event, (ev) {
          if (ev is! PointerScrollEvent || !ctrl.hasClients) return;
          final cur = ctrl.position;
          final target = (cur.pixels + ev.scrollDelta.dy).clamp(
            0.0,
            cur.maxScrollExtent,
          );
          if ((target - cur.pixels).abs() > 0.01) {
            ctrl.jumpTo(target);
          }
        });
      },
      child: widget.child,
    );
  }
}

/// Clean Antigravity-style inline Plan Checklist card (no bulky extra title
/// chrome: accent-colored checkmarks on done steps, animated 2×2 4-dot spinner
/// + crisp high-contrast text on active steps, hollow circles on pending steps).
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
  final ScrollController _planScrollCtrl = ScrollController();

  @override
  void dispose() {
    _planScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (widget.steps.isEmpty) return const SizedBox.shrink();

    return Container(
      key: const ValueKey('antic-plan-checklist'),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: AnticHoverScrollbar(
          controller: _planScrollCtrl,
          child: SingleChildScrollView(
            controller: _planScrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: AnticScrollLockTrap(
            controller: _planScrollCtrl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.steps.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _buildStepRow(widget.steps[i]),
                ],
              ],
            ),
          ),
        ),
      ),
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
        size: 14.5,
        color: AnticColors.emerald,
      );
    } else if (isInProgress) {
      icon = _AntigravityFourDotSpinner(color: AnticColors.emerald);
    } else if (isFailed) {
      icon = Icon(
        Icons.error_outline_rounded,
        size: 14.5,
        color: AnticColors.danger,
      );
    } else {
      icon = Icon(
        Icons.radio_button_unchecked_rounded,
        size: 14.5,
        color: AnticColors.textMuted.withValues(alpha: 0.75),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: 18, child: Center(child: icon)),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            step.title,
            style: TextStyle(
              fontSize: 12.2,
              fontWeight: isInProgress ? FontWeight.w500 : FontWeight.w400,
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

class _AnticWorkPhaseAccordion extends StatefulWidget {
  const _AnticWorkPhaseAccordion({
    super.key,
    required this.records,
    required this.allDiffs,
    required this.isLive,
    this.focusTitle,
    this.liveTailWidget,
    this.onOpenDiff,
  });

  final List<PlaygroundToolExecutionRecord> records;
  final List<AnticChangeDiff> allDiffs;
  final bool isLive;
  final String? focusTitle;
  final Widget? liveTailWidget;
  final AnticOpenDiffCallback? onOpenDiff;

  @override
  State<_AnticWorkPhaseAccordion> createState() =>
      _AnticWorkPhaseAccordionState();
}

class _AnticWorkPhaseAccordionState extends State<_AnticWorkPhaseAccordion> {
  final Set<String> _expandedIds = {};
  final ScrollController _timelineScrollCtrl = ScrollController();
  bool? _userExpandedOverride;
  bool _followTail = true;
  bool _pointerDown = false;

  bool get _isExpanded => _userExpandedOverride ?? widget.isLive;

  @override
  void dispose() {
    _timelineScrollCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _AnticWorkPhaseAccordion oldWidget) {
    super.didUpdateWidget(oldWidget);
    // While live and expanded, auto-scroll the separate inner timeline ONLY
    // when the user hasn't scrolled up to read earlier steps.
    if (widget.isLive &&
        _isExpanded &&
        _followTail &&
        !_pointerDown &&
        widget.records.length > oldWidget.records.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !_followTail ||
            _pointerDown ||
            !_timelineScrollCtrl.hasClients) {
          return;
        }
        final pos = _timelineScrollCtrl.position;
        if (pos.maxScrollExtent > 0) {
          _timelineScrollCtrl.animateTo(
            pos.maxScrollExtent,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  /// Builds a concise Antigravity-style natural summary phrase for this work
  /// phase, e.g. `"Explored files, edited files"`, `"Updated configs"`,
  /// `"Explored, ran command"`, or the active plan step while running.
  String _buildSummaryLabel() {
    if (widget.isLive &&
        widget.focusTitle != null &&
        widget.focusTitle!.trim().isNotEmpty) {
      return widget.focusTitle!.trim();
    }
    var explored = 0;
    var editedFiles = 0;
    var updatedConfigs = 0;
    var ranCommands = 0;
    var delegated = 0;
    var other = 0;
    var thoughtPhases = 0;
    for (final r in widget.records) {
      final n = r.toolName;
      if (n == '_thinking_phase') {
        thoughtPhases++;
        continue;
      }
      if (r.diff != null) {
        if (r.diff!.kind == 'file') {
          editedFiles++;
        } else {
          updatedConfigs++;
        }
      } else if (n == 'read_file' ||
          n == 'search_files' ||
          n == 'list_workspace_files' ||
          n == 'antic_discover_platform' ||
          n == 'inspect_self_config' ||
          n == 'search_conversations' ||
          n == 'search_messages' ||
          n == 'analyze_conversation_history') {
        explored++;
      } else if (n == 'run_command' || n == 'run_tests' || n == 'run_build') {
        ranCommands++;
      } else if (n == 'delegate_to_agent') {
        delegated++;
      } else if (n.startsWith('antic_manage_')) {
        updatedConfigs++;
      } else {
        other++;
      }
    }
    final parts = <String>[];
    if (explored > 0) {
      parts.add(explored == 1 ? 'explored' : 'explored $explored items');
    }
    if (editedFiles > 0) {
      parts.add(editedFiles == 1 ? 'edited file' : 'edited files');
    }
    if (updatedConfigs > 0) {
      parts.add(updatedConfigs == 1 ? 'updated config' : 'updated configs');
    }
    if (ranCommands > 0) {
      parts.add(ranCommands == 1 ? 'ran command' : 'ran commands');
    }
    if (delegated > 0) {
      parts.add(delegated == 1 ? 'delegated task' : 'delegated tasks');
    }
    if (parts.isEmpty && other > 0) {
      parts.add(other == 1 ? 'ran 1 action' : 'ran $other actions');
    }
    if (parts.isEmpty && thoughtPhases > 0) {
      return thoughtPhases == 1 ? 'Thought process' : '$thoughtPhases thought phases';
    }
    if (parts.isEmpty) return 'Completed step';
    final joined = parts.join(', ');
    return joined[0].toUpperCase() + joined.substring(1);
  }

  String _formatPhaseDuration() {
    var totalSecs = 0;
    var ms = 0;
    for (final r in widget.records) {
      if (r.toolName == '_thinking_phase') {
        final s = (r.arguments['elapsedSeconds'] as num?)?.toInt();
        if (s != null && s > 0) {
          totalSecs += s;
        } else {
          ms += r.durationMs;
        }
      } else {
        ms += r.durationMs;
      }
    }
    final secs = totalSecs + (ms / 1000).round();
    if (secs <= 0) return '';
    if (secs < 60) return '${secs}s';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    return rem == 0 ? '${mins}m' : '${mins}m ${rem}s';
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final expanded = _isExpanded;
    final summary = _buildSummaryLabel();
    final durationStr = _formatPhaseDuration();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectionContainer.disabled(
          child: InkWell(
            key: const ValueKey('antic-work-phase-toggle'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _userExpandedOverride = !expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                  if (durationStr.isNotEmpty && widget.isLive) ...[
                    const SizedBox(width: 8),
                    Text(
                      durationStr,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textMuted.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.chevron_right_rounded,
                    size: 15,
                    color: AnticColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 4),
          // Separate bounded scrollable inner timeline beneath the Work-Phase
          // header holding embedded `Thought for Xs >` accordions + file/tool
          // rows chronologically (matching Antigravity IDE).
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _pointerDown = true,
              onPointerUp: (_) => _pointerDown = false,
              onPointerCancel: (_) => _pointerDown = false,
              onPointerSignal: (event) {
                if (event is! PointerScrollEvent) return;
                if (event.scrollDelta.dy < 0) {
                  _followTail = false;
                } else if (event.scrollDelta.dy > 0 &&
                    _timelineScrollCtrl.hasClients) {
                  final pos = _timelineScrollCtrl.position;
                  final projected = (pos.pixels + event.scrollDelta.dy)
                      .clamp(0.0, pos.maxScrollExtent);
                  if (pos.maxScrollExtent - projected <= 12) {
                    _followTail = true;
                  }
                }
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.depth != 0) return false;
                  final m = n.metrics;
                  if (n is UserScrollNotification) {
                    if (n.direction == ScrollDirection.forward) {
                      _followTail = false;
                    } else if (n.direction == ScrollDirection.reverse &&
                        m.maxScrollExtent > 0 &&
                        (m.maxScrollExtent - m.pixels) <= 12) {
                      _followTail = true;
                    }
                  } else if (n is ScrollUpdateNotification &&
                      n.dragDetails != null) {
                    final delta = n.scrollDelta ?? 0.0;
                    if (delta < 0) {
                      _followTail = false;
                    } else if (delta > 0 &&
                        m.maxScrollExtent > 0 &&
                        (m.maxScrollExtent - m.pixels) <= 12) {
                      _followTail = true;
                    }
                  }
                  return false;
                },
                child: AnticHoverScrollbar(
                  controller: _timelineScrollCtrl,
                  child: SingleChildScrollView(
                    controller: _timelineScrollCtrl,
                    padding: const EdgeInsets.only(left: 12, right: 4, bottom: 2),
                    child: AnticScrollLockTrap(
                      controller: _timelineScrollCtrl,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.records.length; i++) ...[
                            if (i > 0) const SizedBox(height: 3),
                            if (widget.records[i].toolName == '_thinking_phase')
                              _buildEmbeddedThinking(widget.records[i])
                            else
                              _buildRow(widget.records[i]),
                          ],
                          if (widget.liveTailWidget != null) ...[
                            if (widget.records.isNotEmpty)
                              const SizedBox(height: 4),
                            widget.liveTailWidget!,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmbeddedThinking(PlaygroundToolExecutionRecord rec) {
    final secs = (rec.arguments['elapsedSeconds'] as num?)?.toInt() ??
        (rec.durationMs > 0
            ? (rec.durationMs / 1000).round().clamp(1, 86400)
            : null);
    return AnticThinkingAccordion(
      key: ValueKey('phase-${rec.id}'),
      thinkingText: rec.output.trim(),
      isStreaming: false,
      elapsedSeconds: secs,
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
    } else if (rec.toolName == '_context_compacted') {
      verb = 'Compacted';
      subject = rec.arguments['summary']?.toString() ?? 'conversation context';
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

/// Antigravity-style compact 1-line collapsible **Modified Changes Bar**
/// (`1 file modified  +86 -64  >   [ View changes ]`) rendered cleanly at the
/// bottom of a turn whenever the agent edited files or ANTIC settings/entities.
class AnticModifiedChangesCard extends StatefulWidget {
  const AnticModifiedChangesCard({
    super.key,
    required this.diffs,
    this.onOpenDiff,
    this.initiallyExpanded = false,
  });

  final List<AnticChangeDiff> diffs;
  final AnticOpenDiffCallback? onOpenDiff;
  final bool initiallyExpanded;

  @override
  State<AnticModifiedChangesCard> createState() =>
      _AnticModifiedChangesCardState();
}

class _AnticModifiedChangesCardState extends State<AnticModifiedChangesCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    if (widget.diffs.isEmpty) return const SizedBox.shrink();

    final totalAdded = widget.diffs.fold<int>(0, (s, d) => s + d.addedLines);
    final totalRemoved =
        widget.diffs.fold<int>(0, (s, d) => s + d.removedLines);
    final noun = widget.diffs.every((d) => d.kind == 'file')
        ? (widget.diffs.length == 1 ? 'file modified' : 'files modified')
        : (widget.diffs.length == 1 ? 'change modified' : 'changes modified');

    return Container(
      key: const ValueKey('antic-modified-changes-card'),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectionContainer.disabled(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7.5),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                '${formatCompactCount(widget.diffs.length)} $noun',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _DiffCountBadge(
                              added: totalAdded,
                              removed: totalRemoved,
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              _expanded
                                  ? Icons.keyboard_arrow_down_rounded
                                  : Icons.chevron_right_rounded,
                              size: 15,
                              color: AnticColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (widget.onOpenDiff != null) ...[
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'View changes',
                      child: InkWell(
                        key: const ValueKey('antic-open-diff-viewer'),
                        borderRadius: BorderRadius.circular(7),
                        onTap: () => widget.onOpenDiff!(widget.diffs),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceInput,
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.difference_outlined,
                                size: 13,
                                color: AnticColors.textSecondary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'View changes',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: AnticColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: AnticColors.hairline),
            for (var i = 0; i < widget.diffs.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: AnticColors.hairline.withValues(alpha: 0.55),
                ),
              _ModifiedFileRow(
                diff: widget.diffs[i],
                onTap: widget.onOpenDiff == null
                    ? null
                    : () => widget.onOpenDiff!(
                          widget.diffs,
                          focusedDiffId: widget.diffs[i].id,
                        ),
              ),
            ],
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
          '+${formatCompactCount(added)}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
            color: AnticColors.emerald,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '-${formatCompactCount(removed)}',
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
  final GlobalKey _diffViewerKey = GlobalKey();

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
                key: _diffViewerKey,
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
      if (idx >= 0) {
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
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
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
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Changes',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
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
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: _splitMode
                      ? 'Switch to Unified diff'
                      : 'Switch to Side-by-Side Split diff',
                  child: IconButton(
                    key: const ValueKey('antic-diff-mode-toggle'),
                    constraints: const BoxConstraints(
                      minWidth: 26,
                      minHeight: 26,
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      _splitMode
                          ? Icons.view_agenda_outlined
                          : Icons.view_column_outlined,
                      size: 15,
                      color: AnticColors.textSecondary,
                    ),
                    onPressed: () => setState(() => _splitMode = !_splitMode),
                  ),
                ),
                Tooltip(
                  message: allCollapsed ? 'Expand all files' : 'Collapse all files',
                  child: IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 26,
                      minHeight: 26,
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      allCollapsed
                          ? Icons.unfold_more_rounded
                          : Icons.unfold_less_rounded,
                      size: 15,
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
                      constraints: const BoxConstraints(
                        minWidth: 26,
                        minHeight: 26,
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      icon: Icon(
                        widget.isMaximized
                            ? Icons.close_fullscreen_rounded
                            : Icons.open_in_full_rounded,
                        size: 14,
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
                Flexible(
                  child: Text(
                    '${formatCompactCount(widget.diffs.length)} modified',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _DiffCountBadge(added: totalAdded, removed: totalRemoved),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => setState(() => _splitMode = !_splitMode),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      _splitMode ? 'Split' : 'Unified',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AnticColors.textSecondary,
                      ),
                    ),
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
                  builder: (context, ctrl) => SelectionContainer.disabled(
                    child: SelectionArea(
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
                '${formatCompactCount(sec.lineCount)} unmodified lines',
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
