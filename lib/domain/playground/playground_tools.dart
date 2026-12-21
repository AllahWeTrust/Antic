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
    (e) => e.wireName == v,
    orElse: () => PlaygroundMode.rawModel,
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

enum ToolRiskLevel { low, medium, destructive }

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

/// Persisted execution record for a single tool invocation in Agentic Mode.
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
  });

  final String id;
  final String toolName;
  final Map<String, dynamic> arguments;
  final String output;
  final int? exitCode;
  final ToolExecutionStatus status;
  final int durationMs;
  final DateTime timestamp;

  PlaygroundToolExecutionRecord copyWith({
    String? output,
    int? exitCode,
    ToolExecutionStatus? status,
    int? durationMs,
  }) => PlaygroundToolExecutionRecord(
    id: id,
    toolName: toolName,
    arguments: arguments,
    output: output ?? this.output,
    exitCode: exitCode ?? this.exitCode,
    status: status ?? this.status,
    durationMs: durationMs ?? this.durationMs,
    timestamp: timestamp,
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
