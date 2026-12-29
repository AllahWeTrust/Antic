import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../playground/playground_tools.dart';

enum ApprovalStatus {
  pending('pending', 'Pending'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected'),
  expired('expired', 'Expired'),
  executed('executed', 'Executed');

  const ApprovalStatus(this.wireName, this.label);

  final String wireName;
  final String label;

  static ApprovalStatus fromWire(String? v) =>
      ApprovalStatus.values.firstWhere(
        (e) => e.wireName == v || e.name == v,
        orElse: () => ApprovalStatus.pending,
      );
}

class ApprovalAuditEvent {
  const ApprovalAuditEvent({
    required this.timestamp,
    required this.kind,
    required this.detail,
    this.actor = 'system',
  });

  final DateTime timestamp;
  final String kind;
  final String detail;
  final String actor;

  Map<String, dynamic> toJson() => {
    'timestamp': timestamp.toUtc().toIso8601String(),
    'kind': kind,
    'detail': detail,
    'actor': actor,
  };

  factory ApprovalAuditEvent.fromJson(Map<String, dynamic> j) =>
      ApprovalAuditEvent(
        timestamp:
            DateTime.tryParse(j['timestamp']?.toString() ?? '') ??
            DateTime.now().toUtc(),
        kind: j['kind']?.toString() ?? 'event',
        detail: j['detail']?.toString() ?? '',
        actor: j['actor']?.toString() ?? 'system',
      );
}

/// Persisted, cryptographically bound approval request for a paused agent
/// tool call (local UI, remote MCP reply-code, or authenticated HTTP API).
class PendingApproval {
  const PendingApproval({
    required this.id,
    required this.workspaceId,
    required this.agentId,
    required this.agentName,
    required this.conversationId,
    required this.toolName,
    required this.argumentsJson,
    required this.payloadHash,
    required this.riskLevel,
    required this.summary,
    required this.explanation,
    required this.challengeCode,
    required this.hmacSignature,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.decidedAt,
    this.decidedBy,
    this.decisionChannel,
    this.notifiedVia,
    this.notificationError,
    this.auditTrail = const [],
  });

  final String id;
  final String workspaceId;
  final String agentId;
  final String agentName;
  final String conversationId;
  final String toolName;
  final String argumentsJson;
  final String payloadHash;
  final ToolRiskLevel riskLevel;
  final String summary;
  final String explanation;
  final String challengeCode;
  final String hmacSignature;
  final ApprovalStatus status;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? decidedAt;
  final String? decidedBy;
  final String? decisionChannel;
  final String? notifiedVia;
  final String? notificationError;
  final List<ApprovalAuditEvent> auditTrail;

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt.toUtc());
  bool get isPendingAndValid => status == ApprovalStatus.pending && !isExpired;

  String get approveTokenPhrase => 'APPROVE-$challengeCode';
  String get rejectTokenPhrase => 'REJECT-$challengeCode';

  /// Canonical SHA-256 hash binding an approval strictly to the exact
  /// `{toolName, arguments}` payload so approved parameters can never be
  /// substituted before execution.
  static String computePayloadHash(
    String toolName,
    Map<String, dynamic> arguments,
  ) {
    final canonical = jsonEncode({
      'toolName': toolName.trim(),
      'arguments': _canonicalize(arguments),
    });
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  static dynamic _canonicalize(dynamic v) {
    if (v is Map) {
      final keys = v.keys.map((k) => k.toString()).toList()..sort();
      return {for (final k in keys) k: _canonicalize(v[k])};
    }
    if (v is List) {
      return v.map(_canonicalize).toList(growable: false);
    }
    return v;
  }

  bool verifyPayloadIntegrity(String toolName, Map<String, dynamic> arguments) =>
      computePayloadHash(toolName, arguments) == payloadHash;

  PendingApproval copyWith({
    ApprovalStatus? status,
    DateTime? decidedAt,
    String? decidedBy,
    String? decisionChannel,
    String? notifiedVia,
    String? notificationError,
    List<ApprovalAuditEvent>? auditTrail,
  }) => PendingApproval(
    id: id,
    workspaceId: workspaceId,
    agentId: agentId,
    agentName: agentName,
    conversationId: conversationId,
    toolName: toolName,
    argumentsJson: argumentsJson,
    payloadHash: payloadHash,
    riskLevel: riskLevel,
    summary: summary,
    explanation: explanation,
    challengeCode: challengeCode,
    hmacSignature: hmacSignature,
    status: status ?? this.status,
    createdAt: createdAt,
    expiresAt: expiresAt,
    decidedAt: decidedAt ?? this.decidedAt,
    decidedBy: decidedBy ?? this.decidedBy,
    decisionChannel: decisionChannel ?? this.decisionChannel,
    notifiedVia: notifiedVia ?? this.notifiedVia,
    notificationError: notificationError ?? this.notificationError,
    auditTrail: auditTrail ?? this.auditTrail,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'workspaceId': workspaceId,
    'agentId': agentId,
    'agentName': agentName,
    'conversationId': conversationId,
    'toolName': toolName,
    'argumentsJson': argumentsJson,
    'payloadHash': payloadHash,
    'riskLevel': riskLevel.wireName,
    'summary': summary,
    'explanation': explanation,
    'challengeCode': challengeCode,
    'hmacSignature': hmacSignature,
    'status': status.wireName,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    if (decidedAt != null) 'decidedAt': decidedAt!.toUtc().toIso8601String(),
    if (decidedBy != null) 'decidedBy': decidedBy,
    if (decisionChannel != null) 'decisionChannel': decisionChannel,
    if (notifiedVia != null) 'notifiedVia': notifiedVia,
    if (notificationError != null) 'notificationError': notificationError,
    'auditTrail': [for (final e in auditTrail) e.toJson()],
  };

  factory PendingApproval.fromJson(Map<String, dynamic> j) => PendingApproval(
    id: j['id']?.toString() ?? '',
    workspaceId: j['workspaceId']?.toString() ?? '',
    agentId: j['agentId']?.toString() ?? '',
    agentName: j['agentName']?.toString() ?? '',
    conversationId: j['conversationId']?.toString() ?? '',
    toolName: j['toolName']?.toString() ?? '',
    argumentsJson: j['argumentsJson']?.toString() ?? '{}',
    payloadHash: j['payloadHash']?.toString() ?? '',
    riskLevel: ToolRiskLevel.fromWire(j['riskLevel']?.toString()),
    summary: j['summary']?.toString() ?? '',
    explanation: j['explanation']?.toString() ?? '',
    challengeCode: j['challengeCode']?.toString() ?? '',
    hmacSignature: j['hmacSignature']?.toString() ?? '',
    status: ApprovalStatus.fromWire(j['status']?.toString()),
    createdAt:
        DateTime.tryParse(j['createdAt']?.toString() ?? '') ??
        DateTime.now().toUtc(),
    expiresAt:
        DateTime.tryParse(j['expiresAt']?.toString() ?? '') ??
        DateTime.now().toUtc(),
    decidedAt: j['decidedAt'] != null
        ? DateTime.tryParse(j['decidedAt'].toString())
        : null,
    decidedBy: j['decidedBy']?.toString(),
    decisionChannel: j['decisionChannel']?.toString(),
    notifiedVia: j['notifiedVia']?.toString(),
    notificationError: j['notificationError']?.toString(),
    auditTrail: (j['auditTrail'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => ApprovalAuditEvent.fromJson(m.cast<String, dynamic>()))
        .toList(growable: false),
  );
}
