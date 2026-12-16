import 'dart:convert';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/universal_connector.dart';
import 'provider_request_templates.dart';

/// Purely configuration-driven AI API connector engine.
/// Transforms ANTIC's canonical [AnticInteractionRequest] into ANY target HTTP
/// API format and normalizes JSON / SSE / NDJSON responses back without
/// hardcoded provider switches.
class UniversalConnectorEngine {
  const UniversalConnectorEngine._();

  static String _cleanBase(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

  /// Builds a ready-to-send [PreparedHttpRequest] from [request], [connection],
  /// and [def]. Validates declared capabilities so unsupported inputs are never
  /// silently discarded.
  static PreparedHttpRequest buildRequest({
    required AnticInteractionRequest request,
    required ProviderConnection connection,
    required UniversalConnectorDefinition def,
  }) {
    // Enforce declared multimodal capabilities honestly.
    final hasImages = request.messages.any(
      (m) => m.parts.any(
        (p) =>
            p.type == AnticContentPartType.imageBase64 ||
            p.type == AnticContentPartType.imageUrl,
      ),
    );
    if (hasImages && !def.supportsVision) {
      throw Exception(
        'Connector "${connection.name}" does not declare vision/image support. Enable Vision in Request settings if the API supports images.',
      );
    }

    final base = _cleanBase(
      connection.endpointUrl.trim().isNotEmpty
          ? connection.endpointUrl
          : def.baseUrl,
    );
    final resolvedPath = def.endpointPath
        .trim()
        .replaceAll('{{model}}', request.modelIdentifier)
        .replaceAll('{model}', request.modelIdentifier);
    final url = resolvedPath.isEmpty
        ? base
        : (resolvedPath.startsWith('http://') ||
                  resolvedPath.startsWith('https://'))
        ? resolvedPath
        : '$base${resolvedPath.startsWith('/') ? resolvedPath : '/$resolvedPath'}';

    final headers = <String, String>{
      'Content-Type': 'application/json',
      for (final e in def.headers.entries)
        e.key: _subString(e.value, request, connection),
    };
    final query = <String, dynamic>{
      for (final e in def.queryParams.entries)
        e.key: _subString(e.value, request, connection),
    };

    final key = connection.apiKey.trim();
    if (key.isNotEmpty) {
      switch (def.authPlacement) {
        case AuthPlacement.bearerHeader:
          headers[def.authFieldName.isEmpty
                  ? 'Authorization'
                  : def.authFieldName] =
              'Bearer $key';
        case AuthPlacement.customHeader:
          headers[def.authFieldName.isEmpty ? 'x-api-key' : def.authFieldName] =
              key;
        case AuthPlacement.queryParam:
          query[def.authFieldName.isEmpty ? 'key' : def.authFieldName] = key;
        case AuthPlacement.none:
          break;
      }
    }

    // Build dynamic variable dictionary for JSON template substitution.
    final serializedMessages = _serializeMessages(request, def);
    final serializedTools = def.supportsTools && request.tools.isNotEmpty
        ? _serializeTools(request.tools, def)
        : null;
    final lastHumanText = request.messages
        .where((m) => m.role == AnticMessageRole.human)
        .lastOrNull
        ?.plainText ?? '';
    final sys = request.composedSystemInstructions;
    final effectiveStream =
        request.stream &&
        def.supportsStreaming &&
        def.streamFormat != ConnectorStreamFormat.none;

    final vars = <String, dynamic>{
      'model': request.modelIdentifier,
      'system': sys.isEmpty ? null : sys,
      'messages': serializedMessages,
      'prompt': lastHumanText,
      'temperature': request.temperature,
      'top_p': request.topP,
      'max_tokens': request.maxTokens,
      'stream': effectiveStream,
      'tools': serializedTools,
      'reasoning_effort':
          (def.supportsReasoning &&
              request.reasoning.enabled &&
              request.reasoning.effort.isNotEmpty)
          ? request.reasoning.effort.toLowerCase()
          : null,
      'response_schema': def.supportsStructuredOutput
          ? request.structuredOutputSchema
          : null,
    };

    final dynamic rawTemplate;
    try {
      rawTemplate = jsonDecode(def.bodyTemplateJson);
    } catch (e) {
      throw Exception('Invalid Request Body JSON template: $e');
    }
    if (rawTemplate is! Map<String, dynamic>) {
      throw Exception('Request Body template must be a JSON object.');
    }

    final resolvedBody = _resolveNode(rawTemplate, vars);
    final bodyMap = resolvedBody is Map<String, dynamic>
        ? resolvedBody
        : <String, dynamic>{};

    return PreparedHttpRequest(
      method: def.httpMethod.trim().isEmpty
          ? 'POST'
          : def.httpMethod.trim().toUpperCase(),
      url: url,
      headers: headers,
      queryParameters: query,
      body: bodyMap,
    );
  }

  /// Extracts a value from nested JSON using dot & bracket notation, e.g.:
  /// - `choices[0].message.content`
  /// - `candidates[0].content.parts[0].text`
  /// - `output[0].content[0].text`
  /// - `message.content`
  static dynamic extractByPath(dynamic root, String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty || root == null) return null;

    dynamic cur = root;
    final segments = _splitPath(trimmed);
    for (final seg in segments) {
      if (cur == null) return null;
      final idxMatch = RegExp(r'^([^[\]]*)\[(\d+)\]$').firstMatch(seg);
      if (idxMatch != null) {
        final key = idxMatch.group(1) ?? '';
        final idx = int.parse(idxMatch.group(2)!);
        if (key.isNotEmpty) {
          if (cur is! Map) return null;
          cur = cur[key];
        }
        if (cur is! List || idx < 0 || idx >= cur.length) return null;
        cur = cur[idx];
      } else {
        if (cur is! Map) return null;
        cur = cur[seg];
      }
    }
    return cur;
  }

  static List<String> _splitPath(String path) {
    final out = <String>[];
    for (final part in path.split('.')) {
      final p = part.trim();
      if (p.isNotEmpty) out.add(p);
    }
    return out;
  }

  /// Normalizes a non-streaming JSON response using [def]'s configured paths.
  static AnticInteractionResponse parseResponse(
    Map<String, dynamic> body,
    UniversalConnectorDefinition def,
  ) {
    if (def.errorPath.isNotEmpty) {
      final errVal = extractByPath(body, def.errorPath);
      if (errVal != null && errVal.toString().trim().isNotEmpty) {
        throw Exception(errVal.toString().trim());
      }
    }

    final textVal = extractByPath(body, def.textPath);
    final text = _stringifyText(textVal);

    final reasoningVal = def.reasoningPath.isEmpty
        ? null
        : extractByPath(body, def.reasoningPath);
    final reasoning = _stringifyText(reasoningVal);

    final toolCalls = _extractToolCalls(
      def.toolCallsPath.isEmpty ? null : extractByPath(body, def.toolCallsPath),
    );

    final finish = def.finishReasonPath.isEmpty
        ? 'completed'
        : (extractByPath(body, def.finishReasonPath)?.toString() ?? 'completed');
    final inTok = def.inputTokensPath.isEmpty
        ? 0
        : ((extractByPath(body, def.inputTokensPath) as num?)?.toInt() ?? 0);
    final outTok = def.outputTokensPath.isEmpty
        ? 0
        : ((extractByPath(body, def.outputTokensPath) as num?)?.toInt() ?? 0);

    return AnticInteractionResponse(
      text: text,
      reasoningText: reasoning,
      toolCalls: toolCalls,
      finishReason: finish,
      usage: AnticTokenUsage(inputTokens: inTok, outputTokens: outTok),
      rawProviderMetadata: body,
    );
  }

  /// Parses one line of SSE or NDJSON stream output using [def]'s stream config.
  static List<AnticStreamEvent> parseStreamLine(
    String line,
    UniversalConnectorDefinition def,
  ) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return const [];

    String payload;
    if (def.streamFormat == ConnectorStreamFormat.sseJson) {
      if (!trimmed.startsWith('data:')) return const [];
      payload = trimmed.substring(5).trim();
      if (payload.isEmpty || payload == def.streamDoneSentinel) {
        return const [AnticStreamEvent(type: AnticStreamEventType.done)];
      }
    } else if (def.streamFormat == ConnectorStreamFormat.ndjson) {
      payload = trimmed;
    } else {
      return const [];
    }

    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) return const [];

      final events = <AnticStreamEvent>[];
      if (def.streamReasoningDeltaPath.isNotEmpty) {
        final r = extractByPath(decoded, def.streamReasoningDeltaPath);
        if (r is String && r.isNotEmpty) {
          events.add(
            AnticStreamEvent(
              type: AnticStreamEventType.reasoningDelta,
              text: r,
            ),
          );
        }
      }
      if (def.streamTextDeltaPath.isNotEmpty) {
        final t = extractByPath(decoded, def.streamTextDeltaPath);
        if (t is String && t.isNotEmpty) {
          events.add(
            AnticStreamEvent(type: AnticStreamEventType.textDelta, text: t),
          );
        }
      }
      if (def.streamFormat == ConnectorStreamFormat.ndjson &&
          decoded['done'] == true) {
        events.add(const AnticStreamEvent(type: AnticStreamEventType.done));
      }
      return events;
    } catch (_) {
      return const [];
    }
  }

  /// Extracts discovered model IDs from a discovery endpoint response.
  static List<String> extractDiscoveredModels(
    dynamic responseBody,
    UniversalConnectorDefinition def,
  ) {
    final listRaw = def.modelsListPath.trim().isEmpty
        ? responseBody
        : extractByPath(responseBody, def.modelsListPath);
    if (listRaw is! List) return const [];
    final out = <String>[];
    for (final item in listRaw) {
      if (item is String && item.trim().isNotEmpty) {
        out.add(item.trim());
      } else if (item is Map) {
        final id = item[def.modelIdField]?.toString().trim() ?? '';
        if (id.isNotEmpty) {
          out.add(id.startsWith('models/') ? id.substring(7) : id);
        }
      }
    }
    return out;
  }

  // ── Internal Helpers ──────────────────────────────────────────────────────

  static String _subString(
    String raw,
    AnticInteractionRequest req,
    ProviderConnection conn,
  ) => raw
      .replaceAll('{{model}}', req.modelIdentifier)
      .replaceAll('{{api_key}}', conn.apiKey.trim());

  static dynamic _resolveNode(dynamic node, Map<String, dynamic> vars) {
    if (node is String) {
      final exact = RegExp(r'^\{\{([a-zA-Z0-9_]+)\}\}$').firstMatch(node.trim());
      if (exact != null) {
        return vars[exact.group(1)!];
      }
      var s = node;
      vars.forEach((k, v) {
        if (v != null && (v is String || v is num || v is bool)) {
          s = s.replaceAll('{{$k}}', '$v');
        }
      });
      return s;
    }
    if (node is List) {
      return [
        for (final item in node)
          if (_resolveNode(item, vars) != null) _resolveNode(item, vars),
      ];
    }
    if (node is Map<String, dynamic>) {
      final out = <String, dynamic>{};
      for (final entry in node.entries) {
        final resolved = _resolveNode(entry.value, vars);
        if (resolved != null) {
          out[entry.key] = resolved;
        }
      }
      return out;
    }
    return node;
  }

  static List<Map<String, dynamic>> _serializeMessages(
    AnticInteractionRequest req,
    UniversalConnectorDefinition def,
  ) {
    final out = <Map<String, dynamic>>[];
    final sys = req.composedSystemInstructions;
    if (def.includeSystemInMessages && sys.isNotEmpty) {
      out.add({'role': def.systemRole, 'content': sys});
    }

    for (final m in req.messages) {
      final role = switch (m.role) {
        AnticMessageRole.human => def.humanRole,
        AnticMessageRole.agent => def.agentRole,
        AnticMessageRole.toolResult => 'tool',
      };

      switch (def.messageFormat) {
        case ConnectorMessageFormat.plainString:
          out.add({'role': role, 'content': m.plainText});

        case ConnectorMessageFormat.openaiParts:
          final hasMedia = m.parts.any(
            (p) => p.type != AnticContentPartType.text,
          );
          if (!hasMedia) {
            out.add({'role': role, 'content': m.plainText});
          } else {
            out.add({
              'role': role,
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
                            : 'data:${p.mimeType ?? 'image/png'};base64,${p.base64Data ?? ''}',
                      },
                    },
              ],
            });
          }

        case ConnectorMessageFormat.anthropicBlocks:
          out.add({
            'role': role,
            'content': [
              for (final p in m.parts)
                if (p.type == AnticContentPartType.text)
                  {'type': 'text', 'text': p.text ?? ''}
                else if (p.type == AnticContentPartType.imageBase64)
                  {
                    'type': 'image',
                    'source': {
                      'type': 'base64',
                      'media_type': p.mimeType ?? 'image/png',
                      'data': p.base64Data ?? '',
                    },
                  },
            ],
          });

        case ConnectorMessageFormat.geminiParts:
          out.add({
            'role': role,
            'parts': [
              for (final p in m.parts)
                if (p.type == AnticContentPartType.text)
                  {'text': p.text ?? ''}
                else if (p.type == AnticContentPartType.imageBase64)
                  {
                    'inlineData': {
                      'mimeType': p.mimeType ?? 'image/png',
                      'data': p.base64Data ?? '',
                    },
                  },
            ],
          });

        case ConnectorMessageFormat.ollamaImages:
          final imgs = [
            for (final p in m.parts)
              if (p.type == AnticContentPartType.imageBase64 &&
                  p.base64Data != null)
                p.base64Data!,
          ];
          out.add({
            'role': role,
            'content': m.plainText,
            if (imgs.isNotEmpty) 'images': imgs,
          });
      }
    }
    return out;
  }

  static List<Map<String, dynamic>> _serializeTools(
    List<AnticToolDefinition> tools,
    UniversalConnectorDefinition def,
  ) {
    if (def.messageFormat == ConnectorMessageFormat.anthropicBlocks) {
      return [
        for (final t in tools)
          {
            'name': t.name,
            'description': t.description,
            'input_schema': t.parametersSchema,
          },
      ];
    }
    return [
      for (final t in tools)
        {
          'type': 'function',
          'function': {
            'name': t.name,
            'description': t.description,
            'parameters': t.parametersSchema,
          },
        },
    ];
  }

  static String _stringifyText(dynamic v) {
    if (v == null) return '';
    if (v is String) return v.trim();
    if (v is List) {
      return v
          .map((e) => e is Map ? (e['text']?.toString() ?? '') : e.toString())
          .where((s) => s.isNotEmpty)
          .join('\n')
          .trim();
    }
    return v.toString().trim();
  }

  static List<AnticToolCall> _extractToolCalls(dynamic raw) {
    if (raw is! List) return const [];
    final out = <AnticToolCall>[];
    var idx = 0;
    for (final item in raw.whereType<Map<String, dynamic>>()) {
      final fn = item['function'] as Map<String, dynamic>?;
      final name = (fn?['name'] ?? item['name'])?.toString() ?? '';
      if (name.isEmpty) continue;
      final argsRaw = fn?['arguments'] ?? item['input'] ?? item['arguments'];
      Map<String, dynamic> args = const {};
      if (argsRaw is Map<String, dynamic>) {
        args = argsRaw;
      } else if (argsRaw is String && argsRaw.trim().isNotEmpty) {
        try {
          final dec = jsonDecode(argsRaw);
          if (dec is Map<String, dynamic>) args = dec;
        } catch (_) {}
      }
      out.add(
        AnticToolCall(
          id: item['id']?.toString() ?? 'call_${idx++}',
          name: name,
          arguments: args,
        ),
      );
    }
    return out;
  }
}
