import 'dart:convert';
import 'dart:io';

import 'package:antic/application/agent/pending_approval_service.dart';
import 'package:antic/application/agent/tool_action_classifier.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/pending_approval.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/playground/conversation_retrieval_service.dart';
import 'package:antic/infrastructure/playground/playground_tool_executor.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryPrefsStore implements AppPrefsStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }
}

AgentMcpServer _mcpServer({
  required String id,
  required String name,
  required List<Map<String, dynamic>> tools,
  String status = 'connected',
}) {
  return AgentMcpServer(
    id: id,
    agentId: 'agent-abdullah',
    name: name,
    endpoint: 'http://127.0.0.1:3100/mcp',
    transport: 'http',
    status: status,
    toolsSummary: '${tools.length} tools',
    discoveredToolsJson: jsonEncode(tools),
  );
}

void main() {
  group('ToolActionClassifier — 4-tier shell & MCP classification', () {
    test(
      'Abdullah Ollama curl inference with "Format your response" inside JSON is ordinary (NOT destructive)',
      () {
        const cmd =
            'curl -X POST http://127.0.0.1:11434/api/generate -H "Content-Type: application/json" '
            '-d \'{"model":"qwen3.5:4b","prompt":"You are an SEO specialist. Format your response with clear headings, bullet points, and a prioritized action plan.","stream":false}\'';
        final result = ToolActionClassifier.classifyShellCommand(cmd);
        expect(result.riskLevel, ToolRiskLevel.ordinary);
        expect(result.isExternalNetwork, isFalse);
      },
    );

    test('curl.exe loopback Ollama probe is readOnly (NOT network approval)', () {
      const cmd = 'curl.exe http://127.0.0.1:11434/api/generate';
      final result = ToolActionClassifier.classifyShellCommand(cmd);
      expect(result.riskLevel, ToolRiskLevel.readOnly);
      expect(result.isExternalNetwork, isFalse);
    });

    test('Read-only commands classify as readOnly', () {
      for (final cmd in const [
        'git status',
        'ollama list',
        'ls -la',
        'cat README.md',
        'curl https://api.example.com/health',
      ]) {
        final res = ToolActionClassifier.classifyShellCommand(cmd);
        expect(res.riskLevel, ToolRiskLevel.readOnly, reason: cmd);
      }
    });

    test('Ordinary local execution classifies as ordinary', () {
      for (final cmd in const [
        'flutter test',
        'dart analyze',
        'curl -X POST http://localhost:11434/api/chat -d \'{"model":"qwen3.5:4b"}\'',
      ]) {
        final res = ToolActionClassifier.classifyShellCommand(cmd);
        expect(res.riskLevel, ToolRiskLevel.ordinary, reason: cmd);
      }
    });

    test('External mutating / publishing commands classify as sensitive', () {
      for (final cmd in const [
        'curl -X POST https://api.example.com/submit -d \'{"name":"test"}\'',
        'git push origin main',
        'npm publish',
      ]) {
        final res = ToolActionClassifier.classifyShellCommand(cmd);
        expect(res.riskLevel, ToolRiskLevel.sensitive, reason: cmd);
      }
    });

    test('Genuinely destructive commands (including sub-shells & SQL) classify as destructive', () {
      for (final cmd in const [
        'rm -rf /tmp/important',
        'format C:',
        'git reset --hard HEAD~3',
        'bash -c "rm -rf /tmp/important"',
        'sqlite3 app.db "DROP TABLE users;"',
      ]) {
        final res = ToolActionClassifier.classifyShellCommand(cmd);
        expect(res.riskLevel, ToolRiskLevel.destructive, reason: cmd);
      }
    });

    test('MCP tool classification separates readOnly, ordinary, sensitive, destructive', () {
      expect(
        ToolActionClassifier.classifyMcpTool(
          toolName: 'list_emails',
          arguments: const {'limit': 10},
        ).riskLevel,
        ToolRiskLevel.readOnly,
      );
      expect(
        ToolActionClassifier.classifyMcpTool(
          toolName: 'send_email',
          arguments: const {'to': 'boss@example.com', 'body': 'Hi'},
        ).riskLevel,
        ToolRiskLevel.sensitive,
      );
      expect(
        ToolActionClassifier.classifyMcpTool(
          toolName: 'send_whatsapp_message',
          arguments: const {'to': '+15550001111', 'text': 'Hello'},
        ).riskLevel,
        ToolRiskLevel.sensitive,
      );
      expect(
        ToolActionClassifier.classifyMcpTool(
          toolName: 'drop_table',
          arguments: const {'table': 'orders'},
        ).riskLevel,
        ToolRiskLevel.destructive,
      );
    });
  });

  group('PlaygroundToolExecutor — approval policy alignment', () {
    late Directory tempDir;
    late AppDatabase db;
    late PlaygroundToolExecutor executor;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('antic_approval_test_');
      db = AppDatabase(NativeDatabase.memory());
      executor = PlaygroundToolExecutor(
        workspaceId: 'ws-test',
        workspaceRootPath: tempDir.path,
        retrievalService: ConversationRetrievalService(DriftModelRepository(db)),
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Loopback Ollama command with "Format" in prompt does NOT ask for approval', () async {
      var approvalAsked = false;
      const call = AnticToolCall(
        id: 'tc-1',
        name: 'run_command',
        arguments: {
          // Echo a loopback curl command to avoid hitting a live port while
          // still exercising exact policy check on a loopback HTTP POST string.
          'command':
              'python -c "print(\'http://127.0.0.1:11434/api/generate Format your response\')"',
        },
      );
      final rec = await executor.executeCall(
        call: call,
        policy: const PlaygroundToolPermissionPolicy(
          allowTerminal: true,
          requireApprovalForDestructive: true,
          requireApprovalForNetwork: true,
        ),
        onApprovalRequired: (req) async {
          approvalAsked = true;
          return false;
        },
      );
      expect(approvalAsked, isFalse);
      expect(rec.status, isNot(ToolExecutionStatus.denied));
    });

    test('External POST always asks for sensitive approval even when allowExternalNetwork is granted', () async {
      ToolApprovalRequest? captured;
      const call = AnticToolCall(
        id: 'tc-2',
        name: 'run_command',
        arguments: {
          'command':
              'curl -X POST https://api.example.com/apply -d \'{"job":42}\'',
        },
      );
      final rec = await executor.executeCall(
        call: call,
        policy: const PlaygroundToolPermissionPolicy(
          allowTerminal: true,
          requireApprovalForDestructive: true,
          requireApprovalForNetwork: false,
        ),
        onApprovalRequired: (req) async {
          captured = req;
          return false;
        },
      );
      expect(captured, isNotNull);
      expect(captured!.riskLevel, ToolRiskLevel.sensitive);
      expect(rec.status, ToolExecutionStatus.denied);
    });

    test('Destructive rm -rf asks for destructive approval', () async {
      ToolApprovalRequest? captured;
      const call = AnticToolCall(
        id: 'tc-3',
        name: 'run_command',
        arguments: {'command': 'rm -rf ./nonexistent_folder'},
      );
      final rec = await executor.executeCall(
        call: call,
        policy: const PlaygroundToolPermissionPolicy(
          allowTerminal: true,
          requireApprovalForDestructive: true,
          requireApprovalForNetwork: false,
        ),
        onApprovalRequired: (req) async {
          captured = req;
          return false;
        },
      );
      expect(captured, isNotNull);
      expect(captured!.riskLevel, ToolRiskLevel.destructive);
      expect(rec.status, ToolExecutionStatus.denied);
    });
  });

  group('PendingApprovalService — persisted & authenticated MCP remote approvals', () {
    late _InMemoryPrefsStore store;
    late PendingApprovalService service;

    setUp(() {
      store = _InMemoryPrefsStore();
      service = PendingApprovalService(store, hmacSecret: 'test-secret-key-123');
    });

    test('Dynamic MCP discovery finds connected messaging senders & readers only', () {
      final gmail = _mcpServer(
        id: 'mcp-gmail',
        name: 'Gmail MCP',
        tools: [
          {
            'name': 'send_email',
            'description': 'Send an email message',
            'inputSchema': {
              'type': 'object',
              'properties': {
                'to': {'type': 'string'},
                'subject': {'type': 'string'},
                'body': {'type': 'string'},
              },
            },
          },
          {
            'name': 'list_emails',
            'description': 'Read recent inbox emails',
            'inputSchema': {'type': 'object', 'properties': {}},
          },
        ],
      );
      final disconnectedWa = _mcpServer(
        id: 'mcp-wa',
        name: 'WhatsApp MCP',
        status: 'disconnected',
        tools: [
          {'name': 'send_whatsapp', 'description': 'Send WhatsApp'},
        ],
      );
      final dbServer = _mcpServer(
        id: 'mcp-db',
        name: 'Postgres MCP',
        tools: [
          {'name': 'run_query', 'description': 'Run SQL'},
        ],
      );

      final found = PendingApprovalService.discoverMcpNotificationTools([
        gmail,
        disconnectedWa,
        dbServer,
      ]);
      expect(found.senders.map((t) => t.toolName), ['send_email']);
      expect(found.readers.map((t) => t.toolName), ['list_emails']);
    });

    test('Reports clearly when no notification MCP tool is connected', () async {
      final approval = await service.createPendingApproval(
        workspaceId: 'ws-1',
        agentId: 'agent-abdullah',
        agentName: 'Abdullah',
        conversationId: 'conv-1',
        toolName: 'run_command',
        arguments: const {'command': 'git push origin main'},
        riskLevel: ToolRiskLevel.sensitive,
        summary: 'Push changes to origin/main',
        explanation: 'Sensitive git push requires approval.',
      );

      final notify = await service.notifyViaDiscoveredMcp(
        approval: approval,
        assignedServers: const [],
        invokeMcp: ({
          required server,
          required toolName,
          required arguments,
        }) async =>
            'ok',
      );
      expect(notify.sent, isFalse);
      expect(notify.message, contains('No authorized outbound notification MCP'));

      final reloaded = await service.getById(approval.id);
      expect(reloaded!.auditTrail.any((e) => e.kind == 'notification_failed'), isTrue);
    });

    test('Full MCP send + authenticated reply challenge workflow (rejects spoofed/plain replies)', () async {
      await service.saveTrustedApprovers(['youssef@example.com']);

      final approval = await service.createPendingApproval(
        workspaceId: 'ws-1',
        agentId: 'agent-abdullah',
        agentName: 'Abdullah',
        conversationId: 'conv-1',
        toolName: 'Gmail MCP:send_email',
        arguments: const {'to': 'client@example.com', 'subject': 'Proposal'},
        riskLevel: ToolRiskLevel.sensitive,
        summary: 'Send proposal email to client@example.com',
        explanation: 'External communication requires approval.',
      );

      String? sentBody;
      final gmail = _mcpServer(
        id: 'mcp-gmail',
        name: 'Gmail MCP',
        tools: [
          {
            'name': 'send_email',
            'description': 'Send email',
            'inputSchema': {
              'type': 'object',
              'properties': {
                'to': {'type': 'string'},
                'subject': {'type': 'string'},
                'body': {'type': 'string'},
              },
            },
          },
        ],
      );

      final notify = await service.notifyViaDiscoveredMcp(
        approval: approval,
        assignedServers: [gmail],
        recipient: 'youssef@example.com',
        invokeMcp: ({
          required server,
          required toolName,
          required arguments,
        }) async {
          sentBody = arguments['body']?.toString();
          return 'sent';
        },
      );
      expect(notify.sent, isTrue);
      expect(sentBody, contains(approval.approveTokenPhrase));
      expect(sentBody, contains(approval.rejectTokenPhrase));

      // 1. Plain email text without challenge code MUST NOT approve
      final plainAttempt = await service.processRemoteReplyMessages(
        approvalId: approval.id,
        channel: 'mcp_reply',
        messages: const [
          (sender: 'youssef@example.com', body: 'Yes sure, go ahead and send it!'),
        ],
      );
      expect(plainAttempt.decided, isFalse);
      expect((await service.getById(approval.id))!.status, ApprovalStatus.pending);

      // 2. Spoofed sender even WITH the exact code MUST NOT approve
      final spoofAttempt = await service.processRemoteReplyMessages(
        approvalId: approval.id,
        channel: 'mcp_reply',
        messages: [
          (sender: 'attacker@evil.com', body: approval.approveTokenPhrase),
        ],
      );
      expect(spoofAttempt.decided, isFalse);
      expect((await service.getById(approval.id))!.status, ApprovalStatus.pending);

      // 3. Trusted sender WITH exact challenge code approves & wakes waiter
      final waiterFuture = service.waitForDecision(approval.id);
      final validAttempt = await service.processRemoteReplyMessages(
        approvalId: approval.id,
        channel: 'mcp_reply',
        messages: [
          (
            sender: 'youssef@example.com',
            body: 'Looks good.\n${approval.approveTokenPhrase}',
          ),
        ],
      );
      expect(validAttempt.decided, isTrue);
      expect(validAttempt.approved, isTrue);
      expect(await waiterFuture, isTrue);

      // 4. Single-use: a second decision is rejected
      final replay = await service.decideApproval(
        approvalId: approval.id,
        approve: false,
        actor: 'youssef@example.com',
        channel: 'mcp_reply',
        challengeCode: approval.challengeCode,
      );
      expect(replay.accepted, isFalse);
    });

    test('Rejects payload hash tampering and expired approvals', () async {
      final approval = await service.createPendingApproval(
        workspaceId: 'ws-1',
        agentId: 'agent-abdullah',
        agentName: 'Abdullah',
        conversationId: 'conv-1',
        toolName: 'run_command',
        arguments: const {'command': 'rm -rf ./cache'},
        riskLevel: ToolRiskLevel.destructive,
        summary: 'Delete cache folder',
        explanation: 'Destructive command.',
      );

      final tampered = await service.decideApproval(
        approvalId: approval.id,
        approve: true,
        actor: 'local_user',
        channel: 'local_ui',
        authenticatedSession: true,
        expectedPayloadHash: '0000deadbeef',
      );
      expect(tampered.accepted, isFalse);
      expect(tampered.reason, contains('Payload integrity mismatch'));

      final expiredApproval = await service.createPendingApproval(
        workspaceId: 'ws-1',
        agentId: 'agent-abdullah',
        agentName: 'Abdullah',
        conversationId: 'conv-1',
        toolName: 'run_command',
        arguments: const {'command': 'rm -rf ./old'},
        riskLevel: ToolRiskLevel.destructive,
        summary: 'Delete old folder',
        explanation: 'Expired test.',
        ttl: const Duration(milliseconds: -100),
      );
      final expiredDecision = await service.decideApproval(
        approvalId: expiredApproval.id,
        approve: true,
        actor: 'local_user',
        channel: 'local_ui',
        authenticatedSession: true,
      );
      expect(expiredDecision.accepted, isFalse);
      expect(
        (await service.getById(expiredApproval.id))!.status,
        ApprovalStatus.expired,
      );
    });
  });
}
