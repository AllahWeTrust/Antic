import 'dart:convert';
import 'dart:io';

import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/model/universal_connector.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/model/universal_connector_engine.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderConnection _conn({
  required String name,
  required String endpointUrl,
  required UniversalConnectorDefinition def,
  String apiKey = 'sk-secret-test-key-9876543210',
}) => ProviderConnection(
  id: 'conn-$name',
  workspaceId: 'ws-test',
  kind: ProviderKind.customEndpoint,
  name: name,
  endpointUrl: endpointUrl,
  apiKey: apiKey,
  requestTemplate: ProviderRequestTemplateKind.customTemplate,
  templateConfigJson: def.toPrettyJson(),
);

void main() {
  final gateway = ModelProviderGateway(Dio());

  group('UniversalConnectorEngine & ModelProviderGateway — multi-format E2E', () {
    test('1. Custom nested JSON API (custom header auth, nested body & response paths)', () async {
      Map<String, dynamic>? capturedBody;
      String? capturedAuthHeader;
      String? capturedPath;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        capturedPath = req.uri.path;
        capturedAuthHeader = req.headers.value('x-custom-token');
        final raw = await utf8.decoder.bind(req).join();
        capturedBody = jsonDecode(raw) as Map<String, dynamic>;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'data': {
              'result': {
                'text': 'Hello from custom nested API!',
                'reason': 'Checked custom format.',
              },
              'tokens': {'in': 12, 'out': 7},
              'stop': 'completed',
            },
          }),
        );
        await req.response.close();
      });

      final def = UniversalConnectorDefinition(
        name: 'Custom Nested API',
        baseUrl: 'http://127.0.0.1:${server.port}',
        httpMethod: 'POST',
        endpointPath: '/v2/infer',
        authPlacement: AuthPlacement.customHeader,
        authFieldName: 'x-custom-token',
        bodyTemplateJson: jsonEncode({
          'meta': {'model': '{{model}}', 'sys': '{{system}}'},
          'input': '{{prompt}}',
          'params': {'temp': '{{temperature}}'},
        }),
        textPath: 'data.result.text',
        reasoningPath: 'data.result.reason',
        finishReasonPath: 'data.stop',
        inputTokensPath: 'data.tokens.in',
        outputTokensPath: 'data.tokens.out',
        streamFormat: ConnectorStreamFormat.none,
        supportsStreaming: false,
      );

      final res = await gateway.executeInteraction(
        provider: _conn(
          name: 'custom-nested',
          endpointUrl: 'http://127.0.0.1:${server.port}',
          def: def,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'my-custom-v2',
          systemInstructions: 'Be concise.',
          messages: [AnticInteractionMessage.human('Ping custom API')],
          temperature: 0.25,
          stream: false,
        ),
      );

      expect(capturedPath, '/v2/infer');
      expect(capturedAuthHeader, 'sk-secret-test-key-9876543210');
      expect((capturedBody?['meta'] as Map)['model'], 'my-custom-v2');
      expect((capturedBody?['meta'] as Map)['sys'], 'Be concise.');
      expect(capturedBody?['input'], 'Ping custom API');
      expect((capturedBody?['params'] as Map)['temp'], 0.25);

      expect(res.text, 'Hello from custom nested API!');
      expect(res.reasoningText, 'Checked custom format.');
      expect(res.finishReason, 'completed');
      expect(res.usage.inputTokens, 12);
      expect(res.usage.outputTokens, 7);
    });

    test('2. Anthropic-style Messages API (x-api-key, top-level system, SSE streaming)', () async {
      Map<String, dynamic>? capturedBody;
      String? capturedKey;
      String? capturedVersion;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        capturedKey = req.headers.value('x-api-key');
        capturedVersion = req.headers.value('anthropic-version');
        final raw = await utf8.decoder.bind(req).join();
        capturedBody = jsonDecode(raw) as Map<String, dynamic>;

        req.response.headers.set('content-type', 'text/event-stream');
        req.response.write(
          'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Anthropic "}}\n\n',
        );
        req.response.write(
          'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"stream works"}}\n\n',
        );
        req.response.write('data: {"type":"message_stop"}\n\n');
        await req.response.close();
      });

      final def = UniversalConnectorBlueprints.all['Messages API (x-api-key)']!
          .copyWith(baseUrl: 'http://127.0.0.1:${server.port}');

      final chunks = <String>[];
      final res = await gateway.executeInteraction(
        provider: _conn(
          name: 'anthropic-sse',
          endpointUrl: 'http://127.0.0.1:${server.port}',
          def: def,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'claude-3-7-sonnet',
          systemInstructions: 'Act as ANTIC.',
          messages: [AnticInteractionMessage.human('Say hi')],
          stream: true,
        ),
        onStreamEvent: (e) {
          if (e.type == AnticStreamEventType.textDelta && e.text.isNotEmpty) {
            chunks.add(e.text);
          }
        },
      );

      expect(capturedKey, 'sk-secret-test-key-9876543210');
      expect(capturedVersion, '2023-06-01');
      expect(capturedBody?['system'], 'Act as ANTIC.');
      expect(capturedBody?['stream'], true);
      expect(chunks, ['Anthropic ', 'stream works']);
      expect(res.text, 'Anthropic stream works');
    });

    test('3. Gemini-style GenerateContent API (query-param key, {{model}} in path, geminiParts)', () async {
      String? capturedPath;
      String? capturedQueryKey;
      Map<String, dynamic>? capturedBody;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        capturedPath = req.uri.path;
        capturedQueryKey = req.uri.queryParameters['key'];
        final raw = await utf8.decoder.bind(req).join();
        capturedBody = jsonDecode(raw) as Map<String, dynamic>;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Gemini response OK'},
                  ],
                },
                'finishReason': 'STOP',
              },
            ],
            'usageMetadata': {
              'promptTokenCount': 9,
              'candidatesTokenCount': 4,
            },
          }),
        );
        await req.response.close();
      });

      final def = UniversalConnectorBlueprints.all['GenerateContent API (?key=)']!
          .copyWith(baseUrl: 'http://127.0.0.1:${server.port}');

      final res = await gateway.executeInteraction(
        provider: _conn(
          name: 'gemini-gen',
          endpointUrl: 'http://127.0.0.1:${server.port}',
          def: def,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'gemini-2.5-pro',
          systemInstructions: 'System rule',
          messages: [
            AnticInteractionMessage.human('Hi'),
            AnticInteractionMessage.agent('Hello!'),
            AnticInteractionMessage.human('Continue'),
          ],
          stream: false,
        ),
      );

      expect(capturedPath, '/models/gemini-2.5-pro:generateContent');
      expect(capturedQueryKey, 'sk-secret-test-key-9876543210');
      final contents = capturedBody?['contents'] as List;
      expect((contents[1] as Map)['role'], 'model');
      expect(res.text, 'Gemini response OK');
      expect(res.finishReason, 'STOP');
      expect(res.usage.inputTokens, 9);
      expect(res.usage.outputTokens, 4);
    });

    test('4. Local NDJSON streaming API (/api/chat, ollamaImages, NDJSON lines)', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        req.response.headers.set('content-type', 'application/x-ndjson');
        req.response.writeln(
          jsonEncode({
            'message': {'role': 'assistant', 'content': 'Local '},
            'done': false,
          }),
        );
        req.response.writeln(
          jsonEncode({
            'message': {'role': 'assistant', 'content': 'NDJSON!'},
            'done': true,
          }),
        );
        await req.response.close();
      });

      final def = UniversalConnectorBlueprints.all['NDJSON Local Chat (/api/chat)']!
          .copyWith(baseUrl: 'http://127.0.0.1:${server.port}');

      final chunks = <String>[];
      final res = await gateway.executeInteraction(
        provider: _conn(
          name: 'local-ndjson',
          endpointUrl: 'http://127.0.0.1:${server.port}',
          def: def,
          apiKey: '',
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'llama3.2:3b',
          messages: [AnticInteractionMessage.human('Stream local')],
          stream: true,
        ),
        onStreamEvent: (e) {
          if (e.type == AnticStreamEventType.textDelta && e.text.isNotEmpty) {
            chunks.add(e.text);
          }
        },
      );

      expect(chunks, ['Local ', 'NDJSON!']);
      expect(res.text, 'Local NDJSON!');
    });

    test('5. Tool-call extraction normalizes provider tool calls', () {
      final def =
          UniversalConnectorBlueprints.all['Chat Completions (JSON / SSE)']!;
      final parsed = UniversalConnectorEngine.parseResponse(
        {
          'choices': [
            {
              'message': {
                'content': '',
                'tool_calls': [
                  {
                    'id': 'call_42',
                    'type': 'function',
                    'function': {
                      'name': 'search_docs',
                      'arguments': '{"query":"antic"}',
                    },
                  },
                ],
              },
              'finish_reason': 'tool_calls',
            },
          ],
        },
        def,
      );

      expect(parsed.toolCalls.length, 1);
      expect(parsed.toolCalls.first.id, 'call_42');
      expect(parsed.toolCalls.first.name, 'search_docs');
      expect(parsed.toolCalls.first.arguments, {'query': 'antic'});
    });

    test('6. Multimodal capability enforcement rejects images when supportsVision is false', () {
      const defNoVision = UniversalConnectorDefinition(
        baseUrl: 'https://api.example.com',
        supportsVision: false,
      );
      const reqWithImage = AnticInteractionRequest(
        modelIdentifier: 'text-only-model',
        messages: [
          AnticInteractionMessage(
            role: AnticMessageRole.human,
            parts: [
              AnticContentPart.text('Describe this'),
              AnticContentPart.imageBase64('AQID', mimeType: 'image/png'),
            ],
          ),
        ],
      );

      expect(
        () => UniversalConnectorEngine.buildRequest(
          request: reqWithImage,
          connection: _conn(
            name: 'no-vision',
            endpointUrl: 'https://api.example.com',
            def: defNoVision,
          ),
          def: defNoVision,
        ),
        throwsException,
      );

      final defWithVision = defNoVision.copyWith(supportsVision: true);
      final built = UniversalConnectorEngine.buildRequest(
        request: reqWithImage,
        connection: _conn(
          name: 'with-vision',
          endpointUrl: 'https://api.example.com',
          def: defWithVision,
        ),
        def: defWithVision,
      );
      final msgs = built.body['messages'] as List;
      final parts = (msgs.first as Map)['content'] as List;
      expect(parts.length, 2);
      expect((parts[1] as Map)['type'], 'image_url');
    });

    test('7. OpenAPI 3.x import & Connector JSON round-trip export/import', () {
      const openApiJson = '''{
        "openapi": "3.0.3",
        "info": {"title": "Acme Inference API", "version": "1.0"},
        "servers": [{"url": "https://inference.acme.ai/v1"}],
        "components": {
          "securitySchemes": {
            "ApiKeyAuth": {"type": "apiKey", "in": "header", "name": "X-Acme-Key"}
          }
        },
        "paths": {
          "/completions/chat": {
            "post": {
              "summary": "Chat inference"
            }
          },
          "/models": {
            "get": {
              "summary": "List models"
            }
          }
        }
      }''';

      final imported = UniversalConnectorImporter.importJson(openApiJson);
      expect(imported.name, 'Acme Inference API');
      expect(imported.baseUrl, 'https://inference.acme.ai/v1');
      expect(imported.endpointPath, '/completions/chat');
      expect(imported.authPlacement, AuthPlacement.customHeader);
      expect(imported.authFieldName, 'X-Acme-Key');

      final roundTripped = UniversalConnectorImporter.importJson(
        imported.toPrettyJson(),
      );
      expect(roundTripped.name, imported.name);
      expect(roundTripped.baseUrl, imported.baseUrl);
      expect(roundTripped.endpointPath, imported.endpointPath);
      expect(roundTripped.authFieldName, imported.authFieldName);
    });

    test('8. Configurable model discovery extracts models via custom paths', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        expect(req.uri.path, '/catalog/list');
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'catalog': {
              'items': [
                {'slug': 'acme-fast-8b'},
                {'slug': 'acme-pro-70b'},
              ],
            },
          }),
        );
        await req.response.close();
      });

      final def = UniversalConnectorDefinition(
        name: 'Custom Discovery',
        baseUrl: 'http://127.0.0.1:${server.port}',
        modelsDiscoveryPath: '/catalog/list',
        modelsListPath: 'catalog.items',
        modelIdField: 'slug',
      );

      final verified = await gateway.verifyConnection(
        _conn(
          name: 'custom-disc',
          endpointUrl: 'http://127.0.0.1:${server.port}',
          def: def,
        ),
      );
      expect(verified.ok, isTrue);
      expect(verified.discoveredModels, ['acme-fast-8b', 'acme-pro-70b']);
    });

    test('9. runConnectorTest diagnostics redacts credentials in headers and URLs', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Diagnostic OK'},
                'finish_reason': 'stop',
              },
            ],
          }),
        );
        await req.response.close();
      });

      const secret = 'sk-super-secret-credential-xyz';
      final def =
          UniversalConnectorBlueprints.all['Chat Completions (JSON / SSE)']!
              .copyWith(
                baseUrl: 'http://127.0.0.1:${server.port}',
                streamFormat: ConnectorStreamFormat.none,
              );

      final diag = await gateway.runConnectorTest(
        connection: _conn(
          name: 'diag-test',
          endpointUrl: 'http://127.0.0.1:${server.port}',
          def: def,
          apiKey: secret,
        ),
        def: def,
        modelIdentifier: 'test-model',
        prompt: 'Hello',
        stream: false,
      );

      expect(diag.error, isNull);
      expect(diag.statusCode, 200);
      expect(diag.parsedResponse?.text, 'Diagnostic OK');
      expect(diag.sanitizedHeaders['Authorization'], isNot(contains(secret)));
      expect(diag.sanitizedHeaders['Authorization'], contains('••••'));
      expect(diag.sanitizedUrl, isNot(contains(secret)));
    });
  });
}
