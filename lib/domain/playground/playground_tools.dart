import 'dart:async';
import 'dart:convert';

/// Two distinct operating modes for Model Playground.
/// Switching modes preserves conversation history while strictly separating
/// raw model experimentation from tool-enabled agentic execution.
enum PlaygroundMode {
  rawModel('raw_model', 'Raw Model'),
  agentic('agentic', 'Agentic Mode');

  const PlaygroundMode(this.wireName, this.label);

  final String wireName;
  final String label;

  static PlaygroundMode fromWire(String? v) => PlaygroundMode.values.firstWhere(
    (e) => e.wireName == v || e.name == v,
    orElse: () => PlaygroundMode.agentic,
  );
}

enum ToolExecutionStatus {
  pendingApproval('pending_approval', 'Awaiting Approval'),
  running('running', 'Running'),
  completed('completed', 'Completed'),
  denied('denied', 'Denied'),
  cancelled('cancelled', 'Cancelled'),
  failed('failed', 'Failed');

  const ToolExecutionStatus(this.wireName, this.label);

  final String wireName;
  final String label;

  static ToolExecutionStatus fromWire(String? v) =>
      ToolExecutionStatus.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => ToolExecutionStatus.completed,
      );
}

enum ToolRiskLevel {
  readOnly('read_only', 'Read-Only'),
  ordinary('ordinary', 'Ordinary'),
  sensitive('sensitive', 'Sensitive'),
  destructive('destructive', 'Destructive');

  const ToolRiskLevel(this.wireName, this.label);

  final String wireName;
  final String label;

  /// Backward-compatible aliases for legacy call sites.
  static const ToolRiskLevel low = ToolRiskLevel.readOnly;
  static const ToolRiskLevel medium = ToolRiskLevel.sensitive;

  static ToolRiskLevel fromWire(String? v) => switch ((v ?? '').trim().toLowerCase()) {
    'read_only' || 'readonly' || 'low' => ToolRiskLevel.readOnly,
    'ordinary' => ToolRiskLevel.ordinary,
    'sensitive' || 'medium' => ToolRiskLevel.sensitive,
    'destructive' || 'high' => ToolRiskLevel.destructive,
    _ => ToolRiskLevel.ordinary,
  };
}

/// Workspace-scoped permission policy controlling what tools Agentic Mode
/// may execute and which operations require explicit user approval.
class PlaygroundToolPermissionPolicy {
  const PlaygroundToolPermissionPolicy({
    this.allowFilesystemRead = true,
    this.allowFilesystemWrite = true,
    this.allowFilesystemDelete = true,
    this.allowOutsideWorkspaceAccess = true,
    this.allowTerminal = true,
    this.allowDevTools = true,
    this.allowConversationRecall = true,
    this.allowWebSearch = false,
    this.requireApprovalForOutsideWorkspace = true,
    this.requireApprovalForDestructive = true,
    this.requireApprovalForInstallOrPrivileged = true,
    this.requireApprovalForNetwork = true,
    this.enableStructuredToolFallback = true,
  });

  final bool allowFilesystemRead;
  final bool allowFilesystemWrite;
  final bool allowFilesystemDelete;
  final bool allowOutsideWorkspaceAccess;
  final bool allowTerminal;
  final bool allowDevTools;
  final bool allowConversationRecall;
  final bool allowWebSearch;
  final bool requireApprovalForOutsideWorkspace;
  final bool requireApprovalForDestructive;
  final bool requireApprovalForInstallOrPrivileged;
  final bool requireApprovalForNetwork;
  final bool enableStructuredToolFallback;

  PlaygroundToolPermissionPolicy copyWith({
    bool? allowFilesystemRead,
    bool? allowFilesystemWrite,
    bool? allowFilesystemDelete,
    bool? allowOutsideWorkspaceAccess,
    bool? allowTerminal,
    bool? allowDevTools,
    bool? allowConversationRecall,
    bool? allowWebSearch,
    bool? requireApprovalForOutsideWorkspace,
    bool? requireApprovalForDestructive,
    bool? requireApprovalForInstallOrPrivileged,
    bool? requireApprovalForNetwork,
    bool? enableStructuredToolFallback,
  }) => PlaygroundToolPermissionPolicy(
    allowFilesystemRead: allowFilesystemRead ?? this.allowFilesystemRead,
    allowFilesystemWrite: allowFilesystemWrite ?? this.allowFilesystemWrite,
    allowFilesystemDelete: allowFilesystemDelete ?? this.allowFilesystemDelete,
    allowOutsideWorkspaceAccess:
        allowOutsideWorkspaceAccess ?? this.allowOutsideWorkspaceAccess,
    allowTerminal: allowTerminal ?? this.allowTerminal,
    allowDevTools: allowDevTools ?? this.allowDevTools,
    allowConversationRecall:
        allowConversationRecall ?? this.allowConversationRecall,
    allowWebSearch: allowWebSearch ?? this.allowWebSearch,
    requireApprovalForOutsideWorkspace:
        requireApprovalForOutsideWorkspace ??
        this.requireApprovalForOutsideWorkspace,
    requireApprovalForDestructive:
        requireApprovalForDestructive ?? this.requireApprovalForDestructive,
    requireApprovalForInstallOrPrivileged:
        requireApprovalForInstallOrPrivileged ??
        this.requireApprovalForInstallOrPrivileged,
    requireApprovalForNetwork:
        requireApprovalForNetwork ?? this.requireApprovalForNetwork,
    enableStructuredToolFallback:
        enableStructuredToolFallback ?? this.enableStructuredToolFallback,
  );

  Map<String, dynamic> toJson() => {
    'allowFilesystemRead': allowFilesystemRead,
    'allowFilesystemWrite': allowFilesystemWrite,
    'allowFilesystemDelete': allowFilesystemDelete,
    'allowOutsideWorkspaceAccess': allowOutsideWorkspaceAccess,
    'allowTerminal': allowTerminal,
    'allowDevTools': allowDevTools,
    'allowConversationRecall': allowConversationRecall,
    'allowWebSearch': allowWebSearch,
    'requireApprovalForOutsideWorkspace': requireApprovalForOutsideWorkspace,
    'requireApprovalForDestructive': requireApprovalForDestructive,
    'requireApprovalForInstallOrPrivileged':
        requireApprovalForInstallOrPrivileged,
    'requireApprovalForNetwork': requireApprovalForNetwork,
    'enableStructuredToolFallback': enableStructuredToolFallback,
  };

  factory PlaygroundToolPermissionPolicy.fromJson(Map<String, dynamic> j) =>
      PlaygroundToolPermissionPolicy(
        allowFilesystemRead: j['allowFilesystemRead'] as bool? ?? true,
        allowFilesystemWrite: j['allowFilesystemWrite'] as bool? ?? true,
        allowFilesystemDelete: j['allowFilesystemDelete'] as bool? ?? true,
        allowOutsideWorkspaceAccess:
            j['allowOutsideWorkspaceAccess'] as bool? ?? true,
        allowTerminal: j['allowTerminal'] as bool? ?? true,
        allowDevTools: j['allowDevTools'] as bool? ?? true,
        allowConversationRecall: j['allowConversationRecall'] as bool? ?? true,
        allowWebSearch: j['allowWebSearch'] as bool? ?? false,
        requireApprovalForOutsideWorkspace:
            j['requireApprovalForOutsideWorkspace'] as bool? ?? true,
        requireApprovalForDestructive:
            j['requireApprovalForDestructive'] as bool? ?? true,
        requireApprovalForInstallOrPrivileged:
            j['requireApprovalForInstallOrPrivileged'] as bool? ?? true,
        requireApprovalForNetwork:
            j['requireApprovalForNetwork'] as bool? ?? true,
        enableStructuredToolFallback:
            j['enableStructuredToolFallback'] as bool? ?? true,
      );

  static PlaygroundToolPermissionPolicy decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const PlaygroundToolPermissionPolicy();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PlaygroundToolPermissionPolicy.fromJson(decoded);
      }
    } catch (_) {}
    return const PlaygroundToolPermissionPolicy();
  }

  String encode() => jsonEncode(toJson());
}

/// Interactive approval prompt surfaced to the user before running destructive,
/// privileged, installation, or network-accessing operations.
class ToolApprovalRequest {
  ToolApprovalRequest({
    required this.id,
    required this.toolName,
    required this.summary,
    required this.detail,
    required this.riskLevel,
  });

  final String id;
  final String toolName;
  final String summary;
  final String detail;
  final ToolRiskLevel riskLevel;
  final Completer<bool> _completer = Completer<bool>();

  Future<bool> get decision => _completer.future;

  void approve() {
    if (!_completer.isCompleted) _completer.complete(true);
  }

  void deny() {
    if (!_completer.isCompleted) _completer.complete(false);
  }
}

/// Single step in an agent's live Antigravity-style execution plan checklist.
class AnticPlanStep {
  const AnticPlanStep({
    required this.title,
    required this.status, // 'pending' | 'in_progress' | 'done' | 'failed'
  });

  final String title;
  final String status;

  Map<String, dynamic> toJson() => {'title': title, 'status': status};

  factory AnticPlanStep.fromJson(Map<String, dynamic> j) => AnticPlanStep(
    title: j['title']?.toString() ?? '',
    status: j['status']?.toString() ?? 'pending',
  );
}

/// Real before/after change diff captured whenever a tool edits a workspace
/// file or mutates an ANTIC platform resource (agent, skill, trigger, model,
/// provider, workspace, or setting).
class AnticChangeDiff {
  const AnticChangeDiff({
    required this.id,
    required this.targetPath,
    required this.title,
    required this.kind,
    required this.beforeText,
    required this.afterText,
    required this.addedLines,
    required this.removedLines,
  });

  final String id;
  final String targetPath;
  final String title;
  final String kind;
  final String beforeText;
  final String afterText;
  final int addedLines;
  final int removedLines;

  Map<String, dynamic> toJson() => {
    'id': id,
    'targetPath': targetPath,
    'title': title,
    'kind': kind,
    'beforeText': beforeText,
    'afterText': afterText,
    'addedLines': addedLines,
    'removedLines': removedLines,
  };

  factory AnticChangeDiff.fromJson(Map<String, dynamic> j) => AnticChangeDiff(
    id: j['id']?.toString() ?? '',
    targetPath: j['targetPath']?.toString() ?? '',
    title: j['title']?.toString() ?? '',
    kind: j['kind']?.toString() ?? 'file',
    beforeText: j['beforeText']?.toString() ?? '',
    afterText: j['afterText']?.toString() ?? '',
    addedLines: (j['addedLines'] as num?)?.toInt() ?? 0,
    removedLines: (j['removedLines'] as num?)?.toInt() ?? 0,
  );
}

/// Persisted execution record for a single tool invocation in Agentic Mode
/// and Agent Studio Chat.
class PlaygroundToolExecutionRecord {
  const PlaygroundToolExecutionRecord({
    required this.id,
    required this.toolName,
    required this.arguments,
    this.output = '',
    this.exitCode,
    this.status = ToolExecutionStatus.running,
    this.durationMs = 0,
    required this.timestamp,
    this.diff,
  });

  final String id;
  final String toolName;
  final Map<String, dynamic> arguments;
  final String output;
  final int? exitCode;
  final ToolExecutionStatus status;
  final int durationMs;
  final DateTime timestamp;
  final AnticChangeDiff? diff;

  PlaygroundToolExecutionRecord copyWith({
    String? output,
    int? exitCode,
    ToolExecutionStatus? status,
    int? durationMs,
    AnticChangeDiff? diff,
  }) => PlaygroundToolExecutionRecord(
    id: id,
    toolName: toolName,
    arguments: arguments,
    output: output ?? this.output,
    exitCode: exitCode ?? this.exitCode,
    status: status ?? this.status,
    durationMs: durationMs ?? this.durationMs,
    timestamp: timestamp,
    diff: diff ?? this.diff,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'toolName': toolName,
    'arguments': arguments,
    'output': output,
    if (exitCode != null) 'exitCode': exitCode,
    'status': status.wireName,
    'durationMs': durationMs,
    'timestamp': timestamp.millisecondsSinceEpoch,
    if (diff != null) 'diff': diff!.toJson(),
  };

  factory PlaygroundToolExecutionRecord.fromJson(Map<String, dynamic> j) =>
      PlaygroundToolExecutionRecord(
        id: j['id']?.toString() ?? '',
        toolName: j['toolName']?.toString() ?? '',
        arguments: (j['arguments'] is Map)
            ? Map<String, dynamic>.from(j['arguments'] as Map)
            : const {},
        output: j['output']?.toString() ?? '',
        exitCode: (j['exitCode'] as num?)?.toInt(),
        status: ToolExecutionStatus.fromWire(j['status']?.toString()),
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          (j['timestamp'] as num?)?.toInt() ?? 0,
        ),
        diff: j['diff'] is Map
            ? AnticChangeDiff.fromJson(
                Map<String, dynamic>.from(j['diff'] as Map),
              )
            : null,
      );

  static String encodeList(List<PlaygroundToolExecutionRecord> list) =>
      jsonEncode([for (final r in list) r.toJson()]);

  static List<PlaygroundToolExecutionRecord> decodeList(String raw) {
    if (raw.trim().isEmpty || raw.trim() == '[]') return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return [
          for (final item in decoded.whereType<Map<String, dynamic>>())
            PlaygroundToolExecutionRecord.fromJson(item),
        ];
      }
    } catch (_) {}
    return const [];
  }
}
