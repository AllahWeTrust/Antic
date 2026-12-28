import 'dart:math' as math;

import '../../domain/playground/playground_tools.dart';

enum AnticDiffLineKind { unchanged, removed, added, empty }

/// Single paired row for side-by-side (Split) AND Unified diff rendering.
class AnticSplitDiffRow {
  const AnticSplitDiffRow({
    this.oldLineNo,
    this.oldText = '',
    required this.oldKind,
    this.newLineNo,
    this.newText = '',
    required this.newKind,
  });

  final int? oldLineNo;
  final String oldText;
  final AnticDiffLineKind oldKind;
  final int? newLineNo;
  final String newText;
  final AnticDiffLineKind newKind;
}

/// Either a visible hunk of diff rows or a collapsible band of unmodified lines.
sealed class AnticDiffSection {
  const AnticDiffSection();
}

class AnticDiffHunkSection extends AnticDiffSection {
  const AnticDiffHunkSection(this.rows);
  final List<AnticSplitDiffRow> rows;
}

class AnticDiffCollapsedSection extends AnticDiffSection {
  const AnticDiffCollapsedSection({
    required this.id,
    required this.rows,
  });

  final String id;
  final List<AnticSplitDiffRow> rows;
  int get lineCount => rows.length;
}

/// Pure-Dart LCS line diff engine used identically for workspace file edits
/// and ANTIC live configuration/entity JSON diffs.
abstract final class AnticChangeDiffEngine {
  static List<String> _splitLines(String text) {
    if (text.isEmpty) return const [];
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    if (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  /// Computes exact `(+added, -removed)` line counts and returns an
  /// [AnticChangeDiff] snapshot.
  static AnticChangeDiff buildDiff({
    required String id,
    required String targetPath,
    required String title,
    required String kind,
    required String beforeText,
    required String afterText,
  }) {
    final ops = _computeOps(_splitLines(beforeText), _splitLines(afterText));
    var added = 0;
    var removed = 0;
    for (final op in ops) {
      if (op.kind == _OpKind.add) added++;
      if (op.kind == _OpKind.remove) removed++;
    }
    return AnticChangeDiff(
      id: id,
      targetPath: targetPath,
      title: title,
      kind: kind,
      beforeText: beforeText,
      afterText: afterText,
      addedLines: added,
      removedLines: removed,
    );
  }

  /// Computes paired side-by-side diff sections with collapsible unmodified
  /// context gaps (matching ChatGPT/Codex's `"N unmodified lines"` bands).
  static List<AnticDiffSection> computeSections(
    String beforeText,
    String afterText, {
    int contextLines = 3,
  }) {
    final oldLines = _splitLines(beforeText);
    final newLines = _splitLines(afterText);
    final ops = _computeOps(oldLines, newLines);

    // Pair consecutive remove/add runs into aligned side-by-side rows.
    final allRows = <AnticSplitDiffRow>[];
    var i = 0;
    var oldNo = 1;
    var newNo = 1;
    while (i < ops.length) {
      final op = ops[i];
      if (op.kind == _OpKind.equal) {
        allRows.add(
          AnticSplitDiffRow(
            oldLineNo: oldNo++,
            oldText: op.line,
            oldKind: AnticDiffLineKind.unchanged,
            newLineNo: newNo++,
            newText: op.line,
            newKind: AnticDiffLineKind.unchanged,
          ),
        );
        i++;
        continue;
      }
      final removed = <String>[];
      final added = <String>[];
      while (i < ops.length && ops[i].kind != _OpKind.equal) {
        if (ops[i].kind == _OpKind.remove) {
          removed.add(ops[i].line);
        } else {
          added.add(ops[i].line);
        }
        i++;
      }
      final pairs = math.max(removed.length, added.length);
      for (var k = 0; k < pairs; k++) {
        final hasOld = k < removed.length;
        final hasNew = k < added.length;
        allRows.add(
          AnticSplitDiffRow(
            oldLineNo: hasOld ? oldNo++ : null,
            oldText: hasOld ? removed[k] : '',
            oldKind: hasOld ? AnticDiffLineKind.removed : AnticDiffLineKind.empty,
            newLineNo: hasNew ? newNo++ : null,
            newText: hasNew ? added[k] : '',
            newKind: hasNew ? AnticDiffLineKind.added : AnticDiffLineKind.empty,
          ),
        );
      }
    }

    if (allRows.isEmpty) return const [];

    // Mark which rows are within `contextLines` of a changed row.
    final visible = List<bool>.filled(allRows.length, false);
    var anyChanged = false;
    for (var r = 0; r < allRows.length; r++) {
      final row = allRows[r];
      if (row.oldKind != AnticDiffLineKind.unchanged ||
          row.newKind != AnticDiffLineKind.unchanged) {
        anyChanged = true;
        final lo = math.max(0, r - contextLines);
        final hi = math.min(allRows.length - 1, r + contextLines);
        for (var k = lo; k <= hi; k++) {
          visible[k] = true;
        }
      }
    }
    if (!anyChanged) {
      return [AnticDiffHunkSection(allRows)];
    }

    final sections = <AnticDiffSection>[];
    var idx = 0;
    var gapCounter = 0;
    while (idx < allRows.length) {
      if (visible[idx]) {
        final start = idx;
        while (idx < allRows.length && visible[idx]) {
          idx++;
        }
        sections.add(AnticDiffHunkSection(allRows.sublist(start, idx)));
      } else {
        final start = idx;
        while (idx < allRows.length && !visible[idx]) {
          idx++;
        }
        final hidden = allRows.sublist(start, idx);
        // Never collapse 1-2 lines — just show them inline.
        if (hidden.length <= 2) {
          sections.add(AnticDiffHunkSection(hidden));
        } else {
          sections.add(
            AnticDiffCollapsedSection(
              id: 'gap-${gapCounter++}-$start',
              rows: hidden,
            ),
          );
        }
      }
    }
    return sections;
  }

  /// Extracts the latest [AnticPlanStep] list from a turn's tool records (if
  /// the agent called `update_plan`), and automatically derives live `done` /
  /// `in_progress` / `failed` state for any step still marked `pending` based
  /// on actual subsequent tool executions (so checkmarks and active spinner
  /// stay accurate in real time even when a local model skips intermediate
  /// `update_plan` calls).
  static List<AnticPlanStep> extractLatestPlan(
    List<PlaygroundToolExecutionRecord> records,
  ) {
    for (var i = records.length - 1; i >= 0; i--) {
      final r = records[i];
      if (r.toolName != 'update_plan') continue;
      final rawSteps = r.arguments['steps'];
      if (rawSteps is List) {
        final parsed = <AnticPlanStep>[];
        for (final item in rawSteps) {
          if (item is Map) {
            final title = item['title']?.toString().trim() ?? '';
            if (title.isNotEmpty) {
              parsed.add(
                AnticPlanStep(
                  title: title,
                  status: item['status']?.toString().trim().toLowerCase() ??
                      'pending',
                ),
              );
            }
          }
        }
        if (parsed.isEmpty) continue;
        final subsequent = [
          for (var j = i + 1; j < records.length; j++)
            if (records[j].toolName != 'update_plan') records[j],
        ];
        final annotated = <({
          AnticPlanStep step,
          int origIndex,
          int execOrder,
        })>[];
        for (var idx = 0; idx < parsed.length; idx++) {
          final synced = subsequent.isEmpty
              ? (step: parsed[idx], execOrder: -1)
              : _syncPlanStepWithRecords(parsed[idx], subsequent);
          annotated.add((
            step: synced.step,
            origIndex: idx,
            execOrder: synced.execOrder,
          ));
        }

        int statusBucket(String raw) {
          final s = raw.toLowerCase();
          if (s == 'done' || s == 'completed' || s == 'skipped') return 0;
          if (s == 'in_progress' || s == 'running') return 1;
          if (s == 'failed' || s == 'error') return 2;
          return 3;
        }

        // Order cleanly by execution progression (done in completion order ->
        // in_progress -> failed -> pending) so checklists never interleave
        // completed and incomplete rows in a zebra pattern when a model batches
        // tool calls out of order.
        annotated.sort((a, b) {
          final ba = statusBucket(a.step.status);
          final bb = statusBucket(b.step.status);
          if (ba != bb) return ba.compareTo(bb);
          if (ba == 0 && a.execOrder != b.execOrder) {
            return a.execOrder.compareTo(b.execOrder);
          }
          return a.origIndex.compareTo(b.origIndex);
        });
        return [for (final item in annotated) item.step];
      }
    }
    return const [];
  }

  static ({AnticPlanStep step, int execOrder}) _syncPlanStepWithRecords(
    AnticPlanStep step,
    List<PlaygroundToolExecutionRecord> subsequent,
  ) {
    final s = step.status.toLowerCase();
    if (s == 'done' || s == 'completed' || s == 'failed' || s == 'error') {
      return (step: step, execOrder: -1);
    }
    final titleLower = step.title.toLowerCase();
    bool sawRunning = false;
    bool sawCompleted = false;
    bool sawFailed = false;
    int firstCompletedIdx = -1;
    for (var k = 0; k < subsequent.length; k++) {
      final rec = subsequent[k];
      if (!_toolMatchesPlanStep(rec, titleLower)) continue;
      if (rec.status == ToolExecutionStatus.running) {
        sawRunning = true;
      } else if (rec.status == ToolExecutionStatus.completed) {
        sawCompleted = true;
        if (firstCompletedIdx == -1) firstCompletedIdx = k;
      } else if (rec.status == ToolExecutionStatus.failed ||
          rec.status == ToolExecutionStatus.denied) {
        sawFailed = true;
      }
    }
    if (sawRunning) {
      return (
        step: AnticPlanStep(title: step.title, status: 'in_progress'),
        execOrder: 100000,
      );
    }
    if (sawCompleted) {
      return (
        step: AnticPlanStep(title: step.title, status: 'done'),
        execOrder: firstCompletedIdx,
      );
    }
    if (sawFailed) {
      return (
        step: AnticPlanStep(title: step.title, status: 'failed'),
        execOrder: 100000,
      );
    }
    return (step: step, execOrder: 100000);
  }

  static bool _toolMatchesPlanStep(
    PlaygroundToolExecutionRecord rec,
    String titleLower,
  ) {
    final argsStr = rec.arguments.toString().toLowerCase();
    final diffPath = (rec.diff?.targetPath ?? '').toLowerCase();
    final tool = rec.toolName.toLowerCase();
    final action = (rec.arguments['action']?.toString() ?? '').toLowerCase();
    final target = (rec.arguments['target']?.toString() ?? '').toLowerCase();
    final scope = (rec.arguments['scope']?.toString() ?? '').toLowerCase();

    if (tool == 'antic_manage_agents') {
      if (action == 'create') {
        final createdName = (rec.arguments['name']?.toString() ?? '')
            .trim()
            .toLowerCase();
        if (titleLower.contains('child') ||
            titleLower.contains('agent') ||
            (createdName.isNotEmpty && titleLower.contains(createdName))) {
          return true;
        }
        return false;
      }
      if (action == 'connect' || action == 'disconnect') {
        return titleLower.contains('connect') || titleLower.contains('link');
      }
      if (action == 'duplicate' && titleLower.contains('duplicate')) return true;
      if (action == 'delete' && titleLower.contains('delete')) return true;
      if (action == 'rename_conversation' &&
          (titleLower.contains('rename') || titleLower.contains('chat'))) {
        return true;
      }
      if (action == 'update') {
        if (rec.arguments.containsKey('soul') && titleLower.contains('soul')) {
          return true;
        }
        if (rec.arguments.containsKey('brain') &&
            titleLower.contains('brain')) {
          return true;
        }
        if (rec.arguments.containsKey('permissions') &&
            titleLower.contains('permission')) {
          return true;
        }
        if (rec.arguments.containsKey('voice_override') &&
            titleLower.contains('voice')) {
          return true;
        }
      }
    }
    if (tool == 'antic_manage_agent_capabilities') {
      if (target == 'memory' &&
          (titleLower.contains('memor') || titleLower.contains('note'))) {
        return true;
      }
      if (target == 'trigger' && titleLower.contains('trigger')) return true;
      if (target == 'skill' && titleLower.contains('skill')) return true;
      if (target == 'tool' && titleLower.contains('tool')) return true;
      if (target == 'mcp' && titleLower.contains('mcp')) return true;
      if (target == 'knowledge' && titleLower.contains('knowledge')) {
        return true;
      }
    }
    if (tool == 'antic_manage_models_and_runtime') {
      if ((action == 'acquire_model' ||
              action == 'create_model' ||
              action == 'search_hub_models' ||
              action == 'pull_ollama_model') &&
          (titleLower.contains('model') ||
              titleLower.contains('hugging') ||
              titleLower.contains('acquir'))) {
        return true;
      }
      if (action == 'runtime_action' &&
          (titleLower.contains('runtime') ||
              titleLower.contains('workspace'))) {
        return true;
      }
      if (action == 'save_provider' && titleLower.contains('provider')) {
        return true;
      }
    }
    if (tool == 'antic_manage_settings') {
      if (scope == 'studio' &&
          (titleLower.contains('studio') ||
              titleLower.contains('tree') ||
              titleLower.contains('graph') ||
              titleLower.contains('radial') ||
              titleLower.contains('view'))) {
        return true;
      }
      if (scope == 'workspace' && titleLower.contains('workspace')) return true;
      if (scope == 'speech' &&
          (titleLower.contains('speech') ||
              titleLower.contains('voice') ||
              titleLower.contains('workspace'))) {
        return true;
      }
      if (scope == 'playground_policy' &&
          (titleLower.contains('policy') || titleLower.contains('workspace'))) {
        return true;
      }
      if (scope == 'host_server' &&
          (titleLower.contains('token') ||
              titleLower.contains('pat') ||
              titleLower.contains('host') ||
              titleLower.contains('api'))) {
        return true;
      }
      if (scope == 'app' &&
          (titleLower.contains('theme') ||
              titleLower.contains('app') ||
              titleLower.contains('light') ||
              titleLower.contains('dark') ||
              titleLower.contains('profile') ||
              titleLower.contains('appearance'))) {
        return true;
      }
    }
    if (diffPath.isNotEmpty) {
      final base = diffPath.split('/').last.replaceAll('.json', '');
      if (base.length >= 4 &&
          base != 'hierarchy' &&
          base != 'atlas' &&
          titleLower.contains(base)) {
        return true;
      }
    }
    return argsStr.isNotEmpty && false;
  }

  /// Collects all non-null change diffs from a turn's tool records.
  static List<AnticChangeDiff> extractDiffs(
    List<PlaygroundToolExecutionRecord> records,
  ) => [
    for (final r in records)
      if (r.diff != null) r.diff!,
  ];

  /// Computes inline character-level changed ranges `(oldRange, newRange)` for
  /// a paired modified line (matching Antigravity / VS Code inline highlights
  /// where the exact modified token gets a brighter red/green highlight).
  static ({
    int oldStart,
    int oldEnd,
    int newStart,
    int newEnd,
  }) computeInlineChangeSpan(String oldLine, String newLine) {
    final oldLen = oldLine.length;
    final newLen = newLine.length;
    var prefix = 0;
    while (prefix < oldLen &&
        prefix < newLen &&
        oldLine.codeUnitAt(prefix) == newLine.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < (oldLen - prefix) &&
        suffix < (newLen - prefix) &&
        oldLine.codeUnitAt(oldLen - 1 - suffix) ==
            newLine.codeUnitAt(newLen - 1 - suffix)) {
      suffix++;
    }
    return (
      oldStart: prefix,
      oldEnd: oldLen - suffix,
      newStart: prefix,
      newEnd: newLen - suffix,
    );
  }

  static List<_DiffOp> _computeOps(List<String> a, List<String> b) {
    final n = a.length;
    final m = b.length;
    if (n == 0) {
      return [for (final line in b) _DiffOp(_OpKind.add, line)];
    }
    if (m == 0) {
      return [for (final line in a) _DiffOp(_OpKind.remove, line)];
    }

    // Trim shared prefix and suffix first for O(changed^2) performance.
    var prefix = 0;
    while (prefix < n && prefix < m && a[prefix] == b[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < (n - prefix) &&
        suffix < (m - prefix) &&
        a[n - 1 - suffix] == b[m - 1 - suffix]) {
      suffix++;
    }

    final out = <_DiffOp>[];
    for (var i = 0; i < prefix; i++) {
      out.add(_DiffOp(_OpKind.equal, a[i]));
    }

    final midA = a.sublist(prefix, n - suffix);
    final midB = b.sublist(prefix, m - suffix);

    if (midA.isEmpty) {
      for (final line in midB) {
        out.add(_DiffOp(_OpKind.add, line));
      }
    } else if (midB.isEmpty) {
      for (final line in midA) {
        out.add(_DiffOp(_OpKind.remove, line));
      }
    } else if (midA.length * midB.length > 600000) {
      // Safe bounded fallback for massive files so UI thread never stalls.
      for (final line in midA) {
        out.add(_DiffOp(_OpKind.remove, line));
      }
      for (final line in midB) {
        out.add(_DiffOp(_OpKind.add, line));
      }
    } else {
      final rows = midA.length;
      final cols = midB.length;
      final dp = List.generate(
        rows + 1,
        (_) => List<int>.filled(cols + 1, 0),
      );
      for (var i = rows - 1; i >= 0; i--) {
        for (var j = cols - 1; j >= 0; j--) {
          if (midA[i] == midB[j]) {
            dp[i][j] = dp[i + 1][j + 1] + 1;
          } else {
            dp[i][j] = math.max(dp[i + 1][j], dp[i][j + 1]);
          }
        }
      }
      var i = 0;
      var j = 0;
      while (i < rows && j < cols) {
        if (midA[i] == midB[j]) {
          out.add(_DiffOp(_OpKind.equal, midA[i]));
          i++;
          j++;
        } else if (dp[i + 1][j] >= dp[i][j + 1]) {
          out.add(_DiffOp(_OpKind.remove, midA[i]));
          i++;
        } else {
          out.add(_DiffOp(_OpKind.add, midB[j]));
          j++;
        }
      }
      while (i < rows) {
        out.add(_DiffOp(_OpKind.remove, midA[i++]));
      }
      while (j < cols) {
        out.add(_DiffOp(_OpKind.add, midB[j++]));
      }
    }

    for (var i = n - suffix; i < n; i++) {
      out.add(_DiffOp(_OpKind.equal, a[i]));
    }
    return out;
  }
}

enum _OpKind { equal, remove, add }

class _DiffOp {
  const _DiffOp(this.kind, this.line);
  final _OpKind kind;
  final String line;
}
