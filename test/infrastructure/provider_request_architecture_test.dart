import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:antic/application/agent/agent_execution_layer.dart';
import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/memory_agent_repository.dart';

typedef _MockResponder = ({
  int statusCode,
  Map<String, List<String>> headers,
  List<int> bodyBytes,
}) Function(RequestOptions options);

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final _MockResponder _handler;
  final List<RequestOptions> captured = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    captured.add(options);
    final res = _handler(options);
    return ResponseBody.fromBytes(
      res.bodyBytes,
      res.statusCode,
      headers: res.headers,
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  AgentEntity makeAgent() => AgentEntity(
    id: 'ag-1',
    workspaceId: 'ws-1',
    name: 'Research Agent',
    iconKey: 'intel.spark',
    type: AgentType.rootOrchestrator,
    status: AgentStatus.idle,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  AgentResourcesBundle makeResources({bool allowWrite = false}) =>
      AgentResourcesBundle(
        soul: const AgentSoul(
          agentId: 'ag-1',
          purpose: 'Research thoroughly',
          systemInstructions: 'Always cite agent memory.',
        ),
        brain: const AgentBrain(agentId: 'ag-1', toolCallingEnabled: true),
        permissions: AgentPermissions(
          agentId: 'ag-1',
          executeTools: true,
          allowToolWrite: allowWrite,
          allowManualExecution: true,
        ),
        memories: [
          AgentMemoryItem(
            id: 'mem-1',
            agentId: 'ag-1',
            title: 'Architecture Note',
            content: 'ANTIC uses Drift SQLite and Flutter.',
            category: 'Fact',
            createdAt: DateTime(2026),
          ),
        ],
        conversations: const [],
        skills: const [],
        tools: const [
          AgentTool(
            id: 't-read',
            agentId: 'ag-1',
            name: 'read_agent_memory',
            description: 'Search agent memory',
            enabled: true,
            permissionLevel: 'Standard',
          ),
          AgentTool(
            id: 't-write',
            agentId: 'ag-1',
            name: 'save_agent_memory',
            description: 'Persist memory item',
            enabled: true,
            permissionLevel: 'Write',
          ),
        ],
        mcpServers: const [],
        knowledgeFiles: const [],
      );

  test(
    'OpenAI Responses API executes full agentic tool-call loop, enforces permissions, and redacts credentials',
    () async {
      var step = 0;
      final adapter = _RecordingAdapter((opts) {
        step++;
        if (step == 1) {
          return (
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
            bodyBytes: utf8.encode(
              jsonEncode({
                'id': 'resp_1',
                'status': 'completed',
                'output': [
                  {
                    'type': 'function_call',
                    'call_id': 'call_read_1',
                    'name': 'read_agent_memory',
                    'arguments': jsonEncode({'query': 'Drift'}),
                  },
                  {
                    'type': 'function_call',
                    'call_id': 'call_write_1',
                    'name': 'save_agent_memory',
                    'arguments': jsonEncode({
                      'title': 'Unauthorized',
                      'content': 'Should be blocked',
                    }),
                  },
                ],
              }),
            ),
          );
        }
        return (
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
          bodyBytes: utf8.encode(
            jsonEncode({
              'id': 'resp_2',
              'status': 'completed',
              'output': [
                {
                  'type': 'message',
                  'content': [
                    {
                      'type': 'output_text',
                      'text': 'Confirmed: ANTIC uses Drift SQLite.',
                    },
                  ],
                },
              ],
              'usage': {'input_tokens': 42, 'output_tokens': 12},
            }),
          ),
        );
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final gateway = ModelProviderGateway(dio);
      final repo = MemoryAgentRepository();
      final exec = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(repo),
      );

      final provider = const ProviderConnection(
        id: 'p-openai',
        workspaceId: 'ws-1',
        kind: ProviderKind.openai,
        name: 'OpenAI Native',
        endpointUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-super-secret-key',
      );
      final model = WorkspaceModel(
        id: 'm-1',
        workspaceId: 'ws-1',
        name: 'o3-mini',
        modelIdentifier: 'o3-mini',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: provider.id,
        createdAt: DateTime(2026),
      );

      final turn = await exec.runTurn(
        agent: makeAgent(),
        model: model,
        provider: provider,
        resources: makeResources(allowWrite: false),
        initialMessages: [AnticInteractionMessage.human('What DB does ANTIC use?')],
        reasoning: const AnticReasoningConfig(enabled: true, effort: 'high'),
      );

      expect(turn.iterations, 2);
      expect(turn.executedToolNames, ['read_agent_memory']);
      expect(repo.memories, isEmpty); // write tool was blocked by Permissions!
      expect(turn.finalResponse.text, 'Confirmed: ANTIC uses Drift SQLite.');

      // Verify native OpenAI Responses endpoint & payload structure
      expect(adapter.captured.first.uri.path, '/v1/responses');
      final firstBody = adapter.captured.first.data as Map<String, dynamic>;
      expect(firstBody['reasoning'], {'effort': 'high'});
      expect(firstBody['instructions'], contains('Always cite agent memory.'));

      // Second request carried function_call_output back in native format
      final secondInput =
          (adapter.captured[1].data as Map<String, dynamic>)['input'] as List;
      expect(
        secondInput.any(
          (i) =>
              i is Map &&
              i['type'] == 'function_call_output' &&
              i['call_id'] == 'call_read_1' &&
              (i['output'] as String).contains('Drift SQLite'),
        ),
        isTrue,
      );
      expect(
        secondInput.any(
          (i) =>
              i is Map &&
              i['type'] == 'function_call_output' &&
              i['call_id'] == 'call_write_1' &&
              (i['output'] as String).contains('Permission denied'),
        ),
        isTrue,
      );

      // Request Inspector never exposes secret API key
      final rec = gateway.recentInspections.first;
      expect(rec.template, ProviderRequestTemplateKind.openaiResponses);
      expect(rec.sanitizedHeaders['Authorization'], 'Bearer ••••••••');
      expect(rec.sanitizedHeaders.toString(), isNot(contains('sk-super-secret')));
    },
  );

  test(
    'Anthropic Messages API builds native thinking + tool_use/tool_result and parses SSE streaming',
    () async {
      final adapter = _RecordingAdapter((opts) {
        final body = opts.data as Map<String, dynamic>;
        if (body['stream'] == true) {
          const sse =
              'data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"Checking memory..."}}\n'
              'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Hello "}}\n'
              'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"world"}}\n'
              'data: {"type":"message_stop"}\n';
          return (
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['text/event-stream'],
            },
            bodyBytes: utf8.encode(sse),
          );
        }
        return (
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
          bodyBytes: utf8.encode(
            jsonEncode({
              'id': 'msg_1',
              'stop_reason': 'end_turn',
              'content': [
                {'type': 'thinking', 'thinking': 'Deep thought'},
                {'type': 'text', 'text': 'Anthropic native reply'},
              ],
              'usage': {'input_tokens': 10, 'output_tokens': 5},
            }),
          ),
        );
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final gateway = ModelProviderGateway(dio);
      final provider = const ProviderConnection(
        id: 'p-ant',
        workspaceId: 'ws-1',
        kind: ProviderKind.anthropic,
        name: 'Anthropic',
        endpointUrl: 'https://api.anthropic.com/v1',
        apiKey: 'sk-ant-secret',
      );

      final deltas = <String>[];
      final res = await gateway.executeInteraction(
        provider: provider,
        request: AnticInteractionRequest(
          modelIdentifier: 'claude-3.7-sonnet',
          systemInstructions: 'Be concise.',
          stream: true,
          reasoning: const AnticReasoningConfig(
            enabled: true,
            effort: 'extended',
          ),
          messages: [AnticInteractionMessage.human('Hi')],
        ),
        onStreamEvent: (ev) {
          if (ev.type == AnticStreamEventType.textDelta) deltas.add(ev.text);
        },
      );

      expect(adapter.captured.first.uri.path, '/v1/messages');
      expect(adapter.captured.first.headers['anthropic-version'], '2023-06-01');
      final sent = adapter.captured.first.data as Map<String, dynamic>;
      expect(sent['thinking'], isA<Map>());
      expect(deltas, ['Hello ', 'world']);
      expect(res.text, 'Hello world');
      expect(res.reasoningText, 'Checking memory...');
      expect(gateway.recentInspections.first.sanitizedHeaders['x-api-key'], '••••••••');
    },
  );

  test(
    'Google Gemini GenerateContent API executes tool call loop and sanitizes ?key= in URL',
    () async {
      var step = 0;
      final adapter = _RecordingAdapter((opts) {
        step++;
        if (step == 1) {
          return (
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
            bodyBytes: utf8.encode(
              jsonEncode({
                'candidates': [
                  {
                    'finishReason': 'STOP',
                    'content': {
                      'parts': [
                        {
                          'functionCall': {
                            'name': 'read_agent_memory',
                            'args': {'query': 'ANTIC'},
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
            ),
          );
        }
        return (
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
          bodyBytes: utf8.encode(
            jsonEncode({
              'candidates': [
                {
                  'finishReason': 'STOP',
                  'content': {
                    'parts': [
                      {'thought': true, 'text': 'Memory confirms Flutter.'},
                      {'text': 'Gemini confirmed: Flutter + Drift.'},
                    ],
                  },
                },
              ],
              'usageMetadata': {
                'promptTokenCount': 20,
                'candidatesTokenCount': 8,
                'thoughtsTokenCount': 5,
              },
            }),
          ),
        );
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final gateway = ModelProviderGateway(dio);
      final exec = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
      );
      final provider = const ProviderConnection(
        id: 'p-gem',
        workspaceId: 'ws-1',
        kind: ProviderKind.googleGemini,
        name: 'Google Gemini',
        endpointUrl: 'https://generativelanguage.googleapis.com/v1beta',
        apiKey: 'AIza-secret-gemini-key',
      );
      final model = WorkspaceModel(
        id: 'm-gem',
        workspaceId: 'ws-1',
        name: 'gemini-2.5-pro',
        modelIdentifier: 'gemini-2.5-pro',
        category: ModelCategory.remoteApi,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: provider.id,
        createdAt: DateTime(2026),
      );

      final turn = await exec.runTurn(
        agent: makeAgent(),
        model: model,
        provider: provider,
        resources: makeResources(),
        initialMessages: [AnticInteractionMessage.human('Stack?')],
        reasoning: const AnticReasoningConfig(enabled: true, effort: 'medium'),
      );

      expect(
        adapter.captured.first.uri.path,
        '/v1beta/models/gemini-2.5-pro:generateContent',
      );
      expect(turn.iterations, 2);
      expect(turn.finalResponse.text, 'Gemini confirmed: Flutter + Drift.');
      expect(turn.finalResponse.reasoningText, 'Memory confirms Flutter.');
      expect(turn.finalResponse.usage.reasoningTokens, 5);
      expect(
        gateway.recentInspections.first.sanitizedUrl,
        isNot(contains('AIza-secret')),
      );
    },
  );

  test(
    'OpenAI-Compatible endpoint normalizes tool calls and continues interaction',
    () async {
      var step = 0;
      final adapter = _RecordingAdapter((opts) {
        step++;
        if (step == 1) {
          return (
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
            bodyBytes: utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'finish_reason': 'tool_calls',
                    'message': {
                      'role': 'assistant',
                      'content': null,
                      'tool_calls': [
                        {
                          'id': 'tc_1',
                          'type': 'function',
                          'function': {
                            'name': 'read_agent_memory',
                            'arguments': '{}',
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
            ),
          );
        }
        return (
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
          bodyBytes: utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {
                    'role': 'assistant',
                    'content': 'OpenAI-compatible tool loop complete.',
                  },
                },
              ],
            }),
          ),
        );
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final gateway = ModelProviderGateway(dio);
      final exec = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(MemoryAgentRepository()),
      );
      final provider = const ProviderConnection(
        id: 'p-compat',
        workspaceId: 'ws-1',
        kind: ProviderKind.openaiCompatible,
        name: 'Local vLLM',
        endpointUrl: 'http://127.0.0.1:8000/v1',
      );
      final model = WorkspaceModel(
        id: 'm-compat',
        workspaceId: 'ws-1',
        name: 'qwen2.5-7b',
        modelIdentifier: 'qwen2.5-7b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.providerApi,
        format: ModelFormat.remoteApi,
        providerConnectionId: provider.id,
        createdAt: DateTime(2026),
      );

      final turn = await exec.runTurn(
        agent: makeAgent(),
        model: model,
        provider: provider,
        resources: makeResources(),
        initialMessages: [AnticInteractionMessage.human('Check memory')],
      );

      expect(adapter.captured.first.uri.path, '/v1/chat/completions');
      expect(turn.iterations, 2);
      expect(turn.executedToolNames, ['read_agent_memory']);
      expect(turn.finalResponse.text, 'OpenAI-compatible tool loop complete.');
    },
  );

  test(
    'Switching a connection requestTemplate and templateConfigJson changes the actual wire HTTP request',
    () async {
      final adapter = _RecordingAdapter((opts) {
        return (
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
          bodyBytes: utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {'role': 'assistant', 'content': 'Custom ok'},
                },
              ],
            }),
          ),
        );
      });

      final dio = Dio()..httpClientAdapter = adapter;
      final gateway = ModelProviderGateway(dio);

      final customCfg = const ProviderTemplateConfig(
        httpMethod: 'POST',
        endpointPath: '/v2/custom-chat',
        authPlacement: AuthPlacement.customHeader,
        authFieldName: 'X-Custom-Auth',
        extraHeaders: {'X-Workspace-Tag': 'antic'},
        queryParams: {'api-version': '2026-01'},
      );
      final conn = ProviderConnection(
        id: 'p-custom-tpl',
        workspaceId: 'ws-1',
        kind: ProviderKind.openai,
        name: 'Custom OpenAI Proxy',
        endpointUrl: 'https://proxy.example.com',
        apiKey: 'secret-proxy-token',
        requestTemplate: ProviderRequestTemplateKind.openaiChatCompletions,
        templateConfigJson: jsonEncode(customCfg.toJson()),
      );

      final res = await gateway.executeInteraction(
        provider: conn,
        request: AnticInteractionRequest(
          modelIdentifier: 'gpt-4.1',
          messages: [AnticInteractionMessage.human('Ping')],
        ),
      );

      expect(res.text, 'Custom ok');
      final sent = adapter.captured.first;
      expect(sent.uri.path, '/v2/custom-chat');
      expect(sent.uri.queryParameters['api-version'], '2026-01');
      expect(sent.headers['X-Custom-Auth'], 'secret-proxy-token');
      expect(sent.headers['X-Workspace-Tag'], 'antic');
      expect(sent.headers.containsKey('Authorization'), isFalse);

      // Sanitized inspector redacts X-Custom-Auth
      final rec = gateway.recentInspections.first;
      expect(rec.sanitizedHeaders['X-Custom-Auth'], '••••••••');
      expect(rec.sanitizedHeaders['X-Workspace-Tag'], 'antic');
    },
  );
}
