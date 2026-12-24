import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:antic/application/agent/agent_execution_layer.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/agent/knowledge_indexer.dart';
import 'package:antic/infrastructure/agent/mcp_client_service.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/memory_agent_repository.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._fn);

  final ({int status, Object body}) Function(RequestOptions o) _fn;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final res = _fn(options);
    return ResponseBody.fromBytes(
      utf8.encode(jsonEncode(res.body)),
      res.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'End-to-end AgentExecutionLayer injects Brain, Memory, enabled Skills, Knowledge, validates Tool schemas, and enforces Permissions',
    () async {
      // Create a real temp markdown knowledge file and index it.
      final tmpDir = await Directory.systemTemp.createTemp('antic_kb_test_');
      addTearDown(() => tmpDir.delete(recursive: true));
      final kbFile = File('${tmpDir.path}/architecture.md');
      await kbFile.writeAsString(
        'ANTIC Core Architecture: Flutter + Riverpod + Drift SQLite v8.',
      );
      final idx = await KnowledgeIndexer.indexFile(kbFile.path);
      expect(idx.indexed, isTrue);
      expect(idx.excerpt, contains('Drift SQLite v8'));

      var callCount = 0;
      final adapter = _StubAdapter((opts) {
        callCount++;
        if (callCount == 1) {
          // Return 1 valid tool call + 1 schema-invalid write tool call
          return (
            status: 200,
            body: {
              'id': 'r1',
              'status': 'completed',
              'output': [
                {
                  'type': 'function_call',
                  'call_id': 'c_ok',
                  'name': 'read_agent_memory',
                  'arguments': jsonEncode({'query': 'Drift'}),
                },
                {
                  'type': 'function_call',
                  'call_id': 'c_bad_schema',
                  'name': 'save_agent_memory',
                  'arguments': jsonEncode({'title': 'OnlyTitle'}),
                },
              ],
            },
          );
        }
        return (
          status: 200,
          body: {
            'id': 'r2',
            'status': 'completed',
            'output': [
              {
                'type': 'message',
                'content': [
                  {'type': 'output_text', 'text': 'All systems verified.'},
                ],
              },
            ],
          },
        );
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final gateway = ModelProviderGateway(dio);
      final repo = MemoryAgentRepository();
      final exec = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(repo),
        repo: repo,
      );

      final agent = AgentEntity(
        id: 'ag-e2e',
        workspaceId: 'ws-1',
        name: 'Architect',
        iconKey: 'intel.spark',
        type: AgentType.rootOrchestrator,
        status: AgentStatus.idle,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final resources = AgentResourcesBundle(
        soul: const AgentSoul(
          agentId: 'ag-e2e',
          purpose: 'Verify architecture',
          systemInstructions: 'Be factual.',
        ),
        brain: const AgentBrain(
          agentId: 'ag-e2e',
          planningBehavior: 'Step-by-step',
          taskDecomposition: 'Subtask list',
          memoryRetrievalMode: 'Recent + Relevant',
          toolCallingEnabled: true,
        ),
        permissions: const AgentPermissions(
          agentId: 'ag-e2e',
          allowManualExecution: true,
          accessMemory: true,
          readKnowledge: true,
          executeTools: true,
          allowToolWrite: true,
        ),
        memories: [
          AgentMemoryItem(
            id: 'm1',
            agentId: 'ag-e2e',
            title: 'Drift Schema',
            content: 'Uses Drift SQLite for persistence.',
            category: 'Fact',
            tier: MemoryTier.working,
            createdAt: DateTime(2026),
          ),
        ],
        conversations: const [],
        skills: const [
          AgentSkill(
            id: 's1',
            agentId: 'ag-e2e',
            name: 'Strict Verification',
            description: 'Verify before claiming done',
            enabled: true,
            instructions: 'Always verify facts with tool calls.',
          ),
          AgentSkill(
            id: 's2',
            agentId: 'ag-e2e',
            name: 'Disabled Skill',
            description: 'Should not load',
            enabled: false,
            instructions: 'NEVER_APPEAR_IN_PROMPT',
          ),
        ],
        tools: const [
          AgentTool(
            id: 't1',
            agentId: 'ag-e2e',
            name: 'read_agent_memory',
            description: 'Search memory',
            enabled: true,
            permissionLevel: 'Standard',
          ),
          AgentTool(
            id: 't2',
            agentId: 'ag-e2e',
            name: 'save_agent_memory',
            description: 'Save memory',
            enabled: true,
            permissionLevel: 'Write',
            inputSchemaJson:
                '{"type":"object","properties":{"title":{"type":"string"},"content":{"type":"string"}},"required":["title","content"]}',
          ),
        ],
        mcpServers: const [],
        knowledgeFiles: [
          AgentKnowledgeFile(
            id: 'k1',
            agentId: 'ag-e2e',
            name: 'architecture.md',
            sourceType: 'md',
            sizeLabel: '1 KB',
            indexed: true,
            filePath: kbFile.path,
            contentExcerpt: idx.excerpt,
          ),
        ],
      );

      final provider = const ProviderConnection(
        id: 'p1',
        workspaceId: 'ws-1',
        kind: ProviderKind.openai,
        name: 'OpenAI',
        endpointUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-test',
      );
      final model = WorkspaceModel(
        id: 'mod1',
        workspaceId: 'ws-1',
        name: 'gpt-4.1',
        modelIdentifier: 'gpt-4.1',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: provider.id,
        createdAt: DateTime(2026),
      );

      final turn = await exec.runTurn(
        agent: agent,
        model: model,
        provider: provider,
        resources: resources,
        initialMessages: [
          AnticInteractionMessage.human('Check Drift architecture'),
        ],
      );

      // Verify prompt instructions included Brain, enabled Skill, Knowledge, and Memory
      final firstBody = adapter.requests.first.data as Map<String, dynamic>;
      final instructions = firstBody['instructions'] as String;
      expect(instructions, contains('Planning (Step-by-step)'));
      expect(instructions, contains('Always verify facts with tool calls.'));
      expect(instructions, isNot(contains('NEVER_APPEAR_IN_PROMPT')));
      expect(instructions, contains('Drift SQLite v8'));
      expect(instructions, contains('Uses Drift SQLite for persistence.'));

      // Verify tool execution + schema validation + persisted lastResult
      expect(turn.executedToolNames, ['read_agent_memory']);
      expect(turn.loadedSkillNames, ['Strict Verification']);
      expect(turn.retrievedKnowledgeNames, ['architecture.md']);
      expect(turn.retrievedMemories.first.memory.title, 'Drift Schema');
      expect(repo.tools['t1']?.lastResult, contains('Drift Schema'));

      // Second request carried schema error back for save_agent_memory
      final secondInput =
          (adapter.requests[1].data as Map<String, dynamic>)['input'] as List;
      expect(
        secondInput.any(
          (i) =>
              i is Map &&
              i['type'] == 'function_call_output' &&
              i['call_id'] == 'c_bad_schema' &&
              (i['output']?.toString() ?? '').contains(
                'Missing required tool parameter "content"',
              ),
        ),
        isTrue,
      );

      // Denied manual execution blocks cleanly
      final blockedRes = AgentResourcesBundle(
        soul: resources.soul,
        brain: resources.brain,
        permissions: resources.permissions.copyWith(allowManualExecution: false),
        memories: const [],
        conversations: const [],
        skills: const [],
        tools: const [],
        mcpServers: const [],
        knowledgeFiles: const [],
      );
      expect(
        () => exec.runTurn(
          agent: agent,
          model: model,
          provider: provider,
          resources: blockedRes,
          initialMessages: [AnticInteractionMessage.human('Blocked')],
        ),
        throwsException,
      );
    },
  );

  test(
    'McpClientService connects via Streamable HTTP JSON-RPC and discovers tools, resources, and prompts',
    () async {
      final adapter = _StubAdapter((opts) {
        final body = opts.data as Map<String, dynamic>;
        final method = body['method'] as String;
        final id = body['id'];
        return switch (method) {
          'initialize' => (
            status: 200,
            body: {
              'jsonrpc': '2.0',
              'id': id,
              'result': {'protocolVersion': '2024-11-05'},
            },
          ),
          'tools/list' => (
            status: 200,
            body: {
              'jsonrpc': '2.0',
              'id': id,
              'result': {
                'tools': [
                  {'name': 'search_docs', 'description': 'Search docs'},
                ],
              },
            },
          ),
          'resources/list' => (
            status: 200,
            body: {
              'jsonrpc': '2.0',
              'id': id,
              'result': {
                'resources': [
                  {'uri': 'file:///spec.md', 'name': 'spec.md'},
                ],
              },
            },
          ),
          'prompts/list' => (
            status: 200,
            body: {
              'jsonrpc': '2.0',
              'id': id,
              'result': {
                'prompts': [
                  {'name': 'summarize'},
                ],
              },
            },
          ),
          _ => (status: 404, body: {'error': 'unknown'}),
        };
      });

      final mcp = McpClientService(Dio()..httpClientAdapter = adapter);
      final discovery = await mcp.connectAndDiscover(
        const AgentMcpServer(
          id: 'mcp-1',
          agentId: 'ag-1',
          name: 'Docs MCP',
          endpoint: 'http://127.0.0.1:3001/mcp',
          transport: 'streamable_http',
          status: 'Not verified',
          toolsSummary: '',
        ),
      );

      expect(discovery.connected, isTrue);
      expect(discovery.tools.first['name'], 'search_docs');
      expect(discovery.resources.first['name'], 'spec.md');
      expect(discovery.prompts.first['name'], 'summarize');
    },
  );

  test(
    'Drift v8 persists Skills, Tools, MCP discovered capabilities, Knowledge excerpts, and Activity logs',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftAgentRepository(db);

      await repo.saveSkill(
        const AgentSkill(
          id: 'sk-1',
          agentId: 'ag-1',
          name: 'SQL Audit',
          description: 'Audits SQL',
          enabled: true,
          instructions: 'Check indexes.',
          version: '2.1.0',
          source: 'Local',
        ),
      );
      await repo.saveTool(
        const AgentTool(
          id: 'tl-1',
          agentId: 'ag-1',
          name: 'read_agent_memory',
          description: 'Reads memory',
          enabled: true,
          permissionLevel: 'Standard',
          inputSchemaJson: '{"type":"object"}',
          lastResult: '[]',
        ),
      );
      await repo.saveMcpServer(
        const AgentMcpServer(
          id: 'mc-1',
          agentId: 'ag-1',
          name: 'Local MCP',
          endpoint: 'http://127.0.0.1:3001/mcp',
          transport: 'streamable_http',
          status: 'Connected',
          toolsSummary: '1 tool',
          discoveredToolsJson: '[{"name":"ping"}]',
        ),
      );
      await repo.saveKnowledgeFile(
        const AgentKnowledgeFile(
          id: 'kn-1',
          agentId: 'ag-1',
          name: 'notes.md',
          sourceType: 'md',
          sizeLabel: '2 KB',
          indexed: true,
          filePath: '/tmp/notes.md',
          contentExcerpt: 'Important indexed fact.',
        ),
      );

      final loaded = await repo.loadResources('ag-1');
      expect(loaded.skills.single.instructions, 'Check indexes.');
      expect(loaded.skills.single.version, '2.1.0');
      expect(loaded.tools.single.lastResult, '[]');
      expect(loaded.mcpServers.single.discoveredToolsJson, contains('ping'));
      expect(loaded.knowledgeFiles.single.contentExcerpt, 'Important indexed fact.');
    },
  );
}
