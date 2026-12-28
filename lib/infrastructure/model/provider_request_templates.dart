import 'dart:convert';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';

/// Prepared wire HTTP request produced by a [ProviderRequestTemplate].
class PreparedHttpRequest {
  const PreparedHttpRequest({
    required this.method,
    required this.url,
    required this.headers,
    this.queryParameters = const {},
    required this.body,
  });

  final String method;
  final String url;
  final Map<String, String> headers;
  final Map<String, dynamic> queryParameters;
  final Map<String, dynamic> body;
}

/// Translates ANTIC's provider-independent [AnticInteractionRequest] into a
/// concrete provider protocol and normalizes responses & streaming events back.
abstract interface class ProviderRequestTemplate {
  ProviderRequestTemplateKind get kind;

  PreparedHttpRequest buildRequest(
    AnticInteractionRequest request,
    ProviderConnection connection,
  );

  AnticInteractionResponse parseResponse(Map<String, dynamic> body);

  List<AnticStreamEvent> parseStreamLine(String line);
}

class ProviderTemplateRegistry {
  static ProviderRequestTemplate resolve(ProviderRequestTemplateKind kind) =>
      switch (kind) {
        ProviderRequestTemplateKind.openaiResponses =>
          const OpenAiResponsesTemplate(),
        ProviderRequestTemplateKind.openaiChatCompletions =>
          const OpenAiCompatibleTemplate(),
        ProviderRequestTemplateKind.anthropicMessages =>
          const AnthropicMessagesTemplate(),
        ProviderRequestTemplateKind.geminiGenerateContent =>
          const GeminiGenerateContentTemplate(),
        ProviderRequestTemplateKind.ollamaChat => const OllamaChatTemplate(),
        ProviderRequestTemplateKind.openaiCompatible =>
          const OpenAiCompatibleTemplate(),
        ProviderRequestTemplateKind.customTemplate =>
          const CustomRequestTemplate(),
      };

  /// Resolves the authoritative provider-specific adapter for [connection].
  /// First-party providers always use their native adapter; only
  /// [ProviderKind.customEndpoint] honors a user-selected compatibility format.
  static ProviderRequestTemplateKind resolveKindForConnection(
    ProviderConnection connection,
  ) {
    if (connection.kind == ProviderKind.customEndpoint) {
      return connection.requestTemplate ??
          ProviderRequestTemplateKind.openaiCompatible;
    }
    return ProviderRequestTemplateKind.defaultForProvider(connection.kind);
  }

  /// Builds a wire [PreparedHttpRequest] using the provider's native adapter
  /// (plus any custom-endpoint overrides where applicable).
  static PreparedHttpRequest buildConfiguredRequest(
    AnticInteractionRequest request,
    ProviderConnection connection, {
    ProviderRequestTemplateKind? templateOverride,
  }) {
    final kind = templateOverride ?? resolveKindForConnection(connection);
    final template = resolve(kind);
    final baseReq = template.buildRequest(request, connection);
    if (connection.kind != ProviderKind.customEndpoint &&
        connection.templateConfigJson.trim().isEmpty) {
      return baseReq;
    }
    final cfg = connection.effectiveTemplateConfig;

    final cleanBase = _cleanBase(connection.endpointUrl);
    final customPath = cfg.endpointPath
        .trim()
        .replaceAll('{model}', request.modelIdentifier);
    final defaultPath = ProviderTemplateConfig.defaultsFor(kind)
        .endpointPath
        .trim()
        .replaceAll('{model}', request.modelIdentifier);
    final url = (customPath.isNotEmpty && customPath != defaultPath)
        ? '$cleanBase${customPath.startsWith('/') ? customPath : '/$customPath'}'
        : baseReq.url;

    final headers = <String, String>{...baseReq.headers, ...cfg.extraHeaders};
    final query = <String, dynamic>{...baseReq.queryParameters, ...cfg.queryParams};
    final key = connection.apiKey.trim();

    if (key.isNotEmpty) {
      switch (cfg.authPlacement) {
        case AuthPlacement.bearerHeader:
          headers.remove('x-api-key');
          headers[cfg.authFieldName.isEmpty ? 'Authorization' : cfg.authFieldName] =
              'Bearer $key';
        case AuthPlacement.customHeader:
          headers.remove('Authorization');
          headers[cfg.authFieldName.isEmpty ? 'x-api-key' : cfg.authFieldName] =
              key;
        case AuthPlacement.queryParam:
          headers.remove('Authorization');
          query[cfg.authFieldName.isEmpty ? 'key' : cfg.authFieldName] = key;
        case AuthPlacement.none:
          headers.remove('Authorization');
          headers.remove('x-api-key');
      }
    }

    return PreparedHttpRequest(
      method: cfg.httpMethod.trim().isEmpty
          ? baseReq.method
          : cfg.httpMethod.trim().toUpperCase(),
      url: url,
      headers: headers,
      queryParameters: query,
      body: baseReq.body,
    );
  }
}

String _cleanBase(String url) => url.trim().replaceAll(RegExp(r'/$'), '');

double? _parseProviderCostUsd(
  Map<String, dynamic>? usage, [
  Map<String, dynamic>? root,
]) {
  double? tryNum(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  for (final src in [usage, root]) {
    if (src == null) continue;
    for (final k in const [
      'cost',
      'total_cost',
      'cost_usd',
      'upstream_inference_cost',
    ]) {
      final parsed = tryNum(src[k]);
      if (parsed != null && parsed >= 0) return parsed;
    }
  }
  return null;
}

Map<String, dynamic> _tryDecodeJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
  }
  return const {};
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. OPENAI RESPONSES API (Native POST /responses)
// ─────────────────────────────────────────────────────────────────────────────

class OpenAiResponsesTemplate implements ProviderRequestTemplate {
  const OpenAiResponsesTemplate();

  @override
  ProviderRequestTemplateKind get kind =>
      ProviderRequestTemplateKind.openaiResponses;

  @override
  PreparedHttpRequest buildRequest(
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) {
    final base = _cleanBase(conn.endpointUrl);
    final input = <Map<String, dynamic>>[];

    for (final m in req.messages) {
      if (m.role == AnticMessageRole.toolResult && m.toolResult != null) {
        input.add({
          'type': 'function_call_output',
          'call_id': m.toolResult!.toolCallId,
          'output': m.toolResult!.output,
        });
        continue;
      }

      if (m.role == AnticMessageRole.agent && m.toolCalls.isNotEmpty) {
        if (m.plainText.isNotEmpty) {
          input.add({
            'role': 'assistant',
            'content': [
              {'type': 'output_text', 'text': m.plainText},
            ],
          });
        }
        for (final tc in m.toolCalls) {
          input.add({
            'type': 'function_call',
            'call_id': tc.id,
            'name': tc.name,
            'arguments': jsonEncode(tc.arguments),
          });
        }
        continue;
      }

      final contentParts = <Map<String, dynamic>>[];
      for (final p in m.parts) {
        switch (p.type) {
          case AnticContentPartType.text:
            contentParts.add({
              'type': m.role == AnticMessageRole.human
                  ? 'input_text'
                  : 'output_text',
              'text': p.text ?? '',
            });
          case AnticContentPartType.imageUrl:
            contentParts.add({'type': 'input_image', 'image_url': p.url ?? ''});
          case AnticContentPartType.imageBase64:
            contentParts.add({
              'type': 'input_image',
              'image_url': 'data:${p.mimeType};base64,${p.base64Data}',
            });
        }
      }
      input.add({
        'role': m.role == AnticMessageRole.human ? 'user' : 'assistant',
        'content': contentParts,
      });
    }

    final sys = req.composedSystemInstructions;
    final lowerModel = req.modelIdentifier.toLowerCase();
    final isOpenAiNativeHost =
        conn.kind == ProviderKind.openai ||
        base.toLowerCase().contains('api.openai.com');
    final supportsBuiltInImageGen =
        req.enableNativeImageGeneration &&
        isOpenAiNativeHost &&
        (lowerModel.contains('gpt-4o') ||
            lowerModel.contains('gpt-4.1') ||
            lowerModel.contains('gpt-5') ||
            lowerModel.contains('chatgpt-4o') ||
            lowerModel.startsWith('o3') ||
            lowerModel.startsWith('o4') ||
            lowerModel.contains('gpt-image'));
    final toolsPayload = <Map<String, dynamic>>[
      for (final t in req.tools)
        {
          'type': 'function',
          'name': t.name,
          'description': t.description,
          'parameters': t.parametersSchema,
        },
      if (supportsBuiltInImageGen)
        {'type': 'image_generation', 'partial_images': 1},
    ];
    final body = <String, dynamic>{
      'model': req.modelIdentifier,
      if (sys.isNotEmpty) 'instructions': sys,
      'input': input,
      'max_output_tokens': req.maxTokens,
      if (req.stream) 'stream': true,
      if (req.stream &&
          (conn.kind == ProviderKind.openai ||
              conn.kind == ProviderKind.openRouter))
        'stream_options': const {'include_usage': true},
      if (!req.reasoning.enabled) 'temperature': req.temperature,
      if (req.topP != null && !req.reasoning.enabled) 'top_p': req.topP,
      if (req.reasoning.enabled && req.reasoning.effort.isNotEmpty)
        'reasoning': {
          'effort': req.reasoning.effort.toLowerCase(),
          ...req.reasoning.providerOverrides,
        },
      if (toolsPayload.isNotEmpty) 'tools': toolsPayload,
      if (toolsPayload.isNotEmpty) 'tool_choice': req.toolChoice,
      if (req.structuredOutputSchema != null)
        'text': {
          'format': {
            'type': 'json_schema',
            'name': 'antic_structured_output',
            'schema': req.structuredOutputSchema,
          },
        },
    };

    return PreparedHttpRequest(
      method: 'POST',
      url: '$base/responses',
      headers: {
        'Content-Type': 'application/json',
        if (conn.apiKey.trim().isNotEmpty)
          'Authorization': 'Bearer ${conn.apiKey.trim()}',
      },
      body: body,
    );
  }

  @override
  AnticInteractionResponse parseResponse(Map<String, dynamic> body) {
    final output = body['output'] as List<dynamic>? ?? const [];
    final texts = <String>[];
    final reasoningParts = <String>[];
    final toolCalls = <AnticToolCall>[];
    final generatedImages = <AnticGeneratedImage>[];

    for (final item in output.whereType<Map<String, dynamic>>()) {
      final type = item['type']?.toString() ?? '';
      if (type == 'message') {
        final content = item['content'] as List<dynamic>? ?? const [];
        for (final part in content.whereType<Map<String, dynamic>>()) {
          if (part['type'] == 'output_text' && part['text'] != null) {
            texts.add(part['text'].toString());
          }
        }
      } else if (type == 'function_call') {
        toolCalls.add(
          AnticToolCall(
            id: item['call_id']?.toString() ?? item['id']?.toString() ?? '',
            name: item['name']?.toString() ?? '',
            arguments: _tryDecodeJsonMap(item['arguments']),
          ),
        );
      } else if (type == 'image_generation_call') {
        final b64 = item['result']?.toString().trim() ?? '';
        if (b64.isNotEmpty) {
          generatedImages.add(
            AnticGeneratedImage(
              base64Data: b64,
              mimeType: 'image/png',
              revisedPrompt: item['revised_prompt']?.toString() ?? '',
            ),
          );
        }
      } else if (type == 'reasoning') {
        final summary = item['summary'] as List<dynamic>? ?? const [];
        for (final s in summary.whereType<Map<String, dynamic>>()) {
          if (s['text'] != null) reasoningParts.add(s['text'].toString());
        }
      }
    }

    // Convenience fallback when output_text top-level field is present.
    if (texts.isEmpty && body['output_text'] is String) {
      texts.add(body['output_text'] as String);
    }

    final u = body['usage'] as Map<String, dynamic>?;
    final inDetails = u?['input_tokens_details'] as Map<String, dynamic>?;
    final outDetails = u?['output_tokens_details'] as Map<String, dynamic>?;
    final combinedText = texts.join('\n').trim();
    return AnticInteractionResponse(
      text: combinedText,
      reasoningText: reasoningParts.join('\n').trim(),
      toolCalls: toolCalls,
      generatedImages: generatedImages,
      structuredOutput: _tryDecodeJsonMap(combinedText).isEmpty
          ? null
          : _tryDecodeJsonMap(combinedText),
      finishReason: body['status']?.toString() ?? 'completed',
      usage: AnticTokenUsage(
        inputTokens: (u?['input_tokens'] as num?)?.toInt() ?? 0,
        outputTokens: (u?['output_tokens'] as num?)?.toInt() ?? 0,
        reasoningTokens:
            (outDetails?['reasoning_tokens'] as num?)?.toInt() ?? 0,
        cachedTokens: (inDetails?['cached_tokens'] as num?)?.toInt() ?? 0,
        imageCount: generatedImages.length,
        providerReported: u != null,
        providerReportedCostUsd: _parseProviderCostUsd(u, body),
      ),
      rawProviderMetadata: {
        if (body['id'] != null) 'responseId': body['id'],
      },
    );
  }

  @override
  List<AnticStreamEvent> parseStreamLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('data:')) return const [];
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') {
      return const [AnticStreamEvent(type: AnticStreamEventType.done)];
    }
    try {
      final map = jsonDecode(payload) as Map<String, dynamic>;
      final type = map['type']?.toString() ?? '';
      if (type == 'response.output_text.delta' && map['delta'] != null) {
        return [
          AnticStreamEvent(
            type: AnticStreamEventType.textDelta,
            text: map['delta'].toString(),
          ),
        ];
      }
      if (type == 'response.reasoning_summary_text.delta' &&
          map['delta'] != null) {
        return [
          AnticStreamEvent(
            type: AnticStreamEventType.reasoningDelta,
            text: map['delta'].toString(),
          ),
        ];
      }
      if (type == 'response.image_generation_call.in_progress' ||
          type == 'response.image_generation_call.generating') {
        return const [
          AnticStreamEvent(
            type: AnticStreamEventType.mediaGenerating,
            text: 'Generating image…',
          ),
        ];
      }
      if (type == 'response.image_generation_call.partial_image') {
        final partial = map['partial_image_b64']?.toString().trim() ?? '';
        return [
          AnticStreamEvent(
            type: AnticStreamEventType.mediaGenerating,
            text: 'Refining image…',
            mediaImage: partial.isNotEmpty
                ? AnticGeneratedImage(
                    base64Data: partial,
                    mimeType: 'image/png',
                  )
                : null,
          ),
        ];
      }
      if (type == 'response.output_item.done') {
        final item = map['item'] as Map<String, dynamic>?;
        if (item?['type'] == 'function_call') {
          return [
            AnticStreamEvent(
              type: AnticStreamEventType.toolCall,
              toolCall: AnticToolCall(
                id: item!['call_id']?.toString() ?? item['id']?.toString() ?? '',
                name: item['name']?.toString() ?? '',
                arguments: _tryDecodeJsonMap(item['arguments']),
              ),
            ),
          ];
        }
        if (item?['type'] == 'image_generation_call') {
          final b64 = item!['result']?.toString().trim() ?? '';
          if (b64.isNotEmpty) {
            return [
              AnticStreamEvent(
                type: AnticStreamEventType.mediaGenerated,
                mediaImage: AnticGeneratedImage(
                  base64Data: b64,
                  mimeType: 'image/png',
                  revisedPrompt: item['revised_prompt']?.toString() ?? '',
                ),
              ),
            ];
          }
        }
      }
      if (type == 'response.completed') {
        final respObj = map['response'] as Map<String, dynamic>?;
        final u = (respObj?['usage'] ?? map['usage']) as Map<String, dynamic>?;
        final inDetails = u?['input_tokens_details'] as Map<String, dynamic>?;
        final outDetails = u?['output_tokens_details'] as Map<String, dynamic>?;
        return [
          if (u != null)
            AnticStreamEvent(
              type: AnticStreamEventType.usage,
              usage: AnticTokenUsage(
                inputTokens: (u['input_tokens'] as num?)?.toInt() ?? 0,
                outputTokens: (u['output_tokens'] as num?)?.toInt() ?? 0,
                reasoningTokens:
                    (outDetails?['reasoning_tokens'] as num?)?.toInt() ?? 0,
                cachedTokens:
                    (inDetails?['cached_tokens'] as num?)?.toInt() ?? 0,
                providerReported: true,
                providerReportedCostUsd: _parseProviderCostUsd(u, map),
              ),
            ),
          const AnticStreamEvent(
            type: AnticStreamEventType.done,
            finishReason: 'completed',
          ),
        ];
      }
    } catch (_) {}
    return const [];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. ANTHROPIC MESSAGES API (Native POST /messages)
// ─────────────────────────────────────────────────────────────────────────────

class AnthropicMessagesTemplate implements ProviderRequestTemplate {
  const AnthropicMessagesTemplate();

  @override
  ProviderRequestTemplateKind get kind =>
      ProviderRequestTemplateKind.anthropicMessages;

  @override
  PreparedHttpRequest buildRequest(
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) {
    final base = _cleanBase(conn.endpointUrl);
    final messages = <Map<String, dynamic>>[];

    for (final m in req.messages) {
      if (m.role == AnticMessageRole.toolResult && m.toolResult != null) {
        messages.add({
          'role': 'user',
          'content': [
            {
              'type': 'tool_result',
              'tool_use_id': m.toolResult!.toolCallId,
              'content': m.toolResult!.output,
              if (m.toolResult!.isError) 'is_error': true,
            },
          ],
        });
        continue;
      }

      final blocks = <Map<String, dynamic>>[];
      for (final p in m.parts) {
        switch (p.type) {
          case AnticContentPartType.text:
            if ((p.text ?? '').isNotEmpty) {
              blocks.add({'type': 'text', 'text': p.text});
            }
          case AnticContentPartType.imageBase64:
            blocks.add({
              'type': 'image',
              'source': {
                'type': 'base64',
                'media_type': p.mimeType ?? 'image/png',
                'data': p.base64Data ?? '',
              },
            });
          case AnticContentPartType.imageUrl:
            blocks.add({
              'type': 'image',
              'source': {'type': 'url', 'url': p.url ?? ''},
            });
        }
      }
      for (final tc in m.toolCalls) {
        blocks.add({
          'type': 'tool_use',
          'id': tc.id,
          'name': tc.name,
          'input': tc.arguments,
        });
      }

      messages.add({
        'role': m.role == AnticMessageRole.human ? 'user' : 'assistant',
        'content': blocks,
      });
    }

    final sys = req.composedSystemInstructions;
    final extendedThinking =
        req.reasoning.enabled &&
        (req.reasoning.effort.toLowerCase() == 'extended' ||
            req.reasoning.effort.toLowerCase() == 'high');

    final budgetTokens = req.reasoning.budgetTokens ?? 2048;
    final effectiveMaxTokens = extendedThinking && req.maxTokens <= budgetTokens
        ? budgetTokens + 1024
        : req.maxTokens;
    final body = <String, dynamic>{
      'model': req.modelIdentifier,
      'max_tokens': effectiveMaxTokens,
      if (!extendedThinking) 'temperature': req.temperature,
      if (req.topP != null && !extendedThinking) 'top_p': req.topP,
      if (sys.isNotEmpty) 'system': sys,
      'messages': messages,
      if (req.stream) 'stream': true,
      if (req.stream &&
          (conn.kind == ProviderKind.openai ||
              conn.kind == ProviderKind.openRouter))
        'stream_options': const {'include_usage': true},
      if (extendedThinking)
        'thinking': {
          'type': 'enabled',
          'budget_tokens': budgetTokens,
        },
      if (req.tools.isNotEmpty)
        'tools': [
          for (final t in req.tools)
            {
              'name': t.name,
              'description': t.description,
              'input_schema': t.parametersSchema,
            },
        ],
    };

    return PreparedHttpRequest(
      method: 'POST',
      url: '$base/messages',
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': conn.apiKey.trim(),
        'anthropic-version': '2023-06-01',
      },
      body: body,
    );
  }

  @override
  AnticInteractionResponse parseResponse(Map<String, dynamic> body) {
    final content = body['content'] as List<dynamic>? ?? const [];
    final texts = <String>[];
    final thoughts = <String>[];
    final toolCalls = <AnticToolCall>[];

    for (final block in content.whereType<Map<String, dynamic>>()) {
      final type = block['type']?.toString() ?? '';
      if (type == 'text' && block['text'] != null) {
        texts.add(block['text'].toString());
      } else if (type == 'thinking' && block['thinking'] != null) {
        thoughts.add(block['thinking'].toString());
      } else if (type == 'tool_use') {
        toolCalls.add(
          AnticToolCall(
            id: block['id']?.toString() ?? '',
            name: block['name']?.toString() ?? '',
            arguments: _tryDecodeJsonMap(block['input']),
          ),
        );
      }
    }

    final u = body['usage'] as Map<String, dynamic>?;
    final rawInput = (u?['input_tokens'] as num?)?.toInt() ?? 0;
    final cachedTok =
        ((u?['cache_read_input_tokens'] as num?)?.toInt() ?? 0) +
        ((u?['cache_creation_input_tokens'] as num?)?.toInt() ?? 0);
    return AnticInteractionResponse(
      text: texts.join('\n').trim(),
      reasoningText: thoughts.join('\n').trim(),
      toolCalls: toolCalls,
      finishReason: body['stop_reason']?.toString() ?? 'end_turn',
      usage: AnticTokenUsage(
        // Anthropic reports non-cached input separately from cache tokens;
        // normalize to total input tokens (matching OpenAI/Gemini) so
        // AiUsageService's `(inputTokens - cachedTokens)` bills accurately.
        inputTokens: rawInput + cachedTok,
        outputTokens: (u?['output_tokens'] as num?)?.toInt() ?? 0,
        cachedTokens: cachedTok,
        providerReported: u != null,
        providerReportedCostUsd: _parseProviderCostUsd(u, body),
      ),
      rawProviderMetadata: {
        if (body['id'] != null) 'messageId': body['id'],
      },
    );
  }

  @override
  List<AnticStreamEvent> parseStreamLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('data:')) return const [];
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty) return const [];
    try {
      final map = jsonDecode(payload) as Map<String, dynamic>;
      final type = map['type']?.toString() ?? '';
      if (type == 'message_start') {
        final msg = map['message'] as Map<String, dynamic>?;
        final u = msg?['usage'] as Map<String, dynamic>?;
        if (u != null) {
          final rawInput = (u['input_tokens'] as num?)?.toInt() ?? 0;
          final cachedTok =
              ((u['cache_read_input_tokens'] as num?)?.toInt() ?? 0) +
              ((u['cache_creation_input_tokens'] as num?)?.toInt() ?? 0);
          return [
            AnticStreamEvent(
              type: AnticStreamEventType.usage,
              usage: AnticTokenUsage(
                inputTokens: rawInput + cachedTok,
                outputTokens: (u['output_tokens'] as num?)?.toInt() ?? 0,
                cachedTokens: cachedTok,
                providerReported: true,
              ),
            ),
          ];
        }
      }
      if (type == 'message_delta') {
        final u = map['usage'] as Map<String, dynamic>?;
        if (u != null) {
          return [
            AnticStreamEvent(
              type: AnticStreamEventType.usage,
              usage: AnticTokenUsage(
                inputTokens: (u['input_tokens'] as num?)?.toInt() ?? 0,
                outputTokens: (u['output_tokens'] as num?)?.toInt() ?? 0,
                providerReported: true,
              ),
            ),
          ];
        }
      }
      if (type == 'content_block_delta') {
        final delta = map['delta'] as Map<String, dynamic>?;
        if (delta?['type'] == 'text_delta' && delta?['text'] != null) {
          return [
            AnticStreamEvent(
              type: AnticStreamEventType.textDelta,
              text: delta!['text'].toString(),
            ),
          ];
        }
        if (delta?['type'] == 'thinking_delta' && delta?['thinking'] != null) {
          return [
            AnticStreamEvent(
              type: AnticStreamEventType.reasoningDelta,
              text: delta!['thinking'].toString(),
            ),
          ];
        }
      }
      if (type == 'message_stop') {
        return const [AnticStreamEvent(type: AnticStreamEventType.done)];
      }
    } catch (_) {}
    return const [];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. GOOGLE GEMINI GENERATECONTENT API (Native POST /models/{m}:generateContent)
// ─────────────────────────────────────────────────────────────────────────────

class GeminiGenerateContentTemplate implements ProviderRequestTemplate {
  const GeminiGenerateContentTemplate();

  @override
  ProviderRequestTemplateKind get kind =>
      ProviderRequestTemplateKind.geminiGenerateContent;

  @override
  PreparedHttpRequest buildRequest(
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) {
    final base = _cleanBase(conn.endpointUrl);
    final contents = <Map<String, dynamic>>[];

    for (final m in req.messages) {
      if (m.role == AnticMessageRole.toolResult && m.toolResult != null) {
        contents.add({
          'role': 'user',
          'parts': [
            {
              'functionResponse': {
                'name': m.toolResult!.toolName,
                'response': {'result': m.toolResult!.output},
              },
            },
          ],
        });
        continue;
      }

      final parts = <Map<String, dynamic>>[];
      for (final p in m.parts) {
        switch (p.type) {
          case AnticContentPartType.text:
            if ((p.text ?? '').isNotEmpty) parts.add({'text': p.text});
          case AnticContentPartType.imageBase64:
            parts.add({
              'inlineData': {
                'mimeType': p.mimeType ?? 'image/png',
                'data': p.base64Data ?? '',
              },
            });
          case AnticContentPartType.imageUrl:
            parts.add({
              'fileData': {
                'mimeType': p.mimeType ?? 'image/png',
                'fileUri': p.url ?? '',
              },
            });
        }
      }
      for (final tc in m.toolCalls) {
        parts.add({
          'functionCall': {'name': tc.name, 'args': tc.arguments},
        });
      }
      contents.add({
        'role': m.role == AnticMessageRole.human ? 'user' : 'model',
        'parts': parts,
      });
    }

    final sys = req.composedSystemInstructions;
    final wantsGeminiImageModality =
        req.enableNativeImageGeneration &&
        req.modelIdentifier.toLowerCase().contains('image');
    final genConfig = <String, dynamic>{
      'temperature': req.temperature,
      'maxOutputTokens': req.maxTokens,
      if (req.topP != null) 'topP': req.topP,
      if (wantsGeminiImageModality) 'responseModalities': const ['TEXT', 'IMAGE'],
      if (req.reasoning.enabled)
        'thinkingConfig': {
          'thinkingBudget': req.reasoning.budgetTokens ??
              switch (req.reasoning.effort.toLowerCase()) {
                'low' => 1024,
                'medium' => 4096,
                'high' || 'extended' => 8192,
                _ => 2048,
              },
        },
      if (req.structuredOutputSchema != null) ...{
        'responseMimeType': 'application/json',
        'responseSchema': req.structuredOutputSchema,
      },
    };

    final body = <String, dynamic>{
      if (sys.isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': sys},
          ],
        },
      'contents': contents,
      'generationConfig': genConfig,
      if (req.tools.isNotEmpty)
        'tools': [
          {
            'functionDeclarations': [
              for (final t in req.tools)
                {
                  'name': t.name,
                  'description': t.description,
                  'parameters': t.parametersSchema,
                },
            ],
          },
        ],
    };

    final action = req.stream ? 'streamGenerateContent' : 'generateContent';
    return PreparedHttpRequest(
      method: 'POST',
      url: '$base/models/${req.modelIdentifier}:$action',
      headers: const {'Content-Type': 'application/json'},
      queryParameters: {
        'key': conn.apiKey.trim(),
        if (req.stream) 'alt': 'sse',
      },
      body: body,
    );
  }

  @override
  AnticInteractionResponse parseResponse(Map<String, dynamic> body) {
    final cands = body['candidates'] as List<dynamic>? ?? const [];
    final first = cands.firstOrNull as Map<String, dynamic>?;
    final parts =
        (first?['content'] as Map<String, dynamic>?)?['parts']
            as List<dynamic>? ??
        const [];

    final texts = <String>[];
    final thoughts = <String>[];
    final toolCalls = <AnticToolCall>[];
    final generatedImages = <AnticGeneratedImage>[];
    var callIdx = 0;

    for (final part in parts.whereType<Map<String, dynamic>>()) {
      if (part['thought'] == true && part['text'] != null) {
        thoughts.add(part['text'].toString());
      } else if (part['text'] != null) {
        texts.add(part['text'].toString());
      } else if (part['inlineData'] is Map<String, dynamic> ||
          part['inline_data'] is Map<String, dynamic>) {
        final inline =
            (part['inlineData'] ?? part['inline_data']) as Map<String, dynamic>;
        final mime =
            (inline['mimeType'] ?? inline['mime_type'])?.toString().trim() ??
            'image/png';
        final data = inline['data']?.toString().trim() ?? '';
        if (data.isNotEmpty && mime.toLowerCase().startsWith('image/')) {
          generatedImages.add(
            AnticGeneratedImage(base64Data: data, mimeType: mime),
          );
        }
      } else if (part['functionCall'] is Map<String, dynamic>) {
        final fc = part['functionCall'] as Map<String, dynamic>;
        toolCalls.add(
          AnticToolCall(
            id: 'gemini_call_${callIdx++}',
            name: fc['name']?.toString() ?? '',
            arguments: _tryDecodeJsonMap(fc['args']),
          ),
        );
      }
    }

    final u = body['usageMetadata'] as Map<String, dynamic>?;
    return AnticInteractionResponse(
      text: texts.join('\n').trim(),
      reasoningText: thoughts.join('\n').trim(),
      toolCalls: toolCalls,
      generatedImages: generatedImages,
      finishReason: first?['finishReason']?.toString() ?? 'STOP',
      usage: AnticTokenUsage(
        inputTokens: (u?['promptTokenCount'] as num?)?.toInt() ?? 0,
        outputTokens: (u?['candidatesTokenCount'] as num?)?.toInt() ?? 0,
        reasoningTokens: (u?['thoughtsTokenCount'] as num?)?.toInt() ?? 0,
        cachedTokens: (u?['cachedContentTokenCount'] as num?)?.toInt() ?? 0,
        imageCount: generatedImages.length,
        providerReported: u != null,
      ),
    );
  }

  @override
  List<AnticStreamEvent> parseStreamLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('data:')) return const [];
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty) return const [];
    try {
      final parsed = parseResponse(jsonDecode(payload) as Map<String, dynamic>);
      return [
        if (parsed.reasoningText.isNotEmpty)
          AnticStreamEvent(
            type: AnticStreamEventType.reasoningDelta,
            text: parsed.reasoningText,
          ),
        if (parsed.text.isNotEmpty)
          AnticStreamEvent(
            type: AnticStreamEventType.textDelta,
            text: parsed.text,
          ),
        for (final tc in parsed.toolCalls)
          AnticStreamEvent(type: AnticStreamEventType.toolCall, toolCall: tc),
        for (final img in parsed.generatedImages)
          AnticStreamEvent(
            type: AnticStreamEventType.mediaGenerated,
            mediaImage: img,
          ),
        if (parsed.usage.hasAnyMetrics)
          AnticStreamEvent(
            type: AnticStreamEventType.usage,
            usage: parsed.usage,
          ),
      ];
    } catch (_) {}
    return const [];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 4. OPENAI-COMPATIBLE CHAT API (OpenRouter, LM Studio, vLLM, Local Servers)
// ─────────────────────────────────────────────────────────────────────────────

class OpenAiCompatibleTemplate implements ProviderRequestTemplate {
  const OpenAiCompatibleTemplate();

  @override
  ProviderRequestTemplateKind get kind =>
      ProviderRequestTemplateKind.openaiCompatible;

  @override
  PreparedHttpRequest buildRequest(
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) {
    final base = _cleanBase(conn.endpointUrl);
    final sys = req.composedSystemInstructions;
    final messages = <Map<String, dynamic>>[
      if (sys.isNotEmpty) {'role': 'system', 'content': sys},
    ];

    for (final m in req.messages) {
      if (m.role == AnticMessageRole.toolResult && m.toolResult != null) {
        messages.add({
          'role': 'tool',
          'tool_call_id': m.toolResult!.toolCallId,
          'content': m.toolResult!.output,
        });
        continue;
      }
      if (m.role == AnticMessageRole.agent && m.toolCalls.isNotEmpty) {
        messages.add({
          'role': 'assistant',
          'content': m.plainText.isEmpty ? null : m.plainText,
          'tool_calls': [
            for (final tc in m.toolCalls)
              {
                'id': tc.id,
                'type': 'function',
                'function': {
                  'name': tc.name,
                  'arguments': jsonEncode(tc.arguments),
                },
              },
          ],
        });
        continue;
      }
      final hasImages = m.parts.any((p) => p.type != AnticContentPartType.text);
      if (hasImages) {
        messages.add({
          'role': m.role == AnticMessageRole.human ? 'user' : 'assistant',
          'content': [
            for (final p in m.parts)
              if (p.type == AnticContentPartType.text)
                {'type': 'text', 'text': p.text ?? ''}
              else
                {
                  'type': 'image_url',
                  'image_url': {
                    'url': p.type == AnticContentPartType.imageUrl
                        ? (p.url ?? '')
                        : 'data:${p.mimeType};base64,${p.base64Data}',
                  },
                },
          ],
        });
      } else {
        messages.add({
          'role': m.role == AnticMessageRole.human ? 'user' : 'assistant',
          'content': m.plainText,
        });
      }
    }

    final body = <String, dynamic>{
      'model': req.modelIdentifier,
      'messages': messages,
      'temperature': req.temperature,
      'max_tokens': req.maxTokens,
      if (req.topP != null) 'top_p': req.topP,
      if (req.stream) 'stream': true,
      if (req.stream &&
          (conn.kind == ProviderKind.openai ||
              conn.kind == ProviderKind.openRouter))
        'stream_options': const {'include_usage': true},
      if (req.reasoning.enabled && req.reasoning.effort.isNotEmpty)
        'reasoning_effort': req.reasoning.effort.toLowerCase(),
      if (req.tools.isNotEmpty)
        'tools': [
          for (final t in req.tools)
            {
              'type': 'function',
              'function': {
                'name': t.name,
                'description': t.description,
                'parameters': t.parametersSchema,
              },
            },
        ],
    };

    return PreparedHttpRequest(
      method: 'POST',
      url: '$base/chat/completions',
      headers: {
        'Content-Type': 'application/json',
        if (conn.apiKey.trim().isNotEmpty)
          'Authorization': 'Bearer ${conn.apiKey.trim()}',
      },
      body: body,
    );
  }

  @override
  AnticInteractionResponse parseResponse(Map<String, dynamic> body) {
    final choices = body['choices'] as List<dynamic>? ?? const [];
    final first = choices.firstOrNull as Map<String, dynamic>?;
    final msg = first?['message'] as Map<String, dynamic>?;
    final rawCalls = msg?['tool_calls'] as List<dynamic>? ?? const [];
    final toolCalls = <AnticToolCall>[
      for (final tc in rawCalls.whereType<Map<String, dynamic>>())
        AnticToolCall(
          id: tc['id']?.toString() ?? '',
          name: (tc['function'] as Map<String, dynamic>?)?['name']?.toString() ??
              '',
          arguments: _tryDecodeJsonMap(
            (tc['function'] as Map<String, dynamic>?)?['arguments'],
          ),
        ),
    ];
    final generatedImages = <AnticGeneratedImage>[];
    final textParts = <String>[];
    final rawContent = msg?['content'];
    if (rawContent is String) {
      textParts.add(rawContent);
    } else if (rawContent is List) {
      for (final p in rawContent.whereType<Map<String, dynamic>>()) {
        if (p['type'] == 'text' && p['text'] != null) {
          textParts.add(p['text'].toString());
        } else if (p['type'] == 'image_url' || p['type'] == 'image') {
          final img = _extractOpenAiImageEntry(p);
          if (img != null) generatedImages.add(img);
        }
      }
    }
    final rawImages = msg?['images'] as List<dynamic>? ?? const [];
    for (final entry in rawImages.whereType<Map<String, dynamic>>()) {
      final img = _extractOpenAiImageEntry(entry);
      if (img != null) generatedImages.add(img);
    }
    final u = body['usage'] as Map<String, dynamic>?;
    final promptDet = u?['prompt_tokens_details'] as Map<String, dynamic>?;
    final compDet = u?['completion_tokens_details'] as Map<String, dynamic>?;
    return AnticInteractionResponse(
      text: textParts.join('\n').trim(),
      reasoningText: (msg?['reasoning_content'] as String? ?? '').trim(),
      toolCalls: toolCalls,
      generatedImages: generatedImages,
      finishReason: first?['finish_reason']?.toString() ?? 'stop',
      usage: AnticTokenUsage(
        inputTokens: (u?['prompt_tokens'] as num?)?.toInt() ?? 0,
        outputTokens: (u?['completion_tokens'] as num?)?.toInt() ?? 0,
        reasoningTokens:
            (compDet?['reasoning_tokens'] as num?)?.toInt() ?? 0,
        cachedTokens: (promptDet?['cached_tokens'] as num?)?.toInt() ?? 0,
        imageCount: generatedImages.length,
        providerReported: u != null,
        providerReportedCostUsd: _parseProviderCostUsd(u, body),
      ),
    );
  }

  static AnticGeneratedImage? _extractOpenAiImageEntry(
    Map<String, dynamic> entry,
  ) {
    final imgUrlObj = entry['image_url'];
    final rawUrl = imgUrlObj is Map
        ? imgUrlObj['url']?.toString().trim() ?? ''
        : (entry['url']?.toString().trim() ?? '');
    if (rawUrl.isEmpty) {
      final b64 = entry['b64_json']?.toString().trim() ?? '';
      if (b64.isNotEmpty) {
        return AnticGeneratedImage(base64Data: b64, mimeType: 'image/png');
      }
      return null;
    }
    final dataMatch = RegExp(
      r'^data:(image/[a-zA-Z0-9.+-]+);base64,(.+)$',
      dotAll: true,
    ).firstMatch(rawUrl);
    if (dataMatch != null) {
      return AnticGeneratedImage(
        base64Data: dataMatch.group(2)!.trim(),
        mimeType: dataMatch.group(1)!,
      );
    }
    return AnticGeneratedImage(url: rawUrl, mimeType: 'image/png');
  }

  @override
  List<AnticStreamEvent> parseStreamLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('data:')) return const [];
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') {
      return const [AnticStreamEvent(type: AnticStreamEventType.done)];
    }
    try {
      final map = jsonDecode(payload) as Map<String, dynamic>;
      final choices = map['choices'] as List<dynamic>? ?? const [];
      final first = choices.firstOrNull as Map<String, dynamic>?;
      final delta = first?['delta'] as Map<String, dynamic>?;
      final events = <AnticStreamEvent>[];
      if (delta?['reasoning_content'] is String) {
        events.add(
          AnticStreamEvent(
            type: AnticStreamEventType.reasoningDelta,
            text: delta!['reasoning_content'] as String,
          ),
        );
      }
      if (delta?['content'] is String) {
        events.add(
          AnticStreamEvent(
            type: AnticStreamEventType.textDelta,
            text: delta!['content'] as String,
          ),
        );
      }
      final deltaImages = delta?['images'] as List<dynamic>? ?? const [];
      for (final entry in deltaImages.whereType<Map<String, dynamic>>()) {
        final img = _extractOpenAiImageEntry(entry);
        if (img != null) {
          events.add(
            AnticStreamEvent(
              type: AnticStreamEventType.mediaGenerated,
              mediaImage: img,
            ),
          );
        }
      }
      final u = map['usage'] as Map<String, dynamic>?;
      if (u != null) {
        final promptDet = u['prompt_tokens_details'] as Map<String, dynamic>?;
        final compDet = u['completion_tokens_details'] as Map<String, dynamic>?;
        events.add(
          AnticStreamEvent(
            type: AnticStreamEventType.usage,
            usage: AnticTokenUsage(
              inputTokens: (u['prompt_tokens'] as num?)?.toInt() ?? 0,
              outputTokens: (u['completion_tokens'] as num?)?.toInt() ?? 0,
              reasoningTokens:
                  (compDet?['reasoning_tokens'] as num?)?.toInt() ?? 0,
              cachedTokens:
                  (promptDet?['cached_tokens'] as num?)?.toInt() ?? 0,
              providerReported: true,
              providerReportedCostUsd: _parseProviderCostUsd(u, map),
            ),
          ),
        );
      }
      return events;
    } catch (_) {}
    return const [];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 5. OLLAMA NATIVE CHAT API (POST /api/chat)
// ─────────────────────────────────────────────────────────────────────────────

class OllamaChatTemplate implements ProviderRequestTemplate {
  const OllamaChatTemplate();

  @override
  ProviderRequestTemplateKind get kind =>
      ProviderRequestTemplateKind.ollamaChat;

  @override
  PreparedHttpRequest buildRequest(
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) {
    final base = _cleanBase(conn.endpointUrl);
    final sys = req.composedSystemInstructions;
    final messages = <Map<String, dynamic>>[
      if (sys.isNotEmpty) {'role': 'system', 'content': sys},
      for (final m in req.messages)
        if (m.role == AnticMessageRole.toolResult && m.toolResult != null)
          {'role': 'tool', 'content': m.toolResult!.output}
        else
          {
            'role': m.role == AnticMessageRole.human ? 'user' : 'assistant',
            'content': m.plainText,
            if (m.role == AnticMessageRole.agent && m.toolCalls.isNotEmpty)
              'tool_calls': [
                for (final tc in m.toolCalls)
                  {
                    'function': {
                      'name': tc.name,
                      'arguments': tc.arguments,
                    },
                  },
              ],
            if (m.parts.any((p) => p.type == AnticContentPartType.imageBase64))
              'images': [
                for (final p in m.parts)
                  if (p.type == AnticContentPartType.imageBase64 &&
                      p.base64Data != null)
                    p.base64Data!,
              ],
          },
    ];

    // Size `num_ctx` dynamically to the actual prompt + tool schema + output
    // budget instead of letting Ollama pre-allocate 256K+ KV cache (which
    // blows past laptop VRAM and spills 80%+ of small models onto slow CPU).
    var approxChars = sys.length;
    for (final m in messages) {
      approxChars += (m['content']?.toString().length ?? 0);
    }
    for (final t in req.tools) {
      approxChars +=
          t.name.length +
          t.description.length +
          jsonEncode(t.parametersSchema).length +
          64;
    }
    final estPromptTokens = (approxChars / 3.2).ceil();
    final capCtx = req.maxContextTokens;
    final int numCtx;
    if (capCtx != null && capCtx > 0 && capCtx <= 8192) {
      // Respect native tight context limits for low-end local models (e.g.
      // 2048 for tinyllama/phi2, 4096 for smollm2:135m, 8192 for gemma:2b).
      numCtx = capCtx;
    } else {
      final upper = (capCtx != null && capCtx > 0) ? capCtx : 131072;
      final neededCtx = estPromptTokens + req.maxTokens + 1024;
      const steps = [8192, 12288, 16384, 24576, 32768, 65536, 131072, 262144];
      var chosen = upper;
      for (final s in steps) {
        if (s >= neededCtx) {
          chosen = s < upper ? s : upper;
          break;
        }
      }
      numCtx = chosen.clamp(4096, upper);
    }
    final safeNumPredict = req.maxTokens.clamp(128, (numCtx - 256).clamp(128, 16384));
    final effortLower = req.reasoning.effort.trim().toLowerCase();
    final explicitThinkOff = effortLower == 'off';
    final explicitThinkOn =
        req.reasoning.enabled && effortLower != 'off' && effortLower != 'auto';
    return PreparedHttpRequest(
      method: 'POST',
      url: '$base/api/chat',
      headers: const {'Content-Type': 'application/json'},
      body: {
        'model': req.modelIdentifier,
        'messages': messages,
        'stream': req.stream,
        if (explicitThinkOff)
          'think': false
        else if (explicitThinkOn)
          'think': true,
        'options': {
          'temperature': req.temperature,
          if (req.topP != null) 'top_p': req.topP,
          'num_predict': safeNumPredict,
          'num_ctx': numCtx,
        },
        if (req.tools.isNotEmpty)
          'tools': [
            for (final t in req.tools)
              {
                'type': 'function',
                'function': {
                  'name': t.name,
                  'description': t.description,
                  'parameters': t.parametersSchema,
                },
              },
          ],
      },
    );
  }

  @override
  AnticInteractionResponse parseResponse(Map<String, dynamic> body) {
    final msg = body['message'] as Map<String, dynamic>?;
    final rawCalls = msg?['tool_calls'] as List<dynamic>? ?? const [];
    var idx = 0;
    final toolCalls = <AnticToolCall>[
      for (final tc in rawCalls.whereType<Map<String, dynamic>>())
        AnticToolCall(
          id: 'ollama_call_${idx++}',
          name: (tc['function'] as Map<String, dynamic>?)?['name']?.toString() ??
              '',
          arguments: _tryDecodeJsonMap(
            (tc['function'] as Map<String, dynamic>?)?['arguments'],
          ),
        ),
    ];
    return AnticInteractionResponse(
      text: (msg?['content'] as String? ?? '').trim(),
      reasoningText: (msg?['thinking'] as String? ?? '').trim(),
      toolCalls: toolCalls,
      finishReason: body['done_reason']?.toString() ?? 'stop',
      usage: AnticTokenUsage(
        inputTokens: (body['prompt_eval_count'] as num?)?.toInt() ?? 0,
        outputTokens: (body['eval_count'] as num?)?.toInt() ?? 0,
        providerReported:
            body['prompt_eval_count'] != null || body['eval_count'] != null,
      ),
    );
  }

  @override
  List<AnticStreamEvent> parseStreamLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return const [];
    try {
      final map = jsonDecode(trimmed) as Map<String, dynamic>;
      final err = map['error']?.toString().trim() ?? '';
      if (err.isNotEmpty) {
        return [
          AnticStreamEvent(type: AnticStreamEventType.error, text: err),
        ];
      }
      final msg = map['message'] as Map<String, dynamic>?;
      final content = msg?['content'];
      final thinking = msg?['thinking'];
      final rawCalls = msg?['tool_calls'] as List<dynamic>? ?? const [];
      final events = <AnticStreamEvent>[];
      if (thinking is String && thinking.isNotEmpty) {
        events.add(
          AnticStreamEvent(
            type: AnticStreamEventType.reasoningDelta,
            text: thinking,
          ),
        );
      }
      if (content is String && content.isNotEmpty) {
        events.add(
          AnticStreamEvent(
            type: AnticStreamEventType.textDelta,
            text: content,
          ),
        );
      }
      var idx = 0;
      for (final tc in rawCalls.whereType<Map<String, dynamic>>()) {
        events.add(
          AnticStreamEvent(
            type: AnticStreamEventType.toolCall,
            toolCall: AnticToolCall(
              id: 'ollama_stream_call_${DateTime.now().microsecondsSinceEpoch}_${idx++}',
              name: (tc['function'] as Map<String, dynamic>?)?['name']
                      ?.toString() ??
                  '',
              arguments: _tryDecodeJsonMap(
                (tc['function'] as Map<String, dynamic>?)?['arguments'],
              ),
            ),
          ),
        );
      }
      if (map['done'] == true) {
        if (map['prompt_eval_count'] != null || map['eval_count'] != null) {
          events.add(
            AnticStreamEvent(
              type: AnticStreamEventType.usage,
              usage: AnticTokenUsage(
                inputTokens: (map['prompt_eval_count'] as num?)?.toInt() ?? 0,
                outputTokens: (map['eval_count'] as num?)?.toInt() ?? 0,
                providerReported: true,
              ),
            ),
          );
        }
        events.add(const AnticStreamEvent(type: AnticStreamEventType.done));
      }
      return events;
    } catch (_) {}
    return const [];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 6. CUSTOM REQUEST TEMPLATE
// ─────────────────────────────────────────────────────────────────────────────

class CustomRequestTemplate extends OpenAiCompatibleTemplate {
  const CustomRequestTemplate();

  @override
  ProviderRequestTemplateKind get kind =>
      ProviderRequestTemplateKind.customTemplate;

  @override
  PreparedHttpRequest buildRequest(
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) {
    final base = super.buildRequest(req, conn);
    final customPath = req.providerExtras['customPath']?.toString();
    final url = (customPath != null && customPath.isNotEmpty)
        ? '${_cleanBase(conn.endpointUrl)}$customPath'
        : base.url;
    return PreparedHttpRequest(
      method: req.providerExtras['httpMethod']?.toString() ?? base.method,
      url: url,
      headers: base.headers,
      queryParameters: base.queryParameters,
      body: base.body,
    );
  }
}
