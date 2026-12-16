import 'dart:convert';

import 'interaction_contract.dart';

/// How canonical ANTIC messages are serialized into the target API's schema.
enum ConnectorMessageFormat {
  plainString('plain_string', 'Standard {role, content: "..."}'),
  openaiParts('openai_parts', 'Multimodal content parts [{type, text/image_url}]'),
  anthropicBlocks('anthropic_blocks', 'Content blocks [{type, text/image/tool_use}]'),
  geminiParts('gemini_parts', 'Parts array {role, parts: [{text/inlineData}]}'),
  ollamaImages('ollama_images', 'Text content + separate images[] array');

  const ConnectorMessageFormat(this.wireName, this.label);

  final String wireName;
  final String label;

  static ConnectorMessageFormat fromWire(String? v) =>
      ConnectorMessageFormat.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => ConnectorMessageFormat.plainString,
      );
}

enum ConnectorStreamFormat {
  none('none', 'Non-streaming (JSON)'),
  sseJson('sse_json', 'SSE (data: {...})'),
  ndjson('ndjson', 'NDJSON (newline JSON)');

  const ConnectorStreamFormat(this.wireName, this.label);

  final String wireName;
  final String label;

  static ConnectorStreamFormat fromWire(String? v) =>
      ConnectorStreamFormat.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => ConnectorStreamFormat.sseJson,
      );
}

/// Complete, provider-independent, importable/exportable AI API connector
/// definition. Drives request construction, authentication, response parsing,
/// streaming, and model discovery purely through configuration.
class UniversalConnectorDefinition {
  const UniversalConnectorDefinition({
    this.connectorVersion = 1,
    this.name = 'Custom API Connector',
    this.baseUrl = '',
    this.httpMethod = 'POST',
    this.endpointPath = '/chat/completions',
    this.authPlacement = AuthPlacement.bearerHeader,
    this.authFieldName = 'Authorization',
    this.headers = const {'Content-Type': 'application/json'},
    this.queryParams = const {},
    this.bodyTemplateJson = _defaultBodyTemplate,
    this.messageFormat = ConnectorMessageFormat.openaiParts,
    this.includeSystemInMessages = true,
    this.humanRole = 'user',
    this.agentRole = 'assistant',
    this.systemRole = 'system',
    this.textPath = 'choices[0].message.content',
    this.reasoningPath = 'choices[0].message.reasoning_content',
    this.toolCallsPath = 'choices[0].message.tool_calls',
    this.finishReasonPath = 'choices[0].finish_reason',
    this.inputTokensPath = 'usage.prompt_tokens',
    this.outputTokensPath = 'usage.completion_tokens',
    this.errorPath = 'error.message',
    this.streamFormat = ConnectorStreamFormat.sseJson,
    this.streamTextDeltaPath = 'choices[0].delta.content',
    this.streamReasoningDeltaPath = 'choices[0].delta.reasoning_content',
    this.streamDoneSentinel = '[DONE]',
    this.modelsDiscoveryPath = '/models',
    this.modelsListPath = 'data',
    this.modelIdField = 'id',
    this.supportsVision = true,
    this.supportsAudio = false,
    this.supportsTools = true,
    this.supportsStreaming = true,
    this.supportsReasoning = false,
    this.supportsStructuredOutput = false,
  });

  static const String _defaultBodyTemplate = '''{
  "model": "{{model}}",
  "messages": "{{messages}}",
  "temperature": "{{temperature}}",
  "max_tokens": "{{max_tokens}}",
  "stream": "{{stream}}"
}''';

  final int connectorVersion;
  final String name;
  final String baseUrl;
  final String httpMethod;
  final String endpointPath;
  final AuthPlacement authPlacement;
  final String authFieldName;
  final Map<String, String> headers;
  final Map<String, String> queryParams;

  // Request construction
  final String bodyTemplateJson;
  final ConnectorMessageFormat messageFormat;
  final bool includeSystemInMessages;
  final String humanRole;
  final String agentRole;
  final String systemRole;

  // Response & streaming parsing (independently configurable)
  final String textPath;
  final String reasoningPath;
  final String toolCallsPath;
  final String finishReasonPath;
  final String inputTokensPath;
  final String outputTokensPath;
  final String errorPath;
  final ConnectorStreamFormat streamFormat;
  final String streamTextDeltaPath;
  final String streamReasoningDeltaPath;
  final String streamDoneSentinel;

  // Model discovery
  final String modelsDiscoveryPath;
  final String modelsListPath;
  final String modelIdField;

  // Explicit capabilities
  final bool supportsVision;
  final bool supportsAudio;
  final bool supportsTools;
  final bool supportsStreaming;
  final bool supportsReasoning;
  final bool supportsStructuredOutput;

  UniversalConnectorDefinition copyWith({
    String? name,
    String? baseUrl,
    String? httpMethod,
    String? endpointPath,
    AuthPlacement? authPlacement,
    String? authFieldName,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    String? bodyTemplateJson,
    ConnectorMessageFormat? messageFormat,
    bool? includeSystemInMessages,
    String? humanRole,
    String? agentRole,
    String? systemRole,
    String? textPath,
    String? reasoningPath,
    String? toolCallsPath,
    String? finishReasonPath,
    String? inputTokensPath,
    String? outputTokensPath,
    String? errorPath,
    ConnectorStreamFormat? streamFormat,
    String? streamTextDeltaPath,
    String? streamReasoningDeltaPath,
    String? streamDoneSentinel,
    String? modelsDiscoveryPath,
    String? modelsListPath,
    String? modelIdField,
    bool? supportsVision,
    bool? supportsAudio,
    bool? supportsTools,
    bool? supportsStreaming,
    bool? supportsReasoning,
    bool? supportsStructuredOutput,
  }) => UniversalConnectorDefinition(
    connectorVersion: connectorVersion,
    name: name ?? this.name,
    baseUrl: baseUrl ?? this.baseUrl,
    httpMethod: httpMethod ?? this.httpMethod,
    endpointPath: endpointPath ?? this.endpointPath,
    authPlacement: authPlacement ?? this.authPlacement,
    authFieldName: authFieldName ?? this.authFieldName,
    headers: headers ?? this.headers,
    queryParams: queryParams ?? this.queryParams,
    bodyTemplateJson: bodyTemplateJson ?? this.bodyTemplateJson,
    messageFormat: messageFormat ?? this.messageFormat,
    includeSystemInMessages:
        includeSystemInMessages ?? this.includeSystemInMessages,
    humanRole: humanRole ?? this.humanRole,
    agentRole: agentRole ?? this.agentRole,
    systemRole: systemRole ?? this.systemRole,
    textPath: textPath ?? this.textPath,
    reasoningPath: reasoningPath ?? this.reasoningPath,
    toolCallsPath: toolCallsPath ?? this.toolCallsPath,
    finishReasonPath: finishReasonPath ?? this.finishReasonPath,
    inputTokensPath: inputTokensPath ?? this.inputTokensPath,
    outputTokensPath: outputTokensPath ?? this.outputTokensPath,
    errorPath: errorPath ?? this.errorPath,
    streamFormat: streamFormat ?? this.streamFormat,
    streamTextDeltaPath: streamTextDeltaPath ?? this.streamTextDeltaPath,
    streamReasoningDeltaPath:
        streamReasoningDeltaPath ?? this.streamReasoningDeltaPath,
    streamDoneSentinel: streamDoneSentinel ?? this.streamDoneSentinel,
    modelsDiscoveryPath: modelsDiscoveryPath ?? this.modelsDiscoveryPath,
    modelsListPath: modelsListPath ?? this.modelsListPath,
    modelIdField: modelIdField ?? this.modelIdField,
    supportsVision: supportsVision ?? this.supportsVision,
    supportsAudio: supportsAudio ?? this.supportsAudio,
    supportsTools: supportsTools ?? this.supportsTools,
    supportsStreaming: supportsStreaming ?? this.supportsStreaming,
    supportsReasoning: supportsReasoning ?? this.supportsReasoning,
    supportsStructuredOutput:
        supportsStructuredOutput ?? this.supportsStructuredOutput,
  );

  Map<String, dynamic> toJson() => {
    'connectorVersion': connectorVersion,
    'name': name,
    'baseUrl': baseUrl,
    'httpMethod': httpMethod,
    'endpointPath': endpointPath,
    'authPlacement': authPlacement.wireName,
    'authFieldName': authFieldName,
    'headers': headers,
    'queryParams': queryParams,
    'bodyTemplateJson': bodyTemplateJson,
    'messageFormat': messageFormat.wireName,
    'includeSystemInMessages': includeSystemInMessages,
    'humanRole': humanRole,
    'agentRole': agentRole,
    'systemRole': systemRole,
    'textPath': textPath,
    'reasoningPath': reasoningPath,
    'toolCallsPath': toolCallsPath,
    'finishReasonPath': finishReasonPath,
    'inputTokensPath': inputTokensPath,
    'outputTokensPath': outputTokensPath,
    'errorPath': errorPath,
    'streamFormat': streamFormat.wireName,
    'streamTextDeltaPath': streamTextDeltaPath,
    'streamReasoningDeltaPath': streamReasoningDeltaPath,
    'streamDoneSentinel': streamDoneSentinel,
    'modelsDiscoveryPath': modelsDiscoveryPath,
    'modelsListPath': modelsListPath,
    'modelIdField': modelIdField,
    'supportsVision': supportsVision,
    'supportsAudio': supportsAudio,
    'supportsTools': supportsTools,
    'supportsStreaming': supportsStreaming,
    'supportsReasoning': supportsReasoning,
    'supportsStructuredOutput': supportsStructuredOutput,
  };

  factory UniversalConnectorDefinition.fromJson(Map<String, dynamic> j) {
    Map<String, String> strMap(dynamic raw) {
      if (raw is! Map) return const {};
      return {for (final e in raw.entries) e.key.toString(): e.value.toString()};
    }

    return UniversalConnectorDefinition(
      connectorVersion: (j['connectorVersion'] as num?)?.toInt() ?? 1,
      name: j['name']?.toString() ?? 'Custom API Connector',
      baseUrl: j['baseUrl']?.toString() ?? '',
      httpMethod: j['httpMethod']?.toString() ?? 'POST',
      endpointPath: j['endpointPath']?.toString() ?? '/chat/completions',
      authPlacement: AuthPlacement.fromWire(j['authPlacement']?.toString()),
      authFieldName: j['authFieldName']?.toString() ?? 'Authorization',
      headers: strMap(j['headers']).isEmpty
          ? const {'Content-Type': 'application/json'}
          : strMap(j['headers']),
      queryParams: strMap(j['queryParams']),
      bodyTemplateJson:
          j['bodyTemplateJson']?.toString() ?? _defaultBodyTemplate,
      messageFormat: ConnectorMessageFormat.fromWire(
        j['messageFormat']?.toString(),
      ),
      includeSystemInMessages: j['includeSystemInMessages'] as bool? ?? true,
      humanRole: j['humanRole']?.toString() ?? 'user',
      agentRole: j['agentRole']?.toString() ?? 'assistant',
      systemRole: j['systemRole']?.toString() ?? 'system',
      textPath: j['textPath']?.toString() ?? 'choices[0].message.content',
      reasoningPath: j['reasoningPath']?.toString() ?? '',
      toolCallsPath: j['toolCallsPath']?.toString() ?? '',
      finishReasonPath: j['finishReasonPath']?.toString() ?? '',
      inputTokensPath: j['inputTokensPath']?.toString() ?? '',
      outputTokensPath: j['outputTokensPath']?.toString() ?? '',
      errorPath: j['errorPath']?.toString() ?? 'error.message',
      streamFormat: ConnectorStreamFormat.fromWire(
        j['streamFormat']?.toString(),
      ),
      streamTextDeltaPath:
          j['streamTextDeltaPath']?.toString() ?? 'choices[0].delta.content',
      streamReasoningDeltaPath:
          j['streamReasoningDeltaPath']?.toString() ?? '',
      streamDoneSentinel: j['streamDoneSentinel']?.toString() ?? '[DONE]',
      modelsDiscoveryPath: j['modelsDiscoveryPath']?.toString() ?? '/models',
      modelsListPath: j['modelsListPath']?.toString() ?? 'data',
      modelIdField: j['modelIdField']?.toString() ?? 'id',
      supportsVision: j['supportsVision'] as bool? ?? true,
      supportsAudio: j['supportsAudio'] as bool? ?? false,
      supportsTools: j['supportsTools'] as bool? ?? true,
      supportsStreaming: j['supportsStreaming'] as bool? ?? true,
      supportsReasoning: j['supportsReasoning'] as bool? ?? false,
      supportsStructuredOutput:
          j['supportsStructuredOutput'] as bool? ?? false,
    );
  }

  /// Attempts to decode a [UniversalConnectorDefinition] from stored JSON.
  /// Returns `null` if [raw] is not a universal connector definition.
  static UniversalConnectorDefinition? tryParse(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> &&
          decoded.containsKey('connectorVersion')) {
        return UniversalConnectorDefinition.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}

/// Optional reusable integration blueprints (starting points — never mandatory
/// provider selection). Users can load, customize, export, or import any JSON.
class UniversalConnectorBlueprints {
  const UniversalConnectorBlueprints._();

  static const Map<String, UniversalConnectorDefinition> all = {
    'Chat Completions (JSON / SSE)': UniversalConnectorDefinition(
      name: 'Chat Completions API',
      baseUrl: 'https://api.example.com/v1',
      endpointPath: '/chat/completions',
      authPlacement: AuthPlacement.bearerHeader,
      authFieldName: 'Authorization',
      messageFormat: ConnectorMessageFormat.openaiParts,
      includeSystemInMessages: true,
      bodyTemplateJson: '''{
  "model": "{{model}}",
  "messages": "{{messages}}",
  "temperature": "{{temperature}}",
  "max_tokens": "{{max_tokens}}",
  "stream": "{{stream}}",
  "tools": "{{tools}}"
}''',
      textPath: 'choices[0].message.content',
      reasoningPath: 'choices[0].message.reasoning_content',
      toolCallsPath: 'choices[0].message.tool_calls',
      finishReasonPath: 'choices[0].finish_reason',
      inputTokensPath: 'usage.prompt_tokens',
      outputTokensPath: 'usage.completion_tokens',
      streamFormat: ConnectorStreamFormat.sseJson,
      streamTextDeltaPath: 'choices[0].delta.content',
      streamReasoningDeltaPath: 'choices[0].delta.reasoning_content',
      modelsDiscoveryPath: '/models',
      modelsListPath: 'data',
      modelIdField: 'id',
      supportsVision: true,
      supportsTools: true,
      supportsStreaming: true,
      supportsReasoning: true,
    ),
    'Responses API (/responses)': UniversalConnectorDefinition(
      name: 'Responses API',
      baseUrl: 'https://api.openai.com/v1',
      endpointPath: '/responses',
      authPlacement: AuthPlacement.bearerHeader,
      authFieldName: 'Authorization',
      messageFormat: ConnectorMessageFormat.openaiParts,
      includeSystemInMessages: false,
      bodyTemplateJson: '''{
  "model": "{{model}}",
  "instructions": "{{system}}",
  "input": "{{messages}}",
  "temperature": "{{temperature}}",
  "max_output_tokens": "{{max_tokens}}",
  "stream": "{{stream}}"
}''',
      textPath: 'output[0].content[0].text',
      finishReasonPath: 'status',
      inputTokensPath: 'usage.input_tokens',
      outputTokensPath: 'usage.output_tokens',
      streamFormat: ConnectorStreamFormat.sseJson,
      streamTextDeltaPath: 'delta',
      modelsDiscoveryPath: '/models',
      modelsListPath: 'data',
      modelIdField: 'id',
      supportsVision: true,
      supportsTools: true,
      supportsStreaming: true,
      supportsReasoning: true,
    ),
    'Messages API (x-api-key)': UniversalConnectorDefinition(
      name: 'Messages API',
      baseUrl: 'https://api.anthropic.com/v1',
      endpointPath: '/messages',
      authPlacement: AuthPlacement.customHeader,
      authFieldName: 'x-api-key',
      headers: {
        'Content-Type': 'application/json',
        'anthropic-version': '2023-06-01',
      },
      messageFormat: ConnectorMessageFormat.anthropicBlocks,
      includeSystemInMessages: false,
      bodyTemplateJson: '''{
  "model": "{{model}}",
  "system": "{{system}}",
  "messages": "{{messages}}",
  "max_tokens": "{{max_tokens}}",
  "temperature": "{{temperature}}",
  "stream": "{{stream}}"
}''',
      textPath: 'content[0].text',
      finishReasonPath: 'stop_reason',
      inputTokensPath: 'usage.input_tokens',
      outputTokensPath: 'usage.output_tokens',
      errorPath: 'error.message',
      streamFormat: ConnectorStreamFormat.sseJson,
      streamTextDeltaPath: 'delta.text',
      modelsDiscoveryPath: '/models',
      modelsListPath: 'data',
      modelIdField: 'id',
      supportsVision: true,
      supportsTools: true,
      supportsStreaming: true,
      supportsReasoning: true,
    ),
    'GenerateContent API (?key=)': UniversalConnectorDefinition(
      name: 'GenerateContent API',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      endpointPath: '/models/{{model}}:generateContent',
      authPlacement: AuthPlacement.queryParam,
      authFieldName: 'key',
      messageFormat: ConnectorMessageFormat.geminiParts,
      includeSystemInMessages: false,
      agentRole: 'model',
      bodyTemplateJson: '''{
  "contents": "{{messages}}",
  "generationConfig": {
    "temperature": "{{temperature}}",
    "maxOutputTokens": "{{max_tokens}}"
  }
}''',
      textPath: 'candidates[0].content.parts[0].text',
      finishReasonPath: 'candidates[0].finishReason',
      inputTokensPath: 'usageMetadata.promptTokenCount',
      outputTokensPath: 'usageMetadata.candidatesTokenCount',
      errorPath: 'error.message',
      streamFormat: ConnectorStreamFormat.none,
      modelsDiscoveryPath: '/models',
      modelsListPath: 'models',
      modelIdField: 'name',
      supportsVision: true,
      supportsAudio: true,
      supportsTools: true,
      supportsStreaming: false,
      supportsReasoning: true,
    ),
    'NDJSON Local Chat (/api/chat)': UniversalConnectorDefinition(
      name: 'Local NDJSON Chat API',
      baseUrl: 'http://127.0.0.1:11434',
      endpointPath: '/api/chat',
      authPlacement: AuthPlacement.none,
      authFieldName: '',
      messageFormat: ConnectorMessageFormat.ollamaImages,
      includeSystemInMessages: true,
      bodyTemplateJson: '''{
  "model": "{{model}}",
  "messages": "{{messages}}",
  "stream": "{{stream}}",
  "options": {
    "temperature": "{{temperature}}",
    "num_predict": "{{max_tokens}}"
  }
}''',
      textPath: 'message.content',
      toolCallsPath: 'message.tool_calls',
      finishReasonPath: 'done_reason',
      inputTokensPath: 'prompt_eval_count',
      outputTokensPath: 'eval_count',
      errorPath: 'error',
      streamFormat: ConnectorStreamFormat.ndjson,
      streamTextDeltaPath: 'message.content',
      streamDoneSentinel: 'done=true',
      modelsDiscoveryPath: '/api/tags',
      modelsListPath: 'models',
      modelIdField: 'name',
      supportsVision: true,
      supportsTools: true,
      supportsStreaming: true,
    ),
    'Minimal Custom JSON API': UniversalConnectorDefinition(
      name: 'Minimal Custom API',
      baseUrl: 'http://127.0.0.1:8080',
      endpointPath: '/generate',
      authPlacement: AuthPlacement.none,
      authFieldName: '',
      messageFormat: ConnectorMessageFormat.plainString,
      includeSystemInMessages: true,
      bodyTemplateJson: '''{
  "model": "{{model}}",
  "prompt": "{{prompt}}",
  "temperature": "{{temperature}}"
}''',
      textPath: 'output',
      errorPath: 'error',
      streamFormat: ConnectorStreamFormat.none,
      modelsDiscoveryPath: '',
      supportsVision: false,
      supportsTools: false,
      supportsStreaming: false,
    ),
  };
}

/// Imports either an exported ANTIC Connector JSON or an OpenAPI 3.x JSON spec
/// into a ready-to-use [UniversalConnectorDefinition].
class UniversalConnectorImporter {
  const UniversalConnectorImporter._();

  static UniversalConnectorDefinition importJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Imported specification must be a JSON object.');
    }

    // 1. Native ANTIC connector definition JSON
    if (decoded.containsKey('connectorVersion') ||
        decoded.containsKey('bodyTemplateJson')) {
      return UniversalConnectorDefinition.fromJson(decoded);
    }

    // 2. OpenAPI 3.x / Swagger 2.0 JSON specification
    if (decoded.containsKey('openapi') || decoded.containsKey('paths')) {
      final info = decoded['info'] as Map<String, dynamic>?;
      final title = info?['title']?.toString() ?? 'Imported OpenAPI Connector';
      final servers = decoded['servers'] as List<dynamic>? ?? const [];
      final firstServer = servers.firstOrNull as Map<String, dynamic>?;
      final baseUrl = firstServer?['url']?.toString() ?? '';

      // Detect first POST path
      var method = 'POST';
      var path = '/chat/completions';
      final paths = decoded['paths'] as Map<String, dynamic>? ?? const {};
      for (final entry in paths.entries) {
        final ops = entry.value;
        if (ops is Map<String, dynamic> && ops.containsKey('post')) {
          path = entry.key.replaceAll('{model}', '{{model}}');
          method = 'POST';
          break;
        }
      }

      // Detect auth strategy from components.securitySchemes
      var authPlacement = AuthPlacement.bearerHeader;
      var authField = 'Authorization';
      final components = decoded['components'] as Map<String, dynamic>?;
      final schemes =
          components?['securitySchemes'] as Map<String, dynamic>? ?? const {};
      for (final s in schemes.values.whereType<Map<String, dynamic>>()) {
        final type = s['type']?.toString().toLowerCase() ?? '';
        if (type == 'apikey') {
          final loc = s['in']?.toString().toLowerCase() ?? 'header';
          authField = s['name']?.toString() ?? 'x-api-key';
          authPlacement = loc == 'query'
              ? AuthPlacement.queryParam
              : AuthPlacement.customHeader;
          break;
        } else if (type == 'http' &&
            (s['scheme']?.toString().toLowerCase() ?? '') == 'bearer') {
          authPlacement = AuthPlacement.bearerHeader;
          authField = 'Authorization';
          break;
        }
      }

      return UniversalConnectorDefinition(
        name: title,
        baseUrl: baseUrl,
        httpMethod: method,
        endpointPath: path,
        authPlacement: authPlacement,
        authFieldName: authField,
      );
    }

    throw Exception(
      'Unrecognized JSON format. Provide an ANTIC Connector JSON or OpenAPI 3.x JSON specification.',
    );
  }
}
