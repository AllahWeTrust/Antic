import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/pending_approval.dart';
import '../../domain/playground/playground_tools.dart';
import '../app_prefs_provider.dart';

/// Descriptor of an MCP tool discovered on an agent that can send or read
/// outbound approval messages (e.g. Gmail, WhatsApp, Slack, Telegram).
class DiscoveredMcpNotificationTool {
  const DiscoveredMcpNotificationTool({
    required this.server,
    required this.toolName,
    required this.description,
    required this.schema,
    required this.isReader,
  });

  final AgentMcpServer server;
  final String toolName;
  final String description;
  final Map<String, dynamic> schema;
  final bool isReader;
}

typedef McpRemoteToolInvoker =
    Future<String> Function({
      required AgentMcpServer server,
      required String toolName,
      required Map<String, dynamic> arguments,
    });

/// Central persisted approval manager + authenticated MCP remote approval
/// coordinator for ANTIC.
///
/// Guarantees:
/// - Every approval is persisted with a SHA-256 `payloadHash` binding it to the
///   exact `{toolName, arguments}` and an HMAC-SHA256 signature.
/// - Remote approvals via email/WhatsApp/Slack MCPs NEVER treat ordinary
///   message text as authorization: the reply must come from a trusted approver
///   AND contain the exact single-use challenge code (`APPROVE-<CODE>` or
///   `REJECT-<CODE>`) before expiry.
/// - Zero hardcoded email/WhatsApp clients: dynamically discovers and invokes
///   the agent's already-assigned, enabled MCP tools.
class PendingApprovalService {
  PendingApprovalService(this._prefsStore, {String? hmacSecret})
    : _hmacSecret = hmacSecret ?? _generateRandomHex(32);

  static const _storageKey = 'antic_pending_approvals_v1';
  static const _trustedApproversKey = 'antic_trusted_approvers_v1';
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _uuid = Uuid();

  final AppPrefsStore _prefsStore;
  final String _hmacSecret;
  final Map<String, Completer<bool>> _liveWaiters = {};
  final StreamController<PendingApproval> _changes =
      StreamController<PendingApproval>.broadcast();

  Stream<PendingApproval> get changes => _changes.stream;

  static String _generateRandomHex(int bytes) {
    final rng = Random.secure();
    final buf = StringBuffer();
    for (var i = 0; i < bytes; i++) {
      buf.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  static String _generateChallengeCode({int length = 6}) {
    final rng = Random.secure();
    final buf = StringBuffer();
    for (var i = 0; i < length; i++) {
      buf.write(_codeAlphabet[rng.nextInt(_codeAlphabet.length)]);
    }
    return buf.toString();
  }

  String _signApproval({
    required String id,
    required String payloadHash,
    required String challengeCode,
    required DateTime expiresAt,
  }) {
    final mac = Hmac(sha256, utf8.encode(_hmacSecret));
    final msg = '$id|$payloadHash|$challengeCode|${expiresAt.toUtc().millisecondsSinceEpoch}';
    return mac.convert(utf8.encode(msg)).toString();
  }

  Future<List<PendingApproval>> listApprovals({
    String? workspaceId,
    ApprovalStatus? status,
  }) async {
    final all = await _loadAll();
    final now = DateTime.now().toUtc();
    var mutated = false;
    final updated = <PendingApproval>[];
    for (final item in all) {
      if (item.status == ApprovalStatus.pending &&
          now.isAfter(item.expiresAt.toUtc())) {
        final expired = item.copyWith(
          status: ApprovalStatus.expired,
          auditTrail: [
            ...item.auditTrail,
            ApprovalAuditEvent(
              timestamp: now,
              kind: 'expired',
              detail: 'Approval expired without a decision.',
            ),
          ],
        );
        updated.add(expired);
        mutated = true;
        final waiter = _liveWaiters.remove(item.id);
        if (waiter != null && !waiter.isCompleted) {
          waiter.complete(false);
        }
      } else {
        updated.add(item);
      }
    }
    if (mutated) {
      await _saveAll(updated);
    }
    return updated
        .where((a) => workspaceId == null || a.workspaceId == workspaceId)
        .where((a) => status == null || a.status == status)
        .toList(growable: false);
  }

  Future<PendingApproval?> getById(String id) async {
    final all = await listApprovals();
    return all.where((a) => a.id == id).firstOrNull;
  }

  Future<List<String>> loadTrustedApprovers() async {
    final raw = await _prefsStore.read(_trustedApproversKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((e) => e.toString().trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveTrustedApprovers(List<String> approvers) async {
    final clean = approvers
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList(growable: false);
    await _prefsStore.write(_trustedApproversKey, jsonEncode(clean));
  }

  /// Creates and persists a new pending approval bound to `{toolName, arguments}`.
  Future<PendingApproval> createPendingApproval({
    required String workspaceId,
    required String agentId,
    required String agentName,
    required String conversationId,
    required String toolName,
    required Map<String, dynamic> arguments,
    required ToolRiskLevel riskLevel,
    required String summary,
    required String explanation,
    Duration ttl = const Duration(minutes: 30),
  }) async {
    final now = DateTime.now().toUtc();
    final expiresAt = now.add(ttl);
    final id = _uuid.v4();
    final payloadHash = PendingApproval.computePayloadHash(toolName, arguments);
    final challengeCode = _generateChallengeCode();
    final hmacSignature = _signApproval(
      id: id,
      payloadHash: payloadHash,
      challengeCode: challengeCode,
      expiresAt: expiresAt,
    );

    final approval = PendingApproval(
      id: id,
      workspaceId: workspaceId,
      agentId: agentId,
      agentName: agentName,
      conversationId: conversationId,
      toolName: toolName,
      argumentsJson: jsonEncode(arguments),
      payloadHash: payloadHash,
      riskLevel: riskLevel,
      summary: summary,
      explanation: explanation,
      challengeCode: challengeCode,
      hmacSignature: hmacSignature,
      status: ApprovalStatus.pending,
      createdAt: now,
      expiresAt: expiresAt,
      auditTrail: [
        ApprovalAuditEvent(
          timestamp: now,
          kind: 'created',
          actor: agentName,
          detail:
              'Created ${riskLevel.label} approval for "$toolName" (hash=${payloadHash.substring(0, 12)}).',
        ),
      ],
    );

    final all = await _loadAll();
    all.insert(0, approval);
    if (all.length > 200) {
      all.removeRange(200, all.length);
    }
    await _saveAll(all);
    _liveWaiters[id] = Completer<bool>();
    _changes.add(approval);
    return approval;
  }

  /// Returns a [Future] that resolves as soon as [approvalId] is decided
  /// (locally in the UI, via MCP reply code, or via authenticated HTTP API).
  Future<bool> waitForDecision(String approvalId) {
    final existing = _liveWaiters[approvalId];
    if (existing != null) return existing.future;
    final c = Completer<bool>();
    _liveWaiters[approvalId] = c;
    return c.future;
  }

  /// Securely validates and records an approval decision.
  ///
  /// - Local UI (`channel == 'local_ui'`) or authenticated ANTIC HTTP session
  ///   (`authenticatedSession == true`) can decide directly.
  /// - Signed link (`hmacToken != null`) verifies HMAC-SHA256 bound to
  ///   `id|payloadHash|challengeCode|expiresAt`.
  /// - Remote MCP reply (`channel == 'mcp_reply'`) MUST match BOTH a configured
  ///   trusted approver sender (when configured) AND the exact single-use
  ///   `APPROVE-<CODE>` or `REJECT-<CODE>` challenge code.
  Future<({bool accepted, String reason, PendingApproval? approval})>
  decideApproval({
    required String approvalId,
    required bool approve,
    required String actor,
    required String channel,
    bool authenticatedSession = false,
    String? challengeCode,
    String? hmacToken,
    String? expectedPayloadHash,
  }) async {
    final all = await _loadAll();
    final idx = all.indexWhere((a) => a.id == approvalId);
    if (idx < 0) {
      return (accepted: false, reason: 'Approval not found.', approval: null);
    }
    final cur = all[idx];
    final now = DateTime.now().toUtc();

    if (cur.status != ApprovalStatus.pending) {
      return (
        accepted: false,
        reason: 'Approval already finalized (${cur.status.wireName}).',
        approval: cur,
      );
    }
    if (now.isAfter(cur.expiresAt.toUtc())) {
      final expired = cur.copyWith(
        status: ApprovalStatus.expired,
        auditTrail: [
          ...cur.auditTrail,
          ApprovalAuditEvent(
            timestamp: now,
            kind: 'expired',
            actor: actor,
            detail: 'Decision rejected because approval expired.',
          ),
        ],
      );
      all[idx] = expired;
      await _saveAll(all);
      final w = _liveWaiters.remove(approvalId);
      if (w != null && !w.isCompleted) w.complete(false);
      _changes.add(expired);
      return (
        accepted: false,
        reason: 'Approval request has expired.',
        approval: expired,
      );
    }
    if (expectedPayloadHash != null &&
        expectedPayloadHash.isNotEmpty &&
        expectedPayloadHash != cur.payloadHash) {
      return (
        accepted: false,
        reason: 'Payload integrity mismatch — action parameters changed.',
        approval: cur,
      );
    }

    // Verify authorization according to channel
    final isLocalOrSession = channel == 'local_ui' || authenticatedSession;
    if (!isLocalOrSession) {
      if (hmacToken != null && hmacToken.isNotEmpty) {
        final expectedHmac = _signApproval(
          id: cur.id,
          payloadHash: cur.payloadHash,
          challengeCode: cur.challengeCode,
          expiresAt: cur.expiresAt,
        );
        if (hmacToken.trim() != expectedHmac) {
          return (
            accepted: false,
            reason: 'Invalid HMAC signature for approval decision.',
            approval: cur,
          );
        }
      } else {
        // Remote message reply MUST prove exact single-use challenge code AND
        // trusted sender identity.
        final trusted = await loadTrustedApprovers();
        if (trusted.isNotEmpty &&
            !trusted.contains(actor.trim().toLowerCase())) {
          final rejectedAudit = cur.copyWith(
            auditTrail: [
              ...cur.auditTrail,
              ApprovalAuditEvent(
                timestamp: now,
                kind: 'unauthorized_sender',
                actor: actor,
                detail:
                    'Ignored remote reply from untrusted sender "$actor" via $channel.',
              ),
            ],
          );
          all[idx] = rejectedAudit;
          await _saveAll(all);
          return (
            accepted: false,
            reason: 'Sender "$actor" is not an authorized approver.',
            approval: rejectedAudit,
          );
        }
        final supplied = (challengeCode ?? '').trim().toUpperCase();
        final expected = approve
            ? cur.approveTokenPhrase.toUpperCase()
            : cur.rejectTokenPhrase.toUpperCase();
        if (supplied != expected) {
          final badCodeAudit = cur.copyWith(
            auditTrail: [
              ...cur.auditTrail,
              ApprovalAuditEvent(
                timestamp: now,
                kind: 'invalid_challenge_code',
                actor: actor,
                detail: 'Rejected remote reply without valid single-use code.',
              ),
            ],
          );
          all[idx] = badCodeAudit;
          await _saveAll(all);
          return (
            accepted: false,
            reason: 'Invalid or missing single-use approval challenge code.',
            approval: badCodeAudit,
          );
        }
      }
    }

    final next = cur.copyWith(
      status: approve ? ApprovalStatus.approved : ApprovalStatus.rejected,
      decidedAt: now,
      decidedBy: actor,
      decisionChannel: channel,
      auditTrail: [
        ...cur.auditTrail,
        ApprovalAuditEvent(
          timestamp: now,
          kind: approve ? 'approved' : 'rejected',
          actor: actor,
          detail:
              '${approve ? "Approved" : "Rejected"} via $channel by $actor.',
        ),
      ],
    );
    all[idx] = next;
    await _saveAll(all);
    final waiter = _liveWaiters.remove(approvalId);
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete(approve);
    }
    _changes.add(next);
    return (accepted: true, reason: 'Decision recorded.', approval: next);
  }

  /// Parses an incoming remote message body (email/WhatsApp/Slack) for an
  /// exact single-use `APPROVE-<CODE>` or `REJECT-<CODE>` directive.
  /// Ordinary conversation text without the exact single-use code returns null.
  static ({bool approve, String phrase})? parseChallengeReply({
    required String messageBody,
    required PendingApproval approval,
  }) {
    final upper = messageBody.toUpperCase();
    final approvePhrase = approval.approveTokenPhrase.toUpperCase();
    final rejectPhrase = approval.rejectTokenPhrase.toUpperCase();
    final approveRe = RegExp('(^|\\b)$approvePhrase(\\b|\$)');
    final rejectRe = RegExp('(^|\\b)$rejectPhrase(\\b|\$)');
    if (rejectRe.hasMatch(upper)) {
      return (approve: false, phrase: rejectPhrase);
    }
    if (approveRe.hasMatch(upper)) {
      return (approve: true, phrase: approvePhrase);
    }
    return null;
  }

  Future<void> markExecuted(
    String approvalId, {
    required bool success,
    String detail = '',
  }) async {
    final all = await _loadAll();
    final idx = all.indexWhere((a) => a.id == approvalId);
    if (idx < 0) return;
    final cur = all[idx];
    final now = DateTime.now().toUtc();
    final next = cur.copyWith(
      status: ApprovalStatus.executed,
      auditTrail: [
        ...cur.auditTrail,
        ApprovalAuditEvent(
          timestamp: now,
          kind: success ? 'executed' : 'execution_failed',
          detail: detail.isEmpty
              ? (success
                    ? 'Approved action executed successfully.'
                    : 'Approved action failed during execution.')
              : detail,
        ),
      ],
    );
    all[idx] = next;
    await _saveAll(all);
    _changes.add(next);
  }

  /// Dynamically discovers outbound notification (send) and reply-checking
  /// (read/search) tools from the agent's already-assigned MCP servers.
  static ({
    List<DiscoveredMcpNotificationTool> senders,
    List<DiscoveredMcpNotificationTool> readers,
  })
  discoverMcpNotificationTools(List<AgentMcpServer> servers) {
    final senders = <DiscoveredMcpNotificationTool>[];
    final readers = <DiscoveredMcpNotificationTool>[];

    final sendNameRe = RegExp(
      r'(send|notify|email|mail|whatsapp|sms|message|slack|telegram|dm|chat_post)',
      caseSensitive: false,
    );
    final readNameRe = RegExp(
      r'(list|get|read|search|fetch|check|inbox|messages|emails|replies)',
      caseSensitive: false,
    );
    final messagingDomainRe = RegExp(
      r'(email|mail|gmail|outlook|whatsapp|telegram|slack|discord|sms|message|inbox|notify)',
      caseSensitive: false,
    );

    for (final s in servers) {
      if (s.status.trim().toLowerCase() != 'connected') continue;
      List<dynamic> rawTools = const [];
      try {
        final decoded = jsonDecode(s.discoveredToolsJson);
        if (decoded is List) rawTools = decoded;
      } catch (_) {}

      final serverIsMessaging = messagingDomainRe.hasMatch(s.name);
      for (final raw in rawTools) {
        if (raw is! Map) continue;
        final name = raw['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final desc = raw['description']?.toString().trim() ?? '';
        final schema = raw['inputSchema'] is Map
            ? Map<String, dynamic>.from(raw['inputSchema'] as Map)
            : const <String, dynamic>{};
        final combined = '$name $desc ${s.name}';
        if (!serverIsMessaging && !messagingDomainRe.hasMatch(combined)) {
          continue;
        }
        if (sendNameRe.hasMatch(name) &&
            !name.toLowerCase().startsWith('get_') &&
            !name.toLowerCase().startsWith('list_') &&
            !name.toLowerCase().startsWith('read_') &&
            !name.toLowerCase().startsWith('search_')) {
          senders.add(
            DiscoveredMcpNotificationTool(
              server: s,
              toolName: name,
              description: desc,
              schema: schema,
              isReader: false,
            ),
          );
        } else if (readNameRe.hasMatch(name)) {
          readers.add(
            DiscoveredMcpNotificationTool(
              server: s,
              toolName: name,
              description: desc,
              schema: schema,
              isReader: true,
            ),
          );
        }
      }
    }
    return (senders: senders, readers: readers);
  }

  /// Sends a remote approval notification using the agent's discovered MCP
  /// send tool (zero hardcoded email/WhatsApp client). Records full audit trail
  /// and clearly reports if no suitable notification MCP tool is connected.
  Future<({bool sent, String message, DiscoveredMcpNotificationTool? usedTool})>
  notifyViaDiscoveredMcp({
    required PendingApproval approval,
    required List<AgentMcpServer> assignedServers,
    required McpRemoteToolInvoker invokeMcp,
    String? recipient,
  }) async {
    final discovered = discoverMcpNotificationTools(assignedServers);
    if (discovered.senders.isEmpty) {
      const msg =
          'No authorized outbound notification MCP tool (e.g. email or WhatsApp) is connected to this agent. Approval remains pending in ANTIC.';
      await _recordNotificationOutcome(
        approval.id,
        notifiedVia: null,
        error: msg,
      );
      return (sent: false, message: msg, usedTool: null);
    }

    final tool = discovered.senders.first;
    final subject =
        '[ANTIC Approval Required] ${approval.agentName}: ${approval.summary}';
    final body =
        'Agent "${approval.agentName}" paused and requires your approval:\n'
        'Action: ${approval.toolName}\n'
        'Risk: ${approval.riskLevel.label}\n'
        'Summary: ${approval.summary}\n'
        'Explanation: ${approval.explanation}\n'
        'Parameters: ${approval.argumentsJson}\n'
        'Expires: ${approval.expiresAt.toUtc().toIso8601String()}\n\n'
        'To approve, reply with exact code: ${approval.approveTokenPhrase}\n'
        'To reject, reply with exact code: ${approval.rejectTokenPhrase}';

    final args = _buildNotificationArguments(
      schema: tool.schema,
      recipient: recipient,
      subject: subject,
      body: body,
    );

    try {
      await invokeMcp(
        server: tool.server,
        toolName: tool.toolName,
        arguments: args,
      );
      final via = '${tool.server.name}:${tool.toolName}';
      await _recordNotificationOutcome(approval.id, notifiedVia: via);
      return (
        sent: true,
        message: 'Approval request sent via $via.',
        usedTool: tool,
      );
    } catch (e) {
      final err = 'Notification via ${tool.server.name}:${tool.toolName} failed: $e';
      await _recordNotificationOutcome(
        approval.id,
        notifiedVia: null,
        error: err,
      );
      return (sent: false, message: err, usedTool: tool);
    }
  }

  /// Checks a batch of remote replies returned by an MCP read tool and
  /// processes any valid authenticated challenge-code decision.
  Future<({bool decided, bool approved, String reason})>
  processRemoteReplyMessages({
    required String approvalId,
    required List<({String sender, String body})> messages,
    required String channel,
  }) async {
    final approval = await getById(approvalId);
    if (approval == null) {
      return (decided: false, approved: false, reason: 'Approval not found.');
    }
    if (!approval.isPendingAndValid) {
      return (
        decided: true,
        approved: approval.status == ApprovalStatus.approved,
        reason: 'Approval is ${approval.status.wireName}.',
      );
    }

    for (final msg in messages) {
      final parsed = parseChallengeReply(
        messageBody: msg.body,
        approval: approval,
      );
      if (parsed == null) continue;
      final res = await decideApproval(
        approvalId: approvalId,
        approve: parsed.approve,
        actor: msg.sender,
        channel: channel,
        challengeCode: parsed.phrase,
      );
      if (res.accepted) {
        return (decided: true, approved: parsed.approve, reason: res.reason);
      }
    }
    return (
      decided: false,
      approved: false,
      reason: 'No valid authorized reply received yet.',
    );
  }

  static Map<String, dynamic> _buildNotificationArguments({
    required Map<String, dynamic> schema,
    required String? recipient,
    required String subject,
    required String body,
  }) {
    final props = schema['properties'] is Map
        ? (schema['properties'] as Map).keys
              .map((k) => k.toString())
              .toSet()
        : const <String>{};
    final args = <String, dynamic>{};

    if (recipient != null && recipient.trim().isNotEmpty) {
      for (final key in const [
        'to',
        'recipient',
        'email',
        'phone',
        'chat_id',
        'channel',
        'target',
      ]) {
        if (props.contains(key)) {
          args[key] = recipient.trim();
          break;
        }
      }
      if (args.isEmpty && props.isEmpty) {
        args['to'] = recipient.trim();
      }
    }

    for (final key in const ['subject', 'title']) {
      if (props.contains(key)) {
        args[key] = subject;
        break;
      }
    }

    var bodySet = false;
    for (final key in const ['body', 'message', 'text', 'content']) {
      if (props.contains(key)) {
        args[key] = body;
        bodySet = true;
        break;
      }
    }
    if (!bodySet) {
      args['message'] = body;
      if (!args.containsKey('subject')) args['subject'] = subject;
    }
    return args;
  }

  Future<void> _recordNotificationOutcome(
    String approvalId, {
    String? notifiedVia,
    String? error,
  }) async {
    final all = await _loadAll();
    final idx = all.indexWhere((a) => a.id == approvalId);
    if (idx < 0) return;
    final cur = all[idx];
    final now = DateTime.now().toUtc();
    final next = cur.copyWith(
      notifiedVia: notifiedVia ?? cur.notifiedVia,
      notificationError: error,
      auditTrail: [
        ...cur.auditTrail,
        ApprovalAuditEvent(
          timestamp: now,
          kind: notifiedVia != null ? 'notified' : 'notification_failed',
          detail: notifiedVia != null
              ? 'Sent remote approval notification via $notifiedVia.'
              : (error ?? 'Notification failed.'),
        ),
      ],
    );
    all[idx] = next;
    await _saveAll(all);
    _changes.add(next);
  }

  Future<List<PendingApproval>> _loadAll() async {
    final raw = await _prefsStore.read(_storageKey);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => PendingApproval.fromJson(m.cast<String, dynamic>()))
            .toList(growable: true);
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveAll(List<PendingApproval> items) async {
    await _prefsStore.write(
      _storageKey,
      jsonEncode([for (final a in items) a.toJson()]),
    );
  }

  void dispose() {
    for (final c in _liveWaiters.values) {
      if (!c.isCompleted) c.complete(false);
    }
    _liveWaiters.clear();
    unawaited(_changes.close());
  }
}
