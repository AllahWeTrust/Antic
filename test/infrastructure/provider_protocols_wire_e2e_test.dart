import 'dart:convert';
import 'dart:io';

import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// End-to-end live HTTP wire test proving ALL 6 third-party & local provider
/// protocols work cleanly over real HTTP/SSE/NDJSON through [ModelProviderGateway]:
///   1. OpenAI Responses API (streaming text + reasoning + tool call + native image_generation)
///   2. Anthropic Messages API (x-api-key + streaming thinking + text + tool_use input_json_delta)
///   3. Google Gemini GenerateContent API (query key + responseModalities TEXT/IMAGE + thought + functionCall + inlineData image)
///   4. OpenAI-Compatible / OpenRouter API (Bearer + reasoning_content + text + images[])
///   5. Ollama Native Chat API (NDJSON streaming thinking + content + tool_calls)
///   6. Custom Endpoint API (custom auth + request/response round-trip)
void main() {
  const tinyPngB64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

  late HttpServer server;
  late String baseUrl;
  final capturedHeaders = <String, Map<String, String>>{};
  final capturedBodies = <String, Map<String, dynamic>>{};

  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      final rawBody = await utf8.decoder.bind(req).join();
      final body = rawBody.trim().isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(rawBody) as Map);
      final hdrs = <String, String>{};
      req.headers.forEach((k, v) => hdrs[k.toLowerCase()] = v.join(','));
      capturedHeaders[path] = hdrs;
      capturedBodies[path] = body;

      // 1. OpenAI Responses API (SSE)
      if (path == '/openai/v1/responses') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('text', 'event-stream');
        final events = [
          'data: {"type":"response.reasoning_summary_text.delta","delta":"Planning visual composition. "}\n\n',
          'data: {"type":"response.image_generation_call.in_progress"}\n\n',
          'data: {"type":"response.image_generation_call.partial_image","partial_image_b64":"$tinyPngB64"}\n\n',
          'data: {"type":"response.output_item.done","item":{"type":"image_generation_call","result":"$tinyPngB64","revised_prompt":"Emerald geometric emblem"}}\n\n',
          'data: {"type":"response.output_text.delta","delta":"OpenAI live reply ready."}\n\n',
          'data: {"type":"response.output_item.done","item":{"type":"function_call","call_id":"call_oa_1","name":"antic_discover_platform","arguments":"{\\"include_api_routes\\":false}"}}\n\n',
          'data: {"type":"response.completed"}\n\n',
        ];
        for (final e in events) {
          req.response.write(e);
        }
        await req.response.close();
        return;
      }

      // 2. Anthropic Messages API (SSE)
      if (path == '/anthropic/v1/messages') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('text', 'event-stream');
        final events = [
          'data: {"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"Analyzing CRM audit metrics."}}\n\n',
          'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"Anthropic live reply ready."}}\n\n',
          'data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"toolu_anth_1","name":"antic_manage_agents","input":{}}}\n\n',
          'data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\\"action\\":\\"list\\"}"}}\n\n',
          'data: {"type":"content_block_stop","index":1}\n\n',
          'data: {"type":"message_stop"}\n\n',
        ];
        for (final e in events) {
          req.response.write(e);
        }
        await req.response.close();
        return;
      }

      // 3. Google Gemini GenerateContent API (SSE)
      if (path.startsWith('/gemini/v1beta/models/') &&
          path.endsWith(':streamGenerateContent')) {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('text', 'event-stream');
        final chunk1 = jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'thought': true, 'text': 'Composing Gemini image + summary.'},
                  {'text': 'Gemini live reply ready.'},
                  {
                    'inlineData': {'mimeType': 'image/png', 'data': tinyPngB64},
                  },
                  {
                    'functionCall': {
                      'name': 'antic_discover_platform',
                      'args': {'include_api_routes': true},
                    },
                  },
                ],
              },
              'finishReason': 'STOP',
            },
          ],
        });
        req.response.write('data: $chunk1\n\n');
        await req.response.close();
        return;
      }

      // 4. OpenRouter / OpenAI-Compatible Chat Completions (SSE)
      if (path == '/openrouter/v1/chat/completions') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('text', 'event-stream');
        final events = [
          'data: {"choices":[{"delta":{"reasoning_content":"Evaluating DeepSeek path."}}]}\n\n',
          'data: {"choices":[{"delta":{"content":"OpenRouter live reply ready.","images":[{"type":"image_url","image_url":{"url":"data:image/png;base64,$tinyPngB64"}}]}}]}\n\n',
          'data: [DONE]\n\n',
        ];
        for (final e in events) {
          req.response.write(e);
        }
        await req.response.close();
        return;
      }

      // 5. Ollama Native Chat API (NDJSON)
      if (path == '/ollama/api/chat') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('application', 'x-ndjson');
        req.response.writeln(jsonEncode({
          'message': {'role': 'assistant', 'thinking': 'Local Ollama thought.'},
          'done': false,
        }));
        req.response.writeln(jsonEncode({
          'message': {
            'role': 'assistant',
            'content': 'Ollama live reply ready.',
            'tool_calls': [
              {
                'function': {
                  'name': 'antic_manage_settings',
                  'arguments': {'scope': 'app', 'action': 'get'},
                },
              },
            ],
          },
          'done': true,
        }));
        await req.response.close();
        return;
      }

      // 6. Custom Endpoint (JSON non-stream)
      if (path == '/custom/v1/chat/completions') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Custom endpoint live reply ready.'},
              'finish_reason': 'stop',
            },
          ],
          'usage': {'prompt_tokens': 12, 'completion_tokens': 8},
        }));
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });
  });

  tearDownAll(() async {
    await server.close(force: true);
  });

  test(
    'All 6 provider protocols (OpenAI Responses, Anthropic Messages, Gemini GenerateContent, OpenAI-Compatible/OpenRouter, Ollama Native, Custom) succeed end-to-end over live HTTP/SSE/NDJSON',
    () async {
      final gateway = ModelProviderGateway(Dio());
      final testTool = const AnticToolDefinition(
        name: 'antic_discover_platform',
        description: 'Discover ANTIC state',
        parametersSchema: {'type': 'object', 'properties': {}},
      );

      // 1. OpenAI Responses API
      final oaMediaEvents = <AnticStreamEventType>[];
      final oaRes = await gateway.executeInteraction(
        provider: ProviderConnection(
          id: 'p-oa',
          workspaceId: 'ws-wire',
          kind: ProviderKind.openai,
          name: 'OpenAI Wire',
          endpointUrl: '$baseUrl/openai/v1',
          apiKey: 'sk-wire-openai',
          requestTemplate: ProviderRequestTemplateKind.openaiResponses,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'gpt-4o',
          messages: [AnticInteractionMessage.human('Create an emblem')],
          tools: [testTool],
          stream: true,
        ),
        onStreamEvent: (ev) {
          if (ev.type == AnticStreamEventType.mediaGenerating ||
              ev.type == AnticStreamEventType.mediaGenerated) {
            oaMediaEvents.add(ev.type);
          }
        },
      );
      expect(capturedHeaders['/openai/v1/responses']?['authorization'], 'Bearer sk-wire-openai');
      expect(
        (capturedBodies['/openai/v1/responses']?['tools'] as List)
            .any((t) => t is Map && t['type'] == 'image_generation'),
        isTrue,
      );
      expect(oaRes.text, 'OpenAI live reply ready.');
      expect(oaRes.reasoningText, contains('Planning visual composition'));
      expect(oaRes.toolCalls.single.name, 'antic_discover_platform');
      expect(oaRes.generatedImages.single.base64Data, tinyPngB64);
      expect(oaMediaEvents, contains(AnticStreamEventType.mediaGenerating));
      expect(oaMediaEvents, contains(AnticStreamEventType.mediaGenerated));

      // 2. Anthropic Messages API
      final anthRes = await gateway.executeInteraction(
        provider: ProviderConnection(
          id: 'p-anth',
          workspaceId: 'ws-wire',
          kind: ProviderKind.anthropic,
          name: 'Anthropic Wire',
          endpointUrl: '$baseUrl/anthropic/v1',
          apiKey: 'sk-ant-wire',
          requestTemplate: ProviderRequestTemplateKind.anthropicMessages,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'claude-sonnet-4-5',
          messages: [AnticInteractionMessage.human('Audit CRM')],
          tools: [testTool],
          stream: true,
        ),
      );
      expect(capturedHeaders['/anthropic/v1/messages']?['x-api-key'], 'sk-ant-wire');
      expect(anthRes.text, 'Anthropic live reply ready.');
      expect(anthRes.reasoningText, contains('Analyzing CRM audit metrics'));
      expect(anthRes.toolCalls.single.name, 'antic_manage_agents');
      expect(anthRes.toolCalls.single.arguments['action'], 'list');

      // 3. Google Gemini GenerateContent API
      final gemRes = await gateway.executeInteraction(
        provider: ProviderConnection(
          id: 'p-gem',
          workspaceId: 'ws-wire',
          kind: ProviderKind.googleGemini,
          name: 'Gemini Wire',
          endpointUrl: '$baseUrl/gemini/v1beta',
          apiKey: 'AIza-wire-key',
          requestTemplate: ProviderRequestTemplateKind.geminiGenerateContent,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'gemini-2.5-flash-image',
          messages: [AnticInteractionMessage.human('Draw + summarize')],
          tools: [testTool],
          stream: true,
        ),
      );
      expect(
        (capturedBodies['/gemini/v1beta/models/gemini-2.5-flash-image:streamGenerateContent']
            ?['generationConfig'] as Map)['responseModalities'],
        ['TEXT', 'IMAGE'],
      );
      expect(gemRes.text, 'Gemini live reply ready.');
      expect(gemRes.reasoningText, contains('Composing Gemini image'));
      expect(gemRes.generatedImages.single.base64Data, tinyPngB64);
      expect(gemRes.toolCalls.single.name, 'antic_discover_platform');

      // 4. OpenAI-Compatible / OpenRouter
      final orRes = await gateway.executeInteraction(
        provider: ProviderConnection(
          id: 'p-or',
          workspaceId: 'ws-wire',
          kind: ProviderKind.openRouter,
          name: 'OpenRouter Wire',
          endpointUrl: '$baseUrl/openrouter/v1',
          apiKey: 'sk-or-wire',
          requestTemplate: ProviderRequestTemplateKind.openaiCompatible,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'deepseek/deepseek-r1',
          messages: [AnticInteractionMessage.human('Test OpenRouter')],
          stream: true,
        ),
      );
      expect(capturedHeaders['/openrouter/v1/chat/completions']?['authorization'], 'Bearer sk-or-wire');
      expect(orRes.text, 'OpenRouter live reply ready.');
      expect(orRes.reasoningText, contains('Evaluating DeepSeek path'));
      expect(orRes.generatedImages.single.base64Data, tinyPngB64);

      // 5. Ollama Native Chat API
      final olRes = await gateway.executeInteraction(
        provider: ProviderConnection(
          id: 'p-ol',
          workspaceId: 'ws-wire',
          kind: ProviderKind.ollama,
          name: 'Ollama Wire',
          endpointUrl: '$baseUrl/ollama',
          requestTemplate: ProviderRequestTemplateKind.ollamaChat,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'qwen3.5:4b',
          messages: [AnticInteractionMessage.human('Test Ollama')],
          stream: true,
        ),
      );
      expect(olRes.text, 'Ollama live reply ready.');
      expect(olRes.reasoningText, contains('Local Ollama thought'));
      expect(olRes.toolCalls.single.name, 'antic_manage_settings');

      // 6. Custom Endpoint
      final custRes = await gateway.executeInteraction(
        provider: ProviderConnection(
          id: 'p-cust',
          workspaceId: 'ws-wire',
          kind: ProviderKind.customEndpoint,
          name: 'Custom Wire',
          endpointUrl: '$baseUrl/custom/v1',
          apiKey: 'custom-tok',
          requestTemplate: ProviderRequestTemplateKind.customTemplate,
        ),
        request: AnticInteractionRequest(
          modelIdentifier: 'custom-business-llm',
          messages: [AnticInteractionMessage.human('Test Custom')],
          stream: false,
        ),
      );
      expect(capturedHeaders['/custom/v1/chat/completions']?['authorization'], 'Bearer custom-tok');
      expect(custRes.text, 'Custom endpoint live reply ready.');
    },
  );
}
